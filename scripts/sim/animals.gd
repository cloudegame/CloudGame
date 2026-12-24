extends RefCounted
## Дикие животные (этап F): популяции по участкам мира, а не поштучно.
##
## Четыре вида: олень и заяц (травоядные), волк и бурый медведь (хищники).
## У каждого участка карты (chunk) — численность каждого вида. Раз в месяц (через планировщик):
## 1. Травоядные растут к ёмкости участка (растительность от биома и плодородия; зимой в холодных биомах меньше).
##    Детёныши появляются весной и летом. Травоядные делят корм между собой (конкуренция).
## 2. Хищники едят травоядных (насыщение: сытый хищник больше не охотится). Их ёмкость — от добычи
##    в участке: нет добычи — хищники голодают и уходят (модель Лесли — Гауэра, устойчивая).
## 3. Расселение и миграции: часть зверей уходит в соседние участки, где есть свободное место;
##    при тесноте и голоде — больше. Зимой ёмкость тундры и гор падает, и олени уходят в леса,
##    весной возвращаются — сезонная миграция получается сама.
## 4. Год от года участок то урожайный, то скудный (случайность через world.rng — детерминированно).
## Медведь зимой спит в берлоге: не охотится, не размножается и не уходит.
## Люди охотятся на оленей и зайцев (этап G2, hunt()); засуха и холодная зима уменьшают урожайность года
## участка (scale_year_quality(), катаклизмы — disasters.gd).
##
## Только RefCounted и массивы: без узлов Godot. Отображение читает численность через count()/population().

const Calendar = preload("res://scripts/sim/calendar.gd")
const Climate = preload("res://scripts/sim/climate.gd")

const HERBIVORE := 0
const PREDATOR := 1

## Номера видов (порядок в SPECIES).
const DEER := 0
const HARE := 1
const WOLF := 2
const BEAR := 3

## Виды. habitat и winter — по номерам биомов WorldMap.BIOME_* (вода, тундра, тайга, смешанный лес,
## широколиственный лес, степь, холодная пустыня, болото, горы, снега, побережье, джунгли, саванна,
## жаркая пустыня). В тропиках зимы нет: winter = 1.
## habitat — насколько биом подходит (0…1); winter — какая доля ёмкости остаётся зимой (снег, нет корма).
## Травоядные: density — зверей на клетку при лучшем биоме и корме, growth — прирост в год (доля),
## food — сколько «пищи» хищника в одном звере (олень = 1).
## Хищники: per_food — хищников на единицу пищи в участке (их ёмкость), need — сколько пищи
## съедает один хищник за год, half — пища в участке, при которой хищник сыт наполовину,
## growth — прирост в год, prey — кого ест и насколько охотно (0…1).
const SPECIES := [
	{
		"id": "deer",
		"name": "олени",
		"diet": HERBIVORE,
		"habitat": [0.0, 0.25, 0.6, 1.0, 1.0, 0.45, 0.0, 0.35, 0.35, 0.0, 0.35, 0.3, 0.5, 0.0],
		"winter": [1.0, 0.15, 0.6, 0.85, 0.9, 0.7, 1.0, 0.6, 0.2, 1.0, 0.8, 1.0, 1.0, 1.0],
		"density": 2.0,
		"growth": 0.45,
		"food": 1.0,
	},
	{
		"id": "hare",
		"name": "зайцы",
		"diet": HERBIVORE,
		"habitat": [0.0, 0.35, 0.4, 0.7, 0.6, 1.0, 0.1, 0.2, 0.25, 0.0, 0.55, 0.1, 0.7, 0.1],
		"winter": [1.0, 0.5, 0.75, 0.85, 0.9, 0.8, 1.0, 0.6, 0.4, 1.0, 0.85, 1.0, 1.0, 1.0],
		"density": 6.0,
		"growth": 1.2,
		"food": 0.08,
	},
	{
		"id": "wolf",
		"name": "волки",
		"diet": PREDATOR,
		"habitat": [0.0, 0.7, 1.0, 1.0, 0.8, 1.0, 0.2, 0.5, 0.7, 0.0, 0.6, 0.2, 0.6, 0.2],
		"per_food": 0.03,
		"need": 9.0,
		"half": 150.0,
		"growth": 0.35,
		"prey": [1.0, 0.8, 0.0, 0.0],
	},
	{
		"id": "bear",
		"name": "медведи",
		"diet": PREDATOR,
		"habitat": [0.0, 0.3, 1.0, 1.0, 0.85, 0.25, 0.0, 0.7, 0.75, 0.0, 0.3, 0.3, 0.05, 0.0],
		"per_food": 0.03,
		"need": 4.0,
		"half": 200.0,
		"growth": 0.3,
		"prey": [1.0, 0.3, 0.0, 0.0],
	},
]

const MONTHS_PER_YEAR := 12
const DT := 1.0 / MONTHS_PER_YEAR  # шаг — месяц, доля года

## Корм клетки для травоядных: VEG_BASE + плодородие (не больше 1).
const VEG_BASE := 0.2
## Доля ёмкости соседнего травоядного, которая давит на вид (олени и зайцы делят траву не полностью).
const COMPETITION := 0.3
## Зима: вес зимы по месяцам (1 — полная зима, 0 — лето). Январь — первый. Таблица для севера:
## в южном полушарии месяц сдвигается на полгода (Climate.season_month).
const WINTER_WEIGHT := [1.0, 1.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 1.0]
## Рождения травоядных по месяцам (в среднем 1): весной и в начале лета.
const BIRTH_SEASON := [0.0, 0.0, 0.5, 2.5, 3.5, 3.0, 1.5, 0.5, 0.5, 0.0, 0.0, 0.0]
## Медведь спит с ноября по март включительно (номера месяцев 1…12, для севера; на юге — со сдвигом
## на полгода).
const BEAR_SLEEP_MONTHS := [11, 12, 1, 2, 3]
## Медведь спит только там, где есть зима: средняя температура суши участка ниже этой, °C
## (как COLD_MAX_T у катаклизмов; в тропиках и субтропиках зимы нет).
const BEAR_SLEEP_MAX_T := 16.0
const SLEEP_DEATH := 0.05  # доля спящих медведей, погибших за зиму (за год сна)
## Голод хищника, когда добычи в участке нет совсем: такая доля погибает за год.
const STARVE_DEATH := 1.5
## Расселение: каждый месяц уходит DISPERSE_BASE зверей, при тесноте больше —
## DISPERSE_CROWD × (теснота − 1), но не больше DISPERSE_MAX.
const DISPERSE_BASE := 0.02
const DISPERSE_CROWD := 0.6
const DISPERSE_MAX := 0.5
## Тяга к простору: если у соседа свободнее на d (доля ёмкости), уходит ещё DISPERSE_PULL × d зверей.
## Так весной стада возвращаются на летние пастбища, откуда зимой их выгнал голод.
const DISPERSE_PULL := 0.3
## Меньше стольких зверей из участка не уходит (иначе расселение дробит стаю на доли зверя).
const MIN_GROUP := 1.0
## Урожайность года: ёмкость участка × случайное число от 1 − YEAR_SPREAD до 1 + YEAR_SPREAD.
const YEAR_SPREAD := 0.15
## Начальное заселение: травоядные — эта доля ёмкости, хищники — эта доля своей ёмкости.
const START_FILL := 0.6
## За месяц хищники съедают не больше этой доли своей добычи в участке.
const MAX_EATEN := 0.5
## Хищников больше ёмкости: гибель растёт с перенаселением, но не больше, чем при PREDATOR_CROWD_MAX × ёмкости.
const PREDATOR_CROWD_MAX := 3.0
## Меньше этого зверей в участке — вид там вымер (не держим «пололеня»).
const MIN_POP := 0.5
## Охота людей не опускает вид в участке ниже стольких зверей.
const HUNT_KEEP := 2.0

var map
var rng: RandomNumberGenerator
var chunk_count := 0
var month := 1  # текущий месяц (1…12), обновляется каждый шаг

## Численность: плоский массив, индекс = вид × chunk_count + участок (участок = cy * chunks_x + cx).
var pop := PackedFloat32Array()
## Сколько зверей каждого вида добыли люди с начала мира (для отчётов и тестов).
var hunted := PackedFloat32Array()
## Ёмкость травоядного летом и зимой (без урожайности года) — индекс как у pop.
var _k_summer := PackedFloat32Array()
var _k_winter := PackedFloat32Array()
## Участок в южном полушарии (1) — сезоны там на полгода позже.
var _south := PackedByteArray()
## В участке есть зима, при которой медведь спит (1).
var _cold := PackedByteArray()
## Средняя пригодность участка для хищника (0…1) — индекс как у pop (у травоядных нули).
var _habitat := PackedFloat32Array()
var _year_quality := PackedFloat32Array()  # урожайность года по участкам
var _land_cells := PackedInt32Array()  # клеток суши в участке
var _neighbors: Array = []  # соседи участка по сторонам (только участки с сушей): PackedInt32Array


func _init(world_map = null, world_rng: RandomNumberGenerator = null) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if world_map == null:
		return
	map = world_map
	rng = world_rng
	chunk_count = map.chunk_count()
	_year_quality.resize(chunk_count)
	_year_quality.fill(1.0)
	hunted.resize(SPECIES.size())
	_build_capacity()
	_build_neighbors()
	_populate()


func species_count() -> int:
	return SPECIES.size()


func species_id(s: int) -> String:
	return SPECIES[s]["id"]


func species_name(s: int) -> String:
	return SPECIES[s]["name"]


func is_predator(s: int) -> bool:
	return SPECIES[s]["diet"] == PREDATOR


func chunk_index(cx: int, cy: int) -> int:
	return cy * map.chunks_x + cx


## Численность вида в участке (дробная: так считает модель).
func population(s: int, chunk: int) -> float:
	return pop[s * chunk_count + chunk]


## Численность вида в участке (cx, cy) целым числом зверей.
func count(s: int, cx: int, cy: int) -> int:
	return int(round(pop[s * chunk_count + chunk_index(cx, cy)]))


## Сколько зверей вида во всём мире.
func total(s: int) -> float:
	var sum := 0.0
	var base := s * chunk_count
	for c in chunk_count:
		sum += pop[base + c]
	return sum


## Клеток суши в участке.
func land_cells(chunk: int) -> int:
	return _land_cells[chunk]


## Ёмкость участка для вида в месяц m (с урожайностью года): сколько зверей он может прокормить.
func capacity(s: int, chunk: int, m: int = -1) -> float:
	if m < 0:
		m = month
	if is_predator(s):
		return _predator_capacity(s, chunk)
	var i: int = s * chunk_count + chunk
	return lerpf(_k_summer[i], _k_winter[i], WINTER_WEIGHT[season_month(chunk, m) - 1]) * _year_quality[chunk]


## Месяц сезона в участке: на юге времена года на полгода позже (Climate.season_month).
func season_month(chunk: int, m: int = -1) -> int:
	if m < 0:
		m = month
	return Climate.season_month(m, 1.0) if _south[chunk] else m


## Участок в южном полушарии.
func is_south(chunk: int) -> bool:
	return _south[chunk] == 1


## Летняя и зимняя ёмкость травоядного без урожайности года (для тестов и отображения).
func summer_capacity(s: int, chunk: int) -> float:
	return _k_summer[s * chunk_count + chunk]


func winter_capacity(s: int, chunk: int) -> float:
	return _k_winter[s * chunk_count + chunk]


## Пригодность участка для хищника (0…1).
func habitat(s: int, chunk: int) -> float:
	return _habitat[s * chunk_count + chunk]


## Пища хищника в участке: травоядные, взвешенные по сытности и охоте вида.
func prey_food(s: int, chunk: int) -> float:
	var prey: Array = SPECIES[s]["prey"]
	var f := 0.0
	for p in prey.size():
		if prey[p] > 0.0:
			f += pop[p * chunk_count + chunk] * SPECIES[p]["food"] * prey[p]
	return f


## Урожайность года в участке умножить на k (катаклизмы: засуха, холодная зима — disasters.gd).
## Вызывается после броска урожайности в январе и действует до конца года.
func scale_year_quality(chunk: int, k: float) -> void:
	_year_quality[chunk] *= k


## Люди охотятся (этап G2): забрать до n зверей вида s из участка. Возвращает, сколько добыто.
## В участке всегда остаётся не меньше HUNT_KEEP зверей: охота не выбивает вид до нуля.
func hunt(s: int, chunk: int, n: float) -> float:
	var i: int = s * chunk_count + chunk
	var taken := clampf(minf(n, pop[i] - HUNT_KEEP), 0.0, pop[i])
	pop[i] -= taken
	hunted[s] += taken
	return taken


## Вид s спит в участке в месяц m (1…12; по умолчанию текущий): только медведь, только где есть зима,
## и в зимние месяцы своего полушария.
func is_sleeping(s: int, chunk: int, m: int = -1) -> bool:
	if s != BEAR or not _cold[chunk]:
		return false
	return season_month(chunk, m) in BEAR_SLEEP_MONTHS


## Шаг месяца (подписка на планировщик). cal — календарь мира, его месяц уже новый.
func step_month(cal) -> void:
	month = cal.month()
	if month == 1:
		_roll_year()
	_step_herbivores_and_predation()
	_step_predators()
	for s in SPECIES.size():
		_disperse(s)
	_clear_tiny()


## --------------------------------------------------------------- построение


func _build_capacity() -> void:
	var cw: int = map.chunks_x
	var cs: int = map.chunk_size
	var n_species := SPECIES.size()
	var n := n_species * chunk_count
	pop.resize(n)
	_k_summer.resize(n)
	_k_winter.resize(n)
	_habitat.resize(n)
	_land_cells.resize(chunk_count)
	var t_sum := PackedFloat32Array()
	t_sum.resize(chunk_count)
	for y in map.height:
		var cy: int = y / cs
		for x in map.width:
			var i: int = y * map.width + x
			var b: int = map.biome[i]
			if b == map.BIOME_NONE:
				continue  # море и озёра
			var c: int = cy * cw + x / cs
			_land_cells[c] += 1
			t_sum[c] += map.temperature[i]
			var veg := minf(VEG_BASE + map.fertility[i], 1.0)
			for s in n_species:
				var sp: Dictionary = SPECIES[s]
				var hab: float = sp["habitat"][b]
				var si := s * chunk_count + c
				if sp["diet"] == HERBIVORE:
					var k: float = hab * veg * sp["density"]
					_k_summer[si] += k
					_k_winter[si] += k * sp["winter"][b]
				else:
					_habitat[si] += hab
	# Пригодность для хищников — средняя по клеткам участка (вода считается непригодной).
	var cells := float(cs * cs)
	for i in n:
		_habitat[i] /= cells
	# Полушарие — по широте середины участка; зима — по средней температуре его суши.
	_south.resize(chunk_count)
	_cold.resize(chunk_count)
	for c in chunk_count:
		var mid_y: int = (c / cw) * cs + cs / 2
		_south[c] = 1 if Climate.latitude(mid_y, map.height) > 0.0 else 0
		_cold[c] = 1 if _land_cells[c] > 0 and t_sum[c] / _land_cells[c] < BEAR_SLEEP_MAX_T else 0


func _build_neighbors() -> void:
	var cw: int = map.chunks_x
	var ch: int = map.chunks_y
	for c in chunk_count:
		var list := PackedInt32Array()
		var cx := c % cw
		var cy := c / cw
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= cw or ny >= ch:
				continue
			var o: int = ny * cw + nx
			if _land_cells[o] > 0:
				list.append(o)
		_neighbors.append(list)


## Начальные популяции: травоядные — доля летней ёмкости, хищники — доля ёмкости по этой добыче.
func _populate() -> void:
	for s in SPECIES.size():
		if not is_predator(s):
			for c in chunk_count:
				pop[s * chunk_count + c] = _k_summer[s * chunk_count + c] * START_FILL
	for s in SPECIES.size():
		if is_predator(s):
			for c in chunk_count:
				pop[s * chunk_count + c] = _predator_capacity(s, c) * START_FILL
	_clear_tiny()


## --------------------------------------------------------------- шаг месяца


## Урожайность нового года по участкам (порядок вызовов rng постоянный — детерминированно).
func _roll_year() -> void:
	for c in chunk_count:
		_year_quality[c] = 1.0 + rng.randf_range(-YEAR_SPREAD, YEAR_SPREAD)


## Ёмкость хищника: пища в участке × хищников на единицу пищи × пригодность участка.
func _predator_capacity(s: int, c: int) -> float:
	return prey_food(s, c) * SPECIES[s]["per_food"] * _habitat[s * chunk_count + c]


## Рост травоядных и их поедание хищниками.
func _step_herbivores_and_predation() -> void:
	var births: float = BIRTH_SEASON[month - 1]
	var cc := chunk_count
	var eaten := [0.0, 0.0]
	var crowd := [0.0, 0.0]
	for c in cc:
		if _land_cells[c] == 0:
			continue
		# Теснота каждого травоядного: численность / ёмкость этого месяца.
		for s in [DEER, HARE]:
			var k := capacity(s, c)
			crowd[s] = pop[s * cc + c] / k if k > 0.0 else INF
		eaten[DEER] = 0.0
		eaten[HARE] = 0.0
		for p in [WOLF, BEAR]:
			if is_sleeping(p, c) or pop[p * cc + c] <= 0.0:
				continue
			_hunt(p, c, eaten)
		for s in [DEER, HARE]:
			var h: float = pop[s * cc + c]
			if h <= 0.0:
				continue
			var other: int = HARE if s == DEER else DEER
			# Сосед по корму давит меньше, чем свой вид (COMPETITION < 1).
			var fill: float = crowd[s] + COMPETITION * minf(crowd[other], 2.0)
			var r: float = SPECIES[s]["growth"]
			var g: float
			if fill <= 1.0:
				g = r * h * (1.0 - fill) * births  # рождения — по сезону
			else:
				g = -r * h * minf(fill - 1.0, 2.0)  # бескормица: гибель от голода в любой месяц
			pop[s * cc + c] = maxf(h + g * DT - eaten[s], 0.0)


## Охота хищника p в участке c: сколько добычи съедено за месяц (в зверях каждого вида) — прибавить в eaten.
## Сытость по Холлингу: хищник съедает need × F / (F + half) пищи в год, F — доступная пища.
func _hunt(p: int, c: int, eaten: Array) -> void:
	var sp: Dictionary = SPECIES[p]
	var food := prey_food(p, c)
	if food <= 0.0:
		return
	var intake: float = pop[p * chunk_count + c] * sp["need"] * food / (food + sp["half"]) * DT
	intake = minf(intake, food * MAX_EATEN)
	var prey: Array = sp["prey"]
	for s in [DEER, HARE]:
		if prey[s] <= 0.0:
			continue
		var share: float = pop[s * chunk_count + c] * SPECIES[s]["food"] * prey[s] / food
		eaten[s] += intake * share / SPECIES[s]["food"]


## Хищники тянутся к ёмкости по добыче (Лесли — Гауэр); без добычи голодают.
func _step_predators() -> void:
	for p in [WOLF, BEAR]:
		var r: float = SPECIES[p]["growth"]
		for c in chunk_count:
			var i: int = p * chunk_count + c
			var n: float = pop[i]
			if n <= 0.0:
				continue
			if is_sleeping(p, c):
				n -= n * SLEEP_DEATH / BEAR_SLEEP_MONTHS.size()
			else:
				var k := _predator_capacity(p, c)
				if k <= 0.0:
					n -= n * STARVE_DEATH * DT
				else:
					n += r * n * (1.0 - minf(n / k, PREDATOR_CROWD_MAX)) * DT
			pop[i] = maxf(n, 0.0)


## Расселение вида s: часть зверей уходит в соседний участок с запасом места.
## Считается по копии численности, чтобы порядок обхода участков не влиял на итог.
func _disperse(s: int) -> void:
	var cc := chunk_count
	var base := s * cc
	var src := pop.slice(base, base + cc)
	var room := PackedFloat32Array()
	room.resize(cc)
	var cap := PackedFloat32Array()
	cap.resize(cc)
	for c in cc:
		cap[c] = capacity(s, c)
		room[c] = maxf(cap[c] - src[c], 0.0)
	for c in cc:
		var n: float = src[c]
		if n <= 0.0 or is_sleeping(s, c):
			continue  # спящие медведи не уходят
		var crowd: float = n / cap[c] if cap[c] > 0.0 else 2.0
		# Звери уходят группой — в соседний участок, где просторнее всего (больше доля свободного места).
		var nb: PackedInt32Array = _neighbors[c]
		var best := -1
		var free_there := 0.0
		for o in nb:
			if room[o] < MIN_GROUP:
				continue
			var f: float = room[o] / cap[o]
			if best < 0 or f > free_there:
				best = o
				free_there = f
		if best < 0:
			continue
		# Уходят понемногу всегда, сильнее — от тесноты и туда, где заметно просторнее (сезонные пастбища).
		var free_here := maxf(1.0 - crowd, 0.0)
		var frac := (
			DISPERSE_BASE + DISPERSE_CROWD * maxf(crowd - 1.0, 0.0) + DISPERSE_PULL * maxf(free_there - free_here, 0.0)
		)
		frac = minf(frac, DISPERSE_MAX)
		var leaving := minf(n * frac, room[best])
		if leaving < MIN_GROUP:
			continue  # меньше одного зверя не уходит
		pop[base + c] -= leaving
		pop[base + best] += leaving
		room[best] -= leaving


## Совсем малочисленные остатки убираем: вид в участке вымер.
func _clear_tiny() -> void:
	for i in pop.size():
		if pop[i] < MIN_POP:
			pop[i] = 0.0

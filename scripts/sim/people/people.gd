extends RefCounted
## Люди мира (этап G1): родовые общины и народы. Люди — группами, не поштучно (решение 16.12).
##
## Старт мира: 5–15 родовых общин по 20–60 человек в пригодных местах — у пресной воды или моря,
## в умеренном климате, на плодородной земле, не в горах и не на снегу; общины не стоят вплотную.
## Народ — соседние общины одного континента (дальние и заморские общины — другие народы): у каждого
## народа свой язык из языковых семей (#37), и имя рода дано на нём.
## Раз в год (через планировщик): рождения, взросление, старение и смерти по возрастам (константы ниже).
## Год от года то удачный, то тяжёлый (случайность через world.rng).
##
## Этап G2 — еда и голод, раз в месяц (через планировщик, после зверей и катаклизмов):
## - община добывает еду собирательством, рыбной ловлей и охотой (foraging.gd), угодья истощаются;
## - голод (решение владельца): при нехватке еды сначала падают силы (strength) и рождения,
##   затем растёт смертность. Полный голод (еды нет совсем) убивает за один месячный шаг
##   (≈ 3 дня без еды — смерть; общине — пропорционально доле нехватки);
## - кочевание: когда еды вокруг мало (голод или истощённые угодья), община уходит на соседнее
##   место (MOVE_STEP квадратов угодий в одну из 8 сторон), если там заметно больше еды, лучше у воды;
## - засуха и холодная зима (disasters.gd) уменьшают еду.
## Рост сдерживает еда: рождения × сытость года² × силы (средние за год) и теснота относительно ёмкости угодий.
##
## Только RefCounted и массивы: без узлов Godot. Отображение читает communities и peoples.

const Community = preload("res://scripts/sim/people/community.gd")
const Language = preload("res://scripts/sim/names/language.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const Families = preload("res://scripts/sim/names/families.gd")
const Foraging = preload("res://scripts/sim/people/foraging.gd")

# --- Старт мира ---
const START_COMMUNITIES := Vector2i(5, 15)  # сколько общин в начале (от и до)
const START_SIZE := Vector2i(20, 60)  # людей в общине в начале (от и до)
## Возрастной состав в начале: доли детей, взрослых и стариков (в сумме 1).
const START_CHILDREN := 0.38
const START_ADULTS := 0.5
const START_ELDERS := 0.12
## Общины не ближе стольких клеток друг к другу. Если места не хватает (маленький мир),
## расстояние уменьшается в MIN_DIST_SHRINK раз, но общин всё равно не меньше START_COMMUNITIES.x.
const MIN_DIST := 14.0
const MIN_DIST_SHRINK := 0.7
## Места для стоянок перебираются через PLACE_STEP клеток (быстрее в PLACE_STEP² раз, точность — пара клеток).
const PLACE_STEP := 2
## Место для стоянки выбирается среди клеток не хуже этой доли лучшей клетки мира.
const PLACE_MIN_SHARE := 0.5

## Народ: общины одного континента не дальше стольких клеток от соседней общины народа.
const PEOPLE_RADIUS := 60.0

# --- Пригодность клетки для жизни (0…1) ---
const COMFORT_T := 16.0  # самая удобная средняя температура, °C
const COMFORT_SPREAD := 13.0  # на столько градусов от неё пригодность падает в e раз
const FOOD_BASE := 0.3  # пригодность бесплодной земли (дичь, рыба) относительно плодородной
const ROUGH := 0.15  # горы и снега
const SWAMP := 0.5  # болота
## Вода рядом: пресная (река, пресное озеро; солёное не в счёт) или море в пределах WATER_RADIUS клеток.
## Без воды — × NO_WATER.
const WATER_RADIUS := 2
const SEA_ONLY := 0.8  # только море рядом (нет пресной воды)
const NO_WATER := 0.3

# --- Голод (по решению владельца: сначала силы и рост, потом смертность) ---
## Силы тянутся к уровню по сытости: 1 − нехватка × STRENGTH_K (лёгкая нехватка — силы чуть ниже,
## половина нужды и меньше — сил нет). Выше уровня — падают на (нехватка × WEAKEN) за месяц,
## ниже — восстанавливаются на RECOVER за месяц, если сытость не ниже RECOVER_SATIETY.
const STRENGTH_K := 2.0
const WEAKEN := 1.0
const RECOVER := 0.25
const RECOVER_SATIETY := 0.9
## Смертей от голода за месяц: численность × доля нехватки × (1 − силы)² × HUNGER_DEATH.
## Пока силы есть, умирают немногие (квадрат); полный голод (силы 0) — вся община за месяц.
const HUNGER_DEATH := 1.0
const VULNERABLE := 1.3  # дети и старики умирают от голода чаще взрослых во столько раз
const FED_POWER := 2.0  # рождения × (средняя сытость года)^FED_POWER × средние силы года

# --- Кочевание ---
const MOVE_COOLDOWN := 3  # месяцев после перехода община не уходит снова
const MOVE_SATIETY := 0.97  # сытость ниже — пора искать место
const MOVE_DEPLETION := 0.4  # или угодья истощены сильнее этого
const MOVE_GAIN := 1.1  # уходят, если на новом месте еды больше во столько раз
const MOVE_STEP := 3  # переход: столько квадратов угодий (по Foraging.BLOCK клеток) в одну из 8 сторон
const CAMP_MIN_DIST := 8.0  # стоянки разных общин не ближе стольких клеток
const NEIGHBOR_PENALTY := 0.5  # место рядом с чужими угодьями (ближе 2 × MOVE_STEP квадратов) — еды × это

# --- Жизнь по годам (доли в год) ---
const BIRTHS_PER_ADULT := 0.12  # рождений на взрослого в год при просторе
const CROWD_BIRTHS := 0.35  # доля рождений, которая остаётся при полной тесноте (община = ёмкость)
const CHILD_YEARS := 14.0  # дети взрослеют в среднем за столько лет
const ADULT_YEARS := 35.0  # взрослые становятся стариками в среднем за столько лет
const CHILD_DEATH := 0.05  # смертность детей в год (в обычный год)
const ADULT_DEATH := 0.012
const ELDER_DEATH := 0.10
## Удачность года: рождения × (1 ± YEAR_SPREAD), смертность детей и взрослых — обратно.
const YEAR_SPREAD := 0.25
const MIN_ALIVE := 2.0  # меньше стольких людей — род угас

var map
var rng: RandomNumberGenerator
var animals  # звери (для охоты) или null
var disasters  # катаклизмы или null
var foraging  # еда: угодья, собирательство, охота (Foraging)
var month := 1  # текущий месяц модели
var months := 0  # месяцев с начала мира (для паузы между кочевьями)
var communities: Array = []  # Community (угасшие остаются в списке с alive = false — для истории)
## Народы: {id, family, language_id, continent, names (NameGenerator), name}.
var peoples: Array = []
var year := 1  # текущий год модели (обновляется каждый шаг)
var _next_id := 1
var _family_order: Array = []  # языковые семьи в порядке раздачи народам
var _camp_cache := {}  # квадрат угодий → лучшая клетка для стоянки в нём (-1 — нет)


func _init(world_map, world_rng: RandomNumberGenerator, world_animals = null, world_disasters = null) -> void:
	map = world_map
	rng = world_rng
	animals = world_animals
	disasters = world_disasters
	foraging = Foraging.new(map, animals, disasters)
	_camp_cache = {}
	_place_communities()


## Живые общины.
func alive_communities() -> Array:
	var list: Array = []
	for c in communities:
		if c.alive:
			list.append(c)
	return list


## Всего людей в мире.
func total() -> float:
	var sum := 0.0
	for c in communities:
		if c.alive:
			sum += c.size()
	return sum


func community_by_id(id: int):
	for c in communities:
		if c.id == id:
			return c
	return null


## Язык народа общины (Language).
func language_of(c):
	return map.languages.get(c.language_id)


## Имя народа общины (на его языке).
func people_name(c) -> String:
	return peoples[c.people_id]["name"]


## Название языковой семьи народа общины по-русски.
func family_title(c) -> String:
	return Families.title(peoples[c.people_id]["family"])


## Шаг года (подписка на планировщик). cal — календарь мира, его год уже новый.
func step_year(cal) -> void:
	year = cal.year()
	for c in communities:
		if c.alive:
			_live_year(c)


## Шаг месяца (подписка на планировщик, после зверей и катаклизмов): еда, голод, кочевание.
func step_month(cal) -> void:
	month = cal.month()
	months += 1
	if month == 1:
		# Год закончился: запомнить его сытость и силы до еды января (по ним — рождения и метрики).
		for c in communities:
			if c.alive:
				c.close_year()
	foraging.regrow()
	for c in communities:
		if c.alive:
			_eat(c)
	for c in communities:
		if c.alive and _wants_to_move(c):
			_try_move(c)


## Всего людей, умерших от голода с начала мира.
func starved_total() -> float:
	var sum := 0.0
	for c in communities:
		sum += c.starved
	return sum


## Средняя сытость живых общин в прошлом месяце (взвешенная по численности), 0…1.
func mean_satiety() -> float:
	var sum := 0.0
	var n := 0.0
	for c in communities:
		if c.alive:
			sum += c.satiety * c.size()
			n += c.size()
	return sum / n if n > 0.0 else 1.0


## Средняя сытость живых общин за прошлый год (взвешенная по численности), 0…1.
func mean_last_year_satiety() -> float:
	var sum := 0.0
	var n := 0.0
	for c in communities:
		if c.alive:
			sum += c.last_year_satiety * c.size()
			n += c.size()
	return sum / n if n > 0.0 else 1.0


## Пригодность клетки для жизни (0…1): климат, плодородие, рельеф. Вода рядом — отдельно (water_factor).
func suitability(i: int) -> float:
	if map.biome[i] == map.BIOME_NONE:
		return 0.0  # море и озёра
	var t: float = (map.temperature[i] - COMFORT_T) / COMFORT_SPREAD
	var s: float = exp(-t * t) * (FOOD_BASE + (1.0 - FOOD_BASE) * map.fertility[i])
	var b: int = map.biome[i]
	if b == map.BIOME_MOUNTAIN or b == map.BIOME_SNOW:
		s *= ROUGH
	elif b == map.BIOME_SWAMP:
		s *= SWAMP
	return s


## Вода рядом с клеткой (x, y): 1 — пресная, SEA_ONLY — только море, NO_WATER — воды нет.
func water_factor(x: int, y: int) -> float:
	var sea := false
	for dy in range(-WATER_RADIUS, WATER_RADIUS + 1):
		for dx in range(-WATER_RADIUS, WATER_RADIUS + 1):
			var nx := x + dx
			var ny := y + dy
			if not map.in_bounds(nx, ny):
				continue
			var i: int = map.index(nx, ny)
			if map.is_fresh_water(i):
				return 1.0  # солёное озеро — не питьевая вода и в счёт не идёт (#124)
			if map.water[i] & map.WATER_SEA:
				sea = true
	return SEA_ONLY if sea else NO_WATER


## Ёмкость угодий клетки (x, y): сколько людей они кормят устойчиво (Foraging.capacity_at).
func range_capacity(x: int, y: int) -> float:
	return foraging.capacity_at(Vector2i(x, y))


## --------------------------------------------------------------- старт мира


func _place_communities() -> void:
	# Кандидаты: клетки суши с оценкой места (пригодность × вода рядом).
	var cells := PackedInt32Array()
	var scores := PackedFloat32Array()
	var best := 0.0
	for y in range(0, map.height, PLACE_STEP):
		for x in range(0, map.width, PLACE_STEP):
			var i: int = map.index(x, y)
			if map.water[i] != map.WATER_NONE and map.water[i] != map.WATER_RIVER:
				continue  # море и озёра (на реке стоять можно — это берег)
			var s := suitability(i)
			if s <= 0.0:
				continue
			cells.append(i)
			scores.append(s)
			best = maxf(best, s)
	# Вода рядом считается только для достаточно хороших клеток (их немного).
	var cand := PackedInt32Array()
	var weights := PackedFloat32Array()
	var best_place := 0.0
	for k in cells.size():
		if scores[k] < best * PLACE_MIN_SHARE * NO_WATER:
			continue
		var i: int = cells[k]
		var p: float = scores[k] * water_factor(i % map.width, i / map.width)
		cand.append(i)
		weights.append(p)
		best_place = maxf(best_place, p)
	var good := PackedInt32Array()
	var good_w := PackedFloat32Array()
	for k in cand.size():
		if weights[k] >= best_place * PLACE_MIN_SHARE:
			good.append(cand[k])
			good_w.append(weights[k] * weights[k])  # лучшие места выбираются заметно чаще
	var want := rng.randi_range(START_COMMUNITIES.x, START_COMMUNITIES.y)
	var dist := MIN_DIST
	var picked := _pick_spread(good, good_w, want, dist)
	while picked.size() < mini(want, START_COMMUNITIES.x) and dist > 1.0:
		dist *= MIN_DIST_SHRINK
		picked = _pick_spread(good, good_w, want, dist)
	for i in picked:
		_found(i)


## Выбрать до want клеток по весам так, чтобы любые две были не ближе dist клеток.
func _pick_spread(list: PackedInt32Array, w: PackedFloat32Array, want: int, dist: float) -> PackedInt32Array:
	var left := list.duplicate()
	var lw := w.duplicate()
	var out := PackedInt32Array()
	var d2 := dist * dist
	while out.size() < want and not left.is_empty():
		var sum := 0.0
		for v in lw:
			sum += v
		var r := rng.randf() * sum
		var k := 0
		while k < lw.size() - 1 and r >= lw[k]:
			r -= lw[k]
			k += 1
		var i: int = left[k]
		out.append(i)
		var px: int = i % map.width
		var py: int = i / map.width
		var nl := PackedInt32Array()
		var nw := PackedFloat32Array()
		for j in left.size():
			var c: int = left[j]
			var dx: int = c % map.width - px
			var dy: int = c / map.width - py
			if dx * dx + dy * dy >= d2:
				nl.append(c)
				nw.append(lw[j])
		left = nl
		lw = nw
	return out


## Основать общину в клетке i: народ по континенту, имя рода на его языке, численность и состав.
func _found(i: int) -> void:
	var c = Community.new()
	c.id = _next_id
	_next_id += 1
	c.cell = Vector2i(i % map.width, i / map.width)
	c.chunk = (c.cell.y / map.chunk_size) * map.chunks_x + c.cell.x / map.chunk_size
	var p: Dictionary = _people_for(map.continent[i], c.cell)
	c.people_id = p["id"]
	c.language_id = p["language_id"]
	c.name = "род " + p["names"].generate(Language.MALE)
	var n := float(rng.randi_range(START_SIZE.x, START_SIZE.y))
	c.children = n * START_CHILDREN
	c.adults = n * START_ADULTS
	c.elders = n * START_ELDERS
	c.capacity = range_capacity(c.cell.x, c.cell.y)
	c.founded_year = year
	communities.append(c)


## Народ новой общины в клетке cell: народ ближайшей общины того же континента не дальше PEOPLE_RADIUS
## клеток, иначе — новый народ со своей языковой семьёй и своим языком.
func _people_for(continent: int, cell: Vector2i) -> Dictionary:
	var nearest = null
	var best := PEOPLE_RADIUS * PEOPLE_RADIUS
	for o in communities:
		var d2: float = Vector2(o.cell - cell).length_squared()
		if map.continent[map.index(o.cell.x, o.cell.y)] == continent and d2 <= best:
			best = d2
			nearest = o
	if nearest != null:
		return peoples[nearest.people_id]
	# Семьи раздаются по очереди из перемешанного по rng списка: у соседних народов разные семьи.
	if peoples.is_empty():
		_family_order = Families.IDS.duplicate()
		for k in range(_family_order.size() - 1, 0, -1):
			var j := rng.randi_range(0, k)
			var tmp = _family_order[k]
			_family_order[k] = _family_order[j]
			_family_order[j] = tmp
	var id := peoples.size()
	var family: String = _family_order[id % _family_order.size()]
	var lang = Language.generate(family, rng)
	lang.id = "people_%d" % id
	map.languages[lang.id] = lang
	var p := {
		"id": id,
		"family": family,
		"language_id": lang.id,
		"continent": continent,
		"names": NameGenerator.new(lang, rng),
	}
	# Имя народа — на его собственном языке (как название страны).
	p["name"] = p["names"].generate(Language.STATE)
	peoples.append(p)
	return p


## --------------------------------------------------------------- год жизни


func _live_year(c) -> void:
	var luck := 1.0 + rng.randf_range(-YEAR_SPREAD, YEAR_SPREAD)
	var crowd := clampf(1.0 - c.size() / maxf(c.capacity, 1.0), 0.0, 1.0)
	# Голодный год — меньше рождений (сытость прошлого года² × его средние силы; close_year — в январе).
	var fed: float = pow(c.last_year_satiety, FED_POWER) * c.last_year_strength
	var births: float = c.adults * BIRTHS_PER_ADULT * (CROWD_BIRTHS + (1.0 - CROWD_BIRTHS) * crowd) * luck * fed
	var grown: float = c.children / CHILD_YEARS
	var aged: float = c.adults / ADULT_YEARS
	var child_deaths: float = c.children * CHILD_DEATH / luck
	var adult_deaths: float = c.adults * ADULT_DEATH / luck
	var elder_deaths: float = c.elders * ELDER_DEATH
	c.children = maxf(0.0, c.children + births - grown - child_deaths)
	c.adults = maxf(0.0, c.adults + grown - aged - adult_deaths)
	c.elders = maxf(0.0, c.elders + aged - elder_deaths)
	if c.size() < MIN_ALIVE:
		c.alive = false


## --------------------------------------------------------------- еда и голод


## Месяц еды общины: добыть, насытиться или голодать (сначала падают силы, потом люди умирают).
func _eat(c) -> void:
	var f: Dictionary = foraging.feed(c, month)
	var need: float = f["need"]
	var food: float = f["gathered"] + f["hunted"]
	c.food_need = need
	c.food_gathered = f["gathered"]
	c.food_hunted = f["hunted"]
	c.satiety = clampf(food / need, 0.0, 1.0) if need > 0.0 else 1.0
	var hunger: float = 1.0 - c.satiety
	c.strength = strength_after(c.strength, c.satiety)
	c.add_month(c.satiety, c.strength)
	if hunger <= 0.0:
		return
	var weak: float = 1.0 - c.strength
	var deaths: float = c.size() * hunger * weak * weak * HUNGER_DEATH
	if deaths <= 0.0:
		return
	# Смерти по возрастам: дети и старики уязвимее (VULNERABLE). Если их уже нет совсем,
	# остаток смертей приходится на взрослых — умирает ровно насчитанное (не больше, чем людей).
	var before: float = c.size()
	var weight: float = (c.children + c.elders) * VULNERABLE + c.adults
	var kv := minf(deaths / weight * VULNERABLE, 1.0)
	var weak_deaths: float = (c.children + c.elders) * kv
	c.children -= c.children * kv
	c.elders -= c.elders * kv
	c.adults = maxf(0.0, c.adults - minf(c.adults, deaths - weak_deaths))
	c.starved += before - c.size()
	if c.size() < MIN_ALIVE:
		c.alive = false


## Силы после месяца с сытостью sat: тянутся к уровню 1 − нехватка × STRENGTH_K (см. константы голода).
static func strength_after(strength: float, sat: float) -> float:
	var hunger := 1.0 - sat
	var target := clampf(1.0 - hunger * STRENGTH_K, 0.0, 1.0)
	if strength > target:
		return maxf(target, strength - hunger * WEAKEN)
	if sat >= RECOVER_SATIETY:
		return minf(target, strength + RECOVER)
	return strength


## --------------------------------------------------------------- кочевание


func _wants_to_move(c) -> bool:
	if months - c.moved_month < MOVE_COOLDOWN:
		return false
	return c.satiety < MOVE_SATIETY or foraging.range_depletion(c.cell) > MOVE_DEPLETION


## Перейти на соседнее место, где еды заметно больше (с водой рядом лучше). Остаться, если такого нет.
func _try_move(c) -> void:
	var here: float = _place_score(c, c.cell)
	var best_cell := Vector2i(-1, -1)
	var best: float = here * MOVE_GAIN
	var bx: int = c.cell.x / Foraging.BLOCK
	var by: int = c.cell.y / Foraging.BLOCK
	var cont: int = map.continent[map.index(c.cell.x, c.cell.y)]
	for d in [
		Vector2i(1, 0),
		Vector2i(-1, 0),
		Vector2i(0, 1),
		Vector2i(0, -1),
		Vector2i(1, 1),
		Vector2i(1, -1),
		Vector2i(-1, 1),
		Vector2i(-1, -1)
	]:
		var nbx: int = bx + d.x * MOVE_STEP
		var nby: int = by + d.y * MOVE_STEP
		if nbx < 0 or nby < 0 or nbx >= foraging.blocks_x or nby >= foraging.blocks_y:
			continue
		var cell := _camp_in_block(nby * foraging.blocks_x + nbx)
		if cell.x < 0 or map.continent[map.index(cell.x, cell.y)] != cont:
			continue  # пешком через море не уйти
		if _too_close(c, cell):
			continue
		var s := _place_score(c, cell)
		if s > best:
			best = s
			best_cell = cell
	if best_cell.x < 0:
		return
	c.prev_cell = c.cell
	c.cell = best_cell
	c.chunk = foraging.chunk_of(best_cell)
	c.capacity = range_capacity(best_cell.x, best_cell.y)
	c.moved_month = months
	c.moved_year = year
	c.moves += 1


## Оценка места для общины: сколько еды она добудет там за месяц × вода рядом; рядом с чужими — меньше.
func _place_score(c, cell: Vector2i) -> float:
	var s: float = foraging.food_estimate(c, cell, month) * water_factor(cell.x, cell.y)
	var near := float(2 * MOVE_STEP * Foraging.BLOCK)
	for o in communities:
		if o != c and o.alive and Vector2(o.cell - cell).length() < near:
			s *= NEIGHBOR_PENALTY
	return s


## Чужая стоянка ближе CAMP_MIN_DIST клеток.
func _too_close(c, cell: Vector2i) -> bool:
	for o in communities:
		if o != c and o.alive and Vector2(o.cell - cell).length() < CAMP_MIN_DIST:
			return true
	return false


## Лучшая клетка для стоянки в квадрате угодий b: суша (берег реки можно), пригодность × вода рядом.
func _camp_in_block(b: int) -> Vector2i:
	if _camp_cache.has(b):
		return _camp_cache[b]
	var x0: int = (b % foraging.blocks_x) * Foraging.BLOCK
	var y0: int = (b / foraging.blocks_x) * Foraging.BLOCK
	var best := Vector2i(-1, -1)
	var best_s := 0.0
	for y in range(y0, mini(y0 + Foraging.BLOCK, map.height)):
		for x in range(x0, mini(x0 + Foraging.BLOCK, map.width)):
			var i: int = map.index(x, y)
			if map.water[i] != map.WATER_NONE and map.water[i] != map.WATER_RIVER:
				continue
			var s := suitability(i)
			if s <= 0.0:
				continue
			s *= water_factor(x, y)
			if s > best_s:
				best_s = s
				best = Vector2i(x, y)
	_camp_cache[b] = best
	return best

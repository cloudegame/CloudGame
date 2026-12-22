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
## Этап G3 — технологии по потребностям и оседание (раз в год, после жизни года):
## - технологии — данные (data/tech/techs.json, правила — tech.gd): открываются, когда рядом есть нужное
##   (вода, глина, руда, степь, лес, плодородная земля) и община чувствует потребность (голод, теснота,
##   холод, излишки). Каждая община развивается сама; эпоха — по набору технологий;
## - земледелие: община оседает и основывает поселение (Settlement), больше не кочует; поля кормят
##   (урожай × плодородие × состояние полей, зимой — только запасы, с гончарством их больше);
##   поля истощаются каждый год (FIELD_WEAR), пока нет технологии, которая это меняет (field_wear);
## - скотоводство: скот даёт еду круглый год.
##
## Только RefCounted и массивы: без узлов Godot. Отображение читает communities и peoples.

const Community = preload("res://scripts/sim/people/community.gd")
const Language = preload("res://scripts/sim/names/language.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const Families = preload("res://scripts/sim/names/families.gd")
const Foraging = preload("res://scripts/sim/people/foraging.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const Settlement = preload("res://scripts/sim/people/settlement.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")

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

# --- Технологии и оседание (этап G3) ---
const ENV_RADIUS := 4  # что рядом со стоянкой: вода, глина, лес, степь — в стольких клетках
const ORE_RADIUS := 10  # руда: горы не дальше стольких клеток
const ORE_BLOCK := 8  # квадраты для поиска гор (_mountains_near)
const BIOME_MIN := 6  # лес или степь «рядом», если их клеток вокруг не меньше
const CLAY_FERTILITY := 0.3  # глина: пресная вода рядом и наносная земля (среднее плодородие не ниже)
## Сила потребностей 0…1. Голод: нехватка еды прошлого года / HUNGER_FULL. Теснота: от CROWD_FROM
## численности к ёмкости до 1 при полной тесноте. Холод: от COLD_FROM °C вниз на COLD_SPAN.
## Излишки: сытость прошлого года выше SURPLUS_FROM.
const HUNGER_FULL := 0.15
const CROWD_FROM := 0.6
const COLD_FROM := 8.0
const COLD_SPAN := 12.0
const SURPLUS_FROM := 0.95
## Поля: работают FARM_WORKERS взрослых, работник даёт FARM_YIELD еды в месяц на плодородной земле
## (на бесплодной — FARM_FERT_BASE от этого). Зимой с полей только запасы: FARM_WINTER + store гончарства.
const FARM_WORKERS := 0.5
const FARM_YIELD := 1.6
const FARM_FERT_BASE := 0.3
const FARM_WINTER := 0.2
## Истощение полей: состояние −FIELD_WEAR в год (× field_wear технологий), но не ниже SOIL_MIN.
const FIELD_WEAR := 0.02
const SOIL_MIN := 0.25
## Биомы, где полей нет: горы, снега, пустыни, болота.
const NO_FIELDS := [
	WorldMap.BIOME_MOUNTAIN,
	WorldMap.BIOME_SNOW,
	WorldMap.BIOME_DESERT,
	WorldMap.BIOME_SWAMP,
	WorldMap.BIOME_HOT_DESERT,
]
## Скот: пасут HERD_WORKERS взрослых, пастух даёт HERD_YIELD еды в месяц круглый год.
## Виды биомов для environment() (биты).
const KIND_FOREST := 1
const _NO_CANDIDATES := [-1, []]
const KIND_GRASS := 2
const KIND_NO_FIELDS := 4
const HERD_WORKERS := 0.2
const HERD_YIELD := 1.5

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
var settlements: Array = []  # поселения (Settlement), покинутые остаются с alive = false
## Народы: {id, family, language_id, continent, names (NameGenerator), name}.
var peoples: Array = []
var year := 1  # текущий год модели (обновляется каждый шаг)
var _next_id := 1
var _next_settlement_id := 1
var _family_order: Array = []  # языковые семьи в порядке раздачи народам
var _tech_candidates := {}  # id общины → [число технологий, Tech.reachable_list]
var _ore_blocks := PackedByteArray()  # квадрат ORE_BLOCK → 0 не смотрели, 1 без гор, 2 с горами
var _env_cache := {}  # клетка → environment() (карта не меняется)
var _biome_kind := PackedByteArray()  # биом → биты KIND_*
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


## Развитие общин за год (отдельная система планировщика, сразу после step_year): поля истощаются,
## открываются технологии, общины оседают. Свой замер в tests/benchmark.gd.
func step_develop(_cal) -> void:
	for c in communities:
		if c.alive:
			_develop(c)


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
	c.founded_year = year
	for id in Tech.start_techs():
		c.techs.append(id)
		c.tech_years[id] = year
	apply_techs(c)
	c.capacity = capacity_of(c)
	environment(c.cell)  # что рядом — посчитать при создании мира, а не в первый новый год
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
		_die(c)


## --------------------------------------------------------------- еда и голод


## Месяц еды общины: добыть, насытиться или голодать (сначала падают силы, потом люди умирают).
func _eat(c) -> void:
	var farmed := produced_food(c, month)
	var f: Dictionary = foraging.feed(c, month, farmed)
	var need: float = f["need"]
	farmed = minf(farmed, need)
	var food: float = f["gathered"] + f["hunted"] + farmed
	c.food_need = need
	c.food_farmed = farmed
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
		_die(c)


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
	if c.settlement != null:
		return false  # осевшие не кочуют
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
	c.capacity = capacity_of(c)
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


## --------------------------------------------------------------- технологии и оседание (G3)


## Живые поселения.
func alive_settlements() -> Array:
	var list: Array = []
	for s in settlements:
		if s.alive:
			list.append(s)
	return list


## Пересчитать, что дают общине её технологии (множители еды, земледелие, скот), и эпоху.
func apply_techs(c) -> void:
	c.gather_mult = Tech.mult(c.techs, "gather")
	c.hunt_mult = Tech.mult(c.techs, "hunt")
	c.need_mult = Tech.mult(c.techs, "need")
	c.store = Tech.best(c.techs, "store")
	c.farm_yield = Tech.mult(c.techs, "farm_yield")
	c.field_wear = Tech.mult(c.techs, "field_wear")
	c.farms = Tech.has_flag(c.techs, "farm")
	c.herds = Tech.has_flag(c.techs, "herd")
	c.era = Tech.era_of(c.techs)["id"]


## Название эпохи общины по-русски.
func era_title(c) -> String:
	for e in Tech.eras():
		if e["id"] == c.era:
			return e["title"]
	return c.era


## Ёмкость места общины: угодья (собирательство) + поля в среднем за год (если осела) — в людях.
func capacity_of(c) -> float:
	var cap: float = range_capacity(c.cell.x, c.cell.y)
	var s = c.settlement
	if c.farms and s != null:
		# Поля — по тем же правилам, что урожай: работают не больше adults × FARM_WORKERS клеток.
		var year_food := 0.0
		for m in range(1, 13):
			year_food += _farm_food(c, m)
		cap += year_food / 12.0 / Foraging.NEED_AVERAGE
	return cap


## Еда с полей и от скота за месяц m (человеко-месяцы); засуха и холод участка её уменьшают.
func produced_food(c, m: int) -> float:
	var food := 0.0
	var s = c.settlement
	if c.farms and s != null:
		food += _farm_food(c, m)
	if c.herds:
		food += c.adults * HERD_WORKERS * HERD_YIELD
	if food > 0.0 and disasters != null:
		food *= disasters.gather_factor(foraging.chunk_of(c.cell), m)
	return food


## Что рядом со стоянкой: вода (пресная, море), глина, руда, лес, степь и среднее плодородие суши.
## Карта не меняется, поэтому ответ для клетки считается один раз (кэш _env_cache); словарь только читать.
func environment(cell: Vector2i) -> Dictionary:
	var key: int = map.index(cell.x, cell.y)
	if _env_cache.has(key):
		return _env_cache[key]
	if _biome_kind.is_empty():
		_init_biome_kinds()
	var water: PackedByteArray = map.water
	var biome: PackedByteArray = map.biome
	var fertility: PackedFloat32Array = map.fertility
	var kinds := _biome_kind
	var width: int = map.width
	var fresh := false
	var sea := false
	var forest := 0
	var grass := 0
	var fert := 0.0
	var land := 0
	var arable := 0
	for y in range(maxi(cell.y - ENV_RADIUS, 0), mini(cell.y + ENV_RADIUS + 1, map.height)):
		for x in range(maxi(cell.x - ENV_RADIUS, 0), mini(cell.x + ENV_RADIUS + 1, width)):
			var i: int = y * width + x
			var w: int = water[i]
			# Пресная вода: река или озеро, но не солёное бессточное (#124).
			if w & (WorldMap.WATER_RIVER | WorldMap.WATER_LAKE) and map.is_fresh_water(i):
				fresh = true
			if w & WorldMap.WATER_SEA:
				sea = true
			var b: int = biome[i]
			if b == WorldMap.BIOME_NONE:
				continue
			land += 1
			fert += fertility[i]
			var k: int = kinds[b]
			if k & KIND_FOREST:
				forest += 1
			elif k & KIND_GRASS:
				grass += 1
			if w == WorldMap.WATER_NONE and not (k & KIND_NO_FIELDS):
				arable += 1
	var mean_fert := fert / land if land > 0 else 0.0
	var env := {
		"water": fresh or sea,
		"fresh_water": fresh,
		"sea": sea,
		"clay": fresh and mean_fert >= CLAY_FERTILITY,
		"ore": _mountains_near(cell),
		"forest": forest >= BIOME_MIN,
		"grassland": grass >= BIOME_MIN,
		"fertility": mean_fert,
		"arable": arable,
	}
	_env_cache[key] = env
	return env


## Вид биома для environment(): лес, степь, без полей (биты KIND_*).
func _init_biome_kinds() -> void:
	_biome_kind.resize(WorldMap.BIOME_COUNT)
	for b in [map.BIOME_TAIGA, map.BIOME_MIXED_FOREST, map.BIOME_BROADLEAF_FOREST, map.BIOME_JUNGLE]:
		_biome_kind[b] |= KIND_FOREST
	for b in [map.BIOME_STEPPE, map.BIOME_SAVANNA]:
		_biome_kind[b] |= KIND_GRASS
	for b in NO_FIELDS:
		_biome_kind[b] |= KIND_NO_FIELDS


## Силы потребностей общины 0…1: голод и излишки (по сытости прошлого года), теснота, холод.
func needs_of(c) -> Dictionary:
	var sat: float = c.last_year_satiety
	var t: float = map.temperature[map.index(c.cell.x, c.cell.y)]
	return {
		"hunger": clampf((1.0 - sat) / HUNGER_FULL, 0.0, 1.0),
		"crowding": clampf((c.size() / maxf(c.capacity, 1.0) - CROWD_FROM) / (1.0 - CROWD_FROM), 0.0, 1.0),
		"cold": clampf((COLD_FROM - t) / COLD_SPAN, 0.0, 1.0),
		"surplus": clampf((sat - SURPLUS_FROM) / (1.0 - SURPLUS_FROM), 0.0, 1.0),
	}


## Год развития общины: поля истощаются; может открыться одна технология; с земледелием — оседание.
func _develop(c) -> void:
	var s = c.settlement
	if s != null and c.farms:
		s.soil = maxf(SOIL_MIN, s.soil - FIELD_WEAR * c.field_wear)
	# До каких технологий община доросла, зависит только от набора технологий — список пересчитывается,
	# когда он меняется. Каждый год по нему проверяются место и потребность (порядок и броски rng те же,
	# что при проверке всего списка технологий).
	var cand: Array = _tech_candidates.get(c.id, _NO_CANDIDATES)
	if cand[0] != c.techs.size():
		cand = [c.techs.size(), Tech.reachable_list(c.techs)]
		_tech_candidates[c.id] = cand
	var env := {}
	var needs := {}
	if not cand[1].is_empty():
		env = environment(c.cell)
		needs = needs_of(c)
	var opened := false
	for t in cand[1]:
		if not Tech.near_ok(t, env):
			continue
		var p: float = t["chance"] * Tech.push(t, needs)
		if p > 0.0 and rng.randf() < p:
			c.techs.append(t["id"])
			c.tech_years[t["id"]] = year
			apply_techs(c)
			opened = true
			break  # не больше одной технологии за год
	if c.settlement == null and Tech.has_flag(c.techs, "settle"):
		_settle(c, environment(c.cell))
	# Ёмкость меняется с полями (работники, истощение) и новой технологией; угодья кочевников — только
	# при переходе (там она и пересчитывается).
	if opened or c.farms:
		c.capacity = capacity_of(c)


## Община оседает: основать поселение на месте стоянки (имя — на языке народа).
func _settle(c, env: Dictionary) -> void:
	var s = Settlement.new()
	s.id = _next_settlement_id
	_next_settlement_id += 1
	s.name = peoples[c.people_id]["names"].generate(Language.SETTLEMENT)
	s.community_id = c.id
	s.cell = c.cell
	s.founded_year = year
	s.fertility = env["fertility"]
	s.arable = env["arable"]
	settlements.append(s)
	c.settlement = s


## Община угасла; её поселение покинуто.
func _die(c) -> void:
	c.alive = false
	if c.settlement != null:
		c.settlement.alive = false


## Урожай полей за месяц m без катаклизмов: работников adults × FARM_WORKERS, но не больше пахотных клеток.
func _farm_food(c, m: int) -> float:
	var s = c.settlement
	var farmers: float = minf(c.adults * FARM_WORKERS, float(s.arable))
	return farmers * FARM_YIELD * _farm_fert(s) * s.soil * c.farm_yield * _farm_season(c, m)


func _farm_fert(s) -> float:
	return FARM_FERT_BASE + (1.0 - FARM_FERT_BASE) * s.fertility


## Доля урожая в месяц m: летом — весь, зимой (в холодном климате) — только запасы (FARM_WINTER + store).
func _farm_season(c, m: int) -> float:
	var w: float = Foraging.WINTER_WEIGHT[foraging.season_month(c.cell, m) - 1]
	var t: float = map.temperature[map.index(c.cell.x, c.cell.y)]
	var cold := clampf((Foraging.WINTER_WARM_T - t) / (Foraging.WINTER_WARM_T - Foraging.WINTER_COLD_T), 0.0, 1.0)
	return 1.0 - w * cold * (1.0 - minf(1.0, FARM_WINTER + c.store))


## Горы (руда) не дальше ORE_RADIUS клеток. Карта разбита на квадраты ORE_BLOCK: квадрат без гор
## пропускается целиком (что в квадрате, узнаётся один раз — _ore_blocks).
func _mountains_near(cell: Vector2i) -> bool:
	var bw: int = ceili(float(map.width) / ORE_BLOCK)
	if _ore_blocks.is_empty():
		_ore_blocks.resize(bw * ceili(float(map.height) / ORE_BLOCK))
	var x0: int = maxi(cell.x - ORE_RADIUS, 0)
	var x1: int = mini(cell.x + ORE_RADIUS, map.width - 1)
	var y0: int = maxi(cell.y - ORE_RADIUS, 0)
	var y1: int = mini(cell.y + ORE_RADIUS, map.height - 1)
	for by in range(y0 / ORE_BLOCK, y1 / ORE_BLOCK + 1):
		for bx in range(x0 / ORE_BLOCK, x1 / ORE_BLOCK + 1):
			var k: int = by * bw + bx
			if _ore_blocks[k] == 0:
				_ore_blocks[k] = 2 if _has_mountain(bx * ORE_BLOCK, by * ORE_BLOCK, ORE_BLOCK - 1, ORE_BLOCK - 1) else 1
			if _ore_blocks[k] == 1:
				continue
			var cx0: int = maxi(x0, bx * ORE_BLOCK)
			var cy0: int = maxi(y0, by * ORE_BLOCK)
			var w: int = mini(x1, bx * ORE_BLOCK + ORE_BLOCK - 1) - cx0
			var h: int = mini(y1, by * ORE_BLOCK + ORE_BLOCK - 1) - cy0
			if _has_mountain(cx0, cy0, w, h):
				return true
	return false


## Есть ли горы в прямоугольнике от (x0, y0) шириной w + 1 и высотой h + 1 клеток (обрезается краем карты).
func _has_mountain(x0: int, y0: int, w: int, h: int) -> bool:
	var biome: PackedByteArray = map.biome
	var mountain: int = WorldMap.BIOME_MOUNTAIN
	for y in range(y0, mini(y0 + h + 1, map.height)):
		var row: int = y * map.width
		for x in range(x0, mini(x0 + w + 1, map.width)):
			if biome[row + x] == mountain:
				return true
	return false

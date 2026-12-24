extends RefCounted
## Тесты технологий, эпох и оседания (этап G3, #102): data/tech/techs.json, scripts/sim/people/tech.gd,
## scripts/sim/people/people.gd (развитие общин, поселения, поля), карточка и значок общины.
## Подключены в run_tests.gd (test_tech). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")

const MEDIUM := {"width": 256, "height": 128}
const TRIES := 300  # лет развития в проверках «открывается / не открывается»

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_tech_data()
	test_chance_needs_conditions()
	test_tech_only_where_possible()
	test_need_pushes_farming()
	test_settle_and_fields()
	test_capacity_matches_fields()
	test_ore_search_by_blocks()
	test_communities_differ()
	test_view_and_history()


func _world(seed_value: int):
	var d := {"seed": seed_value}
	d.merge(MEDIUM)
	return GameWorld.new(d)


## Клетка суши (не вода), для которой проверка env(cell) верна, или (-1, -1).
func _find_cell(p, check: Callable) -> Vector2i:
	var m = p.map
	for y in range(People.ENV_RADIUS, m.height - People.ENV_RADIUS, 3):
		for x in range(People.ENV_RADIUS, m.width - People.ENV_RADIUS, 3):
			var i: int = m.index(x, y)
			if m.biome[i] == m.BIOME_NONE or m.water[i] != m.WATER_NONE:
				continue
			if check.call(p.environment(Vector2i(x, y)), m.temperature[i]):
				return Vector2i(x, y)
	return Vector2i(-1, -1)


## Данные читаются: стартовые технологии, ссылки requires на существующие технологии, эпохи по порядку.
func test_tech_data() -> void:
	var start := Tech.start_techs()
	runner._check(start == ["fire", "gathering", "hunting"], "с начала: огонь, собирательство, охота (%s)" % [start])
	var ids := {}
	for t in Tech.techs():
		ids[t["id"]] = true
		runner._check(Tech.title(t["id"]) != t["id"], "у технологии %s есть название" % t["id"])
	runner._check(ids.size() >= 10, "технологий первых эпох не меньше 10 (%d)" % ids.size())
	for t in Tech.techs():
		for r in t.get("requires", []):
			runner._check(ids.has(r), "%s требует существующую технологию %s" % [t["id"], r])
	runner._check(Tech.era_of(start)["id"] == "clan", "со стартовыми технологиями — родовая община")
	runner._check(Tech.era_of(start + ["farming"])["id"] == "farmers", "с земледелием — первые земледельцы")
	var all: Array = ids.keys()
	runner._check(Tech.era_of(all)["id"] == "copper", "со всеми технологиями — медный век")
	runner._check(Tech.mult(start, "gather") == 1.0, "стартовые технологии не меняют сбор")
	runner._check(Tech.has_flag(["farming"], "settle"), "земледелие ведёт к оседанию")


## Шанс: нужны и прежние технологии, и что-то рядом, и плодородие, и потребность.
func test_chance_needs_conditions() -> void:
	var farming := Tech.by_id("farming")
	var have := Tech.start_techs()
	var env := {"fresh_water": true, "water": true, "fertility": 0.8}
	var hungry := {"hunger": 1.0}
	var full := float(farming["chance"])
	runner._check(is_equal_approx(Tech.chance(farming, have, env, hungry), full), "всё есть — полный шанс")
	runner._check(
		is_equal_approx(Tech.chance(farming, have, env, {"hunger": 0.5}), full * 0.5), "потребность вдвое слабее"
	)
	runner._check(Tech.chance(farming, have, env, {}) == 0.0, "нет потребности — не открывается")
	runner._check(Tech.chance(farming, have, {"fertility": 0.8}, hungry) == 0.0, "нет пресной воды — нет")
	var poor := {"fresh_water": true, "fertility": 0.2}
	runner._check(Tech.chance(farming, have, poor, hungry) == 0.0, "земля бесплодна — нет")
	runner._check(Tech.chance(farming, ["fire"], env, hungry) == 0.0, "без собирательства — нет")
	runner._check(Tech.chance(farming, have + ["farming"], env, hungry) == 0.0, "уже есть — второй раз нет")
	var copper := Tech.by_id("copper")
	var rich := {"ore": true, "fertility": 0.8}
	runner._check(Tech.chance(copper, have + ["farming"], rich, {}) == 0.0, "медь — только после гончарства")
	runner._check(Tech.chance(copper, have + ["farming", "pottery"], rich, {}) > 0.0, "медь у гор после гончарства")


## Без условий технология не откроется за сотни лет, сколько бы ни было нужды.
func test_tech_only_where_possible() -> void:
	var w = _world(1)
	var p = w.people
	var c = p.alive_communities()[0]
	var dry := _find_cell(p, func(env, _t): return not env["fresh_water"])
	runner._check(dry.x >= 0, "нашлось место без пресной воды")
	if dry.x < 0:
		return
	c.cell = dry
	c.last_year_satiety = 0.5  # голод: нужда в земледелии есть
	for _k in TRIES:
		p._develop(c)
	runner._check(not c.techs.has("farming"), "без пресной воды земледелие не открылось за %d лет" % TRIES)
	runner._check(c.settlement == null, "без земледелия не осели")
	runner._check(not c.techs.has("pottery"), "без глины гончарства нет")


## Голод на плодородной земле у реки толкает к земледелию; без голода и тесноты — нет.
func test_need_pushes_farming() -> void:
	var w = _world(2)
	var p = w.people
	var good := _find_cell(p, func(env, _t): return env["fresh_water"] and env["fertility"] >= 0.5)
	runner._check(good.x >= 0, "нашлось плодородное место у пресной воды")
	if good.x < 0:
		return
	var list: Array = p.alive_communities()
	var fed = list[0]
	var hungry = list[1]
	for c in [fed, hungry]:
		c.cell = good
		c.capacity = 1000.0  # простор: тесноты нет
	for _k in TRIES:
		fed.last_year_satiety = 1.0  # сыты: голода нет
		hungry.last_year_satiety = 0.6
		fed.capacity = 1000.0
		hungry.capacity = 1000.0
		p._develop(fed)
		p._develop(hungry)
		if hungry.settlement != null:
			hungry.capacity = 1000.0
	runner._check(hungry.techs.has("farming"), "голодная община у реки освоила земледелие")
	runner._check(hungry.settlement != null, "и осела — основала поселение")
	runner._check(not fed.techs.has("farming"), "сытой общине в просторе земледелие не нужно")
	runner._check(hungry.era == "farmers" or hungry.era == "copper", "эпоха — земледельцы (%s)" % hungry.era)


## Оседание: поселение с именем, община больше не кочует, поля кормят и истощаются, ёмкость растёт.
func test_settle_and_fields() -> void:
	var w = _world(3)
	var p = w.people
	var c = p.alive_communities()[0]
	var before: float = c.capacity
	c.techs.append("farming")
	p.apply_techs(c)
	p._develop(c)
	var s = c.settlement
	runner._check(s != null, "с земледелием община осела")
	if s == null:
		return
	runner._check(s.name != "" and s.community_id == c.id, "у поселения имя (%s) и община" % s.name)
	runner._check(p.alive_settlements().has(s), "поселение в списке живых")
	runner._check(c.capacity > before, "поля кормят: ёмкость %.0f → %.0f" % [before, c.capacity])
	c.satiety = 0.1
	runner._check(not p._wants_to_move(c), "осевшая община не кочует даже в голод")
	var summer := 7 if p.foraging.season_month(c.cell, 7) == 7 else 1
	runner._check(p.produced_food(c, summer) > 0.0, "летом поля дают еду")
	var soil: float = s.soil
	p._develop(c)
	runner._check(s.soil < soil, "поля истощаются за год: %.2f → %.2f" % [soil, s.soil])
	var food: float = p.produced_food(c, summer)
	for _k in 200:
		p._develop(c)
	runner._check(is_equal_approx(s.soil, People.SOIL_MIN), "истощение не ниже SOIL_MIN (%.2f)" % s.soil)
	runner._check(p.produced_food(c, summer) < food, "с истощёнными полями урожай меньше")
	# Урожай идёт в еду: месяц на полях — собирать нужно меньше.
	w.step_days(Calendar.DAYS_PER_MONTH)
	runner._check(c.food_farmed > 0.0 or not c.alive, "община ест урожай (%.1f)" % c.food_farmed)
	p._die(c)
	runner._check(not s.alive, "угасла община — поселение покинуто")


## Ёмкость осевшей общины = угодья + сколько людей кормят её поля: работников adults × FARM_WORKERS,
## не больше пахотных клеток (как урожай в produced_food). Лишняя пашня без рук ёмкость не растит.
func test_capacity_matches_fields() -> void:
	var w = _world(3)
	var p = w.people
	var c = p.alive_communities()[0]
	c.techs.append("farming")
	p.apply_techs(c)
	p._develop(c)
	var s = c.settlement
	runner._check(s != null, "община осела")
	if s == null:
		return
	c.herds = false
	p.disasters = null
	s.arable = maxi(s.arable, int(c.adults * People.FARM_WORKERS) * 4)  # пашни больше, чем рук
	c.capacity = p.capacity_of(c)
	var year_food := 0.0
	for m in range(1, 13):
		year_food += p.produced_food(c, m)
	var fed: float = year_food / 12.0 / People.Foraging.NEED_AVERAGE
	var farm_cap: float = c.capacity - p.range_capacity(c.cell.x, c.cell.y)
	runner._check(absf(farm_cap - fed) < 0.01, "ёмкость от полей = сколько кормят поля: %.1f и %.1f" % [farm_cap, fed])
	var cap: float = c.capacity
	s.arable *= 2
	runner._check(is_equal_approx(p.capacity_of(c), cap), "пашня без работников ёмкость не растит")
	c.adults *= 1.5
	runner._check(p.capacity_of(c) > cap, "больше работников — поля кормят больше")


## Поиск гор по квадратам (_mountains_near) отвечает так же, как полный перебор клеток в ORE_RADIUS.
func test_ore_search_by_blocks() -> void:
	var w = _world(2)
	var p = w.people
	var m = w.map
	var r: int = People.ORE_RADIUS
	var wrong := 0
	for y in range(0, m.height, 5):
		for x in range(0, m.width, 5):
			var near := false
			for ny in range(y - r, y + r + 1):
				for nx in range(x - r, x + r + 1):
					if m.in_bounds(nx, ny) and m.biome[m.index(nx, ny)] == m.BIOME_MOUNTAIN:
						near = true
			if near != p._mountains_near(Vector2i(x, y)):
				wrong += 1
	runner._check(wrong == 0, "горы рядом по квадратам = полный перебор (расхождений %d)" % wrong)


## Каждая община развивается сама: за 80 лет у общин разные наборы технологий; тот же seed — та же история.
func test_communities_differ() -> void:
	var a = _world(1)
	var b = _world(1)
	a.step_days(Calendar.DAYS_PER_YEAR * 80)
	b.step_days(Calendar.DAYS_PER_YEAR * 80)
	var sets := {}
	var opened := 0
	for c in a.people.alive_communities():
		var t: Array = c.techs.duplicate()
		t.sort()
		sets[str(t)] = true
		opened += c.techs.size() - Tech.start_techs().size()
	runner._check(opened > 0, "за 80 лет открыты новые технологии (%d)" % opened)
	runner._check(sets.size() > 1, "наборы технологий у общин разные (%d вариантов)" % sets.size())
	var ta: Array = []
	var tb: Array = []
	for c in a.people.communities:
		ta.append(c.techs)
	for c in b.people.communities:
		tb.append(c.techs)
	runner._check(ta == tb, "одинаковый seed — одинаковые технологии")


## Карточка: эпоха, технологии, поселение; значок осевшей общины выше (имя поселения); снимок истории.
func test_view_and_history() -> void:
	var w = _world(2)
	var p = w.people
	var c = p.alive_communities()[0]
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	layer.select(c)
	var techs_line: String = layer.card.techs_text
	runner._check(techs_line == "огонь, собирательство, охота", "в карточке технологии: %s" % techs_line)
	runner._check(layer.card.facts.get("Эпоха", "") == "родовая община", "эпоха: %s" % layer.card.facts)
	runner._check(layer.card.title_text.begins_with("Род "), "у кочевой общины карточка рода")
	runner._check(not layer.card.facts.has("Поля"), "у кочевой общины нет строки полей")
	var view := Transform2D()
	var screen := Rect2(-1.0e5, -1.0e5, 2.0e5, 2.0e5)
	layer.icon_rects(view, screen)
	var h0: float = layer._labels.get(c.id, Rect2()).size.y
	c.techs.append("farming")
	p.apply_techs(c)
	p._develop(c)
	layer.select(c)
	runner._check(layer.card.facts.has("Поля"), "у осевшей общины строка полей")
	runner._check(layer.card.title_text == c.settlement.name, "карточка поселения — по имени поселения")
	runner._check(InfoTexts.settlement_text(c.settlement).begins_with(c.settlement.name), "поселение по имени")
	runner._check(layer.card.facts.get("Эпоха", "") == "первые земледельцы", "эпоха: %s" % layer.card.facts)
	runner._check(InfoTexts.food_text(c).contains("поля"), "в еде есть поля: %s" % InfoTexts.food_text(c))
	layer.icon_rects(view, screen)
	runner._check(layer._labels.get(c.id, Rect2()).size.y > h0, "под значком поселения — его имя (место занято)")
	layer.free()
	w.step_days(Calendar.DAYS_PER_YEAR)
	var snap: Dictionary = w.history.last()
	runner._check(snap.has("settlements") and snap["settlements"].size() >= 1, "поселения в снимке истории")
	runner._check(snap["communities"][0].has("era"), "эпоха общины в снимке истории")

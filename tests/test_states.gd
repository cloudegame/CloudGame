extends RefCounted
## Тесты этапа H1 (#148): мирное объединение родов в государства (scripts/sim/people/states.gd, state.gd):
## условия объединения, столица, правитель и название, присоединение, смена правителя, территория,
## детерминированность, снимок истории. H2 (#149): выход родов и распад, мирное слияние, наследование без
## наследника и династии, сводка технологий / культуры / веры, указ, границы в снимке истории.
## Подключены в run_tests.gd (test_states). Без окна.
## Долгий прогон «200 лет × 5 миров» — в ночном прогоне истории (tests/history_run.gd, метрики states).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const States = preload("res://scripts/sim/people/states.gd")
const State = preload("res://scripts/sim/people/state.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Exchange = preload("res://scripts/sim/people/exchange.gd")
const WorldView = preload("res://scripts/view/world_view.gd")
const DisasterLayer = preload("res://scripts/view/disaster_layer.gd")
const Disasters = preload("res://scripts/sim/disasters.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")

const MEDIUM := {"width": 256, "height": 128}
const SEEDS := [1, 2, 3]
const NORMAL := {"width": 512, "height": 256}
const CLAN_SEEDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]  # где искать мир с несколькими родами одного народа
const PRIME_TECHS := ["fishing", "shelters", "hides"]  # со стартовыми — 6 технологий: эпоха «племя»
## Стоянки в начале — 10–20 человек (#210), а союз складывают рода от States.MIN_MEMBER_POP человек (вместе
## States.FORM_POP): к эпохе «племени» рода вырастают — _prime увеличивает их во столько раз.
const PRIME_GROW := 3.0
const FOUND_YEARS := 40  # лет на основание (вероятность FORM_CHANCE в год)
const JOIN_TRIES := 200
const OWN_LAND_YEARS := 30  # test_camp_own_land: столько лет шагов государств на каждом seed
const OWN_LAND_EVERY := 5  # и проверка стоянок каждые столько лет
const NEAR_CAMP := 3  # маленький род чужого государства в стольких клетках от большой столицы
const MOVE_DIST := Vector2i(12, 30)  # test_territory_after_move: род уходит на столько клеток (от и до)


## Календарь для шага государств: только год (шаг года читает cal.year()).
class YearCal:
	var y := 1

	func year() -> int:
		return y


var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_conditions()
	test_found()
	test_join()
	test_ruler_succession()
	test_rise_and_fall()
	test_territory()
	test_camp_own_land()
	test_territory_after_move()
	test_determinism()
	test_history()
	test_states_line()
	test_disaster_label_rects()
	test_secede()
	test_breakaway()
	test_merge()
	test_no_remerge()
	test_dynasty_no_heir()
	test_summary()
	test_decree()
	test_borders_snapshot()
	test_territory_by_days()
	test_dead_land_at_once()
	test_life_long()


func _world(seed_value: int):
	var d := {"seed": seed_value}
	d.merge(MEDIUM)
	return GameWorld.new(d)


## Все рода — «племя» (6 технологий) и выросли в PRIME_GROW раз; если ties — соседние рода одного народа
## связаны обменом.
func _prime(w, ties := true) -> void:
	var p = w.people
	for c in p.alive_communities():
		c.children *= PRIME_GROW
		c.adults *= PRIME_GROW
		c.elders *= PRIME_GROW
		for id in PRIME_TECHS:
			if not c.techs.has(id):
				c.techs.append(id)
		p.apply_techs(c)
	if not ties:
		return
	var list: Array = p.alive_communities()
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a = list[i]
			var b = list[j]
			if a.people_id == b.people_id and Vector2(a.cell - b.cell).length() <= Exchange.RADIUS * 1.5:
				w.states.add_tie(a, b, w.calendar.year())


## Прожить years лет только шагом государств (остальной мир стоит): условия под контролем теста.
func _years(w, years: int) -> void:
	for k in years:
		w.states.step_year(w.calendar)


## Мир с хотя бы одним государством (после _prime и FOUND_YEARS лет) или null.
func _world_with_state(seeds := SEEDS):
	for s in seeds:
		var w = _world(s)
		_prime(w)
		_years(w, FOUND_YEARS)
		if not w.states.alive_states().is_empty():
			return w
	return null


## Мир, где у одного народа не меньше n родов, и n этих родов: [мир, рода] (рода — пустой список, если
## не нашлось). Ищет по seed среди малых миров 256×128 (в них родов в начале мало, #207 — не у каждого seed
## у одного народа их столько), потом среди миров обычного размера.
func _world_with_clans(n: int) -> Array:
	var w = null
	for size in [MEDIUM, NORMAL]:
		for s in CLAN_SEEDS:
			var d := {"seed": s}
			d.merge(size)
			w = GameWorld.new(d)
			var by_people := {}
			for c in w.people.alive_communities():
				if not by_people.has(c.people_id):
					by_people[c.people_id] = []
				by_people[c.people_id].append(c)
			for id in by_people:
				if by_people[id].size() >= n:
					return [w, by_people[id].slice(0, n)]
	return [w, []]


## Объединяются только подходящие рода: эпоха не раньше «племени», связь обменом, родство, численность.
func test_conditions() -> void:
	var w = _world(1)
	var st = w.states
	var list: Array = w.people.alive_communities()
	runner._check(not st.eligible(list[0]), "род эпохи «родовая община» в государство не вступает")
	# Без связей обменом государства не появляются, даже если эпоха подходит.
	_prime(w, false)
	runner._check(st.eligible(list[0]), "род эпохи «племя» вступать может")
	_years(w, FOUND_YEARS)
	runner._check(st.alive_states().is_empty(), "без обмена государств нет")
	# Родство: один народ — родня; разные языковые семьи — нет.
	var a = list[0]
	var other = null
	for c in list:
		if w.people.peoples[c.people_id]["family"] != w.people.peoples[a.people_id]["family"]:
			other = c
			break
	runner._check(st.related(a, a), "род родствен своему народу")
	if other != null:
		runner._check(not st.related(a, other), "разные языковые семьи — не родня")
		st.add_tie(a, other, w.calendar.year())
		var group: Array = st._group_of(a, [a, other], {})
		runner._check(group.size() == 1, "неродственные рода не объединяются, хоть и менялись")
	# Мало людей: два связанных рода-«племени» по 20 человек союз не основывают; по 60 — основывают.
	var w2 = _world(2)
	var pair := _tribe_pair(w2)
	runner._check(not pair.is_empty(), "есть два соседних рода одного народа")
	if pair.is_empty():
		return
	for c in pair:
		_resize(c, 20.0)
	_years(w2, FOUND_YEARS)
	runner._check(w2.states.alive_states().is_empty(), "малые рода (по 20 человек) союз не основывают")
	for c in pair:
		_resize(c, 60.0)
	_years(w2, FOUND_YEARS * 2)
	runner._check(w2.states.alive_states().size() == 1, "рода по 60 человек основали союз")


## Два ближайших рода одного народа: только они — «племя» и связаны обменом (остальные — родовые общины).
func _tribe_pair(w) -> Array:
	var p = w.people
	var list: Array = p.alive_communities()
	var best: Array = []
	var best_d := INF
	for i in list.size():
		for j in range(i + 1, list.size()):
			var d: float = Vector2(list[i].cell - list[j].cell).length()
			if list[i].people_id == list[j].people_id and d < best_d:
				best_d = d
				best = [list[i], list[j]]
	for c in best:
		for id in PRIME_TECHS:
			if not c.techs.has(id):
				c.techs.append(id)
		p.apply_techs(c)
	if not best.is_empty():
		w.states.add_tie(best[0], best[1], w.calendar.year())
	return best


func _resize(c, n: float) -> void:
	var k: float = n / c.size()
	c.children *= k
	c.adults *= k
	c.elders *= k


## Основанное государство: столица — род государства, правитель с именем и родом, название, летопись.
func test_found() -> void:
	var w = _world_with_state()
	runner._check(w != null, "после связей обменом появилось государство")
	if w == null:
		return
	var st = w.states
	for s in st.alive_states():
		runner._check(not s.name.is_empty(), "у государства есть название")
		runner._check(s.members.size() >= 2, "в союзе не меньше двух родов (%d)" % s.members.size())
		runner._check(s.members.has(s.capital_id), "столица — род этого государства")
		var cap = w.people.community_by_id(s.capital_id)
		runner._check(cap != null and cap.alive, "род столицы жив")
		runner._check(not s.ruler.get("name", "").is_empty(), "у правителя есть имя")
		var age: int = st.ruler_age(s)
		runner._check(age >= States.HEIR_AGE.x and age <= States.RULER_AGE.y, "возраст правителя %d" % age)
		runner._check(s.members.has(int(s.ruler["clan"])), "правитель — из рода государства")
		runner._check(s.color >= 0 and s.color < States.COLORS, "цвет государства из палитры")
		runner._check(st.population(s) >= States.FORM_POP * 0.5, "в государстве есть люди")
		var fam: String = w.people.peoples[cap.people_id]["family"]
		for id in s.members:
			var m = w.people.community_by_id(id)
			runner._check(st.state_of(m) == s, "род знает своё государство")
			runner._check(w.people.peoples[m.people_id]["family"] == fam, "рода государства — родня")
	var founded: Array = w.chronicle.of_kind(Chronicle.STATE_FOUNDED)
	var broke: Array = w.chronicle.of_kind(Chronicle.STATE_BROKE)
	runner._check(founded.size() + broke.size() == st.states.size(), "каждое основание — в летописи")
	if not founded.is_empty():
		var t := Chronicle.text(founded[0])
		runner._check(t.contains("основали союз племён") and t.contains(founded[0]["state_name"]), "строка: " + t)


## Свободный родственный род, связанный обменом с родом государства, присоединяется к нему.
func test_join() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для проверки присоединения")
		return
	var st = w.states
	# Свободный род: из самого большого государства выводим род не столицы и не правителя (он рядом и связан).
	var s = st.alive_states()[0]
	for o in st.alive_states():
		if o.members.size() > s.members.size():
			s = o
	var member = w.people.community_by_id(s.capital_id)
	var free = null
	for c in w.people.alive_communities():
		# Род, недавно вышедший из этого государства (H2), сразу не возвращается — его не берём.
		if st.state_of(c) == null and st.related(c, member) and not st._left_recently(c, s):
			free = c
			break
	if free == null and s.members.size() >= 3:
		for id in s.members:
			if id != s.capital_id and id != int(s.ruler["clan"]):
				free = w.people.community_by_id(id)
				break
		s.members.erase(free.id)
		st._member_of.erase(free.id)
	runner._check(free != null, "есть свободный род")
	if free == null:
		return
	free.cell = member.cell + Vector2i(10, 0)  # рядом с родом государства
	free.adults = maxf(free.adults, States.MIN_MEMBER_POP)
	st.add_tie(free, member, w.calendar.year())
	var before: int = s.members.size()
	for k in JOIN_TRIES:
		st._try_join()
		if st.state_of(free) != null:
			break
	runner._check(st.state_of(free) == s, "род присоединился к государству")
	runner._check(s.members.size() == before + 1, "родов стало на один больше")
	var joined: Array = w.chronicle.of_kind(Chronicle.STATE_JOINED)
	runner._check(not joined.is_empty() and joined[-1]["community"] == free.id, "присоединение — в летописи")
	if not joined.is_empty():
		runner._check(Chronicle.text(joined[-1]).contains("присоединился к государству"), "строка присоединения")
	# Далёкий род без связи не присоединяется.
	var far = null
	for c in w.people.alive_communities():
		if st.state_of(c) == null:
			far = c
			break
	if far != null:
		far.cell = Vector2i(0, 0)
		for k in 50:
			st._try_join()
		runner._check(st.state_of(far) == null, "далёкий род без связи не присоединяется")


## Правитель умирает старым; наследник — из того же рода (та же династия), если род угас — новая династия.
func test_ruler_succession() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для проверки правителей")
		return
	var st = w.states
	st.no_heir_chance = 0.0  # обычное наследование (без наследника — test_dynasty_no_heir)
	var s = st.alive_states()[0]
	var clan := int(s.ruler["clan"])
	var old_name: String = s.ruler["name"]
	var count: int = s.rulers
	s.ruler["born"] = w.calendar.year() - States.RULER_MAX_AGE
	st._age_ruler(s)
	runner._check(s.rulers == count + 1, "правитель сменился (правителей %d)" % s.rulers)
	runner._check(int(s.ruler["clan"]) == clan, "наследник из того же рода")
	runner._check(s.dynasty == clan, "династия та же")
	var age: int = st.ruler_age(s)
	runner._check(age >= States.HEIR_AGE.x and age <= States.HEIR_AGE.y, "возраст наследника %d" % age)
	var ev: Array = w.chronicle.of_kind(Chronicle.RULER_CHANGED)
	runner._check(not ev.is_empty() and ev[-1]["old_ruler"] == old_name, "смена правителя — в летописи")
	if not ev.is_empty():
		var line := Chronicle.text(ev[-1])
		runner._check(
			line.contains("умер правитель " + old_name) or line.contains("умерла правительница " + old_name), line
		)
		runner._check(not line.contains("после смерти"), "имя правителя не после «после смерти» (#185): " + line)
		runner._check(
			line.contains("правитель — ") or line.contains("правительница — "), "новый правитель назван: " + line
		)
	# Род правителя вышел из государства — наследник из рода столицы, новая династия.
	var other := -1
	for id in s.members:
		if id != clan:
			other = id
			break
	s.capital_id = other
	st._member_of.erase(clan)
	s.ruler["born"] = w.calendar.year() - States.RULER_MAX_AGE
	st._age_ruler(s)
	runner._check(int(s.ruler["clan"]) == other, "без рода правителя — наследник из рода столицы")
	runner._check(s.dynasty == other, "новая династия")
	runner._check(Chronicle.text(w.chronicle.of_kind(Chronicle.RULER_CHANGED)[-1]).contains("новая династия"), "строка")
	# Молодой правитель за год почти никогда не умирает: за 10 лет при 1.5% в год — редкость, не каждый раз.
	var deaths := 0
	for k in 100:
		s.ruler["born"] = w.calendar.year() - 30
		var n: int = s.rulers
		st._age_ruler(s)
		if s.rulers != n:
			deaths += 1
	runner._check(deaths < 10, "молодые правители умирают редко (%d из 100)" % deaths)


## Союз растёт в раннее государство; государство без родов исчезает.
func test_rise_and_fall() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	var s = st.alive_states()[0]
	var cap = w.people.community_by_id(s.capital_id)
	if cap.settlement == null:
		w.people._settle(cap, w.people.environment(cap.cell))
	while s.members.size() < States.EARLY_MEMBERS:
		s.members.append(s.members[0])  # для проверки условия хватит повторов
	cap.adults += States.EARLY_POP
	st._maybe_rise(s)
	runner._check(s.kind == State.KIND_EARLY, "союз с %d родами и столицей-поселением стал ранним государством" % 4)
	runner._check(s.kind_title() == "раннее государство", "вид: " + s.kind_title())
	runner._check(not w.chronicle.of_kind(Chronicle.STATE_RISE).is_empty(), "рост — в летописи")
	for id in s.members:
		w.people.community_by_id(id).alive = false
	st._update_members(s)
	runner._check(not s.alive, "без живых родов государство исчезло")
	runner._check(not w.chronicle.of_kind(Chronicle.STATE_FELL).is_empty(), "исчезновение — в летописи")


## Территория: клетка каждого рода — его государства; ничьи земли есть; море — ничьё; состав не «съедает» мир.
func test_territory() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	st.compute_territory()
	var m = w.map
	var land := 0
	var sea_claimed := 0
	for i in m.cell_count():
		if (m.water[i] & m.WATER_SEA) == 0:
			land += 1
		elif st.regions[i] != States.NONE:
			sea_claimed += 1
	runner._check(sea_claimed == 0, "море ничьё (занято клеток моря: %d)" % sea_claimed)
	var claimed := 0
	for s in st.alive_states():
		var area: int = st.area_of(s)
		claimed += area
		runner._check(area > 50, "у государства %s есть земли (%d клеток)" % [s.name, area])
		for id in s.members:
			var c = w.people.community_by_id(id)
			runner._check(st.state_at(c.cell.x, c.cell.y) == s, "стоянка рода — земля его государства")
		# Земли не больше, чем досягаемость всех родов (круги радиусом TERR_MAX с надбавками столицы и роста).
		var r: float = States.TERR_MAX * States.CAPITAL_REACH * States.EARLY_REACH
		runner._check(area <= PI * r * r * s.members.size(), "земли %s в пределах досягаемости (%d)" % [s.name, area])
	# Здесь все рода нарочно связаны обменом; «не съедают мир» в обычной истории — метрика state_land
	# ночного прогона (tests/history_run.gd). Ничьи земли остаются и тут.
	runner._check(claimed < land, "ничьи земли есть (%d из %d клеток суши заняты)" % [claimed, land])
	var v: int = st.version
	st.compute_territory()
	runner._check(st.version == v + 1, "пересчёт территории меняет версию (для карты)")


## Стоянка каждого рода-члена — земля его государства (кроме клетки, где стоит род другого государства).
func _check_own_land(w, label: String) -> void:
	var st = w.states
	var at_cell := {}  # клетка → сколько государств там стоят
	for s in st.alive_states():
		for id in s.members:
			var c = w.people.community_by_id(id)
			var seen: Dictionary = at_cell.get(c.cell, {})
			seen[s.id] = true
			at_cell[c.cell] = seen
	for s in st.alive_states():
		for id in s.members:
			var c = w.people.community_by_id(id)
			if at_cell[c.cell].size() > 1:
				continue
			var got = st.state_at(c.cell.x, c.cell.y)
			runner._check(
				got == s,
				(
					"%s: стоянка рода %s — земля его государства %s (а не %s)"
					% [label, c.name, s.name, got.name if got != null else "ничья"]
				)
			)


## Стоянку маленького рода не забирает соседнее государство с большой столицей рядом (замечание #152);
## и в обычной истории шагов государств (seed 1–3) стоянки родов — на своей земле.
func test_camp_own_land() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	var big = st.alive_states()[0]
	var cap = w.people.community_by_id(big.capital_id)
	# Второе государство — из свободного рода или из рода первого (не столицы), который из него вышел.
	var small = null
	for c in w.people.alive_communities():
		if not st._member_of.has(c.id) and c.id != big.capital_id:
			small = c
	if small == null:
		for id in big.members:
			if id != big.capital_id:
				small = w.people.community_by_id(id)
	runner._check(small != null, "есть род для второго государства")
	if small == null:
		return
	big.members.erase(small.id)
	st._member_of.erase(small.id)
	# Род чужого государства — в NEAR_CAMP клетках от столицы, столица большая, род маленький.
	var spot := Vector2i(-1, -1)
	for dy in range(-NEAR_CAMP, NEAR_CAMP + 1):
		for dx in range(-NEAR_CAMP, NEAR_CAMP + 1):
			var p: Vector2i = cap.cell + Vector2i(dx, dy)
			if maxi(absi(dx), absi(dy)) != NEAR_CAMP or not w.map.in_bounds(p.x, p.y):
				continue
			if (w.map.water[w.map.index(p.x, p.y)] & w.map.WATER_SEA) == 0 and spot.x < 0:
				spot = p
	runner._check(spot.x >= 0, "у столицы есть суша рядом")
	if spot.x < 0:
		return
	small.cell = spot
	_resize(small, States.MIN_MEMBER_POP)
	_resize(cap, 400.0)
	var other = st.found_state([small])
	st.compute_territory()
	runner._check(st.state_at(spot.x, spot.y) == other, "стоянка маленького рода у чужой столицы — его земля")
	runner._check(st.state_at(cap.cell.x, cap.cell.y) == big, "столица — земля своего государства")
	_check_own_land(w, "два государства рядом")
	# Обычная история шагов государств: стоянки на своей земле на нескольких seed и годах.
	for seed_value in SEEDS:
		var v = _world(seed_value)
		_prime(v)
		var cal := YearCal.new()
		cal.y = v.calendar.year()
		for k in OWN_LAND_YEARS:
			cal.y += 1
			v.states.step_year(cal)
			if k % OWN_LAND_EVERY == OWN_LAND_EVERY - 1:
				v.states.compute_territory()
				_check_own_land(v, "seed %d, год %d" % [seed_value, cal.y])


## Род-член перешёл на новое место в середине года — в следующем году территория пересчитана (замечание #152).
func test_territory_after_move() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	var cal := YearCal.new()
	cal.y = w.calendar.year() + 1
	st.step_year(cal)
	st.compute_territory()
	var s = st.alive_states()[0]
	var c = w.people.community_by_id(s.members[0])
	# Новое место: суша в MOVE_DIST клеток от старого, сейчас не земля этого государства.
	var spot := Vector2i(-1, -1)
	for r in range(MOVE_DIST.x, MOVE_DIST.y + 1):
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var p: Vector2i = c.cell + d * r
			if spot.x >= 0 or not w.map.in_bounds(p.x, p.y):
				continue
			var land: bool = (w.map.water[w.map.index(p.x, p.y)] & w.map.WATER_SEA) == 0
			if land and st.state_at(p.x, p.y) == null:
				spot = p
	runner._check(spot.x >= 0, "есть ничья суша для перехода")
	if spot.x < 0:
		return
	# Переход в середине года (как people.step_month): год перехода — этот, шаг государств — 1 января следующего.
	c.prev_cell = c.cell
	c.cell = spot
	c.moved_year = cal.y
	cal.y += 1
	st.step_year(cal)
	while st.territory_pending():  # пересчёт доделывают шаги дней (#162)
		st.step_day()
	runner._check(st.territory_year == cal.y, "после перехода рода территория пересчитана в следующем году")
	runner._check(st.state_at(spot.x, spot.y) == s, "новое место рода — земля его государства")


## Одинаковый мир — одинаковые государства, правители и границы.
func test_determinism() -> void:
	var a = _world(1)
	var b = _world(1)
	for w in [a, b]:
		_prime(w)
		for y in 3:
			w.step_days(Calendar.DAYS_PER_YEAR)
		_years(w, FOUND_YEARS)
	var sa: Array = a.states.states
	var sb: Array = b.states.states
	runner._check(not sa.is_empty(), "в проверке детерминированности есть государства")
	runner._check(sa.size() == sb.size(), "столько же государств")
	for k in mini(sa.size(), sb.size()):
		runner._check(sa[k].name == sb[k].name, "то же название (%s)" % sa[k].name)
		runner._check(sa[k].members == sb[k].members, "те же рода")
		runner._check(sa[k].ruler == sb[k].ruler, "тот же правитель")
	runner._check(a.states.regions == b.states.regions, "те же границы")


## Снимок истории содержит государства.
func test_history() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	w.history.record(w.calendar.year(), w.people, w.disasters, w.states)
	var snap: Dictionary = w.history.last()
	runner._check(snap.has("states"), "в снимке есть государства")
	var list: Array = snap.get("states", [])
	runner._check(list.size() == w.states.alive_states().size(), "в снимке все живые государства")
	if not list.is_empty():
		for key in ["id", "name", "kind", "capital", "members", "ruler", "population"]:
			runner._check(list[0].has(key), "в снимке государства есть %s" % key)
		var s = w.states.alive_states()[0]
		s.name = "изменено"
		runner._check(list[0]["name"] != "изменено", "снимок не меняется вместе с миром")


## Строка «Государства» в сведениях о мире не растёт с числом государств: самые большие и «и ещё N».
func test_states_line() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	var base: int = st.alive_states().size()
	runner._check(WorldView.states_text(w).begins_with("Государства: %d — " % base), WorldView.states_text(w))
	# Ещё государства из отдельных родов: всего больше STATES_LINE_TOP.
	var extra := 0
	for c in w.people.alive_communities():
		if base + extra > WorldView.STATES_LINE_TOP + 1:
			break
		var s = st.state_of(c)
		if s != null and s.capital_id == c.id:
			continue
		if s != null:
			s.members.erase(c.id)
			st._member_of.erase(c.id)
		st.found_state([c])
		extra += 1
	var n: int = st.alive_states().size()
	var text: String = WorldView.states_text(w)
	runner._check(n > WorldView.STATES_LINE_TOP, "государств больше, чем в строке (%d)" % n)
	runner._check(text.begins_with("Государства: %d — " % n), "в строке число всех государств: " + text)
	runner._check(text.ends_with("и ещё %d" % (n - WorldView.STATES_LINE_TOP)), "остальные — «и ещё N»: " + text)
	runner._check(text.count(" чел.)") == WorldView.STATES_LINE_TOP, "в строке только самые большие: " + text)
	var biggest = null
	for s in st.alive_states():
		if biggest == null or st.population(s) > st.population(biggest):
			biggest = s
	runner._check(text.contains(biggest.name + " ("), "самое большое государство в строке: " + text)


## Подписи катаклизмов отдают свои места на экране (названия государств их обходят): место — над кругом.
func test_disaster_label_rects() -> void:
	var w = _world(1)
	var layer := DisasterLayer.new()
	layer.setup(w, 8.0)
	var e := {"kind": Disasters.DROUGHT, "year": 1, "x": 100, "y": 60, "radius": 10}
	w.disasters._current = [e]
	layer.update_view(Rect2(0, 0, 256 * 8.0, 128 * 8.0), 1.0, 0.0)
	var rects: Array = layer.label_rects(Transform2D())
	runner._check(rects.size() == 1, "одна подпись — одно место (%d)" % rects.size())
	if rects.size() == 1:
		var r: Rect2 = rects[0]
		var circle := layer.event_circle(e)
		runner._check(r.size.x > 50.0 and r.size.y > 10.0, "место подписи по размеру строки (%s)" % r)
		runner._check(
			r.end.y <= circle.position.y + 1.0, "подпись над кругом (%s, круг сверху %f)" % [r, circle.position.y]
		)
		runner._check(absf(r.get_center().x - circle.get_center().x) < 1.0, "подпись по середине круга")
	# #172: круг уходит за нижний край кадра, а над ним всё занято значками — подпись всё равно в кадре.
	var frame := Rect2(0, 0, 1280, 720)
	layer.update_view(frame, 1.0, 0.0)
	var low := {"kind": Disasters.DROUGHT, "year": 401, "x": 80, "y": 85, "radius": 10}  # круг 600…760 по y
	w.disasters._current = [low]
	var low_circle := layer.event_circle(low)
	var above := Rect2(0, 0, 1280, low_circle.position.y + 4.0)  # над кругом и выше — значки
	layer.set_avoid([above])
	var low_rects: Array = layer.label_rects(Transform2D())
	var area := layer.label_area(Transform2D())
	runner._check(low_rects.size() == 1, "подпись у нижнего края есть (%d)" % low_rects.size())
	if low_rects.size() == 1:
		var lr: Rect2 = low_rects[0]
		runner._check(frame.encloses(lr) and area.encloses(lr), "подпись внутри кадра: %s, кадр %s" % [lr, frame])
		runner._check(not lr.intersects(above), "подпись не на значках: %s" % lr)
	# Свободного места нет вовсе — подпись всё равно видна (поверх значков), но не под панелью интерфейса.
	var panel := Rect2(0, 560, 1280, 160)
	layer.set_avoid([frame], [panel])
	low_rects = layer.label_rects(Transform2D())
	if low_rects.size() == 1:
		var lr2: Rect2 = low_rects[0]
		runner._check(area.encloses(lr2) and not lr2.intersects(panel), "подпись видна, не под панелью: %s" % lr2)
	# Ночью (#164): подписи — в отдельном узле на слое экрана, вне ночного затемнения карты.
	var labels := Node2D.new()
	layer.set_label_node(labels)
	runner._check(labels.draw.is_connected(layer._draw_screen_labels), "подписи рисует узел экрана")
	labels.free()
	layer.free()


## --------------------------------------------------------------- H2 (#149)


## Род государства — не столица и не род правителя (или null).
func _plain_member(st, s):
	for id in s.members:
		if id != s.capital_id and id != int(s.ruler["clan"]):
			return st._community(id)
	return null


## Довольный род не уходит; голодный и далёкий — уходят; ушедший долго не возвращается.
func test_secede() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для проверки распада")
		return
	var st = w.states
	var s = st.alive_states()[0]
	var cap = st._community(s.capital_id)
	runner._check(st.secede_reasons(s, cap).is_empty(), "столица из государства не уходит")
	var c = _plain_member(st, s)
	runner._check(c != null, "в государстве есть род не столицы")
	if c == null:
		return
	c.last_year_satiety = 1.0
	s.unrest_until = 0
	var home: Vector2i = c.cell
	c.cell = cap.cell + Vector2i(3, 0)
	runner._check(st.secede_reasons(s, c).is_empty(), "сытый род рядом со столицей доволен")
	c.cell = cap.cell + Vector2i(int(States.FAR_DIST * 2.5), 0)
	runner._check(st.secede_reasons(s, c).has("far"), "далёкий род недоволен")
	c.cell = home
	c.last_year_satiety = 0.3
	runner._check(st.secede_reasons(s, c).has("hunger"), "голодный род недоволен")
	s.unrest_until = st.year
	runner._check(st.secede_reasons(s, c).has("unrest"), "в смуту недовольны")
	runner._check(st.secede_chance(s, c) <= States.SECEDE_MAX, "шанс не больше SECEDE_MAX")
	# Уходит только c: смуты нет, остальные рода сыты и рядом со столицей, прежних выходов нет.
	s.unrest_until = 0
	st._left = {}
	for id in s.members:
		var m = st._community(id)
		if m != c:
			m.last_year_satiety = 1.0
			m.cell = cap.cell + Vector2i(2, 1)
	for k in JOIN_TRIES:
		st._try_secede()
		if not s.members.has(c.id):
			break
	runner._check(st.state_of(c) == null, "голодный род вышел из государства")
	runner._check(not s.members.has(c.id), "рода нет в списке государства")
	var ev: Array = w.chronicle.of_kind(Chronicle.STATE_LEFT)
	runner._check(not ev.is_empty() and ev[-1]["community"] == c.id, "выход — в летописи")
	if not ev.is_empty():
		var t := Chronicle.text(ev[-1])
		runner._check(t.contains("вышел из государства " + s.name), "строка: " + t)
	# Ушедший род REJOIN_YEARS лет не возвращается, хоть и связан обменом.
	c.last_year_satiety = 1.0
	st.add_tie(c, cap, st.year)
	for k in 100:
		st._try_join()
	runner._check(st.state_of(c) == null, "ушедший род не вернулся сразу")
	st.year += States.REJOIN_YEARS
	c.cell = cap.cell + Vector2i(5, 0)
	st.add_tie(c, cap, st.year)
	for k in JOIN_TRIES:
		st._try_join()
		if st.state_of(c) != null:
			break
	runner._check(st.state_of(c) == s, "через REJOIN_YEARS лет род вернулся")


## Ушедшие вместе соседние рода основывают своё государство (распад).
func test_breakaway() -> void:
	var w = _world(2)
	var pair := _tribe_pair(w)
	if pair.is_empty():
		runner._check(false, "нет пары родов для проверки распада")
		return
	var st = w.states
	for c in pair:
		_resize(c, 70.0)
	var parent = st.found_state(pair)
	# Ещё два рода того же народа рядом входят в государство и уходят вместе.
	var extra: Array = []
	for c in w.people.alive_communities():
		if extra.size() < 2 and st.state_of(c) == null and st.related(c, pair[0]):
			extra.append(c)
	if extra.size() < 2:
		runner._check(false, "нет родов для отделения")
		return
	for k in extra.size():
		var c = extra[k]
		c.cell = pair[0].cell + Vector2i(20 + k * 4, 0)
		_resize(c, 60.0)
		st.join(parent, c)
	var n: int = st.states.size()
	for c in extra:
		st.leave(parent, c, "far")
	st._split_off(parent, extra)
	runner._check(st.states.size() == n + 1, "ушедшие рода основали своё государство")
	var child = st.states[-1]
	runner._check(child.parent_id == parent.id, "новое государство помнит, от кого отделилось")
	runner._check(child.members.size() == 2 and st.state_of(extra[0]) == child, "рода — в новом государстве")
	runner._check(parent.alive and parent.members.size() == 2, "прежнее государство живёт без них")
	runner._check(child.color != parent.color, "у отделившегося государства свой цвет")
	var ev: Array = w.chronicle.of_kind(Chronicle.STATE_BROKE)
	runner._check(not ev.is_empty(), "распад — в летописи")
	if not ev.is_empty():
		var t := Chronicle.text(ev[-1])
		runner._check(t.contains("от государства " + parent.name + " отделились"), "строка: " + t)
	# Один ушедший род своего государства не основывает.
	var lone = st._community(child.members[1])
	st.leave(child, lone, "hunger")
	n = st.states.size()
	st._split_off(child, [lone])
	runner._check(st.states.size() == n and st.state_of(lone) == null, "один род государства не основывает")
	var tl := Chronicle.text(w.chronicle.of_kind(Chronicle.STATE_LEFT)[-1])
	runner._check(tl.contains("из-за голода"), "причина ухода в строке: " + tl)


## Два соседних родственных государства, связанные обменом, мирно сливаются: меньшее входит в большее.
func test_merge() -> void:
	var found := _world_with_clans(4)
	var w = found[0]
	var four: Array = found[1]
	_prime(w, false)
	var st = w.states
	var p = w.people
	var list: Array = p.alive_communities()
	if four.size() < 4:
		runner._check(false, "нет четырёх родов одного народа")
		return
	for k in 4:
		four[k].cell = four[0].cell + Vector2i(k * 8, 0)
		_resize(four[k], 80.0 if k < 2 else 40.0)
	var a = st.found_state([four[0], four[1]])
	var b = st.found_state([four[2], four[3]])
	runner._check(not st.neighbors(a, b), "без обмена государства — не соседи для слияния")
	st.add_tie(four[1], four[2], st.year)
	runner._check(st.neighbors(a, b), "связанные обменом родственные государства — соседи")
	b.unrest_until = st.year + 1000  # в смуту меньшего слияние вероятнее
	for k in JOIN_TRIES:
		st._try_merge()
		if not b.alive:
			break
	runner._check(not b.alive and b.merged_into == a.id, "меньшее государство вошло в большее")
	runner._check(a.alive and a.members.size() == 4, "в большем все 4 рода")
	runner._check(st.state_of(four[3]) == a, "рода меньшего знают новое государство")
	runner._check(st.alive_states().size() == 1, "живо одно государство")
	runner._check(b.reigns.size() == 1, "правление прежнего правителя — в списке")
	var ev: Array = w.chronicle.of_kind(Chronicle.STATE_MERGED)
	runner._check(not ev.is_empty(), "слияние — в летописи")
	if not ev.is_empty():
		var t := Chronicle.text(ev[-1])
		runner._check(t.contains("государство " + b.name + " мирно вошло в государство " + a.name), "строка: " + t)
		runner._check(t.contains(a.ruler["name"]), "общий правитель в строке")
		# Род слова — по правителю: «общий правитель», «общая правительница».
		var e: Dictionary = ev[-1].duplicate()
		e["female"] = false
		runner._check(Chronicle.text(e).contains("; общий правитель — "), "правитель: " + Chronicle.text(e))
		e["female"] = true
		var tf := Chronicle.text(e)
		runner._check(tf.contains("; общая правительница — ") and not tf.contains("общий"), "правительница: " + tf)
		var hud: String = WorldView.states_event_text(w)
		runner._check(hud.begins_with("Последнее: ") and hud.contains("мирно вошло"), "строка сведений: " + hud)
		runner._check(hud.length() <= WorldView.STATES_EVENT_MAX, "строка сведений не длиннее предела")
	# Неродственные государства не сливаются.
	var other = null
	for c in list:
		if p.peoples[c.people_id]["family"] != p.peoples[four[0].people_id]["family"]:
			other = c
			break
	if other != null:
		var c2 = null
		for c in list:
			if c != other and c.people_id == other.people_id:
				c2 = c
				break
		if c2 != null:
			other.cell = four[0].cell + Vector2i(0, 6)
			var x = st.found_state([other, c2])
			st.add_tie(other, four[0], st.year)
			runner._check(not st.neighbors(a, x), "неродственные государства не сливаются")


## Только что отделившееся государство не сливается с прежним (и с тем, куда прежнее вошло) раньше
## REMERGE_YEARS лет; слияние не собирает больше MERGE_MAX_MEMBERS (≤ CALM_MEMBERS) родов.
func test_no_remerge() -> void:
	runner._check(States.MERGE_MAX_MEMBERS <= States.CALM_MEMBERS, "слияние не больше CALM_MEMBERS родов")
	var w = _world(2)
	var pair := _tribe_pair(w)
	if pair.is_empty():
		runner._check(false, "нет пары родов для проверки слияния")
		return
	var st = w.states
	for c in pair:
		_resize(c, 70.0)
	var parent = st.found_state(pair)
	var extra: Array = []
	for c in w.people.alive_communities():
		if extra.size() < 2 and st.state_of(c) == null and st.related(c, pair[0]):
			extra.append(c)
	if extra.size() < 2:
		runner._check(false, "нет родов для отделения")
		return
	for k in extra.size():
		var c = extra[k]
		c.cell = pair[0].cell + Vector2i(20 + k * 4, 0)
		_resize(c, 60.0)
		st.join(parent, c)
	for c in extra:
		st.leave(parent, c, "far")
	st._split_off(parent, extra)
	var child = st.states[-1]
	if child.parent_id != parent.id:
		runner._check(false, "отделение не состоялось")
		return
	st.add_tie(extra[0], pair[0], st.year)
	runner._check(st.neighbors(parent, child), "прежнее и отделившееся — соседи")
	runner._check(st.split_recently(child, parent), "отделилось недавно")
	child.unrest_until = st.year + 1000  # смута — слияние вероятнее всего
	for k in JOIN_TRIES:
		st._try_merge()
	runner._check(child.alive and parent.alive, "только что отделившееся не сливается обратно")
	# Без parent_id: рода недавно ушли из прежнего государства — тоже не сливаются.
	child.parent_id = 0
	runner._check(st.split_recently(child, parent), "рода недавно ушли — не сливаются")
	child.parent_id = parent.id
	# Прежнее вошло в третье государство — с ним отделившееся тоже не сливается.
	var third = State.new()
	third.id = 9999
	parent.alive = false
	parent.merged_into = third.id
	st.states.append(third)
	runner._check(st.split_recently(child, third), "прежнее вошло в третье — с ним тоже не сливается")
	st.states.erase(third)
	parent.alive = true
	parent.merged_into = 0
	# Через REMERGE_YEARS (и REJOIN_YEARS) лет — можно.
	st.year += maxi(States.REMERGE_YEARS, States.REJOIN_YEARS)
	st.add_tie(extra[0], pair[0], st.year)
	runner._check(not st.split_recently(child, parent), "через REMERGE_YEARS лет — уже не недавно")
	for k in JOIN_TRIES:
		st._try_merge()
		if not child.alive or not parent.alive:
			break
	runner._check(not child.alive or not parent.alive, "через REMERGE_YEARS лет государства сливаются")


## Наследника нет: смута, новая династия из другого рода; правление — в списке и летописи.
func test_dynasty_no_heir() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для проверки династий")
		return
	var st = w.states
	var s = st.alive_states()[0]
	runner._check(s.dynasty_name == s.ruler["name"] or s.rulers > 1, "династия названа по основателю")
	runner._check(not s.dynasty_name.is_empty(), "у династии есть имя")
	var clan := int(s.ruler["clan"])
	var old_name: String = s.ruler["name"]
	var reigns: int = s.reigns.size()
	st.no_heir_chance = 1.0
	s.ruler["born"] = st.year - States.RULER_MAX_AGE
	st._age_ruler(s)
	st.no_heir_chance = States.NO_HEIR_CHANCE
	runner._check(int(s.ruler["clan"]) != clan, "без наследника правитель — из другого рода")
	runner._check(s.dynasty == int(s.ruler["clan"]) and s.dynasty_name == s.ruler["name"], "новая династия")
	runner._check(s.dynasty_since == st.year, "год начала династии")
	runner._check(s.unrest_until >= st.year, "смута")
	runner._check(s.reigns.size() == reigns + 1 and s.reigns[-1]["name"] == old_name, "правление — в списке")
	runner._check(s.reigns[-1]["to"] == st.year, "год конца правления")
	var t := Chronicle.text(w.chronicle.of_kind(Chronicle.RULER_CHANGED)[-1])
	runner._check(t.contains("наследника не осталось") and t.contains("новая династия"), "строка: " + t)
	runner._check(t.contains("правил") or t.contains("правила"), "срок правления в строке: " + t)
	runner._check(Chronicle._years(1) == "1 год" and Chronicle._years(3) == "3 года", "склонение лет")
	runner._check(Chronicle._years(12) == "12 лет" and Chronicle._years(21) == "21 год", "склонение лет 2")


## Сводка государства: технологии родов, эпоха по ним, доли культур и вер.
func test_summary() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для сводки")
		return
	var st = w.states
	var s = st.alive_states()[0]
	var c = st._community(s.members[0])
	if not c.techs.has("pottery"):
		c.techs.append("pottery")
	st.summarize(s)
	for id in s.members:
		for t in st._community(id).techs:
			runner._check(s.techs.has(t), "технология рода %s есть у государства" % t)
	runner._check(s.era == Tech.era_of(s.techs)["id"], "эпоха — по технологиям государства")
	runner._check(not s.era_title.is_empty(), "у эпохи есть название")
	var sum := 0.0
	for k in s.culture:
		sum += s.culture[k]
	runner._check(absf(sum - 1.0) < 0.001, "доли культур в сумме 1 (%.3f)" % sum)
	runner._check(s.culture.has(s.main_culture) and s.faith.has(s.main_faith), "преобладающие культура и вера")
	var cap = st._community(s.capital_id)
	runner._check(cap.culture.has(s.main_culture), "культура государства — культура его народа")
	var snap: Dictionary = s.snapshot(st.population(s))
	for key in ["era", "techs", "culture", "faith", "dynasty", "color", "parent"]:
		runner._check(snap.has(key), "в снимке государства есть %s" % key)


## Указ: раннее государство с преобладающей верой объявляет её верой государства — один раз.
func test_decree() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для указа")
		return
	var st = w.states
	var s = st.alive_states()[0]
	st.summarize(s)
	st._maybe_decree(s)
	runner._check(s.decrees.is_empty(), "союз племён указов не издаёт")
	s.kind = State.KIND_EARLY
	for k in 2000:
		st._maybe_decree(s)
	runner._check(s.decrees.size() == 1 and s.has_decree(States.DECREE_FAITH), "указ о вере — один")
	if s.decrees.is_empty():
		return
	runner._check(s.decrees[0]["value"] == s.main_faith, "в указе — преобладающая вера")
	var t := Chronicle.text(w.chronicle.of_kind(Chronicle.DECREE)[-1])
	runner._check(t.contains("издал") or t.contains("издала"), "строка указа: " + t)
	runner._check(t.contains("вера государства"), "строка указа о вере: " + t)


## Снимок истории содержит границы; из снимка территория восстанавливается; без пересчёта снимки общие.
func test_borders_snapshot() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством для снимка границ")
		return
	var st = w.states
	st.compute_territory()
	w.history.record(st.year, w.people, w.disasters, st)
	var snap: Dictionary = w.history.last()
	runner._check(snap.has("borders"), "в снимке истории есть границы")
	var b: Dictionary = snap.get("borders", {})
	runner._check(not b.get("runs", PackedInt32Array()).is_empty(), "границы не пусты")
	var back := States.decode_borders(b)
	runner._check(back == st.regions, "территория восстанавливается из снимка")
	runner._check(b["runs"].size() * 4 < st.regions.size(), "снимок границ сжат (%d чисел)" % b["runs"].size())
	w.history.record(st.year + 1, w.people, w.disasters, st)
	runner._check(w.history.last()["borders"]["version"] == b["version"], "без пересчёта — тот же снимок")
	var regions_then: PackedInt32Array = st.regions.duplicate()
	var s = st.alive_states()[0]
	var cap = st._community(s.capital_id)
	_resize(cap, cap.size() * 3.0)
	st.compute_territory()
	w.history.record(st.year + 2, w.people, w.disasters, st)
	var b2: Dictionary = w.history.last()["borders"]
	runner._check(b2["version"] != b["version"], "после пересчёта — новый снимок")
	runner._check(States.decode_borders(b) == regions_then, "старый снимок не изменился")
	runner._check(States.decode_borders(b2) == st.regions, "новый снимок — новая территория")


## Пересчёт территории по дням (#162): шаг года только начинает его, прежние границы видны, пока новые
## не готовы; итог тот же, что за один раз; снимок истории этого года получает новые границы.
func test_territory_by_days() -> void:
	var w = _world_with_state()
	if w == null:
		runner._check(false, "нет мира с государством")
		return
	var st = w.states
	var s = st.alive_states()[0]
	var cap = st._community(s.capital_id)
	st.compute_territory()
	var before: PackedInt32Array = st.regions.duplicate()
	_resize(cap, cap.size() * 3.0)
	st.compute_territory()
	var expected: PackedInt32Array = st.regions.duplicate()
	runner._check(expected != before, "рост столицы меняет территорию")
	_resize(cap, cap.size() / 3.0)
	st.compute_territory()
	runner._check(st.regions == before, "территория снова прежняя")
	_resize(cap, cap.size() * 3.0)
	var cal := YearCal.new()
	cal.y = st.year
	w.history.record(cal.y, w.people, w.disasters, st)
	var v0: int = st.version
	st._begin_territory()
	runner._check(st.territory_pending(), "пересчёт начат")
	runner._check(st.regions == before and st.version == v0, "пока считается — прежние границы")
	var days := 0
	while st.territory_pending() and days < 1000:
		w._step_states_day(cal)
		days += 1
	runner._check(days > 1, "пересчёт занял несколько дней (%d)" % days)
	# Бюджет дня — по размеру задачи (#168): пересчёт кончается за несколько дней, а не неделями.
	var limit: int = States.TERRITORY_SEARCH_DAYS + States.TERRITORY_SMOOTH_DAYS + 2
	runner._check(days <= limit, "и не дольше %d дней (%d)" % [limit, days])
	runner._check(st.regions == expected, "по дням — та же территория, что за один раз")
	runner._check(st.version == v0 + 1, "версия территории — после готовности")
	var b: Dictionary = w.history.last()["borders"]
	runner._check(States.decode_borders(b) == st.regions, "снимок истории года — с новыми границами")


## Исчезнувшее государство пропадает с карты в тот же шаг года, не дожидаясь пересчёта (#168): вошедшее
## в другое — его земли сразу у того, распавшееся — ничьи; по клику (state_at) мёртвое не открывается.
func test_dead_land_at_once() -> void:
	var found := _world_with_clans(6)
	var w = found[0]
	var six: Array = found[1]
	_prime(w, false)
	var st = w.states
	if six.size() < 6:
		runner._check(false, "нет шести родов одного народа")
		return
	for k in 6:
		six[k].cell = six[0].cell + Vector2i(k * 10, 0)
		_resize(six[k], 80.0)
	var a = st.found_state([six[0], six[1]])
	var b = st.found_state([six[2], six[3]])
	var c = st.found_state([six[4], six[5]])
	st.compute_territory()
	var b_cells: Array = []
	var c_cells: Array = []
	for i in st.regions.size():
		if st.regions[i] == b.id:
			b_cells.append(i)
		elif st.regions[i] == c.id:
			c_cells.append(i)
	runner._check(not b_cells.is_empty() and not c_cells.is_empty(), "у b и c есть земли")
	st.merge(a, b)
	# c распалось: рода ушли, государства нет (как в _update_members).
	c.members = []
	c.alive = false
	c.fell_year = st.year
	var v0: int = st.version
	st._begin_territory()
	runner._check(st.territory_pending(), "новая территория ещё считается")
	runner._check(st.version > v0, "версия выросла сразу: карта перерисуется")
	runner._check(st.regions.find(b.id) < 0 and st.regions.find(c.id) < 0, "клеток исчезнувших на карте нет")
	var ok_b := true
	for i in b_cells:
		ok_b = ok_b and st.regions[i] == a.id
	runner._check(ok_b, "земли вошедшего — сразу у того, куда вошло")
	var ok_c := true
	for i in c_cells:
		ok_c = ok_c and st.regions[i] == States.NONE
	runner._check(ok_c, "земли распавшегося — ничьи")
	if not c_cells.is_empty():
		var i: int = c_cells[0]
		var m = w.map
		st.regions[i] = c.id  # даже если клетка осталась за мёртвым — клик его не открывает
		runner._check(st.state_at(i % m.width, i / m.width) == null, "state_at не отдаёт исчезнувшее")
		st.regions[i] = States.NONE


## Долгая жизнь мира (60 лет, все системы): государства появляются, рода выходят и входят, число государств
## меняется; живые государства — с правителем, столицей и сводкой; ни одна клетка не у мёртвого государства.
func test_life_long() -> void:
	var w = _world(1)
	_prime(w)
	var st = w.states
	var counts := {}
	for y in 60:
		w.step_days(Calendar.DAYS_PER_YEAR)
		counts[st.alive_states().size()] = true
	runner._check(not st.states.is_empty(), "за 60 лет появились государства")
	runner._check(counts.size() >= 2, "число государств менялось (%s)" % str(counts.keys()))
	var alive_ids := {}
	for s in st.alive_states():
		alive_ids[s.id] = true
		runner._check(s.members.has(s.capital_id), "столица %s — род государства" % s.name)
		runner._check(not s.ruler.get("name", "").is_empty(), "у %s есть правитель" % s.name)
		runner._check(not s.techs.is_empty() and s.main_culture >= 0, "у %s есть сводка" % s.name)
		for id in s.members:
			runner._check(st.state_of(st._community(id)) == s, "род знает своё государство")
	for s in st.states:
		if not s.alive:
			runner._check(s.members.is_empty() or s.merged_into > 0, "у исчезнувшего %s нет родов" % s.name)
	st.compute_territory()
	var bad := 0
	for v in st.regions:
		if v >= 0 and not alive_ids.has(v):
			bad += 1
	runner._check(bad == 0, "клеток у исчезнувших государств нет (%d)" % bad)

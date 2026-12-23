extends RefCounted
## Тесты этапа H1 (#148): мирное объединение родов в государства (scripts/sim/people/states.gd, state.gd):
## условия объединения, столица, правитель и название, присоединение, смена правителя, территория,
## детерминированность, снимок истории. Подключены в run_tests.gd (test_states). Без окна.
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

const MEDIUM := {"width": 256, "height": 128}
const SEEDS := [1, 2, 3]
const PRIME_TECHS := ["fishing", "shelters", "hides"]  # со стартовыми — 6 технологий: эпоха «племя»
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


func _world(seed_value: int):
	var d := {"seed": seed_value}
	d.merge(MEDIUM)
	return GameWorld.new(d)


## Все рода — «племя» (6 технологий); если ties — соседние рода одного народа связаны обменом.
func _prime(w, ties := true) -> void:
	var p = w.people
	for c in p.alive_communities():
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
	runner._check(founded.size() == st.states.size(), "каждое основание — в летописи")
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
		if st.state_of(c) == null and st.related(c, member):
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
		runner._check(Chronicle.text(ev[-1]).contains("после смерти " + old_name), Chronicle.text(ev[-1]))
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
	layer.free()

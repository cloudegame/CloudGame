extends RefCounted
## Тесты этапа G4 (#103): профессии, культура и вера, разделение и опустение поселений, натуральный обмен,
## летопись (scripts/sim/people/society.gd, exchange.gd, culture.gd, faith.gd, scripts/sim/chronicle.gd,
## People: split, find_home, _maybe_move_out), строки карточки общины.
## Подключены в run_tests.gd (test_society). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Society = preload("res://scripts/sim/people/society.gd")
const Exchange = preload("res://scripts/sim/people/exchange.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")
const Settlement = preload("res://scripts/sim/people/settlement.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const Foraging = preload("res://scripts/sim/people/foraging.gd")

const MEDIUM := {"width": 256, "height": 128}
const SEEDS := [1, 2, 3]
const CHRONICLE_YEARS := 30

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_professions()
	test_beliefs()
	test_split_inherits()
	test_split_by_crowding()
	test_move_out()
	test_warm_homes()
	test_hungry_nomad_settles()
	test_exchange_food()
	test_giver_keeps_food()
	test_barter()
	test_chronicle_and_history()
	test_tech_accusative()
	test_card_text()


func _world(seed_value: int):
	var d := {"seed": seed_value}
	d.merge(MEDIUM)
	return GameWorld.new(d)


## Осевшая община с местом для нового поселения рядом (или null): дать земледелие и осесть.
func _settled_with_home(w):
	var p = w.people
	for c in p.alive_communities():
		if p.find_home(c).x < 0:
			continue
		if not c.techs.has("farming"):
			c.techs.append("farming")
		p.apply_techs(c)
		p._settle(c, p.environment(c.cell))
		c.capacity = p.capacity_of(c)
		return c
	return null


## Места для новых поселений считаются заранее по дням (#162): квадраты угодий вокруг поселения посчитаны,
## а выбор места тот же, что без заготовки.
func test_warm_homes() -> void:
	var a = _world(2)
	var b = _world(2)
	var ca = _settled_with_home(a)
	var cb = _settled_with_home(b)
	runner._check(ca != null and cb != null, "есть осевшая община с местом рядом")
	if ca == null or cb == null:
		return
	var p = a.people
	p._camp_cache = {}
	p._env_cache = {}
	var blocks := (People.HOME_RADIUS * 2 + 1) * (People.HOME_RADIUS * 2 + 1)
	var days := ceili(float(blocks) / People.WARM_BLOCKS_PER_DAY) + 1
	for d in days:
		p.step_day()
	var bx: int = ca.cell.x / Foraging.BLOCK
	var by: int = ca.cell.y / Foraging.BLOCK
	var missing := 0
	for y in range(maxi(0, by - People.HOME_RADIUS), mini(p.foraging.blocks_y, by + People.HOME_RADIUS + 1)):
		for x in range(maxi(0, bx - People.HOME_RADIUS), mini(p.foraging.blocks_x, bx + People.HOME_RADIUS + 1)):
			if not p._camp_cache.has(y * p.foraging.blocks_x + x):
				missing += 1
	runner._check(missing == 0, "квадраты вокруг поселения посчитаны за %d дней (не хватает %d)" % [days, missing])
	runner._check(p.find_home(ca) == b.people.find_home(cb), "место для нового поселения то же, что без заготовки")


## Профессии — данные: доли по еде года, ремёсла только с технологией, сумма долей — 1.
func test_professions() -> void:
	runner._check(Society.professions().size() >= 4, "профессий в данных не меньше 4")
	for id in ["gatherer", "hunter", "farmer", "potter"]:
		runner._check(not Society.profession(id).is_empty(), "есть профессия %s" % id)
		runner._check(not Society.profession(id).get("goods", "").is_empty(), "у профессии %s есть товар" % id)
	var food := {"gathered": 60.0, "hunted": 20.0, "farmed": 20.0, "herded": 0.0}
	var base := Society.profession_shares(food, ["fire", "gathering", "hunting"])
	runner._check(not base.has("farmer"), "без земледелия земледельцев нет")
	runner._check(not base.has("potter"), "без гончарства гончаров нет")
	runner._check(absf(base["gatherer"] - 0.75) < 0.001, "собиратели по доле еды: %.3f" % base["gatherer"])
	var all := Society.profession_shares(food, ["fire", "gathering", "hunting", "farming", "pottery"])
	var sum := 0.0
	for k in all:
		sum += all[k]
	runner._check(absf(sum - 1.0) < 0.0001, "сумма долей занятий 1 (%.4f)" % sum)
	runner._check(absf(all["potter"] - Society.profession("potter")["share"]) < 0.0001, "гончары — своя доля")
	runner._check(all["farmer"] > 0.15, "земледельцы по доле урожая: %.3f" % all["farmer"])
	var empty := Society.profession_shares({}, ["gathering"])
	runner._check(absf(empty.get(Society.DEFAULT_PROFESSION, 0.0) - 1.0) < 0.0001, "без еды — все собиратели")
	runner._check(Society.main_profession(all) == "gatherer", "главное занятие — собиратели")


## У каждого народа культура и вера с чертами из данных, подходящими месту; у общин — доли своего народа.
func test_beliefs() -> void:
	for s in SEEDS:
		var w = _world(s)
		var p = w.people
		runner._check(p.cultures.size() == p.peoples.size(), "seed %d: культур столько же, сколько народов" % s)
		runner._check(p.faiths.size() == p.peoples.size(), "seed %d: вер столько же, сколько народов" % s)
		var ids := {}
		for t in Society.culture_traits():
			ids[t["id"]] = true
		for cu in p.cultures:
			runner._check(
				cu.traits.size() == Society.custom_count(), "seed %d: у культуры %d черт" % [s, cu.traits.size()]
			)
			for t in cu.traits:
				runner._check(ids.has(t), "черта культуры %s есть в данных" % t)
			runner._check(not cu.name.is_empty(), "у культуры есть имя")
		for fa in p.faiths:
			runner._check(Society.title(fa.spirit) != fa.spirit, "у духа веры есть название (%s)" % fa.spirit)
			runner._check(fa.rites.size() == Society.rite_count(), "у веры %d обрядов" % fa.rites.size())
			runner._check(fa.name.begins_with("вера в "), "имя веры: %s" % fa.name)
		for c in p.communities:
			var pp: Dictionary = p.peoples[c.people_id]
			runner._check(c.culture == {pp["culture"]: 1.0}, "seed %d: культура общины — культура её народа" % s)
			runner._check(c.faith == {pp["faith"]: 1.0}, "seed %d: вера общины — вера её народа" % s)
			runner._check(p.main_culture(c) == p.cultures[pp["culture"]], "главная культура общины")
	# Дух веры подходит месту: «хозяин моря» — только у моря.
	var spirit_sea := {}
	for t in Society.spirits():
		spirit_sea[t["id"]] = t["near"]
	var env := {"sea": false, "forest": true, "fresh_water": false, "ore": false, "grassland": false}
	var rng := RandomNumberGenerator.new()
	for k in 20:
		rng.seed = k
		var sp := Society.pick_spirit(env, rng)
		runner._check(Society.near_ok({"near": spirit_sea[sp]}, env), "дух %s подходит месту" % sp)
		runner._check(sp == "forest", "в лесу без воды особый дух — духи леса (%s)" % sp)


## Разделение: часть людей уходит, новый род того же народа с теми же технологиями, культурой и верой,
## своё поселение рядом (родитель — старое), событие летописи у обоих родов.
func test_split_inherits() -> void:
	var w = _world(1)
	var p = w.people
	var c = _settled_with_home(w)
	if c == null:
		runner._check(false, "нашлась община с местом для поселения")
		return
	c.adults = 120.0
	c.children = 60.0
	c.elders = 20.0
	c.professions = {"gatherer": 0.7, "farmer": 0.3}
	var before: float = c.size()
	var n: int = p.communities.size()
	var home: Vector2i = p.find_home(c)
	var d = p.split(c, home)
	runner._check(p.communities.size() == n + 1, "новая община в списке")
	runner._check(absf(c.size() + d.size() - before) < 0.001, "людей столько же (%.1f + %.1f)" % [c.size(), d.size()])
	runner._check(absf(d.size() - before * People.SPLIT_SHARE) < 0.001, "ушла доля SPLIT_SHARE")
	runner._check(d.people_id == c.people_id and d.language_id == c.language_id, "тот же народ и язык")
	runner._check(d.name != c.name and d.name.begins_with("род "), "новый род: %s" % d.name)
	runner._check(d.techs == c.techs and d.techs != null, "технологии наследуются")
	runner._check(d.culture == c.culture and d.faith == c.faith, "доли культуры и веры наследуются")
	d.culture[99] = 0.5
	runner._check(not c.culture.has(99), "доли — копия, а не общий словарь")
	runner._check(d.settlement != null and d.settlement.cell == home, "новое поселение на найденном месте")
	runner._check(d.settlement.parent_id == c.settlement.id, "родитель поселения — старое")
	runner._check(Vector2(home - c.cell).length() >= People.CAMP_MIN_DIST, "новое место не вплотную")
	var env: Dictionary = p.environment(home)
	runner._check(env["fresh_water"] and env["arable"] >= People.HOME_MIN_ARABLE, "у нового места вода и пашня")
	var ev: Array = p.chronicle.of_community(d.id)
	runner._check(not ev.is_empty() and ev[-1]["kind"] == Chronicle.SPLIT, "разделение — в летописи нового рода")
	runner._check(p.chronicle.of_community(c.id)[-1]["kind"] == Chronicle.SPLIT, "и в летописи старого")
	runner._check(Chronicle.text(ev[-1]).contains(d.settlement.name), "строка летописи с именем поселения")
	var from := "ушла из поселения %s " % c.settlement.name
	runner._check(
		Chronicle.text(ev[-1]).contains(from), "название после «из поселения» (#185): " + Chronicle.text(ev[-1])
	)
	# Род без поселения: «отделилась от рода», а не «ушла из <род>».
	var e: Dictionary = Chronicle.new().add(5, Chronicle.SPLIT, c, {"other_name": "род Хадир", "place": "Толвик"})
	runner._check(Chronicle.what(e).contains("отделилась от рода %s" % c.name), Chronicle.what(e))


## Тесная большая осевшая община делится сама (шаг развития), маленькая и просторная — нет.
func test_split_by_crowding() -> void:
	var w = _world(2)
	var p = w.people
	var c = _settled_with_home(w)
	if c == null:
		runner._check(false, "нашлась община с местом для поселения")
		return
	var n: int = p.communities.size()
	c.adults = 10.0
	c.children = 5.0
	c.elders = 2.0
	for k in 40:
		p._maybe_split(c)
	runner._check(p.communities.size() == n, "маленькая община не делится")
	c.adults = maxf(People.SPLIT_SIZE, c.capacity) * 1.2
	c.children = c.adults * 0.5
	var tries := 0
	while p.communities.size() == n and tries < 100:
		p._maybe_split(c)
		tries += 1
	runner._check(p.communities.size() == n + 1, "тесная община разделилась (попыток %d)" % tries)


## Поселение пустеет: голодная ABANDON_YEARS лет община уходит, если место лучше; старое — покинуто.
func test_move_out() -> void:
	var moved := false
	for s in SEEDS:
		var w = _world(s)
		var p = w.people
		for c in p.alive_communities():
			if p.find_home(c).x < 0:
				continue
			if not c.techs.has("farming"):
				c.techs.append("farming")
			p.apply_techs(c)
			var old = p._settle(c, p.environment(c.cell))
			var home: Vector2i = p.find_home(c)
			c.hungry_years = People.ABANDON_YEARS - 1
			p._maybe_move_out(c)
			runner._check(c.settlement == old, "seed %d: раньше срока не уходят" % s)
			c.hungry_years = People.ABANDON_YEARS
			var better: bool = p.home_score(home) >= p.home_score(c.cell) * People.MOVE_GAIN
			p._maybe_move_out(c)
			if not better:
				runner._check(c.settlement == old and old.alive, "seed %d: место не лучше — остаются" % s)
				continue
			runner._check(not old.alive and old.abandoned_year == p.year, "seed %d: старое поселение покинуто" % s)
			runner._check(c.settlement != null and c.settlement != old and c.cell == home, "новое поселение")
			runner._check(c.settlement.parent_id == old.id, "новое поселение помнит старое")
			runner._check(p.chronicle.of_community(c.id)[-1]["kind"] == Chronicle.ABANDONED, "уход — в летописи")
			moved = true
			break
		if moved:
			break
	runner._check(moved, "хотя бы одна голодная община нашла место лучше и ушла")


## Голодавший кочевой род, осев, не бросает новое поселение в тот же год: голодные годы считаются
## только у осевших и начинаются заново при оседании.
func test_hungry_nomad_settles() -> void:
	var w = _world(1)
	var p = w.people
	var c = p.alive_communities()[0]
	c.settlement = null
	c.hungry_years = 0
	for i in People.ABANDON_YEARS + 1:
		c.add_month(0.0, 1.0)  # голодный год
		p._close_year(c, i + 1)
	runner._check(c.hungry_years == 0, "у кочевого рода голодные годы не копятся: %d" % c.hungry_years)
	# Даже если счётчик был (старое сохранение, переселение), оседание обнуляет его.
	c.hungry_years = People.ABANDON_YEARS
	if not c.techs.has("farming"):
		c.techs.append("farming")
	p.apply_techs(c)
	var s = p._settle(c, p.environment(c.cell))
	runner._check(c.hungry_years == 0, "при оседании голодные годы — заново")
	p._maybe_move_out(c)
	runner._check(c.settlement == s and s.alive, "в год оседания поселение не покинуто")
	var kinds: Array = p.chronicle.of_community(c.id).map(func(e): return e["kind"])
	runner._check(not kinds.has(Chronicle.ABANDONED), "в летописи нет ухода")
	# Осевшие голодные годы считают.
	c.add_month(0.0, 1.0)
	p._close_year(c, 10)
	runner._check(c.hungry_years == 1, "у осевших голодный год считается")


## Обмен месяца: излишки уходят соседу с нехваткой (ближнему первому), дальнему — нет; первая пара — одна.
func test_exchange_food() -> void:
	var w = _world(1)
	var p = w.people
	var list: Array = p.alive_communities()
	var a = list[0]
	var near = null
	var far = null
	for c in list:
		if c == a:
			continue
		var same: bool = (
			w.map.continent[w.map.index(c.cell.x, c.cell.y)] == w.map.continent[w.map.index(a.cell.x, a.cell.y)]
		)
		var dist: float = Vector2(c.cell - a.cell).length()
		if same and dist <= Exchange.RADIUS and near == null:
			near = c
		elif dist > Exchange.RADIUS and far == null:
			far = c
	if near == null or far == null:
		runner._check(false, "нашлись ближний и дальний соседи")
		return
	var ex = Exchange.new(w.map)
	for c in list:
		c.surplus = 0.0
		c.shortage = 0.0
		c.spare = 0.0
		c.given = 0.0
		c.food_received = 0.0
	a.surplus = 10.0
	near.shortage = 4.0
	far.shortage = 4.0
	var fresh: Array = ex.step(list)
	runner._check(absf(near.food_received - 4.0) < 0.001, "сосед получил недостающее: %.2f" % near.food_received)
	runner._check(far.food_received == 0.0, "дальний не получил")
	runner._check(absf(a.given - 4.0) < 0.001 and absf(a.trade_out - 4.0) < 0.001, "отдано 4")
	runner._check(a.trade_partners.has(near.id) and near.trade_partners.has(a.id), "партнёры записаны")
	runner._check(fresh.size() == 1 and fresh[0][0] == a and fresh[0][1] == near, "первый обмен пары")
	runner._check(not near.trade_goods.is_empty() and not a.trade_goods.is_empty(), "товары записаны")
	# Отдают не больше SHARE излишков.
	near.shortage = 100.0
	near.food_received = 0.0
	a.surplus = 10.0
	fresh = ex.step(list)
	runner._check(absf(near.food_received - 10.0 * Exchange.SHARE) < 0.001, "отдают долю SHARE излишков")
	runner._check(fresh.is_empty(), "повторный обмен пары — не новое событие")
	# Голод после обмена меньше: еда соседа + полученное.
	near.food_need = 10.0
	near.food_gathered = 5.0
	near.food_hunted = 0.0
	near.food_farmed = 0.0
	near.food_received = 4.0
	p._consume(near)
	runner._check(absf(near.satiety - 0.9) < 0.001, "полученная еда идёт в сытость: %.2f" % near.satiety)
	# В мире обмен идёт сам: за 60 лет у кого-то он был (летопись и обмен еды).
	w.step_days(Calendar.DAYS_PER_YEAR * 60)
	runner._check(not p.chronicle.of_kind(Chronicle.EXCHANGE).is_empty(), "за 60 лет соседи начали обмен")


## Дающий в обмене отдаёт только излишки: его сытость не падает, а угодья истощаются за отданное.
func test_giver_keeps_food() -> void:
	var w = _world(1)
	var p = w.people
	var ex = Exchange.new(w.map)
	var checked := false
	for m in [6, 7, 5, 8]:
		p.month = m
		for a in p.alive_communities():
			if a.settlement != null:
				continue
			p._gather(a)
			if a.spare <= Exchange.MIN_AMOUNT * 4.0 or a.shortage > 0.0:
				continue
			var b = null
			for o in p.alive_communities():
				if o != a and Vector2(o.cell - a.cell).length() <= Exchange.RADIUS:
					var same: bool = (
						w.map.continent[w.map.index(o.cell.x, o.cell.y)]
						== w.map.continent[w.map.index(a.cell.x, a.cell.y)]
					)
					if same:
						b = o
						break
			if b == null:
				continue
			b.surplus = 0.0
			b.spare = 0.0
			b.given = 0.0
			b.food_received = 0.0
			b.shortage = 1000.0
			var own: float = a.food_gathered + a.food_hunted + a.food_farmed
			var expect: float = clampf(own / a.food_need, 0.0, 1.0) if a.food_need > 0.0 else 1.0
			ex.step([a, b])
			runner._check(a.given > 0.0, "дающий отдал излишки: %.2f" % a.given)
			runner._check(a.given <= a.spare + 0.001, "кочевник отдаёт не больше того, что можно ещё собрать")
			var before: float = p.foraging.range_depletion(a.cell)
			p._wear_given(a)
			var after: float = p.foraging.range_depletion(a.cell)
			runner._check(after > before, "угодья дающего истощаются: %.4f → %.4f" % [before, after])
			p._consume(a)
			runner._check(absf(a.satiety - expect) < 0.0001, "сытость дающего не упала: %.3f" % a.satiety)
			checked = true
			break
		if checked:
			break
	runner._check(checked, "нашёлся кочевой род с излишками и сосед")


## Годовой обмен товарами: соседи с разными товарами (хотя бы один осевший) меняются, еды не прибавляется.
func test_barter() -> void:
	var w = _world(3)
	var p = w.people
	var list: Array = p.alive_communities()
	var a = list[0]
	var b = list[1]
	b.cell = a.cell + Vector2i(3, 0)
	a.professions = {"gatherer": 0.6, "farmer": 0.4}
	b.professions = {"gatherer": 0.7, "hunter": 0.24, "potter": 0.06}
	var ex = Exchange.new(w.map)
	a.settlement = null
	runner._check(ex.barter([a, b]).is_empty(), "кочевники без поселения товарами не меняются")
	a.settlement = Settlement.new()
	runner._check(Exchange.goods_for(a) == "зерно" and Exchange.goods_for(b) == "горшки", "товары по занятиям")
	var fresh: Array = ex.barter([a, b])
	runner._check(fresh.size() == 1, "первый обмен товарами — новая пара")
	runner._check(a.trade_goods.has("горшки") and b.trade_goods.has("зерно"), "зерно за горшки")
	runner._check(a.trade_in == 0.0 and b.trade_in == 0.0, "еды обмен товарами не прибавляет")
	b.professions = a.professions.duplicate()
	b.settlement = Settlement.new()
	var before: Dictionary = a.trade_goods.duplicate()
	ex.barter([a, b])
	runner._check(a.trade_goods == before, "одинаковыми товарами не меняются")


## Летопись: появление родов, технологии и оседание пишутся; строки по-русски; в снимках истории —
## новые события без повторов, культуры и веры.
func test_chronicle_and_history() -> void:
	var w = _world(1)
	var p = w.people
	var start: int = p.communities.size()
	runner._check(p.chronicle.of_kind(Chronicle.APPEARED).size() == start, "каждый род появился в летописи")
	w.step_days(Calendar.DAYS_PER_YEAR * CHRONICLE_YEARS)
	var techs: Array = p.chronicle.of_kind(Chronicle.TECH)
	runner._check(not techs.is_empty(), "за %d лет открыты технологии (летопись)" % CHRONICLE_YEARS)
	# Только исходные роды: отделившийся получает технологии родителя без событий TECH.
	var opened := 0
	var first := {}
	for c in p.communities.slice(0, start):
		opened += c.techs.size() - 3
		first[c.id] = true
	var own := 0
	for e in techs:
		if first.has(e["community"]):
			own += 1
		# Название технологии в винительном падеже (#146): «освоил охоту», а не «освоил охота».
		var line := Chronicle.what(e)
		runner._check(not line.contains("освоил охота") and not line.contains("освоил обработка"), "падеж: %s" % line)
	runner._check(own == opened, "каждая открытая технология — событие (%d из %d)" % [own, opened])
	for e in p.chronicle.events:
		var t := Chronicle.text(e)
		runner._check(t.begins_with("Год %d: " % e["year"]) and t.length() > 12, "строка летописи: %s" % t)
		runner._check(e["year"] >= 1 and e["year"] <= w.calendar.year(), "год события в пределах")
	var total := 0
	for snap in w.history.snapshots:
		total += snap["chronicle"].size()
		runner._check(snap["cultures"].size() == p.cultures.size(), "культуры в снимке")
		runner._check(snap["faiths"].size() == p.faiths.size(), "веры в снимке")
	var n: int = p.chronicle.count()
	runner._check(total == n, "в снимках все события ровно по разу (%d из %d)" % [total, n])
	var snap_c: Dictionary = w.history.last()["communities"][0]
	runner._check(snap_c.has("culture") and snap_c.has("faith") and snap_c.has("professions"), "в снимке общины — доли")
	# Все виды событий дают строку без пустых мест.
	var c = p.alive_communities()[0]
	var ch = Chronicle.new()
	for kind in [
		Chronicle.SETTLED,
		Chronicle.SPLIT,
		Chronicle.FAMINE,
		Chronicle.ABANDONED,
		Chronicle.EXTINCT,
		Chronicle.EXCHANGE,
		Chronicle.TECH
	]:
		var extra := {"place": "Ривохаваи", "other": 999, "other_name": "род Хадир", "tech": "огонь"}
		var e: Dictionary = ch.add(5, kind, c, extra)
		runner._check(not Chronicle.what(e).contains(": %s" % kind), "у события %s есть строка" % kind)
	var g: Dictionary = ch.add_group(6, Chronicle.DROUGHT, p.alive_communities())
	runner._check(Chronicle.text(g).begins_with("Год 6: засуха: пострадали "), "засуха — одна строка на всех")
	for o in p.alive_communities():
		runner._check(ch.of_community(o.id)[-1] == g, "засуха в летописи каждого рода")
	runner._check(ch.of_community(999).size() == 7, "вторая сторона события тоже видит его")
	# Согласование (#169): один род — «пострадал», несколько — «пострадали».
	var one: Dictionary = ch.add_group(7, Chronicle.DROUGHT, [c])
	var t1 := Chronicle.text(one)
	runner._check(t1 == "Год 7: засуха: пострадал %s" % c.name, "засуха, один род: " + t1)
	var cold: Dictionary = ch.add_group(8, Chronicle.COLD_WINTER, [c])
	runner._check(Chronicle.text(cold).contains("холодная зима: пострадал " + c.name), Chronicle.text(cold))
	var era := {"year": 9, "kind": Chronicle.STATE_ERA, "name": c.name, "state_name": "Бран", "era_title": "медный век"}
	var te := Chronicle.text(era)
	runner._check(te == "Год 9: государство Бран вступило в эпоху «медный век»", "эпоха государства: " + te)


## Летопись: технология — в винительном падеже (#146): «освоил обработку меди», «освоил охоту»;
## у технологий без title_acc — именительный («освоил гончарство»).
func test_tech_accusative() -> void:
	var expect := {
		"copper": "обработку меди",
		"hunting": "охоту",
		"hides": "обработку шкур",
		"pottery": "гончарство",
		"fire": "огонь"
	}
	for id in expect:
		runner._check(Tech.title_acc(id) == expect[id], "винительный %s: %s" % [id, Tech.title_acc(id)])
	for t in Tech.techs():
		runner._check(not Tech.title_acc(t["id"]).is_empty(), "у технологии %s есть название" % t["id"])
	var e := {"year": 197, "kind": Chronicle.TECH, "name": "род Нипани", "tech": "обработка меди"}
	e["tech_acc"] = Tech.title_acc("copper")
	var line := Chronicle.text(e)
	runner._check(line == "Год 197: род Нипани освоил обработку меди", "строка летописи: %s" % line)
	# Старое событие без tech_acc — как раньше, по tech.
	e.erase("tech_acc")
	runner._check(Chronicle.what(e) == "род Нипани освоил обработка меди", "событие без tech_acc")


## Строки карточки: занятия по убыванию, обмен, летопись (последние события, новые снизу).
func test_card_text() -> void:
	var t := InfoTexts.professions_text({"hunter": 0.2, "gatherer": 0.74, "potter": 0.06})
	runner._check(t == "собиратели 74%, охотники 20%, гончары 6%", "занятия: %s" % t)
	runner._check(InfoTexts.trade_text({}) == "не было", "обмена не было")
	var tr := InfoTexts.trade_text({"in": 12.4, "out": 0.0, "partners": ["род Хадир"], "goods": {"зерно": 3.0}})
	runner._check(tr == "еды получили 12, отдали 0; получили зерно; соседи: род Хадир", "обмен: %s" % tr)
	var events: Array = []
	for y in range(1, 9):
		events.append({"year": y, "kind": Chronicle.EXTINCT, "community": 1, "name": "род %d" % y, "x": 0, "y": 0})
	var ch := InfoTexts.chronicle_text(events, 3)
	runner._check(ch == "Год 6: род 6 угас\nГод 7: род 7 угас\nГод 8: род 8 угас", "летопись карточки: %s" % ch)
	runner._check(InfoTexts.chronicle_text([], 3) == "—", "пустая летопись")

extends RefCounted
## Тесты еды, голода, охоты, кочевания и катаклизмов (этап G2, #101):
## scripts/sim/people/foraging.gd, scripts/sim/people/people.gd (еда, голод, кочевание),
## scripts/sim/disasters.gd, Animals.hunt, слой катаклизмов и карточка общины.
## Подключены в run_tests.gd (test_food). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Foraging = preload("res://scripts/sim/people/foraging.gd")
const Disasters = preload("res://scripts/sim/disasters.gd")
const Animals = preload("res://scripts/sim/animals.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const DisasterLayer = preload("res://scripts/view/disaster_layer.gd")

const SMALL := {"width": 128, "height": 64, "chunk_size": 16}
const MEDIUM := {"width": 256, "height": 128}

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_food_sources()
	test_hunger_weakens_then_kills()
	test_full_hunger_kills()
	test_hunger_reduces_population()
	test_hunting_reduces_animals_not_to_zero()
	test_nomads_leave_depleted_places()
	test_disasters_deterministic()
	test_disaster_effects()
	test_long_run_people_and_game()
	test_view()


func _world(seed_value: int, size: Dictionary = MEDIUM):
	var d := {"seed": seed_value}
	d.merge(size)
	return GameWorld.new(d)


## Истощить угодья общины полностью и убрать дичь из её участка: есть нечего.
func _starve_place(w, c) -> void:
	var f = w.people.foraging
	for b in f.range_blocks(c.cell):
		f.depletion[b] = 1.0
	for s in w.animals.species_count():
		w.animals.pop[s * w.animals.chunk_count + c.chunk] = 0.0


## Еда есть: летом угодья кормят, собирательство и охота дают еду, зимой в холоде растений меньше.
func test_food_sources() -> void:
	var w = _world(1)
	var p = w.people
	var f = p.foraging
	var hunted_any := false
	for c in p.communities:
		var summer: float = f.range_food(c.cell, 7, true)
		var winter: float = f.range_food(c.cell, 1, true)
		runner._check(summer > 0.0, "%s: в угодьях летом есть еда" % c.name)
		runner._check(winter <= summer + 0.001, "%s: зимой еды не больше, чем летом" % c.name)
		runner._check(c.capacity > 0.0, "%s: ёмкость угодий посчитана (%.0f)" % [c.name, c.capacity])
		var food: Dictionary = f.feed(c, 7)
		runner._check(food["gathered"] > 0.0, "%s: летом собирают еду" % c.name)
		runner._check(
			food["gathered"] + food["hunted"] <= food["need"] + 0.001, "%s: добывают не больше, чем нужно" % c.name
		)
		if food["hunted"] > 0.0:
			hunted_any = true
	runner._check(hunted_any, "хотя бы одна община охотится")
	# Холодное место: зимой растений заметно меньше, чем летом.
	var m = w.map
	var cold := Vector2i(-1, -1)
	for y in range(0, m.height, 4):
		for x in range(0, m.width, 4):
			var i: int = m.index(x, y)
			if m.biome[i] != m.BIOME_NONE and m.temperature[i] < 0.0 and m.water[i] == m.WATER_NONE:
				cold = Vector2i(x, y)
	if cold.x >= 0:
		var fr = Foraging.new(m)
		var s: float = fr.range_food(cold, 7, true)
		var wv: float = fr.range_food(cold, 1, true)
		runner._check(wv < s * 0.7, "в холоде зимой еды меньше: %.1f при %.1f летом" % [wv, s])


## Голод (решение владельца): при нехватке еды сначала падают силы, люди почти не умирают;
## если голод тянется, силы кончаются и смертность растёт.
func test_hunger_weakens_then_kills() -> void:
	var w = _world(2)
	var p = w.people
	var c = p.communities[0]
	# Община разрослась в 8 раз: еды не хватает.
	c.children *= 8.0
	c.adults *= 8.0
	c.elders *= 8.0
	var size0: float = c.size()
	p.month = 7
	p._eat(c)
	var size1: float = c.size()
	runner._check(c.satiety < 0.95, "еды не хватает: сытость %.2f" % c.satiety)
	runner._check(c.strength < 1.0, "силы упали: %.2f" % c.strength)
	var first: float = (size0 - size1) / size0
	var hunger1: float = 1.0 - c.satiety
	runner._check(first < hunger1 * 0.5, "в первый голодный месяц умерли немногие: %.1f%%" % (first * 100.0))
	var worst := 0.0
	for k in 4:
		var before: float = c.size()
		p._eat(c)
		worst = maxf(worst, (before - c.size()) / before)
	runner._check(
		worst > first, "голод затянулся — смертность выросла (%.1f%% > %.1f%%)" % [worst * 100.0, first * 100.0]
	)
	runner._check(c.starved > 0.0, "умершие от голода посчитаны")
	runner._check(c.size() < size0, "голод снижает численность")
	# Сытые месяцы — силы восстанавливаются.
	c.children = 2.0
	c.adults = 4.0
	c.elders = 1.0
	c.strength = 0.2
	for b in p.foraging.range_blocks(c.cell):
		p.foraging.depletion[b] = 0.0
	p._eat(c)
	runner._check(c.satiety >= 1.0 and c.strength > 0.2, "сыты — силы восстанавливаются")


## Полный голод: еды нет совсем — община гибнет за один месячный шаг (≈ 3 дня без еды — смерть).
func test_full_hunger_kills() -> void:
	var w = _world(3)
	var p = w.people
	var c = p.communities[0]
	_starve_place(w, c)
	p.month = 7
	p._eat(c)
	runner._check(c.satiety == 0.0, "еды нет: сытость 0, а не %.2f" % c.satiety)
	runner._check(not c.alive, "полный голод — община погибла за месяц")


## Голодные годы снижают численность и рождения: тот же мир с урезанной едой — людей меньше.
func test_hunger_reduces_population() -> void:
	var a = _world(4)
	var b = _world(4)
	# В мире b растений в 4 раза меньше (как засуха каждый год).
	for x in [b]:
		var f = x.people.foraging
		for i in f._pot_summer.size():
			f._ensure(i)
			f._pot_summer[i] *= 0.25
			f._pot_winter[i] *= 0.25
	a.step_days(Calendar.DAYS_PER_YEAR * 10)
	b.step_days(Calendar.DAYS_PER_YEAR * 10)
	runner._check(b.people.starved_total() > a.people.starved_total(), "при нехватке еды больше умерших от голода")
	runner._check(
		b.people.total() < a.people.total() * 0.9,
		"при нехватке еды людей меньше: %d против %d" % [b.people.total(), a.people.total()]
	)


## Охота: звери участков с общинами убывают по сравнению с миром без охоты, но не до нуля.
func test_hunting_reduces_animals_not_to_zero() -> void:
	# Прямой вызов: охота не выбивает вид до нуля.
	var w0 = _world(5, SMALL)
	var an = w0.animals
	var chunk := -1
	for c in an.chunk_count:
		if an.population(Animals.DEER, c) > 10.0:
			chunk = c
			break
	if chunk >= 0:
		var got: float = an.hunt(Animals.DEER, chunk, 1e9)
		runner._check(got > 0.0, "охота добывает оленей")
		runner._check(
			is_equal_approx(an.population(Animals.DEER, chunk), Animals.HUNT_KEEP), "после охоты остались олени"
		)
	# Два одинаковых мира: в b люди не охотятся (случайность от охоты не зависит — миры сравнимы).
	var a = _world(5)
	var b = _world(5)
	b.people.foraging.animals = null
	a.step_days(Calendar.DAYS_PER_YEAR * 15)
	b.step_days(Calendar.DAYS_PER_YEAR * 15)
	var deer_a: float = a.animals.total(Animals.DEER)
	var deer_b: float = b.animals.total(Animals.DEER)
	runner._check(a.animals.hunted[Animals.DEER] > 0.0, "люди добыли оленей")
	runner._check(deer_a < deer_b * 0.97, "охота снижает численность оленей: %d против %d" % [deer_a, deer_b])
	runner._check(deer_a > deer_b * 0.5, "но не выбивает их: %d против %d" % [deer_a, deer_b])
	# В участках с общинами олени остались там, где они есть без охоты.
	for c in a.people.alive_communities():
		var ch: int = c.chunk
		if b.animals.population(Animals.DEER, ch) >= 5.0:
			runner._check(a.animals.population(Animals.DEER, ch) > 0.0, "%s: олени участка не выбиты до нуля" % c.name)
	runner._check(a.animals.total(Animals.HARE) > 0.0, "зайцы живы")


## Кочевание: из истощённого места община уходит на соседнее, где еды больше; на суше того же
## континента, не вплотную к чужим стоянкам.
func test_nomads_leave_depleted_places() -> void:
	var w = _world(1)
	var p = w.people
	var m = w.map
	var moved := 0
	for c in p.communities:
		var old: Vector2i = c.cell
		var f = p.foraging
		for b in f.range_blocks(c.cell):
			f.depletion[b] = 0.95
		var before: float = f.range_food(old, 7)
		p.month = 7
		p.months += People.MOVE_COOLDOWN
		runner._check(p._wants_to_move(c), "%s: истощённое место — пора уходить" % c.name)
		p._try_move(c)
		if c.cell == old:
			continue
		moved += 1
		var i: int = m.index(c.cell.x, c.cell.y)
		var i0: int = m.index(old.x, old.y)
		runner._check(m.biome[i] != m.BIOME_NONE, "%s: новая стоянка на суше" % c.name)
		runner._check(m.continent[i] == m.continent[i0], "%s: ушли по суше своего континента" % c.name)
		runner._check(f.range_food(c.cell, 7) > before, "%s: на новом месте больше еды" % c.name)
		runner._check(c.prev_cell == old and c.moves == 1, "%s: переход записан" % c.name)
		runner._check(c.chunk == f.chunk_of(c.cell), "%s: участок обновлён" % c.name)
		for o in p.communities:
			if o != c and o.alive:
				runner._check(
					Vector2(o.cell - c.cell).length() >= People.CAMP_MIN_DIST, "%s: не вплотную к чужим" % c.name
				)
		# Сразу снова не уходят (пауза между кочевьями).
		runner._check(not p._wants_to_move(c), "%s: после перехода — пауза" % c.name)
	runner._check(
		moved * 2 >= p.communities.size(), "ушли больше половины общин: %d из %d" % [moved, p.communities.size()]
	)
	# Сытая община на свежем месте не уходит.
	var w2 = _world(2)
	var c2 = w2.people.communities[0]
	w2.people.month = 7
	w2.people.months = 100
	w2.people._eat(c2)
	runner._check(not w2.people._wants_to_move(c2), "сытая община на свежем месте остаётся")
	# За 20 лет общины кочуют сами.
	var w3 = _world(3)
	w3.step_days(Calendar.DAYS_PER_YEAR * 20)
	var moves := 0
	for c in w3.people.communities:
		moves += c.moves
	runner._check(moves >= w3.people.communities.size(), "за 20 лет общины кочуют: переходов %d" % moves)


## Катаклизмы детерминированы по seed: тот же seed — те же события, другой — другие.
func test_disasters_deterministic() -> void:
	var a = _world(11, SMALL)
	var b = _world(11, SMALL)
	var c = _world(12, SMALL)
	for w in [a, b, c]:
		w.step_days(Calendar.DAYS_PER_YEAR * 30)
	runner._check(a.disasters.events.size() > 0, "за 30 лет были катаклизмы")
	runner._check(a.disasters.events == b.disasters.events, "одинаковый seed — одинаковые катаклизмы")
	runner._check(a.disasters.events != c.disasters.events, "другой seed — другие катаклизмы")
	var kinds := {}
	for e in a.disasters.events:
		kinds[e["kind"]] = true
		runner._check(e["severity"] > 0.0 and e["severity"] <= 1.0, "сила события 0…1")
		runner._check(e["year"] >= 2 and e["year"] <= 31, "год события в пределах прогона")
	runner._check(kinds.has(Disasters.DROUGHT), "засухи бывают")
	# Снимок истории хранит события прошедшего года.
	var with_events := 0
	for s in a.history.snapshots:
		with_events += s["events"].size()
		for e in s["events"]:
			runner._check(e["year"] == s["year"] - 1, "в снимке — события прошедшего года")
	runner._check(
		with_events == a.disasters.events.size() - a.disasters.current().size(), "все прошлые события в истории"
	)


## Последствия: засуха снижает сбор и дичь; холодная зима — только зимой и не в тропиках, людям нужно больше еды.
func test_disaster_effects() -> void:
	var w = _world(1)
	var d = w.disasters
	var an = w.animals
	var found_drought := false
	var found_cold := false
	for y in range(2, 60):
		var q := PackedFloat32Array()
		for ch in an.chunk_count:
			q.append(an.capacity(Animals.DEER, ch, 7))
		d.roll_year(y)
		for ch in d.chunk_count:
			if d.drought[ch] > 0.0:
				found_drought = true
				runner._check(d.gather_factor(ch, 7) < 1.0, "засуха снижает собирательство")
				if q[ch] > 0.0:
					runner._check(an.capacity(Animals.DEER, ch, 7) < q[ch], "засуха снижает ёмкость для дичи")
			if d.cold[ch] > 0.0:
				found_cold = true
				runner._check(d.cold_at(ch, 1) > 0.0 and d.cold_at(ch, 7) == 0.0, "холодная зима — только зимой")
				runner._check(d.need_factor(ch, 1) > 1.0, "в холодную зиму нужно больше еды")
				runner._check(d.gather_factor(ch, 1) < d.gather_factor(ch, 7) + 0.001, "зимой собирают меньше")
				runner._check(d._chunk_t[ch] < Disasters.COLD_MAX_T, "холодная зима не в тропиках")
		if found_drought and found_cold:
			break
	runner._check(found_drought, "засуха выпала за 60 лет")
	runner._check(found_cold, "холодная зима выпала за 60 лет")
	# Засуха в угодьях общины — еды меньше.
	var c = w.people.communities[0]
	d.drought.fill(0.0)
	var normal: float = w.people.foraging.range_food(c.cell, 7)
	d.drought[c.chunk] = 0.8
	var dry: float = w.people.foraging.range_food(c.cell, 7)
	runner._check(dry < normal * 0.6, "засуха в угодьях: еды %.1f вместо %.1f" % [dry, normal])


## 40 лет на 3 seed: люди не вымирают и голодают изредка, дичь остаётся. (50 лет на 5 seed — test_people.)
func test_long_run_people_and_game() -> void:
	for seed_value in [1, 3, 5]:
		var w = _world(seed_value)
		var p = w.people
		var start: float = p.total()
		w.step_days(Calendar.DAYS_PER_YEAR * 40)
		runner._check(p.total() >= start * 0.6, "seed %d: за 40 лет люди не вымерли" % seed_value)
		runner._check(
			p.starved_total() < start, "seed %d: от голода умерло меньше, чем было людей в начале" % seed_value
		)
		for s in [Animals.DEER, Animals.HARE]:
			runner._check(w.animals.total(s) > 0.0, "seed %d: %s не выбиты" % [seed_value, w.animals.species_name(s)])


## Отображение: карточка общины показывает еду, слой катаклизмов — круг и подпись события.
func test_view() -> void:
	var w = _world(2, SMALL)
	w.step_days(Calendar.DAYS_PER_YEAR + Calendar.DAYS_PER_MONTH * 2)
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	var c = w.people.alive_communities()[0]
	layer.select(c)
	var texts: Array = []
	for l in layer._card_facts.get_children():
		texts.append(l.text)
	runner._check("Сытость, силы" in texts, "в карточке сытость и силы")
	runner._check("Еда за месяц" in texts and "Кочевий" in texts, "в карточке еда и кочевья")
	runner._check(PeopleLayer.food_text(c).begins_with("сбор "), "строка еды: %s" % PeopleLayer.food_text(c))
	c.prev_cell = c.cell + Vector2i(12, 0)
	c.moved_year = w.people.year
	runner._check(layer.has_trail(c), "недавнее кочевье видно пунктиром")
	c.moved_year = w.people.year - 5
	runner._check(not layer.has_trail(c), "давнее кочевье не рисуется")
	layer.free()
	var e := {"kind": Disasters.DROUGHT, "year": 7, "x": 40, "y": 20, "radius": 24.0, "severity": 0.5}
	runner._check(DisasterLayer.label_text(e) == "Засуха, год 7", "подпись: %s" % DisasterLayer.label_text(e))
	e["kind"] = Disasters.COLD_WINTER
	runner._check(DisasterLayer.label_text(e).begins_with("Холодная зима"), "подпись холодной зимы")
	var dl = DisasterLayer.new()
	dl.setup(w, 8.0)
	var box: Rect2 = dl.event_circle(e)
	runner._check(box.has_point(Vector2(40.5, 20.5) * 8.0), "круг события вокруг его центра")
	runner._check(is_equal_approx(box.size.x, 24.0 * 2.0 * 8.0), "радиус круга по радиусу события")
	dl.free()

extends RefCounted
## Тесты животных (этап F, #35): scripts/sim/animals.gd.
## Детерминированность, устойчивость популяций за 100 лет на 5 seed, хищники только там, где есть добыча,
## сезонная миграция, спячка медведя. Подключены в run_tests.gd (test_animals). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Animals = preload("res://scripts/sim/animals.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Climate = preload("res://scripts/sim/climate.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const TerrainChunks = preload("res://scripts/view/terrain_chunks.gd")
const AnimalLayer = preload("res://scripts/view/animal_layer.gd")

const CELL_PX := 8.0  # клетка мира в пикселях мира, как в world_view.gd

const SMALL := {"width": 128, "height": 64, "chunk_size": 16}
const MEDIUM := {"width": 256, "height": 128}  # 8 × 4 участков по 32 клетки
const SEEDS := [1, 2, 3, 4, 5]
const MIGRATION_SEEDS := [2, 1, 3, 4, 5]  # миры для проверки миграции: первый, где есть суровая зима
const YEARS := 100
## Вид не вымер и не обеднел: в конце не меньше этой доли начальной численности.
const MIN_KEEP := 0.1
## Вид не разросся: не больше ёмкости всех участков × это.
const MAX_OVER := 1.3

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_species_and_start()
	test_deterministic()
	test_monthly_step_by_scheduler()
	test_long_run_stable()
	test_no_prey_no_predators()
	test_seasonal_migration()
	test_bear_sleeps_in_winter()
	test_seasons_by_hemisphere()
	test_view_helpers()
	test_view_close_animals()
	test_view_count_change_keeps_animals()
	test_icons_on_land()


func _world(seed_value: int, size: Dictionary = MEDIUM):
	var d := {"seed": seed_value}
	d.merge(size)
	return GameWorld.new(d)


## Четыре вида: два травоядных и два хищника; в начале все живут в мире; в море зверей нет.
func test_species_and_start() -> void:
	var w = _world(1)
	var a = w.animals
	runner._check(a.species_count() == 4, "видов 4, а не %d" % a.species_count())
	var predators := 0
	for s in a.species_count():
		if a.is_predator(s):
			predators += 1
		runner._check(a.total(s) > 0.0, "%s есть в начале" % a.species_name(s))
	runner._check(predators == 2, "хищников 2, а не %d" % predators)
	for c in a.chunk_count:
		if a.land_cells(c) == 0:
			for s in a.species_count():
				runner._check(a.population(s, c) == 0.0, "в участке без суши %d нет зверей (%s)" % [c, a.species_id(s)])


## Один seed — одни и те же популяции после 5 лет; другой seed — другие.
func test_deterministic() -> void:
	var a = _world(7, SMALL)
	var b = _world(7, SMALL)
	var c = _world(8, SMALL)
	for w in [a, b, c]:
		w.step_days(Calendar.DAYS_PER_YEAR * 5)
	runner._check(a.animals.pop == b.animals.pop, "одинаковый seed — одинаковые популяции")
	runner._check(a.animals.pop != c.animals.pop, "другой seed — другие популяции")


## Звери живут по месяцам: шаг идёт от планировщика мира, месяц в модели совпадает с календарём.
func test_monthly_step_by_scheduler() -> void:
	var w = _world(3, SMALL)
	var before: PackedFloat32Array = w.animals.pop.duplicate()
	w.step_days(Calendar.DAYS_PER_MONTH - 1)
	runner._check(w.animals.pop == before, "до начала месяца популяции не меняются")
	w.step_days(1)
	runner._check(w.animals.pop != before, "с началом месяца популяции меняются")
	runner._check(w.animals.month == w.calendar.month(), "месяц модели = месяц календаря")


## За 100 лет на 5 seed ни один вид не вымирает и не разрастается сверх ёмкости;
## хищники не живут там, где нет добычи (проверка — в конце каждого года).
func test_long_run_stable() -> void:
	for seed_value in SEEDS:
		var w = _world(seed_value)
		var a = w.animals
		var start := []
		for s in a.species_count():
			start.append(a.total(s))
		var orphan_years := 0
		for y in YEARS:
			w.step_days(Calendar.DAYS_PER_YEAR)
			for c in a.chunk_count:
				for p in [Animals.WOLF, Animals.BEAR]:
					if a.population(p, c) > 0.0 and a.prey_food(p, c) <= 0.0:
						orphan_years += 1
		runner._check(orphan_years == 0, "seed %d: хищники без добычи %d раз" % [seed_value, orphan_years])
		for s in a.species_count():
			var t: float = a.total(s)
			var cap := 0.0
			for c in a.chunk_count:
				cap += a.summer_capacity(s, c) if not a.is_predator(s) else a.capacity(s, c)
			runner._check(
				t >= start[s] * MIN_KEEP,
				"seed %d: %s не вымерли (%d из %d)" % [seed_value, a.species_name(s), int(t), int(start[s])]
			)
			runner._check(
				t <= cap * MAX_OVER + 1.0,
				"seed %d: %s не больше ёмкости (%d при ёмкости %d)" % [seed_value, a.species_name(s), int(t), int(cap)]
			)


## Без добычи хищники вымирают: убрали всех травоядных — через 3 года нет ни волков, ни медведей.
func test_no_prey_no_predators() -> void:
	var w = _world(2, SMALL)
	var a = w.animals
	for s in [Animals.DEER, Animals.HARE]:
		for c in a.chunk_count:
			a.pop[s * a.chunk_count + c] = 0.0
	w.step_days(Calendar.DAYS_PER_YEAR * 3)
	runner._check(a.total(Animals.WOLF) == 0.0, "волков без добычи нет (%.1f)" % a.total(Animals.WOLF))
	runner._check(a.total(Animals.BEAR) == 0.0, "медведей без добычи нет (%.1f)" % a.total(Animals.BEAR))


## Сезонная миграция: зимой олени уходят из участков, где зимой мало корма (тундра, горы),
## весной возвращаются. Доля оленей в таких участках в их зиму меньше, чем в их лето: на севере
## зима в феврале, на юге — в августе (#113).
## Берём первый мир из MIGRATION_SEEDS, где материк заходит в холодные широты: форма материков
## у каждого seed своя (#56), и в одном мире суровых участков может не оказаться.
func test_seasonal_migration() -> void:
	var w = null
	var a = null
	var harsh := [[], []]  # участки, где зимой корма вдвое меньше: [север, юг]
	for seed_value in MIGRATION_SEEDS:
		w = _world(seed_value)
		a = w.animals
		for c in a.chunk_count:
			var ks: float = a.summer_capacity(Animals.DEER, c)
			if ks > 0.0 and a.winter_capacity(Animals.DEER, c) < ks * 0.5:
				harsh[1 if a.is_south(c) else 0].append(c)
		if not harsh[0].is_empty() or not harsh[1].is_empty():
			break
	var found: bool = not harsh[0].is_empty() or not harsh[1].is_empty()
	runner._check(found, "есть участки с суровой зимой (seed %s)" % str(MIGRATION_SEEDS))
	if not found:
		return
	# Проверяем саму миграцию зверей: без охоты людей и катаклизмов (этап G2), которые тоже меняют
	# численность по участкам и в отдельный год могут перекрыть сезонную разницу.
	w.people.foraging.animals = null
	w.scheduler.unsubscribe(Scheduler.Period.MONTHLY, w.disasters.step_month)
	w.step_days(Calendar.DAYS_PER_YEAR * 3)  # устоялось
	w.step_days(Calendar.DAYS_PER_MONTH * 1)  # 1 февраля 4-го года
	var feb := [_share(a, Animals.DEER, harsh[0]), _share(a, Animals.DEER, harsh[1])]
	w.step_days(Calendar.DAYS_PER_MONTH * 6)  # 1 августа
	var aug := [_share(a, Animals.DEER, harsh[0]), _share(a, Animals.DEER, harsh[1])]
	runner._check(a.month == 8, "август (месяц %d)" % a.month)
	if not harsh[0].is_empty():
		runner._check(
			feb[0] < aug[0] * 0.8, "север: зимой (февраль) оленей меньше: %.3f против %.3f летом" % [feb[0], aug[0]]
		)
	if not harsh[1].is_empty():
		runner._check(
			aug[1] < feb[1] * 0.8, "юг: зимой (август) оленей меньше: %.3f против %.3f летом" % [aug[1], feb[1]]
		)


func _share(a, s: int, chunks: Array) -> float:
	var part := 0.0
	for c in chunks:
		part += a.population(s, c)
	return part / maxf(a.total(s), 1.0)


## Медведь зимой спит: на холодном севере с декабря по март не уходит из своих участков и не охотится
## (численность только немного падает), весной снова живёт.
func test_bear_sleeps_in_winter() -> void:
	var w = _world(4, SMALL)
	var a = w.animals
	var north := []  # участки севера с зимой
	for c in a.chunk_count:
		if not a.is_south(c) and a.is_sleeping(Animals.BEAR, c, 1):
			north.append(c)
	runner._check(north.size() > 0, "на севере есть участки, где медведь спит")
	for c in north:
		runner._check(not a.is_sleeping(Animals.BEAR, c, 6), "в июне медведь участка %d не спит" % c)
		runner._check(not a.is_sleeping(Animals.WOLF, c, 1), "волк не спит")
	w.step_days(Calendar.DAYS_PER_MONTH * 11)  # 1 декабря 1-го года (медведи уже спят с ноября)
	runner._check(a.month == 12, "декабрь (месяц %d)" % a.month)
	var before := []
	for c in a.chunk_count:
		before.append(a.population(Animals.BEAR, c))
	w.step_days(Calendar.DAYS_PER_MONTH * 3)  # 1 марта
	var moved := 0
	for c in north:
		var now: float = a.population(Animals.BEAR, c)
		if now > before[c]:
			moved += 1
	runner._check(moved == 0, "спящие медведи не уходят и не плодятся (изменились %d участков)" % moved)
	runner._check(a.total(Animals.BEAR) > 0.0, "медведи пережили зиму")


## Отображение: сколько спрайтов на численность, числа под значками, значки гаснут вблизи и на карте целиком.
## Зима по полушариям (#113): на юге сезоны на полгода позже, у экватора медведь не спит.
func test_seasons_by_hemisphere() -> void:
	runner._check(Climate.season_month(1, -45.0) == 1, "на севере январь — январь")
	runner._check(Climate.season_month(1, 45.0) == 7, "на юге январь — как июль севера")
	runner._check(Climate.season_month(7, 45.0) == 1, "на юге июль — как январь севера")
	runner._check(Climate.season_month(12, 45.0) == 6, "на юге декабрь — как июнь севера")
	var w = _world(1)
	var a = w.animals
	var south_winter := 0  # южные участки с зимой
	var north_winter := 0
	var bad := 0
	for c in a.chunk_count:
		var ks: float = a.summer_capacity(Animals.DEER, c)
		if ks <= 0.0 or a.winter_capacity(Animals.DEER, c) >= ks * 0.9:
			continue
		var jan: float = a.capacity(Animals.DEER, c, 1)
		var jul: float = a.capacity(Animals.DEER, c, 7)
		var cold := _cold_chunk(a, c)
		if a.is_south(c):
			south_winter += 1
			if not jul < jan or a.is_sleeping(Animals.BEAR, c, 1) or a.is_sleeping(Animals.BEAR, c, 7) != cold:
				bad += 1
		else:
			north_winter += 1
			if not jan < jul or a.is_sleeping(Animals.BEAR, c, 7) or a.is_sleeping(Animals.BEAR, c, 1) != cold:
				bad += 1
	runner._check(south_winter > 0 and north_winter > 0, "участки с зимой есть на севере и юге")
	runner._check(bad == 0, "зима в своём полушарии: оленей зимой меньше, медведь спит зимой (ошибок %d)" % bad)
	# Участок в тропиках (суша в среднем теплее 20 °C, есть джунгли): медведь не спит ни в один месяц.
	var tropic := _tropic_chunk(w)
	for seed_value in [2, 3]:
		if tropic >= 0:
			break
		w = _world(seed_value)
		a = w.animals
		tropic = _tropic_chunk(w)
	runner._check(tropic >= 0, "есть участок в тропиках с джунглями")
	if tropic >= 0:
		for month in range(1, 13):
			runner._check(
				not a.is_sleeping(Animals.BEAR, tropic, month), "в джунглях медведь не спит (месяц %d)" % month
			)


## Участок с джунглями, где суша в среднем теплее 20 °C (−1 — нет такого).
func _tropic_chunk(w) -> int:
	var m = w.map
	for c in w.animals.chunk_count:
		var r: Rect2i = m.chunk_rect(c % m.chunks_x, c / m.chunks_x)
		var land := 0
		var jungle := 0
		var t := 0.0
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var i: int = m.index(x, y)
				if m.biome[i] == m.BIOME_NONE:
					continue
				land += 1
				jungle += 1 if m.biome[i] == m.BIOME_JUNGLE else 0
				t += m.temperature[i]
		if jungle > 0 and t / land >= 20.0:
			return c
	return -1


## Медведь в участке спит хоть в какой-то месяц (там есть зима).
func _cold_chunk(a, c: int) -> bool:
	for month in range(1, 13):
		if a.is_sleeping(Animals.BEAR, c, month):
			return true
	return false


func test_view_helpers() -> void:
	runner._check(AnimalLayer.sprites_for(Animals.DEER, 0.0) == 0, "нет оленей — нет спрайтов")
	runner._check(AnimalLayer.sprites_for(Animals.DEER, 1.0) == 1, "один олень — один спрайт")
	runner._check(
		AnimalLayer.sprites_for(Animals.DEER, 1e6) == AnimalLayer.MAX_SPRITES[Animals.DEER],
		"спрайтов не больше предела"
	)
	runner._check(AnimalLayer.short_number(950) == "950", "950")
	runner._check(AnimalLayer.short_number(1234) == "1,2 тыс.", "1,2 тыс. (а не %s)" % AnimalLayer.short_number(1234))
	runner._check(AnimalLayer.short_number(25600) == "25 тыс.", "25 тыс.")
	# #84: без «10,0 тыс.» у 9 950–9 999 и без «,0» в конце.
	for c in [[9950, "10 тыс."], [9999, "10 тыс."], [10000, "10 тыс."], [1000, "1 тыс."], [1049, "1 тыс."]]:
		var got: String = AnimalLayer.short_number(c[0])
		runner._check(got == c[1], "%d → %s (а не %s)" % [c[0], c[1], got])
	runner._check(AnimalLayer.short_number(9949) == "9,9 тыс.", "9949 → 9,9 тыс.")
	runner._check(AnimalLayer.short_number(999) == "999", "999")
	runner._check(AnimalLayer.icons_alpha(0.3, 0.0) == 0.0, "на карте целиком значков нет")
	runner._check(AnimalLayer.icons_alpha(1.0, 0.0) == 1.0, "на среднем масштабе значки видны")
	runner._check(AnimalLayer.icons_alpha(4.0, 1.0) == 0.0, "на местности значков нет")
	_check_icon_rects()


## #119: значки стад и стай занимают место на экране (подписи карты их обходят), пока они видны.
func _check_icon_rects() -> void:
	var w = GameWorld.new({"seed": 3, "width": 128, "height": 64, "chunk_size": 16})
	var layer = AnimalLayer.new()
	layer.world = w
	layer.cell_px = CELL_PX
	var view := Transform2D.IDENTITY
	var screen := Rect2(-1e5, -1e5, 2e5, 2e5)
	layer.icon_alpha = 0.0
	runner._check(layer.icon_rects(view, screen).is_empty(), "значков не видно — место не занято")
	layer.icon_alpha = 1.0
	var rects: Array = layer.icon_rects(view, screen)
	var with_animals := 0
	var a = w.animals
	for cy in w.map.chunks_y:
		for cx in w.map.chunks_x:
			var n: int = 0
			for sp in Animals.SPECIES.size():
				n += a.count(sp, cx, cy)
			if n > 0:
				with_animals += 1
	runner._check(rects.size() == with_animals, "место — у каждого участка со зверями (%d)" % rects.size())
	if not rects.is_empty():
		var r: Rect2 = rects[0]
		runner._check(r.size.x >= AnimalLayer.ICON_PX and r.size.y > AnimalLayer.ICON_PX, "место значка с числом")
		# #178: под названием государства значок с числами скрыт, вне его — виден.
		runner._check(not layer.hidden_at(r), "названий нет — значок виден")
		var name_box := Rect2(r.get_center() - Vector2(40, 6), Vector2(80, 12))
		layer.set_hide_under([name_box])
		runner._check(layer.hidden_at(r), "значок под названием государства скрыт")
		runner._check(not layer.hidden_at(Rect2(r.position + Vector2(500, 500), r.size)), "значок в стороне виден")
		layer.set_hide_under([])
		runner._check(not layer.hidden_at(r), "названия убраны — значок снова виден")
	layer.free()


## Звери вблизи: появляются на местности в участках с численностью, стоят на суше,
## их число по численности участка; при отдалении убираются.
func test_view_close_animals() -> void:
	var w = _world(1, SMALL)
	var data := MapData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	data.build(w, rng)
	var terrain := TerrainChunks.new()
	terrain.setup(w, data, CELL_PX)
	runner.root.add_child(terrain)
	var layer := AnimalLayer.new()
	layer.setup(w, terrain, CELL_PX, TerrainChunks.LAB_CELL_PX)
	layer.animate = false
	runner.root.add_child(layer)
	var a = w.animals
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	layer.update_view(whole, 4.0, 1.0)
	var expected := 0
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			for s in a.species_count():
				var n := AnimalLayer.sprites_for(s, a.population(s, a.chunk_index(cx, cy)))
				var key := Vector2i(cx, cy)
				if n > 0 and layer.first_group_cell(key, s).x >= 0:
					expected += n
	runner._check(layer.sprite_count > 0, "вблизи видны звери")
	runner._check(
		layer.sprite_count <= expected,
		"зверей не больше, чем по численности (%d из %d)" % [layer.sprite_count, expected]
	)
	runner._check(
		layer.sprite_count >= expected * 0.8, "почти все звери нашли место (%d из %d)" % [layer.sprite_count, expected]
	)
	var wet := 0
	for g in layer._groups.values():
		for an in g["animals"]:
			var p: Vector2 = an["sprite"].position / TerrainChunks.LAB_CELL_PX
			if m.water[m.index(int(p.x), int(p.y))] != m.WATER_NONE:
				wet += 1
	runner._check(wet == 0, "звери не стоят в воде (%d)" % wet)
	# Звери держатся в стороне от людей (#163): ни один не стоит в округе стоянки или поселения.
	var comms: Array = w.people.alive_communities()
	runner._check(not comms.is_empty(), "в мире есть общины")
	var near := 0
	for g in layer._groups.values():
		for an in g["animals"]:
			var p: Vector2 = an["sprite"].position / TerrainChunks.LAB_CELL_PX
			for c in comms:
				if p.distance_to(Vector2(c.cell) + Vector2(0.5, 0.5)) < AnimalLayer.CAMP_KEEP_CELLS:
					near += 1
	runner._check(near == 0, "звери не стоят у стоянок (%d)" % near)
	if not comms.is_empty():
		var at: Vector2 = Vector2(comms[0].cell) + Vector2(0.5, 0.5)
		runner._check(layer.near_people(at), "клетка общины — в округе людей")
		runner._check(not layer._walkable(at * TerrainChunks.LAB_CELL_PX), "зверю туда нельзя")
	runner._check(layer.icons_alpha(4.0, 1.0) == 0.0 and not layer.visible, "значков на местности нет")
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer.sprite_count == 0, "на карте зверей вблизи нет")
	runner._check(layer.visible, "на карте видны значки")
	runner.root.remove_child(layer)
	layer.free()
	runner.root.remove_child(terrain)
	terrain.free()


## Клеток суши (не вода) в участке (cx, cy) и соседних участках.
static func _land_around_chunk(m, cx: int, cy: int) -> int:
	var n := 0
	var cs: int = m.chunk_size
	for y in range(maxi(0, (cy - 1) * cs), mini(m.height, (cy + 2) * cs)):
		for x in range(maxi(0, (cx - 1) * cs), mini(m.width, (cx + 2) * cs)):
			var i: int = m.index(x, y)
			if m.biome[i] != m.BIOME_NONE and m.water[i] == m.WATER_NONE:
				n += 1
	return n


## Численность сменилась (новый месяц): оставшиеся звери на своих местах, меняется только хвост (#83).
func test_view_count_change_keeps_animals() -> void:
	var w = _world(1, SMALL)
	var data := MapData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	data.build(w, rng)
	var terrain := TerrainChunks.new()
	terrain.setup(w, data, CELL_PX)
	runner.root.add_child(terrain)
	var layer := AnimalLayer.new()
	layer.setup(w, terrain, CELL_PX, TerrainChunks.LAB_CELL_PX)
	runner.root.add_child(layer)
	var a = w.animals
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	# Участок, где оленей можно поставить хотя бы 3, — среди таких самый сухопутный вокруг (новым оленям
	# есть откуда прийти: точка входа на воде — зверь появляется сразу на месте). Так тест не зависит
	# от того, какой участок мира окажется первым.
	var key := Vector2i(-1, -1)
	var best_land := -1
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			if layer.first_group_cell(Vector2i(cx, cy), Animals.DEER).x < 0:
				continue
			var land := _land_around_chunk(m, cx, cy)
			if land > best_land:
				best_land = land
				key = Vector2i(cx, cy)
	runner._check(key.x >= 0, "есть участок для оленей")
	if key.x < 0:
		_done_layer(layer, terrain)
		return
	var idx: int = a.chunk_index(key.x, key.y)
	var per: float = AnimalLayer.ANIMALS_PER_SPRITE[Animals.DEER]
	a.pop[Animals.DEER * a.chunk_count + idx] = per * 3.0
	layer.update_view(whole, 4.0, 1.0)
	var deer: Array = layer._groups[key]["species"][Animals.DEER].duplicate()
	runner._check(deer.size() == 3, "в участке 3 оленя (%d)" % deer.size())
	# Олени успели разойтись: сдвигаем их, как будто они идут.
	var moved: Array = []
	for an in deer:
		an["sprite"].position += Vector2(5, 3)
		moved.append(an["sprite"].position)
	var others: Array = []  # звери других видов участка — их смена числа оленей не касается
	for an in layer._groups[key]["animals"]:
		if an["s"] != Animals.DEER:
			others.append(an["sprite"])
	# Стало больше: старые на месте, новые идут к своим местам издалека.
	a.pop[Animals.DEER * a.chunk_count + idx] = per * 5.0
	layer.update_view(whole, 4.0, 1.0)
	var now: Array = layer._groups[key]["species"][Animals.DEER]
	var kept := true
	for i in 3:
		if now[i] != deer[i] or now[i]["sprite"].position != moved[i]:
			kept = false
	runner._check(kept, "при росте численности прежние олени не телепортируются")
	runner._check(now.size() == 5, "оленей стало 5 (%d)" % now.size())
	var walking := 0
	for i in range(3, now.size()):
		if now[i]["state"] == "walk" and now[i]["sprite"].position != now[i]["home"]:
			walking += 1
	runner._check(walking > 0, "новые олени приходят к своему месту, а не появляются на нём")
	var others_kept := true
	for sp in others:
		if not is_instance_valid(sp):
			others_kept = false
	runner._check(others_kept, "звери других видов не пересоздаются")
	# Места первых зверей при любом числе те же (расстановка «с продолжением»).
	var fresh: Array = layer._place_species(key, Animals.DEER, 5)
	var same := true
	for i in 5:
		if fresh[i]["home"] != now[i]["home"]:
			same = false
	runner._check(same, "места зверей те же, что при расстановке заново")
	# Стало меньше: лишние уходят, остальные стоят, где были.
	var count_before: int = layer.sprite_count
	a.pop[Animals.DEER * a.chunk_count + idx] = per * 2.0
	layer.update_view(whole, 4.0, 1.0)
	now = layer._groups[key]["species"][Animals.DEER]
	runner._check(now.size() == 2 and now[0] == deer[0] and now[1] == deer[1], "при убыли остаются первые олени")
	runner._check(now[0]["sprite"].position == moved[0], "оставшиеся олени не двигаются с места")
	var leaving := 0
	for an in layer._groups[key]["animals"]:
		if an["leaving"]:
			leaving += 1
	runner._check(
		leaving + (count_before - layer.sprite_count) == 3 and leaving > 0,
		"трое лишних оленей уходят (уходят %d, пропали сразу %d)" % [leaving, count_before - layer.sprite_count]
	)
	# Уходящие доходят до своей точки и пропадают.
	for t in 200:
		layer._process(0.1)
	var gone := true
	for an in layer._groups[key]["animals"]:
		if an["leaving"]:
			gone = false
	runner._check(gone, "ушедшие олени пропали")
	var total := 0
	for g in layer._groups.values():
		total += g["animals"].size()
	runner._check(total == layer.sprite_count, "счётчик зверей совпадает с числом спрайтов (%d)" % total)
	_done_layer(layer, terrain)


func _done_layer(layer, terrain) -> void:
	runner.root.remove_child(layer)
	layer.free()
	runner.root.remove_child(terrain)
	terrain.free()


## Значок стада/стаи на карте стоит на суше своего участка, а не в море (#96): seed 1, 2, 3, мир по умолчанию.
func test_icons_on_land() -> void:
	for seed_value in [1, 2, 3]:
		var w = GameWorld.new({"seed": seed_value})
		var layer := AnimalLayer.new()
		layer.world = w
		var a = w.animals
		var m = w.map
		var with_animals := 0
		var wet := 0
		var outside := 0
		for cy in m.chunks_y:
			for cx in m.chunks_x:
				var total := 0
				for s in a.species_count():
					total += a.count(s, cx, cy)
				if total <= 0:
					continue
				with_animals += 1
				var key := Vector2i(cx, cy)
				var p := layer.icon_cell(key)
				var c := Vector2i(floori(p.x), floori(p.y))
				if not m.chunk_rect(cx, cy).has_point(c):
					outside += 1
					continue
				if (m.water[m.index(c.x, c.y)] & (m.WATER_SEA | m.WATER_LAKE)) != 0:
					wet += 1
		runner._check(with_animals > 0, "seed %d: есть участки со зверями" % seed_value)
		runner._check(outside == 0, "seed %d: значок внутри своего участка (вне: %d)" % [seed_value, outside])
		runner._check(
			wet == 0, "seed %d: значки зверей на суше (в море или озере %d из %d)" % [seed_value, wet, with_animals]
		)
		layer.free()

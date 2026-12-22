extends RefCounted
## Тесты стоянок общин вблизи (#116): scripts/view/camp_layer.gd и поляны местности.
## Число жилищ и людей растёт с численностью и ограничено потолком; стоянки видны только на местности;
## при кочевании стоянка переезжает, на старом месте — кострище; деревья на месте стоянки не растут.
## Подключены в run_tests.gd (test_camps). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const TerrainChunks = preload("res://scripts/view/terrain_chunks.gd")
const CampLayer = preload("res://scripts/view/camp_layer.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")

const CELL_PX := 8.0  # клетка мира в пикселях мира, как в world_view.gd
const SMALL := {"width": 128, "height": 64, "chunk_size": 16}

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_counts_grow_and_capped()
	test_camps_close_only()
	test_camp_moves()
	test_clearings()
	test_clearings_only_on_new_day()
	test_no_ruin_under_camp()
	test_glow_fades_with_terrain()
	test_camp_select_close()


## Число жилищ и людей у стоянки растёт с численностью общины и ограничено потолком.
func test_counts_grow_and_capped() -> void:
	var prev_d := 0
	var prev_p := 0
	for n in range(1, 400):
		var d := CampLayer.dwellings_for(n)
		var p := CampLayer.people_for(n)
		runner._check(d >= prev_d and p >= prev_p, "жилищ и людей не меньше при %d людях, чем при меньшем числе" % n)
		runner._check(d >= 1 and d <= CampLayer.MAX_DWELLINGS, "жилищ 1…потолок при %d людях: %d" % [n, d])
		runner._check(p >= 1 and p <= CampLayer.MAX_PEOPLE, "людей 1…потолок при %d людях: %d" % [n, p])
		prev_d = d
		prev_p = p
	runner._check(CampLayer.dwellings_for(60) > CampLayer.dwellings_for(20), "у большой общины жилищ больше")
	runner._check(CampLayer.people_for(60) > CampLayer.people_for(20), "у большой общины людей больше")
	runner._check(CampLayer.dwellings_for(10000) == CampLayer.MAX_DWELLINGS, "жилищ не больше потолка")
	runner._check(CampLayer.people_for(10000) == CampLayer.MAX_PEOPLE, "людей не больше потолка")


func _setup(w) -> Array:
	var data := MapData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	data.build(w, rng)
	var terrain := TerrainChunks.new()
	terrain.setup(w, data, CELL_PX)
	runner.root.add_child(terrain)
	var layer := CampLayer.new()
	layer.setup(w, terrain, CELL_PX, TerrainChunks.LAB_CELL_PX)
	layer.animate = false
	runner.root.add_child(layer)
	return [terrain, layer]


func _teardown(nodes: Array) -> void:
	for n in [nodes[1], nodes[0]]:
		runner.root.remove_child(n)
		n.free()


## Стоянки видны только на местности: у каждой живой общины в кадре — стоянка с жилищами и людьми
## по численности; днём часть людей ходит, ночью — сидят и спят; на карте стоянок нет.
func test_camps_close_only() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer.sprite_count == 0, "на карте стоянок вблизи нет")
	layer.update_view(whole, 4.0, 1.0)
	var alive: Array = w.people.alive_communities()
	runner._check(not alive.is_empty(), "в мире есть общины")
	for c in alive:
		var camp := layer.camp_of(c)
		runner._check(not camp.is_empty(), "%s: стоянка видна вблизи" % c.name)
		if camp.is_empty():
			continue
		runner._check(camp["cell"] == c.cell, "%s: стоянка на клетке общины" % c.name)
		runner._check(camp["dwellings"] >= 1, "%s: есть жилища" % c.name)
		runner._check(camp["dwellings"] <= CampLayer.dwellings_for(c.headcount()), "%s: жилищ по численности" % c.name)
		runner._check(camp["people"] == CampLayer.people_for(c.headcount()), "%s: людей по численности" % c.name)
		runner._check(camp["fires"].size() == 1, "%s: у стоянки костёр" % c.name)
		if camp["people"] > 1:
			runner._check(not camp["walkers"].is_empty(), "%s: днём кто-то ходит в угодья" % c.name)
	layer.set_night(true)
	layer.update_view(whole, 4.0, 1.0)
	var camp0 := layer.camp_of(alive[0])
	runner._check(camp0["night"] and camp0["walkers"].is_empty(), "ночью никто не ходит: все у огня или спят")
	runner._check(camp0["people"] == CampLayer.people_for(alive[0].headcount()), "ночью людей столько же")
	runner._check(layer._glow_layer.visible, "ночью костры светятся")
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer.sprite_count == 0 and layer._camps.is_empty(), "отдалились — стоянки убраны")
	_teardown(nodes)


## При кочевании стоянка переезжает на новую клетку, на старой остаётся кострище (пока виден пунктир).
func test_camp_moves() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	layer.update_view(whole, 4.0, 1.0)
	var c = w.people.alive_communities()[0]
	var old: Vector2i = c.cell
	# Кочевание (как его делает people.gd): новая клетка, старая запомнена, год перехода.
	var to := old
	for d in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
		var q: Vector2i = old + d
		if m.in_bounds(q.x, q.y) and m.water[m.index(q.x, q.y)] == m.WATER_NONE:
			to = q
			break
	runner._check(to != old, "нашлась сухая клетка для кочевья")
	c.prev_cell = old
	c.cell = to
	c.moved_year = w.people.year
	layer.update_view(whole, 4.0, 1.0)
	runner._check(layer.camp_of(c)["cell"] == to, "стоянка переехала на новую клетку")
	runner._check(layer.has_ruin(old), "на старом месте — остывшее кострище")
	c.moved_year = w.people.year - 5
	layer.update_view(whole, 4.0, 1.0)
	runner._check(not layer.has_ruin(old), "через годы кострище пропадает")
	_teardown(nodes)


## Деревья и кусты на месте стоянки не видны (поляна), вне поляны — видны; поляна ушла — снова видны.
func test_clearings() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var terrain: TerrainChunks = nodes[0]
	var layer: CampLayer = nodes[1]
	var m = w.map
	# Община в самом лесистом месте: на её поляне точно были деревья и кусты.
	var c = null
	for o in w.people.alive_communities():
		if c == null or m.forest[m.index(o.cell.x, o.cell.y)] > m.forest[m.index(c.cell.x, c.cell.y)]:
			c = o
	var center: Vector2 = (Vector2(c.cell) + Vector2(0.5, 0.5)) * CELL_PX
	var view := Rect2(center - Vector2(40, 30), Vector2(80, 60))
	terrain.update_view(view, 4.0, true)
	layer.update_view(view, 4.0, 1.0)
	terrain.process_jobs(INF)
	var near := Vector2(c.cell) * TerrainChunks.LAB_CELL_PX + Vector2(16, 16)
	var inside := 0
	var inside_visible := 0
	var outside_visible := 0
	var grass_inside := 0
	var grass_inside_visible := 0
	var grass_ring_visible := 0  # трава на краю поляны (дальше CLEAR_GRASS радиуса) растёт
	var grass_r := CampLayer.CLEAR_CAMP * TerrainChunks.CLEAR_GRASS
	for key in terrain.loaded:
		var plants: Node2D = terrain.loaded[key]["plants"]
		for s in terrain.loaded[key]["grass"].get_children():
			var g: float = s.position.distance_to(near)
			if g < grass_r - 1.0:
				grass_inside += 1
				if s.visible:
					grass_inside_visible += 1
			elif g > grass_r + 1.0 and g < CampLayer.CLEAR_CAMP and s.visible:
				grass_ring_visible += 1
		for s in plants.get_children():
			if not s is Sprite2D:
				continue
			var d: float = s.position.distance_to(near)
			if d < CampLayer.CLEAR_CAMP - 1.0:
				inside += 1
				if s.visible:
					inside_visible += 1
			elif d > CampLayer.CLEAR_CAMP + 1.0 and s.visible:
				outside_visible += 1
	runner._check(inside > 0, "на месте стоянки в лесу росли деревья и кусты (%d)" % inside)
	runner._check(inside_visible == 0, "на поляне стоянки растения скрыты (видно %d из %d)" % [inside_visible, inside])
	runner._check(grass_inside > 0, "у середины стоянки росла трава (%d)" % grass_inside)
	runner._check(grass_inside_visible == 0, "у середины стоянки трава вытоптана (видно %d)" % grass_inside_visible)
	runner._check(grass_ring_visible > 0, "трава по краю поляны дальше CLEAR_GRASS видна")
	runner._check(outside_visible > 0 or m.forest[m.index(c.cell.x, c.cell.y)] < 0.01, "вне поляны растения видны")
	terrain.set_clearings([])
	var shown := 0
	for key in terrain.loaded:
		for s in terrain.loaded[key]["plants"].get_children():
			if s is Sprite2D and s.position.distance_to(near) < CampLayer.CLEAR_CAMP - 1.0 and s.visible:
				shown += 1
	runner._check(shown == inside, "поляна ушла — растения снова видны (%d из %d)" % [shown, inside])
	_teardown(nodes)


## Поляны пересчитываются только с ходом дней: в тот же день кадр за кадром — нет; на обзорной карте — нет.
func test_clearings_only_on_new_day() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer._clearings.is_empty(), "на обзорной карте поляны не считаются")
	layer.update_view(whole, 4.0, 1.0)
	runner._check(layer._clearings.size() >= w.people.alive_communities().size(), "вблизи у каждой стоянки поляна")
	layer._clearings = []  # если бы список пересчитывался, он бы снова заполнился
	layer.update_view(whole, 4.0, 1.0)
	runner._check(layer._clearings.is_empty(), "в тот же день поляны не пересчитываются")
	w.step_days(1)
	layer.update_view(whole, 4.0, 1.0)
	runner._check(not layer._clearings.is_empty(), "прошёл день — поляны пересчитаны")
	_teardown(nodes)


## Остывшее кострище не ставится туда, где сейчас стоит живая община.
func test_no_ruin_under_camp() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	var alive: Array = w.people.alive_communities()
	runner._check(alive.size() >= 2, "в мире есть две общины")
	if alive.size() < 2:
		_teardown(nodes)
		return
	var a = alive[0]
	var b = alive[1]
	# Община a ушла с клетки, на которой сейчас стоит община b.
	a.prev_cell = b.cell
	a.moved_year = w.people.year
	layer.update_view(whole, 4.0, 1.0)
	runner._check(not layer.has_ruin(b.cell), "на клетке живой общины кострища нет")
	runner._check(not layer.camp_of(b).is_empty(), "стоянка живой общины на месте")
	_teardown(nodes)


## Свет костров (свой слой поверх затемнения) гаснет вместе с местностью при отдалении.
func test_glow_fades_with_terrain() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	layer.set_night(true)
	layer.update_view(whole, 4.0, 1.0)
	runner._check(layer._glow_root.get_child_count() > 0, "ночью у стоянок горят огни")
	runner._check(layer._glow_root.modulate.a == 1.0, "вблизи свет в полную силу")
	layer.update_view(whole, 2.0, 0.4)
	runner._check(absf(layer._glow_root.modulate.a - 0.4) < 0.001, "местность наполовину — свет слабее")
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer._glow_root.modulate.a == 0.0, "на карте свет погас")
	_teardown(nodes)


## Вблизи клик по любому месту площадки стоянки выбирает общину; площадка — как поляна стоянки.
func test_camp_select_close() -> void:
	runner._check(
		is_equal_approx(PeopleLayer.CAMP_RADIUS_CELLS, CampLayer.CLEAR_CAMP / TerrainChunks.LAB_CELL_PX),
		"площадка выбора стоянки — размером с её поляну"
	)
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var layer = PeopleLayer.new()
	layer.setup(w, CELL_PX)
	var c = w.people.alive_communities()[0]
	var view := Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * CELL_PX)
	var edge := Vector2(PeopleLayer.CAMP_RADIUS_CELLS * CELL_PX * 0.9, 0.0)  # у края площадки
	layer.update_view(view, 1.0, 0.0)
	runner._check(layer.community_at(layer.icon_center(c) + edge, 1.0) == null, "на карте край площадки — мимо значка")
	layer.update_view(view, 8.0, 1.0)
	runner._check(layer.community_at(layer.icon_center(c) + edge, 8.0) == c, "вблизи клик у края площадки — та община")
	runner._check(layer.community_at(layer.icon_center(c) + edge * 2.0, 8.0) != c, "за площадкой — не она")
	layer.select(c)
	layer.update_view(view, 8.0, 1.0)
	runner._check(layer.selected == c, "выбранная стоянка остаётся выбранной вблизи")
	layer.free()

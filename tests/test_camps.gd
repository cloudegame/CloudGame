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
const State = preload("res://scripts/sim/people/state.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const SMALL := {"width": 128, "height": 64, "chunk_size": 16}
const WorldMap = preload("res://scripts/sim/world_map.gd")
const OPEN_RADIUS := 5  # радиус «открытого места» для столицы вблизи, клеток
const CAPITAL_SEEDS := [1, 2, 3, 4, 5, 6]  # где искать малый мир с открытым местом для столицы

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
	test_dwellings_by_era()
	test_settlement_close()
	test_capital_close()
	test_political_marks_fade()
	test_plot_fences_apart()
	test_settlement_trails()
	test_worker_professions()
	test_camp_off_river()


## Жилища по эпохе (#135): родовая община — шалаши (в степи — чумы), племя — хижины, дальше —
## полуземлянки, осевшая — мазанки; делянки по обработанным полям, вид делянки по сезону.
func test_dwellings_by_era() -> void:
	var cases := [
		["clan", false, CampLayer.STYLE_FOREST, "shelter_branch"],
		["clan", false, CampLayer.STYLE_RIVER, "shelter_branch"],
		["clan", false, CampLayer.STYLE_STEPPE, "hut_hide"],
		["tribe", false, CampLayer.STYLE_FOREST, "hut_hide"],
		["tribe", false, CampLayer.STYLE_STEPPE, "hut_hide"],
		["farmers", false, CampLayer.STYLE_RIVER, "pit_house"],
		["copper", false, CampLayer.STYLE_FOREST, "pit_house"],
		["clan", true, CampLayer.STYLE_STEPPE, "mazanka"],
		["farmers", true, CampLayer.STYLE_RIVER, "mazanka"],
	]
	for t in cases:
		var got := CampLayer.dwelling_kind(t[0], t[1], t[2])
		runner._check(got == t[3], "эпоха %s, осела %s, вид %d: %s (а не %s)" % [t[0], t[1], t[2], t[3], got])
	runner._check(CampLayer.plots_for(0.0) == 0, "без полей делянок нет")
	runner._check(CampLayer.plots_for(1.0) == 1, "одно поле — одна делянка")
	runner._check(CampLayer.plots_for(CampLayer.FIELDS_PER_PLOT * 2.5) == 3, "делянок по числу полей")
	runner._check(CampLayer.plots_for(1.0e4) == CampLayer.MAX_PLOTS, "делянок не больше потолка")
	runner._check(CampLayer.plot_kind(8) == "plot_ripe" and CampLayer.plot_kind(5) == "plot_sown", "делянка по сезону")
	runner._check(CampLayer.plot_kind(1) == "plot_sown", "зимой — всходы, а не колосья")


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
	var near := layer.hearth_point(c.cell)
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


## Поселение вблизи (#135): мазанки со светом в окнах ночью, делянки за плетнём по числу полей;
## у кочевой общины эпоха меняет жилища (стоянка пересобирается).
func test_settlement_close() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var p = w.people
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	var alive: Array = p.alive_communities()
	var c = alive[0]
	var nomad = alive[1]
	if not c.techs.has("farming"):
		c.techs.append("farming")
	p.apply_techs(c)
	p._settle(c, p.environment(c.cell))
	c.adults = 40.0
	layer.update_view(whole, 4.0, 1.0)
	var camp := layer.camp_of(c)
	runner._check(camp["dwelling"] == "mazanka", "у осевшей общины мазанки (%s)" % camp["dwelling"])
	var want := CampLayer.plots_for(CampLayer.fields_of(c))
	runner._check(want > 0, "у поселения есть обработанные поля")
	runner._check(camp["plots"] > 0 and camp["plots"] <= want, "делянки по полям: %d из %d" % [camp["plots"], want])
	var mazanki := 0
	var plots := 0
	var fences := 0
	for s in camp["node"].get_children():
		var path: String = (s as Sprite2D).texture.resource_path
		if path.ends_with("mazanka.svg"):
			mazanki += 1
		elif path.ends_with("plot_sown.svg") or path.ends_with("plot_ripe.svg"):
			plots += 1
		elif path.contains("wattle_low"):
			fences += 1
	runner._check(mazanki == camp["dwellings"] and mazanki > 0, "жилища — мазанки (%d)" % mazanki)
	runner._check(plots == camp["plots"], "спрайтов делянок столько же, сколько делянок")
	runner._check(fences >= plots * 7, "у каждой делянки плетень (%d секций)" % fences)
	runner._check(camp["windows"].size() == camp["dwellings"], "у каждой мазанки окно со светом")
	var season: int = p.foraging.season_month(c.cell, w.calendar.month())
	runner._check(camp["plot_kind"] == CampLayer.plot_kind(season), "делянки по сезону своего полушария")
	# Кочевая община: эпоха сменилась — стоянка пересобрана с другими жилищами.
	nomad.era = "clan"
	layer.update_view(whole, 4.0, 1.0)
	var before: String = layer.camp_of(nomad)["dwelling"]
	nomad.era = "tribe"
	layer.update_view(whole, 4.0, 1.0)
	runner._check(layer.camp_of(nomad)["dwelling"] == "hut_hide", "племя живёт в хижинах из шкур")
	runner._check(before == CampLayer.dwelling_kind("clan", false, layer.camp_style(nomad.cell)), "род — по эпохе")
	# Поляна поселения шире, чем у стоянки.
	layer._sync_clearings()
	var radius := 0.0
	var center := layer.hearth_point(c.cell)
	var by_layout := {}
	for v in layer._clearings:
		if v is Vector3 and Vector2(v.x, v.y).distance_to(center) < 1.0:
			radius = v.z
		elif v is Dictionary:
			by_layout = v
	runner._check(radius == CampLayer.CLEAR_SETTLED, "поляна поселения — CLEAR_SETTLED (%.0f)" % radius)
	_check_layout_clearing(nodes, c, by_layout)
	_check_ring_and_bounds(layer, c)
	_teardown(nodes)


## Поляна по планировке поселения (#143, возврат): под делянками, загоном, ямой и местами у леса нет ни
## деревьев, ни травы, ниже построек (CLEAR_BELOW) деревьев нет; вдоль троп деревьев нет.
func _check_layout_clearing(nodes: Array, c, v: Dictionary) -> void:
	var terrain: TerrainChunks = nodes[0]
	var layer: CampLayer = nodes[1]
	var lay = layer.camp_of(c)["layout"]
	runner._check(not v.is_empty(), "у построенного поселения поляна по планировке")
	if v.is_empty():
		return
	var center := layer.hearth_point(c.cell)
	var bad := 0
	for w in lay.workplaces:
		var r: Rect2 = Rect2(w.rect.position + center, w.rect.size)
		for p in [r.get_center(), r.position + Vector2(1, 1), r.end - Vector2(1, 1)]:
			if not terrain.cleared(p, false) or not terrain.cleared(p, true):
				bad += 1
		var below := Vector2(r.get_center().x, r.end.y + CampLayer.CLEAR_BELOW - 2.0)
		if not terrain.cleared(below, false):
			bad += 1
	runner._check(bad == 0, "под рабочими местами поселения и ниже них деревьев нет (мимо: %d)" % bad)
	var off_trail := 0
	var trail_pts := 0
	for path in lay.paths:
		var pts: PackedVector2Array = path.points
		for i in pts.size() - 1:
			var mid: Vector2 = (pts[i] + pts[i + 1]) * 0.5 + center
			trail_pts += 1
			var side: Vector2 = (pts[i + 1] - pts[i]).orthogonal().normalized() * (CampLayer.CLEAR_TRAIL - 2.0)
			if not terrain.cleared(mid, true) or not terrain.cleared(mid + side, false):
				off_trail += 1
	runner._check(trail_pts > 0 and off_trail == 0, "вдоль троп деревьев и травы нет (мимо: %d)" % off_trail)
	var far := center + Vector2(CampLayer.CLEAR_SETTLED * 4.0, 0.0)
	runner._check(not terrain.cleared(far, false), "далеко от поселения растения не скрыты")


## Кольцо выбранного поселения — в слое стоянки, под постройками, по основаниям жилищ; рамка поселения
## для камеры охватывает жилища и делянки.
func _check_ring_and_bounds(layer: CampLayer, c) -> void:
	var lay = layer.camp_of(c)["layout"]
	runner._check(not layer.ring_drawn(c), "кольцо не рисуется, пока община не выбрана")
	layer.selected = c
	layer._update_ring(4.0)
	runner._check(layer.ring_drawn(c), "кольцо выбранного поселения рисует слой стоянок (под постройками)")
	var inside := 0
	for h in lay.houses:
		if Vector2(h.base.x, h.base.y / PeopleLayer.CAMP_SQUASH).length() >= layer._ring_radius:
			inside += 1
	runner._check(inside == 0, "кольцо — за основаниями жилищ (r = %.0f)" % layer._ring_radius)
	layer.selected = null
	layer._update_ring(4.0)
	runner._check(not layer.ring_drawn(c), "выбор снят — кольца нет")
	var box: Rect2 = layer.layout_bounds(c)
	var k := CELL_PX / TerrainChunks.LAB_CELL_PX
	var center := layer.hearth_point(c.cell) * k
	var missed := 0
	for w in lay.workplaces:
		if w.kind == "forest":
			continue
		var r := Rect2(w.rect.position * k + center, w.rect.size * k)
		if not box.grow(0.01).encloses(r):
			missed += 1
	runner._check(box.has_area() and missed == 0, "рамка поселения охватывает делянки, загон и яму (мимо: %d)" % missed)


## Плетни делянок не пересекаются (#138): при любом числе делянок и любом направлении блока,
## и блок не заходит на круг жилищ.
func test_plot_fences_apart() -> void:
	var center := Vector2(500, 400)
	var bad := 0
	var near := 0
	for n in range(1, CampLayer.MAX_PLOTS + 1):
		for d in CampLayer.PLOT_DIRECTIONS:
			var spots: Array = CampLayer._plot_spots(center, n, TAU * d / CampLayer.PLOT_DIRECTIONS)
			runner._check(spots.size() == n, "делянок столько, сколько просили (%d)" % n)
			var rects: Array = spots.map(func(p): return CampLayer.plot_fence_rect(p))
			for i in rects.size():
				if rects[i].grow(-0.5).has_point(center) or _rect_dist(rects[i], center) < CampLayer.RING_RADIUS.y:
					near += 1
				for j in range(i + 1, rects.size()):
					if rects[i].intersects(rects[j]):
						bad += 1
	runner._check(bad == 0, "плетни делянок не пересекаются (пересечений: %d)" % bad)
	runner._check(near == 0, "делянки за кругом жилищ (ближе: %d)" % near)


func _rect_dist(r: Rect2, p: Vector2) -> float:
	var q := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
	return q.distance_to(p)


## Поселение вблизи по планировке (#143): тропинки нарисованы, рабочие места по занятиям общины,
## люди идут по тропам от своих жилищ к своим местам, на точке — один; ничего не стоит в воде.
## Кочевая община — по-старому, без планировки.
func test_settlement_trails() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var p = w.people
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	var alive: Array = p.alive_communities()
	var c = alive[0]
	if not c.techs.has("farming"):
		c.techs.append("farming")
	p.apply_techs(c)
	p._settle(c, p.environment(c.cell))
	c.adults = 40.0
	c.professions = {"farmer": 0.5, "gatherer": 0.2, "hunter": 0.15, "herder": 0.1, "potter": 0.05}
	layer.update_view(whole, 4.0, 1.0)
	var camp := layer.camp_of(c)
	var lay = camp["layout"]
	runner._check(lay != null, "у поселения есть планировка")
	if lay == null:
		_teardown(nodes)
		return
	runner._check(camp["trails"].get_child_count() == lay.paths.size(), "тропинки нарисованы: %d" % lay.paths.size())
	runner._check(camp["dwellings"] == lay.houses.size(), "жилищ столько же, сколько в планировке")
	for prof in ["farmer", "gatherer", "hunter", "herder", "potter"]:
		runner._check(not lay.workplaces_for(prof).is_empty(), "есть место работы «%s»" % prof)
	var center := layer.hearth_point(c.cell)
	var doors: Array = lay.houses.map(func(h): return center + h.door)
	var spots := {}
	var shared := 0
	var off_trail := 0.0
	runner._check(camp["walkers"].size() >= 3, "днём люди ходят на работу (%d)" % camp["walkers"].size())
	for wk in camp["walkers"]:
		var ws: Vector2i = wk["spot"]
		runner._check(ws.x >= 0, "у каждого работника есть место")
		if ws.x < 0:
			continue
		if spots.has(ws):
			shared += 1
		spots[ws] = true
		var place: Dictionary = lay.workplaces[ws.x]
		runner._check(place.profession == wk["profession"], "работник идёт на место своего занятия")
		var pts: PackedVector2Array = wk["pts"]
		runner._check(doors.has(pts[0]), "путь начинается у входа жилища")
		runner._check(pts[pts.size() - 1] == center + place.spots[ws.y], "путь кончается на точке места")
		for q in pts:
			off_trail = maxf(off_trail, lay.distance_to_graph(q - center))
	runner._check(shared == 0, "на одной точке рабочего места — один работник (лишних: %d)" % shared)
	runner._check(off_trail < 0.5, "люди ходят по тропам (дальше всех: %.1f px)" % off_trail)
	var wet := 0
	for s in camp["node"].get_children():
		if not layer._walkable((s as Sprite2D).position):
			wet += 1
	runner._check(wet == 0, "ничего не стоит в воде (%d)" % wet)
	# Ходок движется по своей ломаной и остаётся на ней.
	var wk0: Dictionary = camp["walkers"][0]
	for i in 50:
		layer._walk_step(wk0, 0.3)
	var sp: Vector2 = (wk0["sprite"] as Sprite2D).position
	runner._check(lay.distance_to_graph(sp - center) < 0.5, "ходок на тропе после 15 с ходьбы")
	runner._check(layer.camp_of(alive[1])["layout"] == null, "у кочевой общины стоянка без планировки")
	# Ночью планировка та же, люди спят у жилищ.
	layer.set_night(true)
	layer.update_view(whole, 4.0, 1.0)
	camp = layer.camp_of(c)
	runner._check(camp["walkers"].is_empty() and camp["layout"] != null, "ночью никто не ходит, тропы на месте")
	_teardown(nodes)


## Работники по долям занятий: каждое заметное занятие получает человека, всего — сколько просили.
func test_worker_professions() -> void:
	var shares := {"farmer": 0.6, "gatherer": 0.25, "potter": 0.05, "hunter": 0.1}
	var all := ["farmer", "gatherer", "potter", "hunter"]
	var got := CampLayer.worker_professions(shares, 7, all)
	runner._check(got.size() == 7, "работников столько, сколько просили (%d)" % got.size())
	for id in all:
		runner._check(got.has(id), "занятие «%s» представлено" % id)
	runner._check(got.count("farmer") >= 3, "земледельцев больше всех (%d)" % got.count("farmer"))
	var two := CampLayer.worker_professions(shares, 2, all)
	runner._check(two == ["farmer", "gatherer"], "двое — из двух главных занятий: %s" % str(two))
	var none := CampLayer.worker_professions({"herder": 1.0}, 3, ["gatherer"])
	runner._check(none == ["gatherer", "gatherer", "gatherer"], "занятия без места — собиратели")


## Поселение и стоянка у реки (#145): река рисуется по сглаженному руслу и заходит в клетки суши, поэтому
## воду проверяем по руслу (TerrainChunks.river_gap). Община на клетке суши, через которую идёт река:
## костёр отодвинут от воды, жилища, вещи, рабочие места и тропы не в реке и не на кромке.
func test_camp_off_river() -> void:
	for seed_value in [1, 2, 3]:
		var w = GameWorld.new({"seed": seed_value}.merged(SMALL))
		var nodes := _setup(w)
		var terrain: TerrainChunks = nodes[0]
		var layer: CampLayer = nodes[1]
		var p = w.people
		var m = w.map
		# Клетка суши, середина которой ближе всего к воде реки (река идёт через клетку суши).
		var cell := Vector2i(-1, -1)
		var low := INF
		for y in m.height:
			for x in m.width:
				var q := (Vector2(x, y) + Vector2(0.5, 0.5)) * TerrainChunks.LAB_CELL_PX
				if m.water[m.index(x, y)] != m.WATER_NONE or m.heights[m.index(x, y)] < w.params.sea_level:
					continue
				var gap: float = terrain.river_gap(q)
				if gap < low:
					low = gap
					cell = Vector2i(x, y)
		runner._check(
			low < CampLayer.RIVER_KEEP_PX, "seed %d: река заходит в клетку суши (%.1f px)" % [seed_value, low]
		)
		if cell.x < 0:
			_teardown(nodes)
			continue
		var mid := (Vector2(cell) + Vector2(0.5, 0.5)) * TerrainChunks.LAB_CELL_PX
		runner._check(not layer._walkable(mid), "seed %d: середина клетки у реки — не суша для стоянки" % seed_value)
		var hp := layer.hearth_point(cell)
		runner._check(
			terrain.river_gap(hp) >= CampLayer.HEARTH_KEEP_PX and layer._land(hp),
			"seed %d: костёр отодвинут от реки (%.1f px)" % [seed_value, terrain.river_gap(hp)]
		)
		runner._check(hp == layer.hearth_point(cell), "место костра не меняется")
		var alive: Array = p.alive_communities()
		var c = alive[0]
		var nomad = alive[1]
		c.cell = cell
		if not c.techs.has("farming"):
			c.techs.append("farming")
		p.apply_techs(c)
		p._settle(c, p.environment(c.cell))
		c.adults = 40.0
		c.professions = {"farmer": 0.5, "gatherer": 0.2, "hunter": 0.15, "herder": 0.1, "potter": 0.05}
		nomad.cell = cell
		var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
		layer.update_view(whole, 4.0, 1.0)
		var camp := layer.camp_of(c)
		var lay = camp["layout"]
		runner._check(lay != null, "seed %d: у поселения у реки есть планировка" % seed_value)
		if lay == null:
			_teardown(nodes)
			continue
		var center := layer.hearth_point(c.cell)
		var wet := 0
		for s in camp["node"].get_children():
			if not layer._walkable((s as Sprite2D).position):
				wet += 1
		var rects: Array = []
		for h in lay.houses:
			rects.append(h.rect)
		for o in lay.objects:
			rects.append(o.rect)
		for wp in lay.workplaces:
			rects.append(wp.rect)
		for pen in lay.pens:
			rects.append(pen.rect)
		for r in rects:
			for q in [
				r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), r.get_center()
			]:
				if not layer._walkable(q + center):
					wet += 1
		for path in lay.paths:
			var pts: PackedVector2Array = path.points
			for i in pts.size() - 1:
				for t in 5:
					if not layer._walkable(pts[i].lerp(pts[i + 1], t / 4.0) + center):
						wet += 1
		runner._check(
			wet == 0, "seed %d: у реки ничего не стоит в воде и тропы её не пересекают (%d)" % [seed_value, wet]
		)
		runner._check(not lay.paths.is_empty(), "seed %d: у поселения у реки есть тропы" % seed_value)
		var nomad_wet := 0
		for s in layer.camp_of(nomad)["node"].get_children():
			if not layer._walkable((s as Sprite2D).position):
				nomad_wet += 1
		for wk in layer.camp_of(nomad)["walkers"]:
			var wp: PackedVector2Array = wk["pts"]
			for i in wp.size() - 1:
				if not layer._dry_line(wp[i], wp[i + 1]):
					nomad_wet += 1
		runner._check(nomad_wet == 0, "seed %d: стоянка кочевников у реки — не в воде (%d)" % [seed_value, nomad_wet])
		_teardown(nodes)


## Род на самом открытом месте: больше всего ровной суши (не вода, не горы) в радиусе OPEN_RADIUS клеток —
## там поместятся все постройки столицы (у воды и гор капищу может не хватить места, это законно).
func _open_community(list: Array, m):
	return _openest(list, m)[0]


## [самая открытая община списка, сколько вокруг неё клеток суши не в горах].
func _openest(list: Array, m) -> Array:
	var best = list[0]
	var best_n := -1
	for c in list:
		var n := 0
		for dy in range(-OPEN_RADIUS, OPEN_RADIUS + 1):
			for dx in range(-OPEN_RADIUS, OPEN_RADIUS + 1):
				var x: int = c.cell.x + dx
				var y: int = c.cell.y + dy
				if not m.in_bounds(x, y):
					continue
				var i: int = m.index(x, y)
				if m.water[i] == WorldMap.WATER_NONE and m.biome[i] != WorldMap.BIOME_MOUNTAIN:
					n += 1
		if n > best_n:
			best_n = n
			best = c
	return [best, best_n]


## Малый мир, где у какой-то общины открытое место вокруг больше всего (seed из CAPITAL_SEEDS): в малом мире
## общин мало (#207), и у seed 1 может не найтись места, куда встанут все постройки столицы.
func _open_world():
	var best_w = null
	var best_n := -1
	for s in CAPITAL_SEEDS:
		var w = GameWorld.new({"seed": s}.merged(SMALL))
		var n: int = _openest(w.people.alive_communities(), w.map)[1]
		if n > best_n:
			best_n = n
			best_w = w
		if n == (2 * OPEN_RADIUS + 1) * (2 * OPEN_RADIUS + 1):
			break
	return best_w


## Спрайты стоянки c по имени файла (без .svg) → сколько; вложенные (полотнище, ленты) — тоже.
func _sprite_counts(camp: Dictionary) -> Dictionary:
	var out := {}
	var stack: Array = camp["node"].get_children()
	while not stack.is_empty():
		var n = stack.pop_back()
		if n is Sprite2D and n.texture != null:
			var f: String = n.texture.resource_path.get_file().get_basename()
			out[f] = out.get(f, 0) + 1
		stack.append_array(n.get_children())
	return out


## Столица вблизи (#154): у столицы союза племён — шатёр вождя, тотем и знамя цвета государства, круг менгиров;
## у столицы раннего государства — частокол с воротами, дом правителя со светом в окнах, знамя, капище с идолом.
## Постройки на суше; стоянка-столица (не поселение) — тоже со ставкой вождя; та же столица — те же места.
func test_capital_close() -> void:
	var w = _open_world()
	var nodes := _setup(w)
	var layer: CampLayer = nodes[1]
	var p = w.people
	var m = w.map
	var whole := Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	var alive: Array = p.alive_communities()
	var c = _open_community(alive, m)
	var other = alive[1] if c == alive[0] else alive[0]
	if not c.techs.has("farming"):
		c.techs.append("farming")
	p.apply_techs(c)
	p._settle(c, p.environment(c.cell))
	c.adults = 40.0
	var s = w.states.found_state([c, other])
	runner._check(s.capital_id == c.id, "столица — поселение")
	runner._check(layer.capital_of(c)[0] == CampLayer.CAPITAL_CHIEFDOM, "столица союза племён")
	runner._check(layer.capital_of(other)[0] == "", "второй род — не столица")
	layer.update_view(whole, 4.0, 1.0)
	var camp: Dictionary = layer.camp_of(c)
	var n := _sprite_counts(camp)
	runner._check(n.get("chief_hut", 0) == 1, "у ставки вождя шатёр вождя (%s)" % str(n.keys()))
	runner._check(n.get("totem", 0) == 1 and n.get("totem_ribbons", 0) == 1, "тотем с лентами (%s)" % str(n))
	runner._check(n.get("banner_pole", 0) == 1, "знамя")
	runner._check(n.get("menhir", 0) >= 5, "круг менгиров (%d)" % n.get("menhir", 0))
	runner._check(n.get("palisade_h", 0) == 0, "у союза племён частокола нет")
	var color: Color = StateLayer.color_of(s)
	var tinted := 0
	for b in camp["banners"]:
		if (b["sprite"] as Sprite2D).modulate == color:
			tinted += 1
	runner._check(camp["banners"].size() == 1 and tinted == 1, "полотнище — цвета государства")
	# Знамя колышется: кадры по кругу 0 → 1 → 2 → 1.
	var b0: Dictionary = camp["banners"][0]
	var frames := {}
	for k in 8:
		b0["timer"] = 0.0
		layer._banner_step(b0, 0.01)
		frames[(b0["sprite"] as Sprite2D).texture.resource_path.get_file()] = true
	runner._check(frames.size() == 3, "знамя колышется тремя кадрами (%d)" % frames.size())
	# Раннее государство: стоянка пересобирается со стенами и домом правителя.
	s.kind = State.KIND_EARLY
	layer.update_view(whole, 4.0, 1.0)
	camp = layer.camp_of(c)
	n = _sprite_counts(camp)
	runner._check(camp["capital"] == CampLayer.CAPITAL_STATE, "столица раннего государства")
	runner._check(n.get("chief_house", 0) == 1, "дом правителя (%s)" % str(n.keys()))
	runner._check(n.get("idol", 0) == 1, "идол на капище")
	runner._check(n.get("palisade_h", 0) + n.get("palisade_v", 0) >= 8, "частокол")
	runner._check(n.get("palisade_gate", 0) >= 1, "ворота в частоколе")
	runner._check(n.get("chief_hut", 0) == 0, "шатра вождя нет")
	var lay = camp["layout"]
	var center: Vector2 = layer.hearth_point(c.cell)
	var wet := 0
	for r in CampLayer.capital_rects(lay.capital):
		for q in [r.position, r.end, r.get_center()]:
			if not layer._land(center + q):
				wet += 1
	runner._check(wet == 0, "постройки столицы на суше (%d точек в воде)" % wet)
	runner._check(camp["windows"].size() == camp["dwellings"] + 2, "свет в двух окнах дома правителя")
	var sig := str(lay.capital)
	layer._drop_camp(c.id)
	layer.update_view(whole, 4.0, 1.0)
	runner._check(str(layer.camp_of(c)["layout"].capital) == sig, "та же столица — те же места построек")
	# Столица-стоянка (рода без поселения): ставка вождя без планировки.
	var w2 = GameWorld.new({"seed": 2}.merged(SMALL))
	_teardown(nodes)
	nodes = _setup(w2)
	layer = nodes[1]
	var list: Array = w2.people.alive_communities()
	var s2 = w2.states.found_state([list[0], list[1]])
	var cap = w2.people.community_by_id(s2.capital_id)
	runner._check(cap.settlement == null, "столица — стоянка")
	layer.update_view(Rect2(Vector2.ZERO, Vector2(w2.map.width, w2.map.height) * CELL_PX), 4.0, 1.0)
	n = _sprite_counts(layer.camp_of(cap))
	runner._check(n.get("chief_hut", 0) == 1 and n.get("banner_pole", 0) <= 1, "у стоянки-столицы шатёр вождя")
	# Жилища и вещи стоянки не стоят в шатре, у знамени и тотема (основание спрайта — вне их прямоугольников).
	var center2: Vector2 = layer.hearth_point(cap.cell)
	var ccap: Dictionary = layer._camp_capital(center2, CampLayer.CAPITAL_CHIEFDOM)
	var busy: Array = []
	for key in ["house", "banner", "totem"]:
		if ccap.has(key):
			busy.append(Rect2(ccap[key]["rect"].position + center2, ccap[key]["rect"].size))
	var inside := 0
	var state_files := ["chief_hut", "banner_pole", "totem", "menhir", "hearth_0", "hearth_1", "hearth_2"]
	for sp in layer.camp_of(cap)["node"].get_children():
		var f: String = (sp as Sprite2D).texture.resource_path.get_file().get_basename()
		if state_files.has(f) or f.begins_with("gatherer") or f.begins_with("hunter") or f == "sitter":
			continue
		for r in busy:
			if r.has_point(sp.position):
				inside += 1
	runner._check(not busy.is_empty() and inside == 0, "в шатре вождя ничего не стоит (%d)" % inside)
	_teardown(nodes)


## Значки политической карты гаснут вблизи своим узлом: прозрачность самого слоя (кольцо и пунктир кочевья
## выбранной стоянки) не меняется — и после политического режима вблизи, и после его выключения.
func test_political_marks_fade() -> void:
	var w = GameWorld.new({"seed": 1}.merged(SMALL))
	var list: Array = w.people.alive_communities()
	w.states.found_state([list[0], list[1]])
	var layer = PeopleLayer.new()
	layer.setup(w, CELL_PX)
	runner.root.add_child(layer)
	var whole := Rect2(Vector2.ZERO, Vector2(w.map.width, w.map.height) * CELL_PX)
	layer.political = true
	layer.update_view(whole, 1.0, 0.0)
	runner._check(layer._marks.visible and layer._marks.modulate.a == 1.0, "издалека значки видны")
	layer.update_view(whole, 6.0, 0.97)
	runner._check(layer._marks.modulate.a < 0.1, "при приближении значки гаснут")
	layer.update_view(whole, 8.0, 1.0)
	runner._check(not layer._marks.visible, "вблизи значков нет")
	runner._check(layer.self_modulate.a == 1.0 and layer.modulate.a == 1.0, "слой не прозрачный: кольцо видно")
	layer.political = false
	runner._check(not layer._marks.visible, "без политического режима значков MapMarks нет")
	layer.update_view(whole, 1.0, 0.0)
	runner._check(not layer._marks.visible, "издалека без политического режима — обычные значки")
	var rects: Array = layer.icon_rects(Transform2D(), Rect2(Vector2.ZERO, whole.size))
	layer.political = true
	layer.update_view(whole, 1.0, 0.0)
	var marks: Array = layer.icon_rects(Transform2D(), Rect2(Vector2.ZERO, whole.size))
	runner._check(not rects.is_empty() and not marks.is_empty(), "места значков заняты в обоих режимах")
	runner.root.remove_child(layer)
	layer.free()

extends RefCounted
## Тесты поселений, государств и подписей 3D-карты (#218): scripts/view/world3d/settlements3d.gd, props3d.gd,
## plates3d.gd, paper_map.gd (названия по кривой), world3d_view.gd (клик лучом, политический режим).
## Число домиков от численности и эпохи, вид жилища по эпохе, домики на суше и в своём месте, поля по модели
## (картинка поселений и расчистка леса), выбор по точке луча (поселение раньше государства, допуск),
## заливка государств в шейдере рельефа, раскладка плашек, название по изгибу земель.
## Подключены в run_tests.gd (test_world3d_settlements). Без окна: мир маленький, общины и государство —
## добавлены в него вручную (симуляция не прокручивается).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Community = preload("res://scripts/sim/people/community.gd")
const Settlement = preload("res://scripts/sim/people/settlement.gd")
const State = preload("res://scripts/sim/people/state.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const ChunkMesh = preload("res://scripts/view/world3d/chunk_mesh.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")
const Photo = preload("res://scripts/view/world3d/photo.gd")
const Props3D = preload("res://scripts/view/world3d/props3d.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const DistrictPlan = preload("res://scripts/view/world3d/district_plan.gd")
const Kit3D = preload("res://scripts/view/world3d/kit3d.gd")
const Plates3D = preload("res://scripts/view/world3d/plates3d.gd")
const PaperMap = preload("res://scripts/view/world3d/paper_map.gd")
const World3DView = preload("res://scripts/view/world3d/world3d_view.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

const WORLD := {"seed": 5, "width": 96, "height": 48}
const CELL_PX := 8.0
const STATE_ID := 900  # id государства, добавленного в тестовый мир

var runner
var _world
var _data: MapData
var _relief: Relief
var _village  # осевшая община (поселение с полями), добавлена в мир
var _camp  # стоянка родовой общины


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	_world = GameWorld.new(WORLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_data = MapData.new()
	_data.build(_world, rng)
	_relief = Relief.new()
	_relief.setup(_world.map, _world.params.sea_level, _world.params.seed_value, _data.rivers, _data.river_widths)
	_add_people()
	test_house_counts()
	test_dwelling_by_era()
	test_village_built()
	test_fields_and_clearing()
	test_pick_index()
	test_plates_layout()
	test_name_curve()
	test_view_pick_and_political()
	test_view_rebuild_on_clearing()
	test_kit_houses()
	test_kit_ruins()
	test_districts()
	Forest3D.clear_cache()
	Photo.clear_cache()


## Две общины на сухих клетках равнины далеко от рек и друг от друга: деревня земледельцев и стоянка.
func _add_people() -> void:
	var m = _world.map
	var spots: Array = []
	for y in range(4, m.height - 4):
		for x in range(4, m.width - 4):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * Relief.CELL
			if m.water[m.index(x, y)] != m.WATER_NONE or _relief.base_height(p.x, p.y) < 1.5:
				continue
			if _relief.base_height(p.x, p.y) > 12.0 or _relief.river_dist_at(p.x, p.y) < 8.0:
				continue
			var far := true
			for s in spots:
				if (s as Vector2i).distance_to(Vector2i(x, y)) < 12.0:
					far = false
			if far:
				spots.append(Vector2i(x, y))
	runner._check(spots.size() >= 2, "в тестовом мире есть место для двух общин: %d" % spots.size())
	_village = _community(9001, spots[0], "first_farmers", 60)
	var st := Settlement.new()
	st.name = "Тестоград"
	st.cell = spots[0]
	st.arable = 30
	_village.settlement = st
	_village.farms = true
	_camp = _community(9002, spots[1], "clan", 18)


func _community(id: int, cell: Vector2i, era: String, n: int):
	var c := Community.new()
	c.id = id
	c.name = "род Тест"
	c.cell = cell
	c.era = era
	c.adults = n * 0.6
	c.children = n * 0.3
	c.elders = n - c.adults - c.children
	_world.people.communities.append(c)
	return c


## Домиков — по численности: больше людей — не меньше домиков, в пределах; у стоянки — теснее.
func test_house_counts() -> void:
	var prev := 0
	var ok := true
	for n in range(0, 400, 7):
		var h := Settlements3D.houses_for(n, true)
		ok = ok and h >= prev and h >= Settlements3D.MIN_HOUSES and h <= Settlements3D.MAX_HOUSES
		prev = h
	runner._check(ok, "домиков деревни не меньше с ростом численности, в пределах")
	runner._check(Settlements3D.houses_for(100, true) == 20, "деревня из 100 человек — 20 мазанок")
	runner._check(Settlements3D.houses_for(1000, true) == Settlements3D.MAX_HOUSES, "большая деревня — потолок")
	runner._check(
		(
			Settlements3D.houses_for(30, false) == 5
			and Settlements3D.houses_for(500, false) == Settlements3D.MAX_CAMP_HOUSES
		),
		"стоянка: жилище на 6 человек, не больше потолка стоянки"
	)
	runner._check(Settlements3D.village_radius(40) > Settlements3D.village_radius(4), "место шире с числом домиков")


## Жилище по эпохе (как 2D): осевшие — мазанки, родовая община — шалаши (в степи — чумы), племя — хижины
## из шкур, дальше — полуземлянки; у моделей есть треугольники, знамя — цвета государства.
func test_dwelling_by_era() -> void:
	runner._check(Settlements3D.dwelling_kind("clan", true, false) == Props3D.MAZANKA, "осевшая община — мазанки")
	runner._check(Settlements3D.dwelling_kind("clan", false, false) == Props3D.SHELTER, "родовая община — шалаши")
	runner._check(Settlements3D.dwelling_kind("clan", false, true) == Props3D.HIDE_TENT, "в степи — чумы")
	runner._check(Settlements3D.dwelling_kind("tribe", false, false) == Props3D.HIDE_TENT, "племя — хижины из шкур")
	runner._check(Settlements3D.dwelling_kind("chiefdom", false, false) == Props3D.PIT_HOUSE, "дальше — полуземлянки")
	var all_ok := true
	for kind in [
		Props3D.SHELTER,
		Props3D.HIDE_TENT,
		Props3D.PIT_HOUSE,
		Props3D.MAZANKA,
		Props3D.CHIEF_HOUSE,
		Props3D.BIG_TENT,
		Props3D.POST,
		Props3D.BANNER,
		Props3D.TOTEM
	]:
		var tri := Props3D.triangles(kind)
		all_ok = all_ok and tri > 0 and tri < 200
	runner._check(all_ok, "у всех построек есть треугольники (и их немного)")
	var tinted := false
	for c in Props3D.model(Props3D.BANNER)[2]:
		tinted = tinted or c.a > 0.5
	runner._check(tinted, "полотнище знамени — цвета государства")


## Узел общины: домиков столько, сколько по численности (на суше, в своём месте); стоянка — шалаши.
func test_village_built() -> void:
	var s := Settlements3D.new()
	s.setup(_world, _relief, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8)))
	s.refresh(true)
	runner._check(s.records.has(_village.id) and s.records.has(_camp.id), "у обеих общин есть узлы")
	var rec: Dictionary = s.records[_village.id]
	var want := Settlements3D.houses_for(_village.headcount(), true)
	runner._check(
		rec.houses >= ceili(want * 0.8) and rec.houses <= want,
		"домиков деревни по численности: %d из %d" % [rec.houses, want]
	)
	var camp: Dictionary = s.records[_camp.id]
	runner._check(camp.houses == Settlements3D.houses_for(_camp.headcount(), false), "жилищ стоянки по численности")
	var mi := (rec.node as Node3D).get_node_or_null("Houses") as MeshInstance3D
	runner._check(mi != null and mi.mesh.get_surface_count() == 1, "постройки общины — один меш")
	# все вершины построек — в месте поселения и над сушей
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var inside := true
	var c := Vector2(rec.center.x, rec.center.z)
	for v in verts:
		inside = inside and Vector2(v.x, v.z).distance_to(c) <= rec.radius + 2.0 and v.y > 0.0
	runner._check(inside, "постройки — в месте поселения, на суше")
	runner._check(rec.triangles == verts.size() / 3 and s.totals()[0] >= rec.triangles, "сводка треугольников")
	# повтор без изменений — ничего не перестраивается; выросла деревня — перестроена только она
	var rebuilt: int = s.stats.rebuilt
	s.refresh(true)
	runner._check(s.stats.rebuilt == rebuilt, "без изменений общины не перестраиваются")
	_village.adults += 40.0
	s.refresh(true)
	runner._check(s.stats.rebuilt == rebuilt + 1, "выросла деревня — перестроена только она")
	_village.adults -= 40.0
	s.free()


## Поля: клеток — как обработанные поля модели, рядом с деревней, не на воде; у стоянки полей нет;
## деревья куска с полями и двором не растут на расчистке.
func test_fields_and_clearing() -> void:
	var s := Settlements3D.new()
	s.setup(_world, _relief, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8)))
	var dirty := s.refresh(true)
	var m = _world.map
	var want := Settlements3D.fields_of(_village)
	runner._check(want > 0, "у деревни земледельцев есть поля: %d клеток" % want)
	runner._check(Settlements3D.fields_of(_camp) == 0, "у стоянки полей нет")
	runner._check(
		(
			Settlements3D.season_byte(8) == 255
			and Settlements3D.season_byte(5) == 128
			and Settlements3D.season_byte(1) == 0
		),
		"поля по времени года: колосья, всходы, пашня"
	)
	var bytes: PackedByteArray = s.settle_bytes
	var fields := 0
	var near := true
	var dry := true
	for i in m.cell_count():
		if bytes[i * 4] > 0:
			fields += 1
			var cell := Vector2i(i % m.width, i / m.width)
			near = near and cell.distance_to(_village.cell) <= Settlements3D.FIELD_RADIUS * 1.5
			dry = dry and m.water[i] == m.WATER_NONE
	runner._check(fields == want, "клеток полей — как в модели: %d из %d" % [fields, want])
	runner._check(near and dry, "поля — у деревни и не на воде")
	runner._check(bytes[m.index(_village.cell.x, _village.cell.y) * 4 + 1] == 255, "двор — в клетке поселения")
	runner._check(bytes[m.index(_camp.cell.x, _camp.cell.y) * 4 + 1] == 255, "двор у стоянки")
	var key := Vector2i(_village.cell.x / Relief.CHUNK_CELLS, _village.cell.y / Relief.CHUNK_CELLS)
	runner._check(key in dirty, "кусок с новыми полями — к перестройке деревьев")
	runner._check(s.refresh(true).is_empty(), "без изменений — кусков к перестройке нет")
	# деревья куска деревни: на расчистке — ни одного
	var grid := _relief.build_grid(key.x, key.y, 0)
	var trees: Dictionary = Forest3D.place(_relief, grid, key.x, key.y, bytes)
	var bad := 0
	for sq in trees.squares:
		for kind in ["conifer", "broadleaf"]:
			var buf: PackedFloat32Array = sq[kind]
			for t in range(0, buf.size(), Forest3D.FLOATS):
				var x: float = key.x * Relief.CHUNK + sq.center.x + buf[t + 3]
				var z: float = key.y * Relief.CHUNK + sq.center.z + buf[t + 11]
				if Settlements3D.clear_at(bytes, m.width, m.height, x, z) > Forest3D.CLEAR_TREES:
					bad += 1
	runner._check(bad == 0, "на полях и дворах деревьев нет: %d" % bad)
	s.free()


## Выбор по точке: в круге поселения (с допуском) — оно, из двух — ближайшее, мимо — ничего.
func test_pick_index() -> void:
	var pts := [Vector2(0, 0), Vector2(20, 0)]
	var radii := [5.0, 5.0]
	runner._check(Settlements3D.pick_index(pts, radii, Vector2(3, 1), 0.0) == 0, "точка в круге — это поселение")
	runner._check(Settlements3D.pick_index(pts, radii, Vector2(12, 0), 0.0) == -1, "между поселениями — ничего")
	runner._check(Settlements3D.pick_index(pts, radii, Vector2(12, 0), 4.0) == 1, "с допуском — ближайшее")
	runner._check(Settlements3D.pick_index([], [], Vector2.ZERO, 10.0) == -1, "поселений нет — ничего")


## Плашки: важная остаётся, менее важная под ней скрыта; плашка под панелью скрыта.
func test_plates_layout() -> void:
	var a := {"community": 1, "name": "Столица", "color": Color.RED, "capital": 2, "tier": 1, "rank": 100}
	a["ground"] = Vector2(300, 300)
	a["top"] = Vector2(300, 280)
	var b := a.duplicate()
	b["community"] = 2
	b["name"] = "Деревня"
	b["capital"] = 0
	b["rank"] = 10
	b["top"] = Vector2(310, 284)
	var c := b.duplicate()
	c["community"] = 3
	c["top"] = Vector2(900, 280)
	c["ground"] = Vector2(900, 300)
	var shown := Plates3D.arrange([b, a, c], [], false)
	var ids := shown.map(func(e): return e.community)
	runner._check(ids.has(1) and not ids.has(2) and ids.has(3), "налезающая плашка скрыта: %s" % str(ids))
	shown = Plates3D.arrange([a, c], [Rect2(850, 240, 120, 60)], false)
	ids = shown.map(func(e): return e.community)
	runner._check(ids == [1], "плашка под панелью скрыта: %s" % str(ids))
	var p := Plates3D.new()
	p.layout([a], [], true)
	runner._check(p.hit(Vector2(300, 300)) == 1 and p.hit(Vector2(10, 10)) == null, "клик по значку политической карты")
	p.free()


## Название по изгибу земель: дуга земель — буквы идут по порядку слева направо, внутри земель, наклон
## меняется вдоль дуги; прямая полоса — буквы в ряд без наклона.
func test_name_curve() -> void:
	var w := 200
	# полоса 120×8 клеток
	var band := PackedInt32Array()
	var band_set := {}
	for y in range(50, 58):
		for x in range(40, 160):
			band.append(y * w + x)
			band_set[y * w + x] = true
	var lay := PaperMap.name_curve(band, w, 6)
	var pts: PackedVector2Array = lay.points
	var flat := pts.size() == 6
	for k in pts.size():
		flat = flat and absf(lay.angles[k]) < 0.05 and absf(pts[k].y - 54.0) < 1.0
		if k > 0:
			flat = flat and pts[k].x > pts[k - 1].x
	runner._check(flat, "прямая полоса: буквы в ряд слева направо")
	runner._check(pts[0].x > 40.0 and pts[5].x < 160.0, "название — внутри земель по длине")
	# дуга: часть кольца радиусом 120 (±35° от верха) толщиной 16
	var arc := PackedInt32Array()
	var arc_set := {}
	for y in range(0, 160):
		for x in range(0, w):
			var d := Vector2(x + 0.5 - 100.0, y + 0.5 - 160.0)
			if absf(d.angle_to(Vector2.UP)) <= deg_to_rad(35.0) and d.length() >= 112.0 and d.length() <= 128.0:
				arc.append(y * w + x)
				arc_set[y * w + x] = true
	lay = PaperMap.name_curve(arc, w, 8)
	pts = lay.points
	var order := true
	var inside := 0
	for k in pts.size():
		if k > 0:
			order = order and pts[k].x > pts[k - 1].x
		if arc_set.has(int(pts[k].y) * w + int(pts[k].x)):
			inside += 1
	runner._check(order, "дуга: буквы слева направо")
	runner._check(inside >= 6, "дуга: буквы внутри земель: %d из 8" % inside)
	runner._check(lay.angles[0] < -0.2 and lay.angles[7] > 0.2, "дуга: строка изгибается по земле")
	runner._check(PaperMap.name_curve(PackedInt32Array(), w, 5).is_empty(), "без земель — без названия")


## 3D-вид: клик лучом от камеры по середине экрана над деревней — её община; в политическом режиме мимо
## поселений — государство клетки; в природном — ничего. Заливка государств: текстура областей — та же,
## что у слоя государств; переключатель режима.
func test_view_pick_and_political() -> void:
	# государство: деревня и клетки вокруг неё
	var m = _world.map
	var s := State.new()
	s.id = STATE_ID
	s.name = "Тестия"
	s.capital_id = _village.id
	s.members = [_village.id]
	_world.states.states.append(s)
	var regions: PackedInt32Array = _world.states.regions
	if regions.size() != m.cell_count():
		regions.resize(m.cell_count())
		regions.fill(-1)
	for y in range(_village.cell.y - 8, _village.cell.y + 9):
		for x in range(_village.cell.x - 8, _village.cell.x + 9):
			if m.in_bounds(x, y):
				regions[m.index(x, y)] = STATE_ID
	_world.states.regions = regions
	_world.states.version += 1
	var layer := StateLayer.new()
	layer.setup(_world, CELL_PX, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF)))
	var cam := CameraController.new()
	cam.world_rect = Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	cam.zoom_min = 0.05
	cam.zoom_max = 30.0
	var v := World3DView.new()
	v.setup(_world, _data, layer, cam, CELL_PX)
	var lm: ShaderMaterial = layer.rect.material
	runner._check(
		v.terrain_mat.get_shader_parameter("region_map") == lm.get_shader_parameter("region_map"),
		"рельеф заливает государства по той же текстуре, что слой государств"
	)
	var z := v.zoom_for_distance(120.0)
	cam.zoom = Vector2(z, z)
	cam.position = (Vector2(_village.cell) + Vector2(0.5, 0.5)) * CELL_PX
	v.update(0.0)
	v.finish_jobs()
	var mid := v.screen_size() * 0.5
	var hit = v.terrain_hit(mid)
	runner._check(
		hit != null and Vector2(hit.x, hit.z).distance_to(Settlements3D.center_of(_village)) < Relief.CELL,
		"луч из середины экрана — в землю под камерой"
	)
	var pick := v.pick_at(mid)
	runner._check(pick[0] == _village and pick[1] == null, "клик по деревне — её община (раньше государства)")
	# точка земли в 5 клетках от деревни — мимо поселений
	var off := Vector2(_village.cell) + Vector2(5.5, 0.5)
	cam.position = off * CELL_PX
	v.update(0.0)
	v.finish_jobs()
	pick = v.pick_at(mid)
	runner._check(pick[0] == null and pick[1] == null, "природный режим: мимо поселения — ничего")
	v.set_political(true)
	runner._check(v.terrain_mat.get_shader_parameter("political") == 1.0, "политический режим — заливка в рельефе")
	pick = v.pick_at(mid)
	runner._check(pick[0] == null and pick[1] == s, "политический режим: мимо поселения — государство клетки")
	var got := []
	v.picked.connect(func(c, st): got.append([c, st]))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = mid
	v.handle_input(press)
	var release := press.duplicate()
	release.pressed = false
	release.position = mid + Vector2(40, 0)
	v.handle_input(release)
	runner._check(got.is_empty(), "перетаскивание левой кнопкой — не клик")
	v.handle_input(press)
	release.position = mid + Vector2(2, 1)
	v.handle_input(release)
	runner._check(got.size() == 1 and got[0][1] == s, "клик — сигнал выбора")
	v.free()
	cam.free()
	layer.overlay.free()
	layer.free()
	# убрать государство из мира (другие тесты мира не трогает: мир свой)
	_world.states.states.erase(s)


## Деревья перестраиваются по новой расчистке и тогда, когда она сменилась, пока кусок ещё строился по старой
## картинке поселений (задание в потоке), и у уже готового куска. Кусок деревни: без полей → поля → без полей.
func test_view_rebuild_on_clearing() -> void:
	var m = _world.map
	var layer := StateLayer.new()
	layer.setup(_world, CELL_PX, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF)))
	var cam := CameraController.new()
	cam.world_rect = Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	cam.zoom_min = 0.05
	cam.zoom_max = 30.0
	_village.farms = false
	var v := World3DView.new()
	v.setup(_world, _data, layer, cam, CELL_PX)
	var z := v.zoom_for_distance(120.0)
	cam.zoom = Vector2(z, z)
	cam.position = (Vector2(_village.cell) + Vector2(0.5, 0.5)) * CELL_PX
	var key := Vector2i(_village.cell.x / Relief.CHUNK_CELLS, _village.cell.y / Relief.CHUNK_CELLS)
	v.coarse_first = false
	v.max_jobs = 1 << 20
	v.update(0.0)  # задания кусков — по картинке без полей
	runner._check(v.jobs.has(key), "кусок деревни строится")
	_village.farms = true
	v.refresh_settlements(true)  # появились поля, пока кусок ещё в потоке
	var version := v.settle_version
	runner._check(version > 0, "поля появились — версия расчистки выросла")
	v.build_now()
	var c = v.chunks.get(key)
	runner._check(
		c != null and int(c.settle) == version and not v.is_stale(key),
		"кусок, собранный по старой расчистке, перестроен по новой"
	)
	_village.farms = false
	v.refresh_settlements(true)  # поля пропали у готового куска
	runner._check(v.is_stale(key) and v.pending(), "готовый кусок со сменившейся расчисткой — к перестройке")
	v.build_now()
	c = v.chunks.get(key)
	runner._check(c != null and int(c.settle) == v.settle_version, "готовый кусок перестроен")
	_village.farms = true
	v.finish_jobs()
	v.free()
	cam.free()
	layer.overlay.free()
	layer.free()


## Рецепты домов деревни без построек (для сравнения): природа, план, стены, крыша, богатство, возраст, узор.
static func _recipes(plan: Dictionary) -> Array:
	var out: Array = []
	for h in plan.houses:
		var r: Dictionary = h.recipe
		out.append([r.nature, r.plan, r.wall, r.roof, r.roof_mat, r.wealth, r.age, r.pattern, r.ridge, h.p])
	for w in plan.shops:
		out.append([w.trade, w.p])
	return out


## Модульные дома (#246): рецепты из данных общины детерминированы (тот же мир — те же дома); другая культура
## и другая природа — другие дома; две культуры — смесь почерков; мастерские по занятиям, святилище по вере;
## дома строятся только рядом с камерой (макеты вблизи прячутся) и забываются вдали.
func test_kit_houses() -> void:
	var saved := [_village.culture, _village.faith, _village.professions, _village.techs]
	_village.culture = {0: 1.0}
	_village.faith = {2: 1.0}
	_village.professions = {"farmer": 0.7, "potter": 0.1, "gatherer": 0.2}
	_village.techs = ["farming", "pottery", "copper"]
	_village.settlement.founded_year = _world.calendar.year() - 120
	var noise := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8))
	var s := Settlements3D.new()
	s.setup(_world, _relief, noise)
	s.refresh(true)
	var rec: Dictionary = s.records[_village.id]
	runner._check(not rec.kit_key.is_empty(), "у деревни земледельцев — модульные дома")
	runner._check((s.records[_camp.id].kit_key as Array).is_empty(), "у стоянки — макеты (модульных домов нет)")
	var plan := s.kit_plan(rec)
	runner._check(plan.houses.size() == rec.homes.size(), "модульный дом на каждое жилище: %d" % plan.houses.size())
	var trades: Array = []
	for w in plan.shops:
		trades.append(w.trade)
	runner._check(
		trades.has("farmer") and trades.has("potter") and trades.has("smith") and trades.has("priest"),
		"мастерские по занятиям, кузня по меди, святилище по вере: %s" % str(trades)
	)
	runner._check(not trades.has("hunter"), "нет охотников — нет и охотничьей мастерской")
	var shrine_faith := ""
	for w in plan.shops:
		if w.trade == "priest":
			shrine_faith = w.cult.faith
	runner._check(shrine_faith == Kit3D.FAITHS[2 % Kit3D.FAITHS.size()], "святилище — по вере общины")
	var wealth := {}
	var ages := {}
	for h in plan.houses:
		wealth[h.recipe.wealth] = true
		ages[h.recipe.age] = true
	runner._check(wealth.has(0) and wealth.has(1) and wealth.has(2), "дворы бедные, обычные и богатые")
	runner._check(ages.has("old") and ages.size() >= 2, "дома разного возраста: %s" % str(ages.keys()))
	# тот же мир — те же дома (и в другом экземпляре отображения)
	var s2 := Settlements3D.new()
	s2.setup(_world, _relief, noise)
	s2.refresh(true)
	var same := _recipes(s2.kit_plan(s2.records[_village.id])) == _recipes(plan)
	runner._check(same, "рецепты домов детерминированы: тот же мир — те же дома")
	s2.free()
	# другая культура — другой почерк; другая природа — другие материалы
	_village.culture = {7: 1.0}
	s.refresh(true)
	runner._check(rec.kit_key[1][0] == 7, "сменилась культура — сменился ключ модульных домов")
	var plan_b := s.kit_plan(rec)
	runner._check(_recipes(plan_b) != _recipes(plan), "другая культура — другие дома")
	var walls := {}
	for nature in ["taiga", "desert", "steppe", "mountains"]:
		rec.kit_key[0] = nature
		var kinds := {}
		for h in s.kit_plan(rec).houses:
			kinds[h.recipe.wall] = true
		walls[nature] = kinds.keys()
	runner._check(
		(
			walls.taiga.has("logs")
			and walls.desert.has("adobe")
			and walls.steppe.has("felt")
			and walls.mountains.has("stone")
		),
		"природа — материалы: тайга брёвна, пустыня саман, степь войлок, горы камень"
	)
	# две культуры — смесь почерков
	_village.culture = {0: 0.6, 7: 0.4}
	s.refresh(true)
	runner._check(rec.kit_key[1][1] == 7, "вторая культура общины заметна в домах")
	runner._check(not (s.kit_culture(rec.kit_key[1]).mix as Array).is_empty(), "две культуры — смешанный почерк")
	_village.culture = {0: 0.95, 7: 0.05}
	runner._check(Settlements3D.culture_pick(_village.culture)[1] == -1, "малая примесь культуры не видна")
	runner._check(Settlements3D.nature_of(_world.map, _village.cell) != "", "природа клетки по биому")
	# строятся только рядом с камерой
	var near: Vector3 = rec.center + Vector3(0, 40, 30)
	runner._check(s.kits_pending(near), "камера рядом — модульные дома ещё не построены")
	s.update_kits(rec.center + Vector3(5000, 0, 0))
	runner._check(rec.kit == null, "камера далеко — модульные дома не строятся")
	s.update_kits(near, INF)
	runner._check(rec.kit != null and not s.kits_pending(near), "камера рядом — модульные дома построены")
	var parts: int = rec.get("kit_parts", 0)
	var houses_mi := (rec.node as Node3D).get_node("Houses") as MeshInstance3D
	runner._check(parts > 0 and rec.kit.get_child_count() == parts, "один меш на материал на поселение: %d" % parts)
	runner._check(
		int(rec.kit_triangles) > 1000, "у модульных домов есть подробности: %d треугольников" % rec.kit_triangles
	)
	runner._check(
		houses_mi.visibility_range_begin == Settlements3D.KIT_FAR and s.kit_totals()[0] >= 1,
		"вблизи макеты прячутся за модульными домами"
	)
	var bounds_ok := true
	var c2 := Vector2(rec.center.x, rec.center.z)
	for ch in rec.kit.get_children():
		var box: AABB = (ch as MeshInstance3D).get_aabb()
		var far := maxf(box.position.length(), box.end.length()) * Settlements3D.KIT_SCALE
		bounds_ok = bounds_ok and far < float(rec.radius) * 2.5 + 4.0
	runner._check(bounds_ok, "модульные дома — в месте поселения")
	runner._check(c2.distance_to(Vector2(rec.kit.position.x, rec.kit.position.z)) < 0.01, "дома — у середины места")
	s.update_kits(rec.center + Vector3(5000, 0, 0))
	runner._check(
		rec.kit == null and houses_mi.visibility_range_begin == 0.0, "камера ушла — дома забыты, макеты видны"
	)
	_village.culture = saved[0]
	_village.faith = saved[1]
	_village.professions = saved[2]
	_village.techs = saved[3]
	s.free()


## Покинутое поселение (#246): пустые модульные дома ещё RUIN_YEARS лет, потом исчезают; на занятой клетке руин нет.
func test_kit_ruins() -> void:
	var st := Settlement.new()
	st.id = 9100
	st.cell = Vector2i(-1, -1)
	for d in range(3, 10):  # сухая клетка рядом со стоянкой (дома руин — на суше)
		for q in [_camp.cell + Vector2i(d, 0), _camp.cell + Vector2i(-d, 0), _camp.cell + Vector2i(0, d)]:
			var p := (Vector2(q) + Vector2(0.5, 0.5)) * Relief.CELL
			if st.cell.x < 0 and _relief.base_height(p.x, p.y) > 1.5 and _relief.river_dist_at(p.x, p.y) > 8.0:
				st.cell = q
	runner._check(st.cell.x >= 0, "рядом со стоянкой есть сухая клетка для руин")
	st.alive = false
	st.community_id = _village.id
	st.abandoned_year = _world.calendar.year() - 3
	_world.people.settlements.append(st)
	var noise := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8))
	var s := Settlements3D.new()
	s.setup(_world, _relief, noise)
	s.refresh(true)
	runner._check(s.ruins.has(st.id), "недавно покинутое поселение — руины")
	var ruin: Dictionary = s.ruins.get(st.id, {})
	if not ruin.is_empty():
		var plan := s.kit_plan(ruin)
		var empty: bool = plan.shops.is_empty() and not plan.houses.is_empty()
		for h in plan.houses:
			empty = empty and h.recipe.age == "abandoned"
		runner._check(empty, "в руинах — пустые дома без мастерских: %d" % plan.houses.size())
	st.abandoned_year = _world.calendar.year() - Settlements3D.RUIN_YEARS - 1
	s.refresh(true)
	runner._check(not s.ruins.has(st.id), "давно покинутое — руин не видно")
	_world.people.settlements.erase(st)
	s.free()


## Районы в мире (#237): у деревни — план; мастерские с огнём не ближе порога к жилью и к клеткам полей,
## которые на самом деле распаханы; дома — не на полях; у модульных домов — дороги.
func test_districts() -> void:
	var saved := [_village.professions, _village.techs]
	_village.professions = {"farmer": 0.6, "potter": 0.15, "hunter": 0.15, "gatherer": 0.1}
	_village.techs = ["farming", "pottery", "copper"]
	var s := Settlements3D.new()
	s.setup(_world, _relief, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8)))
	s.refresh(true)
	var rec: Dictionary = s.records[_village.id]
	var plan: Dictionary = rec.plan
	runner._check(not plan.is_empty() and (s.records[_camp.id].plan as Dictionary).is_empty(), "план — у деревни")
	var rects: Array = []
	var m = _world.map
	for i in m.cell_count():
		if s.settle_bytes[i * 4] > 0:
			rects.append(Settlements3D.cell_rect(Vector2i(i % m.width, i / m.width)))
	runner._check(rects.size() == Settlements3D.fields_of(_village), "поля распаханы: %d" % rects.size())
	var noisy := 0
	var bad := 0
	for w in plan.shops:
		if w.trade in DistrictPlan.NOISY:
			noisy += 1
			bad += int(DistrictPlan.field_dist(w.p, rects) < DistrictPlan.CRAFT_FIELD_MIN)
			for h in rec.homes:
				bad += int((h[0] as Vector2).distance_to(w.p) < DistrictPlan.CRAFT_HOME_MIN)
	runner._check(noisy >= 2, "мастерские с огнём в деревне: %d" % noisy)
	runner._check(bad == 0, "мастерские с огнём — не у жилья и не у полей: нарушений %d" % bad)
	var on_field := 0
	for h in rec.homes:
		on_field += int(DistrictPlan.field_dist(h[0], rects) < DistrictPlan.FIELD_KEEP)
	runner._check(on_field == 0, "дома — не на полях")
	s.update_kits(rec.center + Vector3(0, 40, 30), INF)
	var kp := s.kit_plan(rec)
	runner._check(not (kp.roads as Array).is_empty(), "у деревни дороги: %d" % kp.roads.size())
	_village.professions = saved[0]
	_village.techs = saved[1]
	s.free()

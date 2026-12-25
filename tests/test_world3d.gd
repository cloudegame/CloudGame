extends RefCounted
## Тесты 3D-карты мира (#217): scripts/view/world3d/. Без окна (рендерер-заглушка).
## Рельеф из карты мира: число кусков, берег около нуля, море ниже суши, озёра — чаша под уровнем воды, реки —
## уровень не растёт вниз по течению и русло ниже берега; детализация по расстоянию и стыки кусков; лес только
## по лесистости; бумажная карта нужного размера; куски в кадре строятся и выгружаются; настройка «3D-карта»
## сохраняется и есть в окне настроек. Подключены в run_tests.gd (test_world3d).
## Переключение 2D ↔ 3D на карте мира (world_view.gd) проверяют кадры world3d_*
## (вне дерева сцены WorldView не строится).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const ChunkMesh = preload("res://scripts/view/world3d/chunk_mesh.gd")
const ChunkJob = preload("res://scripts/view/world3d/chunk_job.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")
const Photo = preload("res://scripts/view/world3d/photo.gd")
const PaperMap = preload("res://scripts/view/world3d/paper_map.gd")
const World3DView = preload("res://scripts/view/world3d/world3d_view.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const Settings = preload("res://scripts/view/settings.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const KeysWindow = preload("res://scripts/view/ui/keys_window.gd")

const WORLD := {"seed": 5, "width": 96, "height": 48}  # 6 × 3 куска по 16 клеток
const CELL_PX := 8.0  # клетка в пикселях 2D-карты, как в world_view.gd
const TEST_CFG := "user://test_world3d_settings.cfg"
const COAST_MAX := 2.5  # между клетками моря и суши рельеф проходит через ноль: высота середины не дальше этого
const SAMPLE_CELLS := 400  # сколько клеток проверять

var runner
var _world
var _data: MapData
var _relief: Relief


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
	test_chunk_count()
	test_coast_and_sea()
	test_lakes_below_level()
	test_rivers()
	test_lod()
	test_chunk_seams()
	test_forest_only_where_wooded()
	test_paper_map()
	test_view_builds_chunks()
	test_settings_view3d()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	Forest3D.clear_cache()
	Photo.clear_cache()


## Кусков — по 16 клеток со стороны (неполный край — тоже кусок).
func test_chunk_count() -> void:
	runner._check(_relief.chunks == Vector2i(6, 3), "мир 96×48 — 6×3 куска: %s" % _relief.chunks)
	var r := Relief.new()
	var m = _world.map
	var small = load("res://scripts/sim/world_map.gd").new(40, 20, 8)
	small.heights = m.heights.slice(0, 800)
	small.water = m.water.slice(0, 800)
	small.biome = m.biome.slice(0, 800)
	small.forest = m.forest.slice(0, 800)
	small.moisture = m.moisture.slice(0, 800)
	r.setup(small, 0.0, 1)
	runner._check(r.chunks == Vector2i(3, 2), "мир 40×20 — 3×2 куска (край неполный): %s" % r.chunks)
	runner._check(r.size_units == Vector2(40, 20) * Relief.CELL, "размер мира в единицах — клетки × 8")


## Глубокое море ниже нуля, суша выше; между клетками моря и суши рельеф проходит около нуля.
func test_coast_and_sea() -> void:
	var m = _world.map
	var sea_ok := 0
	var sea_n := 0
	var land_ok := 0
	var land_n := 0
	var coast_ok := 0
	var coast_n := 0
	for k in SAMPLE_CELLS:
		var i: int = (k * 7919) % (m.width * m.height)
		var x: int = i % m.width
		var y: int = i / m.width
		var h := _relief.base_height((x + 0.5) * Relief.CELL, (y + 0.5) * Relief.CELL)
		var deep: bool = _relief.wh[i] < -0.1
		var high: bool = _relief.wh[i] > 0.1 and (m.water[i] & m.WATER_LAKE) == 0
		if deep:
			sea_n += 1
			sea_ok += 1 if h < 0.0 else 0
		elif high:
			land_n += 1
			land_ok += 1 if h > 0.0 else 0
		if x + 1 < m.width and (_relief.wh[i] < 0.0) != (_relief.wh[i + 1] < 0.0):
			coast_n += 1
			var hc := _relief.base_height((x + 1.0) * Relief.CELL, (y + 0.5) * Relief.CELL)
			coast_ok += 1 if absf(hc) < COAST_MAX else 0
	runner._check(sea_n > 10 and sea_ok == sea_n, "глубокое море ниже уровня моря: %d из %d" % [sea_ok, sea_n])
	runner._check(land_n > 10 and land_ok == land_n, "суша выше уровня моря: %d из %d" % [land_ok, land_n])
	runner._check(
		coast_n > 0 and coast_ok >= coast_n * 0.75, "на берегу высота около нуля: %d из %d" % [coast_ok, coast_n]
	)


## Озёра: дно ниже уровня воды, берег вокруг — выше; вода озера в своём куске.
func test_lakes_below_level() -> void:
	var m = _world.map
	if m.lakes.is_empty():
		runner._check(true, "в мире нет озёр")
		return
	var lk = m.lakes[0]
	var cells: PackedInt32Array = lk["cells"]
	var below := 0
	for c in cells:
		var lvl: float = _relief.lake_level[c]
		var x: int = c % m.width
		var y: int = c / m.width
		if _relief.base_height((x + 0.5) * Relief.CELL, (y + 0.5) * Relief.CELL) < lvl:
			below += 1
	runner._check(below >= cells.size() * 0.8, "дно озера ниже уровня воды: %d из %d клеток" % [below, cells.size()])
	var c0: int = cells[0]
	var key := Vector2i((c0 % m.width) / Relief.CHUNK_CELLS, (c0 / m.width) / Relief.CHUNK_CELLS)
	var lake := ChunkMesh.lake_arrays(_relief, key.x, key.y)
	runner._check(not lake.is_empty(), "у куска с озером есть вода озера")
	var verts: PackedVector3Array = lake[Mesh.ARRAY_VERTEX] if not lake.is_empty() else PackedVector3Array()
	runner._check(verts.size() % 6 == 0 and verts.size() > 0, "вода озера — квадраты по клеткам")


## Реки: уровень воды не растёт вниз по течению; рельеф у оси русла ниже, чем без русла.
func test_rivers() -> void:
	runner._check(not _relief.rivers.is_empty(), "реки карты перенесены в рельеф: %d" % _relief.rivers.size())
	var rising := 0
	for r in _relief.rivers:
		var pts: PackedVector3Array = r.points
		for k in range(1, pts.size()):
			if pts[k].y > pts[k - 1].y + 0.0001:
				rising += 1
	runner._check(rising == 0, "уровень рек не растёт вниз по течению (подъёмов: %d)" % rising)
	if _relief.river_segments.is_empty():
		return
	var key: Vector2i = _relief.river_segments.keys()[0]
	var grid := _relief.build_grid(key.x, key.y, 0)
	var rd: PackedFloat32Array = grid.river_dist
	var hs: PackedFloat32Array = grid.heights
	var m: int = grid.n + 2
	var deeper := 0
	var near := 0
	for id in rd.size():
		if rd[id] < 0.5:
			near += 1
			var x: float = key.x * Relief.CHUNK + (id % m - 1) * float(grid.step)
			var z: float = key.y * Relief.CHUNK + (id / m - 1) * float(grid.step)
			if hs[id] <= _relief.base_height(x, z) + 0.001:
				deeper += 1
	runner._check(near > 0, "у оси реки есть вершины ближней сетки")
	runner._check(deeper == near, "русло не выше рельефа без русла: %d из %d" % [deeper, near])
	var arr := ChunkMesh.river_arrays(_relief, key.x, key.y, 0)
	runner._check(
		arr.is_empty() or (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() % 6 == 0,
		"лента реки — четырёхугольники"
	)


## Детализация по расстоянию: ближе — подробнее; сетка куска с шагом своей детализации и юбкой по краю.
func test_lod() -> void:
	runner._check(World3DView.lod_for(10.0) == 0, "рядом — самая подробная")
	runner._check(World3DView.lod_for(100000.0) == Relief.LOD_STEPS.size() - 1, "далеко — самая грубая")
	var prev := 0
	var mono := true
	for d in range(0, 4000, 50):
		var l := World3DView.lod_for(float(d))
		mono = mono and l >= prev
		prev = l
	runner._check(mono, "детализация не растёт с расстоянием")
	runner._check(
		World3DView.lod_for(300.0, 2.0) < World3DView.lod_for(300.0, 1.0), "дальность «Высокое» — подробнее дальше"
	)
	for lod in Relief.LOD_STEPS.size():
		var g := _relief.build_grid(2, 1, lod)
		var n: int = g.n
		runner._check(
			n == int(Relief.CHUNK / Relief.LOD_STEPS[lod]) + 1, "шаг детализации %d — %d вершин по стороне" % [lod, n]
		)
		var arr := ChunkMesh.terrain_arrays(g)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		runner._check(verts.size() == n * n + (n - 1) * 4, "детализация %d: сетка и юбка по краю" % lod)
	# переход бумаги: вдали — бумага, вблизи — рельеф; наклон камеры растёт с расстоянием
	runner._check(
		World3DView.paper_alpha_for(5000.0) == 1.0 and World3DView.paper_alpha_for(200.0) == 0.0,
		"бумага вдали, рельеф вблизи"
	)
	runner._check(
		World3DView.relief_for(200.0) == 1.0 and World3DView.relief_for(5000.0) < 0.05, "рельеф поднимается из бумаги"
	)
	runner._check(
		World3DView.pitch_for(150.0) < World3DView.pitch_for(3000.0), "вблизи камера наклонена, вдали — сверху"
	)


## Соседние куски одной детализации совпадают на общем крае (одна формула высоты).
func test_chunk_seams() -> void:
	var a := _relief.build_grid(1, 1, 1)
	var b := _relief.build_grid(2, 1, 1)
	var n: int = a.n
	var m := n + 2
	var worst := 0.0
	for j in n:
		var ha: float = a.heights[(j + 1) * m + n]  # правый край a
		var hb: float = b.heights[(j + 1) * m + 1]  # левый край b
		worst = maxf(worst, absf(ha - hb))
	runner._check(worst < 0.001, "стык кусков без щели (разница %.4f)" % worst)


## Лес — только по лесистости: в каждом дереве лесистость точки (формула шейдера) или редкое одиночное;
## в куске моря деревьев нет; расстановка одинакова при повторе.
func test_forest_only_where_wooded() -> void:
	var best := Vector2i(-1, -1)
	var best_f := -1.0
	var sea := Vector2i(-1, -1)
	for cz in _relief.chunks.y:
		for cx in _relief.chunks.x:
			var f := 0.0
			var land := 0
			for z in range(cz * 16, cz * 16 + 16):
				for x in range(cx * 16, cx * 16 + 16):
					var i := z * _relief.width + x
					f += _relief.cells[i * 4] / 255.0
					land += 1 if _relief.wh[i] > 0.0 else 0
			if f > best_f:
				best_f = f
				best = Vector2i(cx, cz)
			if land == 0:
				sea = Vector2i(cx, cz)
	var grid := _relief.build_grid(best.x, best.y, 0)
	var t := Forest3D.place(_relief, grid, best.x, best.y)
	runner._check(t.count > 100, "в самом лесистом куске деревья есть: %d" % t.count)
	var in_forest := 0
	var total := 0
	for sq in t.squares:
		for kind in ["conifer", "broadleaf"]:
			var buf: PackedFloat32Array = sq[kind]
			for k in range(0, buf.size(), Forest3D.FLOATS):
				var x: float = best.x * Relief.CHUNK + sq.center.x + buf[k + 3]
				var z: float = best.y * Relief.CHUNK + sq.center.z + buf[k + 11]
				var h: float = buf[k + 7] + 0.05
				var nrm := ChunkMesh.grid_normal(grid, x - best.x * Relief.CHUNK, z - best.y * Relief.CHUNK)
				total += 1
				in_forest += 1 if _relief.forest_mask(x, z, h, 1.0 - nrm.y) > 0.05 else 0  # одиночные — где леса нет
	runner._check(in_forest >= total * 0.9, "деревья — в лесу (одиночных мало): %d из %d" % [in_forest, total])
	var again := Forest3D.place(_relief, grid, best.x, best.y)
	runner._check(
		again.count == t.count and again.squares[0].conifer == t.squares[0].conifer, "расстановка повторяется"
	)
	if sea.x >= 0:
		var sg := _relief.build_grid(sea.x, sea.y, 0)
		runner._check(Forest3D.place(_relief, sg, sea.x, sea.y).count == 0, "в море деревьев нет")
	var job := {"relief": _relief, "key": best, "lod": ChunkJob.TREE_MAX_LOD + 1}
	ChunkJob.run(job)
	runner._check((job.trees as Dictionary).is_empty(), "у дальних кусков деревьев нет (лес рисует шейдер)")


## Бумажная карта: акварель биомов размером с карту, лист шире мира, прозрачность гасит названия.
func test_paper_map() -> void:
	var img := PaperMap.color_image(_world.map)
	runner._check(img.get_size() == Vector2i(_world.map.width, _world.map.height), "картинка акварели — размер карты")
	runner._check(_relief.cell_image().get_size() == Vector2i(96, 48), "картинка клеток для шейдера — размер карты")
	var p := PaperMap.new()
	p.setup(_world, _data, _relief, null)
	var size: Vector2 = (p.sheet.mesh as PlaneMesh).size
	runner._check(size.x > _relief.size_units.x and size.y > _relief.size_units.y, "лист бумаги шире мира")
	var params := ["height_map", "color_map", "cell_tex", "water_map", "lake_map", "region_map"]
	var ok := true
	for k in params:
		ok = ok and p.material.get_shader_parameter(k) != null
	runner._check(ok, "у бумажной карты есть все данные мира")
	p.set_alpha(0.0)
	runner._check(not p.visible, "прозрачная бумага не рисуется")
	runner._check(PaperMap.spaced("АБВ") == "А Б В", "название разреженными буквами")
	p.free()


## 3D-вид в дереве сцены: в кадре регионального масштаба строятся куски, ближний — самый подробный, с деревьями;
## на масштабе карты — только бумага; при отъезде лишние куски выгружаются.
func test_view_builds_chunks() -> void:
	var cam := CameraController.new()
	cam.world_rect = Rect2(Vector2.ZERO, Vector2(96, 48) * CELL_PX)
	cam.zoom_min = 0.05
	cam.zoom_max = 8.0
	runner.root.add_child(cam)
	var v := World3DView.new()
	v.setup(_world, _data, null, cam, CELL_PX)
	runner.root.add_child(v)
	cam.position = Vector2(48, 24) * CELL_PX
	var z := v.zoom_for_distance(190.0)
	cam.zoom = Vector2(z, z)
	runner._check(absf(v.distance_for_zoom(z) - 190.0) < 0.01, "масштаб 2D ↔ расстояние 3D-камеры")
	v.update(0.0)
	runner._check(not v.wanted_chunks().is_empty(), "в кадре есть куски")
	v.build_now()
	runner._check(not v.pending(), "куски кадра построены")
	runner._check(
		v.chunks.size() > 0 and v.paper_alpha == 0.0, "вблизи — рельеф без бумаги: %d кусков" % v.chunks.size()
	)
	var nearest := Vector2i(48 / Relief.CHUNK_CELLS, 24 / Relief.CHUNK_CELLS)
	var c = v.chunks.get(nearest)
	runner._check(c != null and c.lod <= 1, "кусок под камерой подробный")
	var cell := v.cell_at_screen(v.screen_size() * 0.5)
	runner._check(
		cell.x >= 0 and absi(cell.x - 48) <= 2 and absi(cell.y - 24) <= 2,
		"середина экрана — клетка под камерой: %s" % cell
	)
	# вращение и масштаб колесом к точке
	var before: float = cam.zoom.x
	v.zoom_at(Vector2(640, 360), World3DView.ZOOM_STEP)
	runner._check(cam.zoom.x > before, "колесо приближает")
	v.yaw = 1.0
	v.update(0.0)
	runner._check(v.camera.transform.basis.z.x > 0.5, "поворот камеры")
	# вся карта — только бумага; куски уходят через UNLOAD_FRAMES кадров
	cam.zoom = Vector2(cam.zoom_min, cam.zoom_min)
	v.update(0.0)
	runner._check(v.paper_alpha == 1.0 and not v.relief_root.visible, "издалека — бумажная карта")
	for i in World3DView.UNLOAD_FRAMES + 2:
		v.update(0.0)
	runner._check(v.chunks.is_empty(), "куски вне кадра выгружены")
	runner._check(v.stats.trees == 0, "деревья выгруженных кусков не считаются: %d" % v.stats.trees)
	# «только бумага» — с расстояния, где вся карта на экране (по размеру окна, не по 2D-масштабу заранее)
	v.set_fit(Vector2(96, 48) * CELL_PX, 0.96)
	var scr := v.screen_size()
	var fit := minf(scr.x / (96 * CELL_PX), scr.y / (48 * CELL_PX)) * 0.96
	runner._check(
		absf(v.paper_full - minf(World3DView.PAPER_FULL, v.distance_for_zoom(fit) * 0.98)) < 0.01,
		"бумага целиком — по окну: %.1f" % v.paper_full
	)
	runner.root.remove_child(v)
	v.free()
	runner.root.remove_child(cam)
	cam.free()


## Настройка «3D-карта»: по умолчанию 2D, сохраняется и читается; переключатель в окне настроек;
## клавиша — в окне клавиш.
func test_settings_view3d() -> void:
	var s := Settings.new()
	runner._check(not s.view_3d, "по умолчанию — 2D-карта")
	s.view_3d = true
	s.save_to(TEST_CFG)
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(t.view_3d, "3D-карта сохраняется и читается")
	var panel := SettingsPanel.new(t)
	panel.settings_path = TEST_CFG
	runner._check(
		panel.view3d_check != null and panel.view3d_check.button_pressed, "в окне настроек — переключатель 3D-карты"
	)
	var got := [null]
	panel.view3d_toggled.connect(func(on: bool): got[0] = on)
	panel.view3d_check.button_pressed = false
	runner._check(got[0] == false and not t.view_3d, "выключили — сигнал и настройка")
	var u := Settings.new()
	u.load_from(TEST_CFG)
	runner._check(not u.view_3d, "выбор записан в файл")
	panel.free()
	var keys := []
	for k in KeysWindow.KEYS:
		keys.append(k[0])
	runner._check("V" in keys, "клавиша V — в окне клавиш")

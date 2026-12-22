extends RefCounted
## Тесты детальной местности вблизи (#34): scripts/view/terrain_chunks.gd.
## Подгрузка и выгрузка участков по кадру, одинаковые растения при повторной подгрузке,
## поле без швов между участками, местность по данным генератора (лес, пустыня, море, снег).
## Подключены в run_tests.gd (test_terrain_chunks). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const TerrainChunks = preload("res://scripts/view/terrain_chunks.gd")
const TerrainField = preload("res://scripts/view/terrain_field.gd")
const Ecotone = preload("res://scripts/view/ecotone.gd")

const WORLD := {"seed": 5, "width": 128, "height": 64}  # 16 × 8 участков местности
const CELL_PX := 8.0  # клетка мира в пикселях мира, как в world_view.gd
const ZOOM := 4.0  # масштаб камеры: местность с травой

var runner
var _world
var _data


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	_world = GameWorld.new(WORLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_data = MapData.new()
	_data.build(_world, rng)
	test_chunks_in_rect()
	test_load_and_unload()
	test_reload_same_plants()
	test_fine_grid_matches_field()
	test_no_seam_between_chunks()
	test_field_follows_biomes()
	test_lakes_one_piece()


func _make_terrain() -> TerrainChunks:
	var t := TerrainChunks.new()
	t.setup(_world, _data, CELL_PX)
	runner.root.add_child(t)
	return t


func _free(t: TerrainChunks) -> void:
	runner.root.remove_child(t)
	t.free()


## Кадр камеры (пиксели мира) с центром в клетке cell при масштабе ZOOM на экране 1280×720.
static func _view(cell: Vector2) -> Rect2:
	var size := Vector2(1280, 720) / ZOOM
	return Rect2(cell * CELL_PX - size * 0.5, size)


## Какие участки попадают в прямоугольник: запас, края карты, ближние к центру — первыми.
func test_chunks_in_rect() -> void:
	var s := 256.0
	var one := TerrainChunks.chunks_in_rect(Rect2(10, 10, 100, 100), 0, s, 16, 8)
	runner._check(one == [Vector2i(0, 0)], "маленький прямоугольник в углу — один участок")
	var corner := TerrainChunks.chunks_in_rect(Rect2(10, 10, 100, 100), 1, s, 16, 8)
	runner._check(corner.size() == 4, "у угла карты запас не выходит за карту (2×2 участка)")
	var mid := TerrainChunks.chunks_in_rect(Rect2(s * 5 + 10, s * 3 + 10, 100, 100), 1, s, 16, 8)
	runner._check(mid.size() == 9, "в середине карты запас в один участок со всех сторон (3×3)")
	runner._check(mid[0] == Vector2i(5, 3), "первым идёт участок в центре кадра")
	var edge := TerrainChunks.chunks_in_rect(Rect2(s * 15 + 10, s * 7 + 10, 1000, 1000), 2, s, 16, 8)
	var inside := true
	for k in edge:
		if k.x < 0 or k.y < 0 or k.x >= 16 or k.y >= 8:
			inside = false
	runner._check(inside, "участки за краем карты не берутся")


## Строятся только участки в кадре и запас вокруг; ушедшие с экрана выгружаются; вдали — ничего.
func test_load_and_unload() -> void:
	var t := _make_terrain()
	t.update_view(_view(Vector2(30, 30)), ZOOM, true)
	var done := t.process_jobs(INF)
	runner._check(done, "все нужные участки построены")
	var expected := {}
	for k in t.wanted:
		expected[k] = true
	runner._check(t.loaded.size() == expected.size(), "построены ровно нужные участки (%d)" % t.loaded.size())
	var all_ready := true
	for k in t.loaded:
		var c: Dictionary = t.loaded[k]
		if not expected.has(k) or not c["trees_done"] or (t.in_view.has(k) and not c["grass_done"]):
			all_ready = false
	runner._check(all_ready, "у построенных участков есть деревья, у участков в кадре — трава")
	runner._check(t.sprite_count > 0, "растения поставлены (%d)" % t.sprite_count)
	var first := t.loaded.keys()
	# Камера уехала на другой край карты: старые участки выгружены, новые построены.
	t.update_view(_view(Vector2(110, 40)), ZOOM, true)
	t.process_jobs(INF)
	var left := 0
	for k in first:
		if t.loaded.has(k):
			left += 1
	runner._check(left == 0, "участки, ушедшие далеко с экрана, выгружены")
	var lakes_ok := true
	for id in t._lake_pieces:
		var r: Rect2i = t._group_rects[id]
		var near := false
		for k in t.loaded:
			var kr := Rect2i(k * TerrainChunks.CHUNK_CELLS, Vector2i.ONE * TerrainChunks.CHUNK_CELLS)
			if kr.intersects(r):
				near = true
		if not near:
			lakes_ok = false
	runner._check(lakes_ok, "озёра далеко от построенных участков выгружены")
	var nodes_ok := true
	for k in t.loaded:
		if not is_instance_valid(t.loaded[k]["ground"]):
			nodes_ok = false
	runner._check(nodes_ok and not t.loaded.is_empty(), "новые участки построены")
	# Немного сдвинулись: соседние участки из запаса остаются, заново не строятся.
	var before: Dictionary = t.loaded.duplicate()
	t.update_view(_view(Vector2(112, 40)), ZOOM, true)
	var kept := 0
	for k in before:
		if t.loaded.has(k) and t.loaded[k]["ground"] == before[k]["ground"]:
			kept += 1
	runner._check(kept == before.size(), "при небольшом сдвиге построенные участки остаются")
	# Камера отдалилась: местность не нужна, всё выгружено.
	t.update_view(_view(Vector2(110, 40)), 0.5, false)
	runner._check(t.loaded.is_empty() and t.sprite_count == 0, "вдали участки местности выгружены")
	_free(t)


## Повторная подгрузка участка ставит те же растения на те же места.
func test_reload_same_plants() -> void:
	var t := _make_terrain()
	var view := _view(Vector2(64, 32))
	t.update_view(view, ZOOM, true)
	t.process_jobs(INF)
	var first := _plants_signature(t)
	t.update_view(view, 0.5, false)
	t.update_view(view, ZOOM, true)
	t.process_jobs(INF)
	runner._check(first == _plants_signature(t), "после выгрузки и подгрузки растения те же")
	_free(t)


func _plants_signature(t: TerrainChunks) -> Array:
	var out: Array = []
	var keys: Array = t.loaded.keys()
	keys.sort()
	for k in keys:
		var plants: Node2D = t.loaded[k]["plants"]
		var pos: Array = []
		for n in plants.get_children():
			if n is Sprite2D:
				pos.append(n.position)
		for n in t.loaded[k]["grass"].get_children():
			pos.append(n.position)
		out.append([k, pos])
	return out


## Сетка участка считает тот же B-сплайн, что TerrainField.sample (и шейдер земли).
func test_fine_grid_matches_field() -> void:
	var t := _make_terrain()
	var key := Vector2i(5, 3)
	var field: TerrainField = t.chunk_field(key)
	var start := Vector2(TerrainChunks.FIELD_MARGIN, TerrainChunks.FIELD_MARGIN) * TerrainChunks.LAB_CELL_PX
	var n := 10
	var grid := TerrainChunks.fine_grid(field, start, TerrainChunks.GRID_PX, n, n)
	var worst := 0.0
	for j in n:
		for i in n:
			var v := field.sample(start + Vector2(i, j) * TerrainChunks.GRID_PX)
			var a := (j * n + i) * 4
			var d: Vector4 = (v - Vector4(grid[a], grid[a + 1], grid[a + 2], grid[a + 3])).abs()
			worst = maxf(worst, maxf(maxf(d.x, d.y), maxf(d.z, d.w)))
	runner._check(worst < 1e-4, "сетка участка совпадает с B-сплайном поля (расхождение %.6f)" % worst)
	_free(t)


## На общей границе соседних участков поле одинаковое: земля без швов.
func test_no_seam_between_chunks() -> void:
	var t := _make_terrain()
	var a := Vector2i(6, 3)
	var b := Vector2i(7, 3)
	var fa: TerrainField = t.chunk_field(a)
	var fb: TerrainField = t.chunk_field(b)
	var oa := (
		Vector2(a * TerrainChunks.CHUNK_CELLS - Vector2i.ONE * TerrainChunks.FIELD_MARGIN) * TerrainChunks.LAB_CELL_PX
	)
	var ob := (
		Vector2(b * TerrainChunks.CHUNK_CELLS - Vector2i.ONE * TerrainChunks.FIELD_MARGIN) * TerrainChunks.LAB_CELL_PX
	)
	var x := float(b.x * TerrainChunks.CHUNK_CELLS) * TerrainChunks.LAB_CELL_PX
	var worst := 0.0
	for k in 20:
		var p := Vector2(x, (a.y * TerrainChunks.CHUNK_CELLS + k * 0.4) * TerrainChunks.LAB_CELL_PX)
		var d: Vector4 = (fa.sample(p - oa) - fb.sample(p - ob)).abs()
		worst = maxf(worst, maxf(maxf(d.x, d.y), maxf(d.z, d.w)))
	runner._check(worst < 1e-5, "на границе участков поле одинаковое (расхождение %.6f)" % worst)
	_free(t)


## Местность по данным генератора: лес генератора — лес, пустыня — песок, море — ниже уровня моря, снега — снег.
func test_field_follows_biomes() -> void:
	var m = _world.map
	var sea: float = _world.params.sea_level
	var stats := {}  # биом → [клеток, совпало]
	var water_ok := true
	for i in m.cell_count():
		var v := TerrainChunks.cell_field(m, i, sea)
		var is_sea: bool = (m.water[i] & m.WATER_SEA) != 0
		if is_sea != (v.z < Ecotone.SEA_LEVEL):
			water_ok = false
		if is_sea or (m.water[i] & m.WATER_LAKE) != 0:
			continue
		var d := Ecotone.describe(v, 0.0, Vector2.ZERO)
		var b: int = m.biome[i]
		var ok := true
		match b:
			m.BIOME_MIXED_FOREST, m.BIOME_BROADLEAF_FOREST, m.BIOME_TAIGA:
				if m.forest[i] < 0.6:
					continue
				ok = d.forest > 0.4
			m.BIOME_DESERT, m.BIOME_HOT_DESERT:
				ok = d.sand > 0.5 and d.forest < 0.05
			m.BIOME_STEPPE:
				ok = d.forest < 0.2
			m.BIOME_SNOW:
				ok = d.snow > 0.5
			_:
				continue
		if not stats.has(b):
			stats[b] = [0, 0]
		stats[b][0] += 1
		stats[b][1] += 1 if ok else 0
	runner._check(water_ok, "море генератора — ниже уровня моря местности, суша — выше")
	for b in stats:
		var share := float(stats[b][1]) / float(stats[b][0])
		runner._check(share >= 0.9, "биом %s: местность совпадает в %.0f%% клеток" % [m.BIOME_NAMES[b], share * 100.0])
	runner._check(stats.size() >= 3, "проверено несколько биомов (%d)" % stats.size())
	runner._check(stats.has(m.BIOME_HOT_DESERT), "жаркая пустыня в мире есть и проверена")


## Озёра (#78, #79): соседние озёра — один кусок воды (куски не накладываются), форма считается по частям,
## а числа те же, что у прямого расчёта _lake_shape; маска растений — тоже.
func test_lakes_one_piece() -> void:
	var t := _make_terrain()
	var n: int = t._lake_rects.size()
	runner._check(n > 0, "в мире есть озёра (%d)" % n)
	var disjoint := true
	for a in t._group_rects.size():
		for b in range(a + 1, t._group_rects.size()):
			if t._group_rects[a].intersects(t._group_rects[b]):
				disjoint = false
	runner._check(disjoint, "куски воды разных групп не пересекаются (%d групп)" % t._group_rects.size())
	var inside := true
	for id in n:
		var r: Rect2i = t._lake_rects[id].grow(TerrainChunks.FIELD_MARGIN)
		if not t._group_rects[t._lake_group[id]].encloses(r):
			inside = false
	runner._check(inside, "каждое озеро целиком в куске своей группы")
	# Самое большое озеро в кадре.
	var big := 0
	for id in n:
		if t._lake_rects[id].get_area() > t._lake_rects[big].get_area():
			big = id
	var center := Vector2(t._lake_rects[big].get_center())
	t.update_view(_view(center), ZOOM, true)
	# Земля в кадре готова, а озеро ещё строится — карта под местностью остаётся (нет дыры вместо воды).
	while not t._next_job(false).is_empty() and t._next_job(false)[1] == "ground":
		t.process_jobs(0.0)
	runner._check(not t._lake_builds.is_empty(), "земля в кадре построена, а большое озеро ещё строится")
	runner._check(not t.ground_ready(), "пока озеро строится, местность не считается готовой")
	t.process_jobs(INF)
	runner._check(t._lake_builds.is_empty(), "озёра достроены")
	var g: int = t._lake_group[big]
	runner._check(t._lake_pieces.has(g), "кусок воды большого озера построен")
	var worst := 0.0
	var checked := 0
	for key in t._lake_pieces:
		var piece = t._lake_pieces[key]
		var img: Image = piece.tex.get_image()
		for y in range(0, img.get_height(), 3):
			for x in range(0, img.get_width(), 3):
				var p: Vector2 = piece.rect.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * TerrainChunks.GRID_PX
				worst = maxf(worst, absf(img.get_pixel(x, y).r - t._lake_shape(p)))
				checked += 1
	runner._check(worst < 1e-4, "форма озёр та же, что прямым расчётом (%d точек, расхождение %.6f)" % [checked, worst])
	var mask_ok := true
	for key in t.loaded:
		var c: Dictionary = t.loaded[key]
		if not t._has_lake(key):
			continue
		var tw: int = c["mask_w"]
		for y in c["mask_h"]:
			for x in tw:
				var p: Vector2 = c["rect"].position + (Vector2(x, y) + Vector2(0.5, 0.5)) * TerrainChunks.GRID_PX
				var wet: bool = t._lake_shape(p) > TerrainChunks.LAKE_EDGE
				if wet and c["mask"][y * tw + x] == 0:
					mask_ok = false
	runner._check(mask_ok, "растения не встают в озёра (маска как прямым расчётом)")
	_free(t)

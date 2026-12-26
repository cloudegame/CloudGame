extends RefCounted
## Тесты переноса качества пробы 3D в игру (#230): эрозия гор по плиткам (erosion3d.gd) — только в горах,
## без швов между кусками, детерминирована; верховья рек не идут щелью сквозь хребет; граница леса по холоду;
## смена суток (lighting3d.gd) — настрои по часу, плавные переходы; постройки пробы (buildings3d.gd) — вид по
## эпохе, геометрия постоянна для того же дома, ночью проёмы светятся. Подключены в run_tests.gd.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const Erosion3D = preload("res://scripts/view/world3d/erosion3d.gd")
const ChunkMesh = preload("res://scripts/view/world3d/chunk_mesh.gd")
const Lighting3D = preload("res://scripts/view/world3d/lighting3d.gd")
const Buildings3D = preload("res://scripts/view/world3d/buildings3d.gd")

const WORLD := {"seed": 3, "width": 128, "height": 64}
const HOUR_STEP := 0.05  # шаг часа при проверке плавности
const SMOOTH_MAX := 0.25  # сила солнца за шаг меняется не больше чем на столько

var runner
var _world
var _relief: Relief


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	_world = GameWorld.new(WORLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var data := MapData.new()
	data.build(_world, rng)
	_relief = Relief.new()
	_relief.setup(_world.map, _world.params.sea_level, _world.params.seed_value, data.rivers, data.river_widths)
	test_erosion_tiles()
	test_river_heads()
	test_treeline()
	test_day_cycle_light()
	test_buildings()
	Buildings3D.clear_cache()


## Кусок с самыми высокими горами (по высоте середины).
func _mountain_chunk() -> Vector2i:
	var best := Vector2i(-1, -1)
	var bv := -INF
	for cz in _relief.chunks.y:
		for cx in _relief.chunks.x:
			var x := mini(cx * Relief.CHUNK_CELLS + Relief.CHUNK_CELLS / 2, _relief.width - 1)
			var z := mini(cz * Relief.CHUNK_CELLS + Relief.CHUNK_CELLS / 2, _relief.height - 1)
			var v := _relief.wh[z * _relief.width + x]
			if v > bv:
				bv = v
				best = Vector2i(cx, cz)
	return best


func test_erosion_tiles() -> void:
	runner._check(is_equal_approx(Erosion3D.TILE, Relief.CHUNK), "плитка эрозии = кусок рельефа")
	runner._check(Erosion3D.BLEND < Erosion3D.APRON - Erosion3D.STEP, "полоса смешивания внутри полей плитки")
	var key := _mountain_chunk()
	var tile: Dictionary = _relief.erosion.tile(key)
	runner._check(not tile.is_empty(), "в горном куске %s есть плитка эрозии" % key)
	if tile.is_empty():
		return
	var moved := 0
	for d in tile.delta:
		if absf(d) > 0.05:
			moved += 1
	runner._check(moved > tile.delta.size() / 20, "эрозия меняет рельеф гор: %d точек" % moved)
	# только в горах: в плитках без гор поправки нет
	var flat := 0
	for cz in _relief.chunks.y:
		for cx in _relief.chunks.x:
			if not _relief.erosion._has_mountains(Vector2i(cx, cz)):
				flat += 1
				runner._check(_relief.erosion.tile(Vector2i(cx, cz)).is_empty(), "без гор — без эрозии")
				break
		if flat > 0:
			break
	# детерминированность: другой рельеф того же мира — та же плитка
	var r2 := Relief.new()
	r2.setup(_world.map, _world.params.sea_level, _world.params.seed_value)
	r2.rivers = _relief.rivers
	r2.river_segments = _relief.river_segments
	var tile2: Dictionary = r2.erosion.tile(key)
	runner._check(tile2.delta == tile.delta and tile2.mask == tile.mask, "та же плитка у того же мира")
	# стыки соседних кусков совпадают (с эрозией), у ближних кусков есть маски для шейдера
	var g := _relief.build_grid(key.x, key.y, 0)
	var nx := key.x + 1 if key.x + 1 < _relief.chunks.x else key.x - 1
	var g2 := _relief.build_grid(nx, key.y, 0)
	var n: int = g.n
	var m := n + 2
	var worst := 0.0
	for j in n:
		var a: float = g.heights[(j + 1) * m + (n if nx > key.x else 1)]
		var b: float = g2.heights[(j + 1) * m + (1 if nx > key.x else n)]
		worst = maxf(worst, absf(a - b))
	runner._check(worst < 0.0001, "стык горных кусков без щели: %.5f" % worst)
	var curved := 0
	for c in g.ero:
		if absf(c.b - 0.5) > 0.05:
			curved += 1
	runner._check(curved > 0, "у горного куска есть маска кривизны")
	var arr := ChunkMesh.terrain_arrays(g)
	runner._check(
		(arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() == (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(),
		"маски эрозии — цвет каждой вершины рельефа"
	)
	var far := _relief.build_grid(key.x, key.y, Relief.EROSION_MAX_LOD + 1)
	var neutral := true
	for c in far.ero:
		neutral = neutral and is_equal_approx(c.b, 0.5)
	runner._check(neutral, "дальний кусок — без масок эрозии (ровно)")


## Верховья рек: в горах вода не глубже RIVER_MAX_CUT под землёй (нет щели сквозь хребет).
func test_river_heads() -> void:
	var bad := 0
	var checked := 0
	for r in _relief.rivers:
		var pts: PackedVector3Array = r.points
		var along: PackedFloat32Array = r.along
		runner._check(along.size() == pts.size() and along[0] == 0.0, "у реки — путь от истока по точкам")
		for k in pts.size():
			var ground := _relief.base_height(pts[k].x, pts[k].z)
			if ground >= Relief.RIVER_TRIM_ABOVE:
				checked += 1
				if ground - pts[k].y > Relief.RIVER_MAX_CUT + 0.001:
					bad += 1
	runner._check(bad == 0, "реки не идут щелью сквозь хребет: %d из %d точек в горах" % [bad, checked])
	# у обрезанного истока — ручей: ширина растёт от доли RIVER_HEAD_WIDTH
	var pts := PackedVector3Array()
	var wid := PackedFloat32Array()
	for k in 12:
		pts.append(Vector3(k * 4.0, 0.5, 0.0))
		wid.append(1.0)
	var same: Array = _relief.trim_head(pts, wid)
	runner._check((same[0] as PackedVector3Array).size() == 12, "река на равнине не обрезается")


## Граница леса ниже в холодных местах и к полюсам; выше неё леса нет.
func test_treeline() -> void:
	var mid := _relief.size_units * 0.5
	var pole := Vector2(mid.x, _relief.size_units.y * 0.02)
	runner._check(_relief.coldness(pole.x, pole.y) > 0.9, "у полюса холодно")
	runner._check(
		_relief.treeline(pole.x, pole.y) < Relief.TREELINE_COLD + Relief.TREELINE_SPREAD + 0.01,
		"у полюса граница леса низко: %.1f" % _relief.treeline(pole.x, pole.y)
	)
	runner._check(_relief.snow_line(pole.x, pole.y) < _relief.snow_line(mid.x, mid.y) + 0.001, "снег у полюса ниже")
	var tl := _relief.treeline(mid.x, mid.y)
	runner._check(_relief.forest_mask(mid.x, mid.y, tl + 3.5, 0.0) == 0.0, "выше границы леса деревьев нет")


## Смена суток: настрои пробы в свои часы, переходы плавные, ночь — луна и звёзды.
func test_day_cycle_light() -> void:
	var noon := Lighting3D.mood_at(12.0)
	runner._check(is_equal_approx(noon.sun_energy, Lighting3D.DAY.sun_energy), "полдень — дневной настрой")
	var night := Lighting3D.mood_at(0.0)
	runner._check(night.sky == Vector2.ZERO, "полночь — ночное небо")
	runner._check(night.sun_energy < 0.5, "ночью светит луна (слабо)")
	var morning := Lighting3D.mood_at(6.0)
	runner._check(morning.sky.y > 0.99 and morning.fog_height_density > noon.fog_height_density, "утро: закат и туман")
	var worst := 0.0
	var prev: Dictionary = Lighting3D.mood_at(0.0)
	var h := HOUR_STEP
	while h <= 24.0:
		var cur := Lighting3D.mood_at(h)
		worst = maxf(worst, absf(float(cur.sun_energy) - float(prev.sun_energy)))
		prev = cur
		h += HOUR_STEP
	runner._check(worst < SMOOTH_MAX, "свет меняется плавно: скачок %.3f за %.2f ч" % [worst, HOUR_STEP])
	runner._check(Lighting3D.sun_direction(24.0, 140.0).y > 0.3, "солнце над горизонтом")
	var mixed := Lighting3D.blend(Lighting3D.EVENING, Lighting3D.NIGHT, 0.5)
	runner._check(absf(wrapf(float(mixed.sun_azim) - 244.0, -180.0, 180.0)) < 0.01, "азимут — по ближней дуге")


## Постройки пробы: вид по эпохе, все виды строятся, тот же дом — та же геометрия, ночью проёмы светятся.
func test_buildings() -> void:
	runner._check(Buildings3D.PIT in Buildings3D.kinds_for("tribe", false), "кочевое племя — землянки")
	runner._check(Buildings3D.SHELTER in Buildings3D.kinds_for("clan", false), "родовая община — шалаши")
	var farm := Buildings3D.kinds_for("clan", true)
	runner._check(Buildings3D.ROUND in farm and Buildings3D.GRANARY in farm, "земледельцы — мазанки и амбары")
	runner._check(not Buildings3D.LONG in farm, "у первых земледельцев срубов нет")
	runner._check(Buildings3D.LONG in Buildings3D.kinds_for("chiefdom", true), "позже — срубы")
	for kind in Buildings3D.ALL:
		var b := Buildings3D.new(4)
		b.add(kind, Transform3D.IDENTITY, 11)
		runner._check(b.triangles() > 20, "постройка %s построена: %d треугольников" % [kind, b.triangles()])
	var a := Buildings3D.new(4)
	var c := Buildings3D.new(4)
	for bld in [a, c]:
		bld.add(Buildings3D.ROUND, Transform3D(Basis(), Vector3(5, 0, 2)), 33)
	var va: PackedVector3Array = a.meshes()[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var vc: PackedVector3Array = c.meshes()[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	runner._check(va == vc, "тот же дом — та же геометрия")
	var day := Buildings3D.new(4)
	day.add(Buildings3D.WATTLE, Transform3D.IDENTITY, 5)
	var nightb := Buildings3D.new(4)
	nightb.night = true
	nightb.add(Buildings3D.WATTLE, Transform3D.IDENTITY, 5)
	var fire_day := false
	var fire_night := false
	for p in day.meshes():
		fire_day = fire_day or p.kind == Buildings3D.M_FIRE
	for p in nightb.meshes():
		fire_night = fire_night or p.kind == Buildings3D.M_FIRE
	runner._check(not fire_day and fire_night, "ночью проём светится очагом, днём — нет")
	var mat := Buildings3D.material(Buildings3D.M_THATCH, Color(1, 1, 1), null)
	runner._check(mat.get_shader_parameter("bld_albedo") is Texture2DArray, "у материала построек — фото")

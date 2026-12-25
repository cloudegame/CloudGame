extends RefCounted
## Лес 3D-карты мира (#217): деревья из карточек листвы (перенесено из пробы 3D, probe3d/scripts/trees.gd, #198) —
## ствол с корой (фото CC0) и плоские «лапы»/«клоки» с прозрачностью (assets/world3d/foliage/).
## Две детализации: близко — много карточек, далеко — мало (visibility range узлов).
## Расстановка по куску (place) — в потоке: лесистость — формула relief.gd (forest_mask, общая с шейдером
## рельефа), высоты — сетка куска. Случайность — свой генератор по seed мира и номеру куска (только вид).

const Photo = preload("res://scripts/view/world3d/photo.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const ChunkMesh = preload("res://scripts/view/world3d/chunk_mesh.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const SHADER := preload("res://assets/shaders/world3d/tree.gdshader")

const CONIFER_HI := [9, 7]  # ярусов лап, лап в ярусе
const CONIFER_LO := [5, 4]
const BROAD_HI := 34  # клоков листвы в кроне
const BROAD_LO := 16
const GOLDEN := 2.39996  # поворот следующего яруса (золотой угол), чтобы лапы не стояли рядами
const LEAF_COLOR := Color(0.17, 0.25, 0.085)  # средний цвет листвы (линейный)
const NEEDLE_COLOR := Color(0.085, 0.14, 0.06)
const WIND := 0.03

## Расстановка (как region.gd пробы).
const SPACING := 0.9  # шаг сетки посадки деревьев (в пробе 0,8: на карте мира в кадре больше земли)
const HEIGHT_MIN := 1.2
const HEIGHT_MAX := 1.9
const LONE_TREE_CHANCE := 0.025  # одиночные деревья на лугах
const DENSITY := 0.85  # доля занятых мест сетки в сплошном лесу (в пробе 1: на карте мира в кадре больше леса)
const CONIFER_LINE := 9.0  # выше — в основном ели
const CONIFER_BASE := 0.18  # доля елей в тёплом лесу
const CONIFER_COLD := 1.6  # прибавка доли елей на единицу «холода» клетки (тайга — почти одни ели)
const RIVER_CLEAR := 2.5  # у реки (в её ширинах) деревьев нет
const SQUARES := 2  # кусок делится на SQUARES² квадратов леса (у каждого своя ближняя и дальняя детализация)
const FLOATS := 16  # чисел на дерево в буфере MultiMesh: 12 — положение, 4 — оттенок
const CLEAR_TREES := 0.3  # на полях и дворах поселений (расчистка выше этого, settlements3d.gd) деревьев нет

static var _meshes := {}
static var _cards := {}


## Кривой конус ствола: UV.x — вокруг, UV.y — вдоль (в метрах модели × 4).
static func _trunk(st: SurfaceTool, base: Vector3, top: Vector3, r0: float, r1: float, sides: int) -> void:
	var axis := top - base
	var up := axis.normalized()
	var side := up.cross(Vector3(0, 0, 1)) if absf(up.z) < 0.9 else up.cross(Vector3(1, 0, 0))
	side = side.normalized()
	var fwd := up.cross(side)
	var len := axis.length()
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var d0 := side * cos(a0) + fwd * sin(a0)
		var d1 := side * cos(a1) + fwd * sin(a1)
		var q := [
			[base + d0 * r0, d0, Vector2(float(s) / sides, 0.0)],
			[top + d0 * r1, d0, Vector2(float(s) / sides, len * 4.0)],
			[base + d1 * r0, d1, Vector2(float(s + 1) / sides, 0.0)],
			[top + d1 * r1, d1, Vector2(float(s + 1) / sides, len * 4.0)],
		]
		for i in [0, 1, 2, 2, 1, 3]:
			st.set_normal(q[i][1])
			st.set_uv(q[i][2])
			st.add_vertex(q[i][0])


## Карточка: прямоугольник от a вдоль dir длиной len, шириной wid поперёк across. Нормаль — мягкая (nrm).
static func _card(
	st: SurfaceTool, a: Vector3, dir: Vector3, across: Vector3, len: float, wid: float, nrm: Vector3
) -> void:
	var b := a + dir * len
	var h := across * wid * 0.5
	var q := [[a - h, Vector2(0, 0)], [b - h, Vector2(1, 0)], [b + h, Vector2(1, 1)], [a + h, Vector2(0, 1)]]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_uv(q[i][1])
		st.add_vertex(q[i][0])


## Ель: ствол и ярусы лап (карточка fir_card 2:1), к верху короче; лапы чуть провисают.
static func conifer(seed_value: int, hi: bool) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var cfg: Array = CONIFER_HI if hi else CONIFER_LO
	var tiers: int = cfg[0]
	var per: int = cfg[1]
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	_trunk(bark, Vector3.ZERO, Vector3(0, 1.0, 0), 0.03, 0.004, 7 if hi else 5)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ang := rng.randf() * TAU
	for t in tiers:
		var k := float(t) / maxf(tiers - 1, 1)
		var y := lerpf(0.16, 0.9, k)
		var len := lerpf(0.36, 0.09, k) * rng.randf_range(0.9, 1.1)
		for c in per:
			var a := ang + TAU * c / per + rng.randf_range(-0.25, 0.25)
			var radial := Vector3(cos(a), 0, sin(a))
			var droop := rng.randf_range(0.15, 0.45)
			var dir := (radial + Vector3(0, -droop, 0)).normalized()
			var across := Vector3(-sin(a), 0, cos(a)).rotated(radial, rng.randf_range(-0.35, 0.35))
			var nrm := (radial * 0.55 + Vector3(0, 0.85, 0)).normalized()
			_card(leaves, Vector3(0, y, 0) + radial * 0.01, dir, across, len, len * 0.55, nrm)
		ang += GOLDEN
	# макушка: две перекрещённые вертикальные карточки
	for c in 2:
		var a := ang + PI * 0.5 * c
		_card(leaves, Vector3(0, 0.82, 0), Vector3.UP, Vector3(cos(a), 0, sin(a)), 0.2, 0.1, Vector3.UP)
	return _commit(bark, leaves)


## Лиственное дерево: ствол, 3–4 толстые ветви и клоки листвы (по 2 перекрещённые карточки) в кроне-эллипсоиде.
## Нормали клоков — от центра кроны: крона освещается как цельный шар, но край рваный.
static func broadleaf(seed_value: int, hi: bool, bush: bool = false) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var clumps: int = BROAD_HI if hi else BROAD_LO
	var center := Vector3(0, 0.25 if bush else 0.62, 0)
	var rad := Vector3(0.42, 0.25, 0.42) if bush else Vector3(0.3, 0.25, 0.3)
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	if bush:
		_trunk(bark, Vector3.ZERO, Vector3(0, 0.2, 0), 0.02, 0.01, 4)  # стебли (и поверхность коры есть всегда)
	else:
		_trunk(bark, Vector3.ZERO, Vector3(0, 0.5, 0), 0.04, 0.025, 7 if hi else 5)
		for b in 4 if hi else 2:
			var a := rng.randf() * TAU
			var tip := center + Vector3(cos(a) * 0.2, rng.randf_range(0.0, 0.15), sin(a) * 0.2)
			_trunk(bark, Vector3(0, 0.45, 0), tip, 0.022, 0.006, 4)
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in clumps:
		# точка в эллипсоиде, ближе к поверхности (там листва гуще)
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.7, 1), rng.randf_range(-1, 1)).normalized()
		var p := center + d * rad * sqrt(rng.randf_range(0.35, 1.0))
		var size := rng.randf_range(0.2, 0.3) * (1.3 if bush else 1.0) * (1.0 if hi else 1.5)
		var nrm := ((p - center) / rad + Vector3(0, 0.3, 0)).normalized()
		for c in 2:
			var a := rng.randf() * TAU
			var across := Vector3(cos(a), 0, sin(a))
			# первая карточка почти лежит (видна сверху — с высоты макета), вторая стоит (видна сбоку)
			var tilt := rng.randf_range(1.0, 1.4) if c == 0 else rng.randf_range(-0.5, 0.5)
			var up := Vector3(0, 1, 0).rotated(across, tilt)
			_card(leaves, p - up * size * 0.5, up, across, size, size, nrm)
	return _commit(bark, leaves)


static func _commit(bark: SurfaceTool, leaves: SurfaceTool) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	bark.commit(mesh)
	leaves.commit(mesh)
	return mesh


## Забыть модели и карточки листвы (тесты: перед выходом из Godot).
static func clear_cache() -> void:
	_meshes.clear()
	_cards.clear()


## Модели вида kind ("conifer" | "broadleaf") для ближней (hi) и дальней детализации; кэш.
static func mesh(kind: String, hi: bool) -> ArrayMesh:
	var key := "%s_%s" % [kind, hi]
	if not _meshes.has(key):
		var tex := "fir_card" if kind == "conifer" else "broadleaf_card"
		var col := NEEDLE_COLOR if kind == "conifer" else LEAF_COLOR
		var m: ArrayMesh = conifer(1, hi) if kind == "conifer" else broadleaf(2, hi)
		m.surface_set_material(0, _material(0, tex, col))
		m.surface_set_material(1, _material(1, tex, col))
		_meshes[key] = m
	return _meshes[key]


static func _material(part: int, tex_name: String, leaf_col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("model_height", 1.0)
	m.set_shader_parameter("wind_strength", WIND)
	m.set_shader_parameter("leaf_color", Vector3(leaf_col.r, leaf_col.g, leaf_col.b))
	m.set_shader_parameter("bark_layer", Photo.LAYERS.find("pine_bark" if tex_name == "fir_card" else "bark_brown_02"))
	if part == 1:
		if not _cards.has(tex_name):
			_cards[tex_name] = Photo.card("res://assets/world3d/foliage/%s.png" % tex_name)
		m.set_shader_parameter("leaf_tex", _cards[tex_name])
	else:
		Photo.apply(m)
	return m


## Деревья куска (cx, cz) по его сетке высот grid: буферы MultiMesh по квадратам леса.
## Возвращает {"squares": [{"center": Vector3, "conifer": PackedFloat32Array, "broadleaf": …}], "count": int}.
## Координаты деревьев — относительно центра квадрата (центр — относительно угла куска).
## settle — картинка поселений (settlements3d.gd, RGBA на клетку): на полях и дворах деревьев нет.
static func place(relief: Relief, grid: Dictionary, cx: int, cz: int, settle := PackedByteArray()) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([relief.seed_value, cx, cz, 7919])
	var origin := Vector2(cx * Relief.CHUNK, cz * Relief.CHUNK)
	var sq_size := Relief.CHUNK / SQUARES
	var all := PackedFloat32Array()  # все деревья подряд (FLOATS чисел), потом — по квадратам и видам
	var bucket := PackedByteArray()  # квадрат × 2 + вид (0 — ель, 1 — лиственное)
	var count := 0
	var cells: PackedByteArray = relief.cells
	var steps := int(Relief.CHUNK / SPACING)
	var clearing := Settlements3D.chunk_has_clear(settle, relief.width, relief.height, cx, cz)
	for j in steps:
		for i in steps:
			var lx := (i + 0.5 + rng.randf_range(-0.45, 0.45)) * SPACING
			var lz := (j + 0.5 + rng.randf_range(-0.45, 0.45)) * SPACING
			var roll := rng.randf()
			var h := ChunkMesh.grid_height(grid, lx, lz)
			if h < 0.6 or h > 38.0:
				continue
			var x := origin.x + lx
			var z := origin.y + lz
			var nrm := ChunkMesh.grid_normal(grid, lx, lz)
			var chance := relief.forest_mask(x, z, h, 1.0 - nrm.y) * DENSITY
			if chance < 0.1 * DENSITY and h > 1.2 and h < 26.0 and nrm.y > 0.8:
				var cell := relief.cell_at(x, z)
				var dry := cells[(cell.y * relief.width + cell.x) * 4 + 2] / 255.0 if cell.x >= 0 else 1.0
				chance = maxf(chance, LONE_TREE_CHANCE * (1.0 - dry))
			if roll > chance:
				continue
			if ChunkMesh.grid_river_dist(grid, lx, lz) < RIVER_CLEAR:
				continue
			if clearing and Settlements3D.clear_at(settle, relief.width, relief.height, x, z) > CLEAR_TREES:
				continue
			var height := rng.randf_range(HEIGHT_MIN, HEIGHT_MAX)
			var cold := relief.cell_value(3, x, z)
			var conifer_p := CONIFER_BASE + cold * CONIFER_COLD
			var is_conifer := h + rng.randf_range(-6.0, 6.0) > CONIFER_LINE or rng.randf() < conifer_p
			if is_conifer:
				height *= 1.1
			if h > 22.0:
				height *= lerpf(1.0, 0.6, clampf((h - 22.0) / 10.0, 0.0, 1.0))  # к границе леса ниже
			var tint := Color(
				0.5 + rng.randf_range(-0.07, 0.07),
				0.5 + rng.randf_range(-0.06, 0.06),
				0.5 + rng.randf_range(-0.05, 0.04)
			)
			if not is_conifer and rng.randf() < 0.08:
				tint = Color(0.62, 0.56, 0.36)  # изредка — желтоватые и рыжеватые кроны
			var sq := mini(int(lz / sq_size), SQUARES - 1) * SQUARES + mini(int(lx / sq_size), SQUARES - 1)
			var c := Vector2((sq % SQUARES + 0.5) * sq_size, (sq / SQUARES + 0.5) * sq_size)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(height * rng.randf_range(0.9, 1.15), height, height * rng.randf_range(0.9, 1.15))
			)
			(
				all
				. append_array(
					PackedFloat32Array(
						[
							b.x.x,
							b.y.x,
							b.z.x,
							lx - c.x,
							b.x.y,
							b.y.y,
							b.z.y,
							h - 0.05,
							b.x.z,
							b.y.z,
							b.z.z,
							lz - c.y,
							tint.r,
							tint.g,
							tint.b,
							1.0,
						]
					)
				)
			)
			bucket.append(sq * 2 + (0 if is_conifer else 1))
			count += 1
	var squares: Array = []
	for s in SQUARES * SQUARES:
		var c := Vector3((s % SQUARES + 0.5) * sq_size, 0.0, (s / SQUARES + 0.5) * sq_size)
		squares.append({"center": c, "conifer": _pick(all, bucket, s * 2), "broadleaf": _pick(all, bucket, s * 2 + 1)})
	return {"squares": squares, "count": count}


## Деревья одной корзины (квадрат и вид) из общего буфера.
static func _pick(all: PackedFloat32Array, bucket: PackedByteArray, b: int) -> PackedFloat32Array:
	var cnt := bucket.count(b)
	var out := PackedFloat32Array()
	out.resize(cnt * FLOATS)
	var o := 0
	for t in bucket.size():
		if bucket[t] != b:
			continue
		var src := t * FLOATS
		for k in FLOATS:
			out[o + k] = all[src + k]
		o += FLOATS
	return out

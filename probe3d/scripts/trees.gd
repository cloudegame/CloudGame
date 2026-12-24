extends RefCounted
## Деревья из карточек листвы (#198): ствол с корой (фото CC0) и плоские «лапы»/«клоки» с прозрачностью
## из assets/foliage/ (собраны из атласов Poly Haven, см. tools/make_foliage_cards.py).
## Две детализации (LOD): близко — много карточек, далеко — мало. Лес режется на квадраты, у каждого свои
## MultiMesh для ближней и дальней детализации, переключение — по расстоянию до камеры (visibility range).
## Высота модели ≈ 1 (масштаб — в MultiMesh). Поверхность 0 — кора, 1 — листва.

const Photo := preload("res://scripts/photo.gd")

const CONIFER_HI := [9, 7]  # ярусов лап, лап в ярусе
const CONIFER_LO := [5, 4]
const BROAD_HI := 34  # клоков листвы в кроне
const BROAD_LO := 16
const GOLDEN := 2.39996  # поворот следующего яруса (золотой угол), чтобы лапы не стояли рядами
const LEAF_COLOR := Color(0.17, 0.25, 0.085)  # средний цвет листвы (линейный)
const NEEDLE_COLOR := Color(0.085, 0.14, 0.06)

static var _cards := {}
static var _shader: Shader


static func _card_tex(name: String) -> Texture2D:
	if not _cards.has(name):
		_cards[name] = Photo.card("res://assets/foliage/%s.png" % name)
	return _cards[name]


static func _material(part: int, tex_name: String, model_h: float, wind: float, leaf_col: Color) -> ShaderMaterial:
	if _shader == null:
		_shader = load("res://shaders/tree.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("part", part)
	m.set_shader_parameter("model_height", model_h)
	m.set_shader_parameter("wind_strength", wind)
	m.set_shader_parameter("leaf_color", Vector3(leaf_col.r, leaf_col.g, leaf_col.b))
	m.set_shader_parameter("bark_layer", Photo.LAYERS.find("pine_bark" if tex_name == "fir_card" else "bark_brown_02"))
	if part == 1:
		m.set_shader_parameter("leaf_tex", _card_tex(tex_name))
	else:
		Photo.apply(m)
	return m


## Кривой конус ствола: UV.x — вокруг, UV.y — вдоль (в метрах модели × 4).
static func _trunk(st: SurfaceTool, base: Vector3, top: Vector3, r0: float, r1: float, sides: int) -> void:
	var axis := (top - base)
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
static func _card(st: SurfaceTool, a: Vector3, dir: Vector3, across: Vector3, len: float, wid: float, nrm: Vector3) -> void:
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


## Посадить деревья одного вида: квадраты по chunk метров, в каждом — ближняя (до lod_dist) и дальняя детализация.
## kind: "conifer" | "broadleaf" | "bush". wind — сила качания. Возвращает число квадратов.
static func plant(
	parent: Node3D,
	kind: String,
	trs: Array[Transform3D],
	tints: PackedColorArray,
	chunk: float,
	lod_dist: float,
	wind: float,
	seed_value: int
) -> int:
	var tex := "fir_card" if kind == "conifer" else "broadleaf_card"
	var col := NEEDLE_COLOR if kind == "conifer" else LEAF_COLOR
	var meshes := []
	for hi in [true, false]:
		var mesh: ArrayMesh
		if kind == "conifer":
			mesh = conifer(seed_value, hi)
		else:
			mesh = broadleaf(seed_value, hi, kind == "bush")
		mesh.surface_set_material(0, _material(0, tex, 1.0, wind, col))
		mesh.surface_set_material(1, _material(1, tex, 1.0, wind, col))
		meshes.append(mesh)
	var groups := {}
	for i in trs.size():
		var o := trs[i].origin
		var key := Vector2i(floori(o.x / chunk), floori(o.z / chunk))
		if not groups.has(key):
			groups[key] = []
		groups[key].append(i)
	for key in groups:
		var ids: Array = groups[key]
		for lod in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = true
			mm.mesh = meshes[lod]
			mm.instance_count = ids.size()
			# узел — в центре квадрата (расстояние LOD считается от него), деревья — относительно него
			var c := Vector3((key.x + 0.5) * chunk, trs[ids[0]].origin.y, (key.y + 0.5) * chunk)
			for j in ids.size():
				var tr: Transform3D = trs[ids[j]]
				tr.origin -= c
				mm.set_instance_transform(j, tr)
				mm.set_instance_custom_data(j, tints[ids[j]])
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "%s_%d_%d_%s" % [kind, key.x, key.y, "hi" if lod == 0 else "lo"]
			mmi.multimesh = mm
			mmi.position = c
			# переключение по расстоянию до центра квадрата. Без полосы гистерезиса (margin): с ней квадраты,
			# попавшие в полосу на первом кадре, остаются невидимыми, пока камера не сдвинется.
			if lod == 0:
				mmi.visibility_range_end = lod_dist
			else:
				mmi.visibility_range_begin = lod_dist
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			parent.add_child(mmi)
	return groups.size()

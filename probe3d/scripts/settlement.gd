extends Node3D
## Поселение вблизи (ориентир — Manor Lords): хижины ранней эпохи (мазанки с соломой, сруб, землянка),
## утоптанная земля с лужами и колеями, высокая трава, грядки за плетнём, костёр с дымом,
## лес по краю, несколько жителей. Вечерний свет — в lighting.gd (EVENING). Масштаб — метры.

const Meshes := preload("res://scripts/meshes.gd")
const Tex := preload("res://scripts/tex.gd")

const GROUND_SIZE := 120.0
const GROUND_CELLS := 120
const MASK_RES := 256
const GRASS_SPACING := 0.27  # шаг посадки пучков травы
const GRASS_RADIUS := 52.0
const FOREST_RADIUS_MIN := 30.0
const FOREST_RADIUS_MAX := 58.0
const FOREST_TREES := 520
const BUSHES := 90
const CLEARING_DIR := 2.65  # направление поляны (рад, от +x к +z): к камере и к солнцу
const CLEARING_HALF := 1.0

## Постройки: вид, позиция (x, z), поворот (градусы), размер.
const BUILDINGS := [
	["round", Vector2(-9.0, -5.0), 20.0, 1.0],
	["round", Vector2(-2.0, -11.5), 70.0, 1.15],
	["round", Vector2(8.5, -8.0), 140.0, 0.95],
	["long", Vector2(10.0, 4.5), 105.0, 1.0],
	["round", Vector2(-10.5, 6.5), 300.0, 0.9],
	["pit", Vector2(1.5, 12.0), 0.0, 1.0],
	["long", Vector2(-19.0, -14.0), 35.0, 0.9],
]
## Огороды за плетнём: центр, размер, поворот.
const GARDENS := [
	[Vector2(-17.0, 2.0), Vector2(7.0, 5.0), 15.0],
	[Vector2(17.0, -6.0), Vector2(6.0, 8.0), 105.0],
]

var stats := {}
var noise_tex: Texture2D
var noise_normal: Texture2D
var rng := RandomNumberGenerator.new()
var mask: Image
var _height_noise := FastNoiseLite.new()
var _mats := {}


func build(seed_value: int) -> void:
	var t0 := Time.get_ticks_msec()
	rng.seed = seed_value * 977 + 11
	_height_noise.seed = seed_value + 3
	_height_noise.frequency = 0.03
	_height_noise.fractal_octaves = 3
	noise_tex = Tex.noise(seed_value, 512, 0.012, 5)
	noise_normal = Tex.noise_normal(seed_value + 5, 512, 0.03, 4, 5.0)
	_build_mask()
	_build_ground()
	for b in BUILDINGS:
		_build_building(b[0], b[1], deg_to_rad(b[2]), b[3])
	for g in GARDENS:
		_build_garden(g[0], g[1], deg_to_rad(g[2]))
	_build_fire(Vector2(0.5, -1.0))
	_build_props()
	_build_people()
	var t1 := Time.get_ticks_msec()
	_build_grass()
	stats["grass_ms"] = Time.get_ticks_msec() - t1
	_build_forest()
	_build_smoke(Vector3(0.5, ground_h(0.5, -1.0) + 0.6, -1.0), 1.0)
	# дымок из дымовых отверстий хижин
	_build_smoke(Vector3(-2.0, ground_h(-2.0, -11.5) + 5.1, -11.5), 0.5)
	_build_smoke(Vector3(10.0, ground_h(10.0, 4.5) + 4.6, 4.5), 0.45)
	stats["build_ms"] = Time.get_ticks_msec() - t0


func ground_h(x: float, z: float) -> float:
	var flat := smoothstep(16.0, 34.0, Vector2(x, z).length())  # поселение на ровной площадке
	return _height_noise.get_noise_2d(x, z) * lerpf(0.25, 1.6, flat) + flat * 0.8


func _mat(kind: int, tint := Color(1, 1, 1)) -> ShaderMaterial:
	var key := "%d_%s" % [kind, tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/props.gdshader")
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("noise_normal", noise_normal)
	_mats[key] = m
	return m


# --- маска земли ----------------------------------------------------------


func _to_px(p: Vector2) -> Vector2:
	return (p / GROUND_SIZE + Vector2(0.5, 0.5)) * MASK_RES


func _build_mask() -> void:
	mask = Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_RGBA8)
	mask.fill(Color(0, 0, 0, 0))
	var paths := [
		[Vector2(0, -1), Vector2(-40, 30)],
		[Vector2(0, -1), Vector2(45, 22)],
		[Vector2(0, -1), Vector2(-6, -45)],
	]
	var px_size := GROUND_SIZE / MASK_RES
	var dn := FastNoiseLite.new()
	dn.seed = 77
	dn.frequency = 0.08
	for y in MASK_RES:
		for x in MASK_RES:
			var p := (Vector2(x + 0.5, y + 0.5) / MASK_RES - Vector2(0.5, 0.5)) * GROUND_SIZE
			var r := 0.0
			var rut := 0.0
			# площадь вокруг костра и вытоптанные дворы у входов
			r = maxf(r, smoothstep(6.5, 3.0, p.distance_to(Vector2(0.5, -1.0))))
			for b in BUILDINGS:
				var bp: Vector2 = b[1]
				r = maxf(r, smoothstep(4.0 * b[3], 2.6 * b[3], p.distance_to(bp)) * 0.8)
			for seg in paths:
				var a: Vector2 = seg[0]
				var bb: Vector2 = seg[1]
				var ab := bb - a
				var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
				var c := a + ab * t
				var d := p.distance_to(c) + dn.get_noise_2d(p.x, p.y) * 0.8
				var width := lerpf(1.6, 0.9, t)
				r = maxf(r, smoothstep(width + 0.8, width - 0.4, d) * lerpf(1.0, 0.6, t))
				# две колеи по краям тропы
				rut = maxf(rut, smoothstep(0.35, 0.05, absf(d - width * 0.55)) * (1.0 - t * 0.6))
			var garden := 0.0
			for g in GARDENS:
				var local: Vector2 = (p - g[0]).rotated(-deg_to_rad(g[2]))
				var half: Vector2 = g[1] * 0.5 - Vector2(0.6, 0.6)
				if absf(local.x) < half.x and absf(local.y) < half.y:
					garden = 1.0
			# лужи в низинах утоптанной земли
			var puddle := 0.0
			if r > 0.4:
				var pn := dn.get_noise_2d(p.x * 2.3 + 40.0, p.y * 2.3)
				puddle = smoothstep(0.35, 0.65, pn) * smoothstep(0.4, 0.9, r)
			mask.set_pixel(x, y, Color(r, garden, puddle, rut))
	stats["mask_px"] = px_size


func _mask_at(x: float, z: float) -> Color:
	var p := _to_px(Vector2(x, z))
	return mask.get_pixel(clampi(int(p.x), 0, MASK_RES - 1), clampi(int(p.y), 0, MASK_RES - 1))


# --- земля ----------------------------------------------------------------


func _build_ground() -> void:
	var n := GROUND_CELLS + 1
	var step := GROUND_SIZE / GROUND_CELLS
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	for j in n:
		for i in n:
			var x := -GROUND_SIZE * 0.5 + i * step
			var z := -GROUND_SIZE * 0.5 + j * step
			var h := ground_h(x, z)
			# лужи чуть ниже
			var m := _mask_at(x, z)
			h -= m.b * 0.06
			verts.append(Vector3(x, h, z))
			var hx := ground_h(x + 0.5, z) - ground_h(x - 0.5, z)
			var hz := ground_h(x, z + 0.5) - ground_h(x, z - 0.5)
			norms.append(Vector3(-hx, 1.0, -hz).normalized())
			uvs.append(Vector2(float(i) / GROUND_CELLS, float(j) / GROUND_CELLS))
	var ind := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			ind.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = mesh
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/ground.gdshader")
	mat.set_shader_parameter("mask_tex", ImageTexture.create_from_image(mask))
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("noise_normal", noise_normal)
	mat.set_shader_parameter("ground_size", GROUND_SIZE)
	mi.material_override = mat
	add_child(mi)
	# дальний фон за краем — простая плоскость травяного цвета (скрыта дымкой)
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	far.mesh = pm
	far.position = Vector3(0, -2.5, 0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.17, 0.22, 0.09)
	fm.roughness = 1.0
	far.material_override = fm
	add_child(far)


# --- простая геометрия с UV ------------------------------------------------


## Цилиндр/конус вдоль Y: UV.x — по окружности (метры), UV.y — 0 внизу, 1 наверху.
static func _ring(st: SurfaceTool, base: Vector3, r0: float, r1: float, h: float, sides: int, wobble := 0.0, seed_value := 0, a0 := 0.0, a1 := TAU) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var jit := PackedFloat32Array()
	for s in sides + 1:
		jit.append(1.0 + rng.randf_range(-wobble, wobble))
	jit[sides] = jit[0] if is_equal_approx(a1 - a0, TAU) else jit[sides]
	var circ := (a1 - a0) * maxf(r0, r1)
	for s in sides:
		var t0 := float(s) / sides
		var t1 := float(s + 1) / sides
		var ang0 := lerpf(a0, a1, t0)
		var ang1 := lerpf(a0, a1, t1)
		var d0 := Vector3(cos(ang0), 0, sin(ang0))
		var d1 := Vector3(cos(ang1), 0, sin(ang1))
		var b0 := base + d0 * r0 * jit[s]
		var b1 := base + d1 * r0 * jit[s + 1]
		var u0 := base + Vector3(0, h, 0) + d0 * r1 * jit[s]
		var u1 := base + Vector3(0, h, 0) + d1 * r1 * jit[s + 1]
		var slope := (r0 - r1) / h
		var n0 := (d0 + Vector3(0, slope, 0)).normalized()
		var n1 := (d1 + Vector3(0, slope, 0)).normalized()
		var verts := [[b0, n0, Vector2(t0 * circ, 0)], [u0, n0, Vector2(t0 * circ, 1)], [b1, n1, Vector2(t1 * circ, 0)], [b1, n1, Vector2(t1 * circ, 0)], [u0, n0, Vector2(t0 * circ, 1)], [u1, n1, Vector2(t1 * circ, 1)]]
		# порядок вершин: снаружи — по часовой (лицевая сторона в Godot)
		for v in [verts[0], verts[2], verts[1], verts[3], verts[5], verts[4]]:
			st.set_normal(v[1])
			st.set_uv(v[2])
			st.add_vertex(v[0])


## Купол (холм землянки, стог): кольца по профилю четверти круга, неровность края общая для всех колец.
static func _dome(st: SurfaceTool, base: Vector3, r: float, h: float, rings: int, sides: int, wobble: float, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var jit := PackedFloat32Array()
	for s in sides:
		jit.append(1.0 + rng.randf_range(-wobble, wobble))
	for k in rings:
		var a0 := PI * 0.5 * k / rings
		var a1 := PI * 0.5 * (k + 1) / rings
		var ra := r * cos(a0)
		var rb := r * cos(a1)
		var ya := h * sin(a0)
		var yb := h * sin(a1)
		for s in sides:
			var s1 := (s + 1) % sides
			var t0 := TAU * s / sides
			var t1 := TAU * (s + 1) / sides
			var d0 := Vector3(cos(t0), 0, sin(t0))
			var d1 := Vector3(cos(t1), 0, sin(t1))
			var p00 := base + d0 * ra * jit[s] + Vector3(0, ya, 0)
			var p10 := base + d1 * ra * jit[s1] + Vector3(0, ya, 0)
			var p01 := base + d0 * rb * jit[s] + Vector3(0, yb, 0)
			var p11 := base + d1 * rb * jit[s1] + Vector3(0, yb, 0)
			var n00 := (d0 * cos(a0) * h + Vector3(0, sin(a0) * r, 0)).normalized()
			var n10 := (d1 * cos(a0) * h + Vector3(0, sin(a0) * r, 0)).normalized()
			var n01 := (d0 * cos(a1) * h + Vector3(0, sin(a1) * r, 0)).normalized()
			var n11 := (d1 * cos(a1) * h + Vector3(0, sin(a1) * r, 0)).normalized()
			var uv_x0 := t0 * r
			var uv_x1 := t1 * r
			var v := [[p00, n00, Vector2(uv_x0, float(k) / rings)], [p10, n10, Vector2(uv_x1, float(k) / rings)], [p01, n01, Vector2(uv_x0, float(k + 1) / rings)], [p11, n11, Vector2(uv_x1, float(k + 1) / rings)]]
			for i in [0, 1, 2, 1, 3, 2]:
				st.set_normal(v[i][1])
				st.set_uv(v[i][2])
				st.add_vertex(v[i][0])


## Плоский четырёхугольник a-b-c-d (по часовой, если смотреть с лицевой стороны), UV — в метрах.
static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv_scale := Vector2(1, 1)) -> void:
	var nrm := (c - a).cross(b - a).normalized()
	var w := a.distance_to(b)
	var h := a.distance_to(d)
	var pts := [[a, Vector2(0, 0)], [b, Vector2(w, 0)], [c, Vector2(w, h)], [d, Vector2(0, h)]]
	for i in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_uv(pts[i][1] * uv_scale)
		st.add_vertex(pts[i][0])


static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, uv_scale := Vector2(1, 1)) -> void:
	var p := [
		Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)
	]
	_quad(st, p[0], p[1], p[5], p[4], uv_scale)  # -z: снизу вверх, нормаль наружу
	_quad(st, p[2], p[3], p[7], p[6], uv_scale)
	_quad(st, p[3], p[0], p[4], p[7], uv_scale)
	_quad(st, p[1], p[2], p[6], p[5], uv_scale)
	_quad(st, p[4], p[5], p[6], p[7], uv_scale)


func _add_mesh(st: SurfaceTool, mat: Material, parent: Node3D, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


# --- постройки ------------------------------------------------------------


func _build_building(kind: String, pos: Vector2, yaw: float, size: float) -> void:
	var node := Node3D.new()
	node.name = "%s_%d_%d" % [kind, int(pos.x), int(pos.y)]
	node.position = Vector3(pos.x, ground_h(pos.x, pos.y) - 0.08, pos.y)
	node.rotation.y = yaw
	node.scale = Vector3(size, size, size)
	add_child(node)
	match kind:
		"round":
			_round_house(node)
		"long":
			_long_house(node)
		"pit":
			_pit_house(node)


## Круглая мазанка с конической соломенной крышей.
func _round_house(node: Node3D) -> void:
	var r := 2.6
	var wall_h := 1.75
	var door := 0.55  # половина угла проёма двери (рад)
	var st := _new_st()
	# стена с проёмом двери (дверь смотрит в +x локально)
	_ring(st, Vector3.ZERO, r, r * 0.98, wall_h, 26, 0.02, 3, door, TAU - door)
	_add_mesh(st, _mat(0), node)
	# тёмный проём и косяки
	var st2 := _new_st()
	var dx := r * cos(door) - 0.05
	var dz := r * sin(door)
	_quad(st2, Vector3(dx, 0, -dz), Vector3(dx, 0, dz), Vector3(dx, wall_h, dz), Vector3(dx, wall_h, -dz))
	_add_mesh(st2, _mat(3, Color(0.25, 0.2, 0.16)), node, false)
	var st3 := _new_st()
	_box(st3, Vector3(dx - 0.1, 0, -dz - 0.12), Vector3(dx + 0.12, wall_h + 0.1, -dz + 0.05))
	_box(st3, Vector3(dx - 0.1, 0, dz - 0.05), Vector3(dx + 0.12, wall_h + 0.1, dz + 0.12))
	_box(st3, Vector3(dx - 0.1, wall_h - 0.05, -dz - 0.15), Vector3(dx + 0.14, wall_h + 0.12, dz + 0.15))
	_add_mesh(st3, _mat(2, Color(0.8, 0.75, 0.7)), node)
	# крыша: два яруса конуса с неровным краем, наверху — пучок
	var st4 := _new_st()
	_ring(st4, Vector3(0, wall_h - 0.35, 0), r + 0.75, 0.55, 2.6, 30, 0.05, 7)
	_ring(st4, Vector3(0, wall_h + 2.2, 0), 0.62, 0.0, 0.7, 14, 0.08, 9)
	_add_mesh(st4, _mat(1), node)


## Сруб с двускатной соломенной крышей.
func _long_house(node: Node3D) -> void:
	var hw := 2.0  # полуширина
	var hl := 3.4  # полудлина
	var wh := 1.9
	var ridge := 4.3
	var o := 0.6  # свес
	var st := _new_st()
	_box(st, Vector3(-hl, 0, -hw), Vector3(hl, wh, hw), Vector2(1.0 / 2.0, 1.0 / 1.9))
	_add_mesh(st, _mat(2), node)
	# фронтоны из досок
	var stg := _new_st()
	for sgn in [-1.0, 1.0]:
		var x: float = hl * sgn
		var a := Vector3(x, wh, -hw * sgn)
		var b := Vector3(x, wh, hw * sgn)
		var c := Vector3(x, ridge - 0.2, 0)
		var nrm := Vector3(sgn, 0, 0)
		for v in [[a, Vector2(0, 0)], [b, Vector2(1, 0)], [c, Vector2(0.5, 1)]]:
			stg.set_normal(nrm)
			stg.set_uv(v[1])
			stg.add_vertex(v[0])
	_add_mesh(stg, _mat(3, Color(0.9, 0.85, 0.8)), node)
	# скаты крыши (UV.y: 0 у края, 1 у конька)
	var st_r := _new_st()
	for sgn in [-1.0, 1.0]:
		var e0 := Vector3(-hl - o, wh - 0.35, (hw + o) * sgn)
		var e1 := Vector3(hl + o, wh - 0.35, (hw + o) * sgn)
		var r0 := Vector3(-hl - o, ridge, 0)
		var r1 := Vector3(hl + o, ridge, 0)
		var nrm := (Vector3(0, hw + o, 0) + Vector3(0, 0, (ridge - wh + 0.35) * sgn)).normalized()
		var verts := [[e0, Vector2(0, 0)], [e1, Vector2(hl * 2.0, 0)], [r1, Vector2(hl * 2.0, 1)], [r0, Vector2(0, 1)]]
		var order := [0, 2, 1, 0, 3, 2] if sgn > 0 else [0, 1, 2, 0, 2, 3]
		for i in order:
			st_r.set_normal(nrm)
			st_r.set_uv(verts[i][1])
			st_r.add_vertex(verts[i][0])
	_add_mesh(st_r, _mat(1), node)
	# конёк
	var stk := _new_st()
	_box(stk, Vector3(-hl - o, ridge - 0.12, -0.16), Vector3(hl + o, ridge + 0.1, 0.16))
	_add_mesh(stk, _mat(1, Color(0.8, 0.75, 0.7)), node)
	# дверь
	var std := _new_st()
	_box(std, Vector3(hl - 0.02, 0, -0.5), Vector3(hl + 0.06, 1.5, 0.5))
	_add_mesh(std, _mat(3, Color(0.6, 0.5, 0.45)), node)


## Землянка: низкий холм дёрна с входом из жердей.
func _pit_house(node: Node3D) -> void:
	var st := _new_st()
	_dome(st, Vector3(0, -0.15, 0), 3.0, 1.35, 6, 24, 0.07, 4)
	_add_mesh(st, _mat(4), node)
	var ste := _new_st()
	_box(ste, Vector3(2.0, 0, -0.55), Vector3(3.2, 0.12, 0.55))
	_box(ste, Vector3(2.6, 0, -0.62), Vector3(2.75, 1.15, -0.48))
	_box(ste, Vector3(2.6, 0, 0.48), Vector3(2.75, 1.15, 0.62))
	_box(ste, Vector3(2.0, 1.05, -0.7), Vector3(2.8, 1.2, 0.7))
	_add_mesh(ste, _mat(2, Color(0.85, 0.8, 0.75)), node)


func _build_garden(center: Vector2, size: Vector2, yaw: float) -> void:
	var node := Node3D.new()
	node.position = Vector3(center.x, ground_h(center.x, center.y), center.y)
	node.rotation.y = -yaw
	add_child(node)
	# плетень по периметру с проходом
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var corners := [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]
	var st_band := _new_st()
	var st_posts := _new_st()
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		if i == 3:
			b = a.lerp(b, 0.7)  # проход
		var dir := (b - a).normalized()
		var side := Vector2(-dir.y, dir.x) * 0.05
		var seg_len := a.distance_to(b)
		var y0 := 0.12
		var y1 := 0.95
		var pa := Vector3(a.x, 0, a.y)
		var pb := Vector3(b.x, 0, b.y)
		var s3 := Vector3(side.x, 0, side.y)
		_quad(st_band, pa + s3 + Vector3(0, y0, 0), pb + s3 + Vector3(0, y0, 0), pb + s3 + Vector3(0, y1, 0), pa + s3 + Vector3(0, y1, 0), Vector2(1.0, 1.0 / (y1 - y0)))
		_quad(st_band, pb - s3 + Vector3(0, y0, 0), pa - s3 + Vector3(0, y0, 0), pa - s3 + Vector3(0, y1, 0), pb - s3 + Vector3(0, y1, 0), Vector2(1.0, 1.0 / (y1 - y0)))
		var posts := int(seg_len / 0.9) + 1
		for k in posts + 1:
			var p := a.lerp(b, float(k) / posts)
			_ring(st_posts, Vector3(p.x, 0, p.y), 0.05, 0.04, 1.15, 5)
	_add_mesh(st_band, _mat(6), node)
	_add_mesh(st_posts, _mat(2, Color(0.8, 0.75, 0.7)), node)
	# зелень на грядках рядами
	var st_g := _new_st()
	var rows := int(size.x / 0.7)
	for r in rows:
		var x := -hx + 0.8 + r * 0.7
		if x > hx - 0.8:
			break
		var z := -hz + 0.8
		while z < hz - 0.8:
			var s := rng.randf_range(0.12, 0.2)
			_ring(st_g, Vector3(x + rng.randf_range(-0.05, 0.05), 0, z), s, 0.02, s * 1.6, 5, 0.2, rng.randi())
			z += rng.randf_range(0.35, 0.5)
	_add_mesh(st_g, _mat(8, Color(0.24, 0.36, 0.12)), node, false)


# --- костёр, дым, предметы, люди --------------------------------------------


func _build_fire(pos: Vector2) -> void:
	var base := Vector3(pos.x, ground_h(pos.x, pos.y), pos.y)
	var node := Node3D.new()
	node.position = base
	add_child(node)
	var st := _new_st()
	for i in 10:
		var a := TAU * i / 10.0
		var p := Vector3(cos(a), 0, sin(a)) * 0.75
		var s := rng.randf_range(0.14, 0.22)
		_ring(st, p - Vector3(0, 0.05, 0), s, s * 0.5, s * 1.1, 6, 0.2, i)
	_add_mesh(st, _mat(5), node)
	var stl := _new_st()
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		var d := Vector3(cos(a), 0, sin(a))
		var tr := Transform3D(Basis(Vector3(-d.z, 0, d.x), 0.9), Vector3.ZERO)
		var lst := _new_st()
		_ring(lst, Vector3(0, -0.4, 0), 0.07, 0.06, 0.85, 6)
		var m := lst.commit()
		stl.append_from(m, 0, tr.translated(d * 0.25 + Vector3(0, 0.2, 0)))
	_add_mesh(stl, _mat(2, Color(0.5, 0.42, 0.38)), node)
	var shader: Shader = load("res://shaders/flame.gdshader")
	for i in 3:
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		f.mesh = q
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("noise_tex", noise_tex)
		m.set_shader_parameter("seed", i * 0.37)
		f.material_override = m
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = Vector3(rng.randf_range(-0.12, 0.12), 0.45 + i * 0.05, rng.randf_range(-0.12, 0.12))
		f.scale = Vector3(0.75 - i * 0.12, 1.0 - i * 0.12, 1.0)
		node.add_child(f)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.28)
	light.light_energy = 2.5
	light.omni_range = 9.0
	light.omni_attenuation = 1.6
	light.shadow_enabled = true
	light.position = Vector3(0, 0.9, 0)
	node.add_child(light)


func _smoke_texture() -> ImageTexture:
	var size := 64
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var fn := FastNoiseLite.new()
	fn.seed = 9
	fn.frequency = 0.08
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) / size * 2.0 - Vector2.ONE
			var a := clampf(1.0 - p.length(), 0.0, 1.0)
			a = a * a * (0.6 + 0.4 * (fn.get_noise_2d(x, y) * 0.5 + 0.5))
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _build_smoke(pos: Vector3, amount: float) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = int(40 * amount) + 8
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 8.0
	p.gravity = Vector3(0.35, 0.28, 0.12)  # дым сносит ветром
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 0.9
	p.damping_min = 0.05
	p.damping_max = 0.1
	p.angle_min = 0.0
	p.angle_max = 360.0
	p.scale_amount_min = 0.6 * amount + 0.2
	p.scale_amount_max = 1.0 * amount + 0.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.55, 0.52, 0.5, 0.0))
	grad.add_point(0.08, Color(0.5, 0.48, 0.46, 0.5))
	grad.set_color(grad.get_point_count() - 1, Color(0.7, 0.68, 0.66, 0.0))
	p.color_ramp = grad
	if "use_fixed_seed" in p:
		p.set("use_fixed_seed", true)
		p.set("seed", 1234)
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _smoke_texture()
	m.roughness = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func _build_props() -> void:
	# поленница у сруба
	var st := _new_st()
	var base := Vector3(13.6, ground_h(13.6, 1.0), 1.0)
	for row in 4:
		for k in 9 - row:
			var c := base + Vector3(0, 0.13 + row * 0.22, -1.0 + k * 0.23 + row * 0.11)
			var lst := _new_st()
			_ring(lst, Vector3(0, -0.5, 0), 0.11, 0.11, 1.0, 7, 0.05, k + row * 9)
			st.append_from(lst.commit(), 0, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), c))
	_add_mesh(st, _mat(2, Color(0.9, 0.8, 0.7)), self)
	# стога сена
	for pos in [Vector2(-21.0, 8.0), Vector2(-23.5, 5.5), Vector2(19.5, 10.0)]:
		var s := _new_st()
		_ring(s, Vector3.ZERO, 1.1, 1.2, 0.9, 16, 0.05, int(pos.x))
		_ring(s, Vector3(0, 0.9, 0), 1.2, 0.0, 1.5, 16, 0.07, int(pos.y))
		var mi := _add_mesh(s, _mat(1, Color(1.05, 1.0, 0.9)), self)
		mi.position = Vector3(pos.x, ground_h(pos.x, pos.y) - 0.05, pos.y)
	# сушилка для шкур: две жерди и перекладина, шкура
	var sr := _new_st()
	var rp := Vector3(-4.5, ground_h(-4.5, 4.0), 4.0)
	_box(sr, rp + Vector3(-1.2, 0, -0.05), rp + Vector3(-1.1, 1.7, 0.05))
	_box(sr, rp + Vector3(1.1, 0, -0.05), rp + Vector3(1.2, 1.7, 0.05))
	_box(sr, rp + Vector3(-1.3, 1.6, -0.05), rp + Vector3(1.3, 1.7, 0.05))
	_add_mesh(sr, _mat(2, Color(0.7, 0.62, 0.55)), self)
	var hide := _new_st()
	_quad(hide, rp + Vector3(-0.8, 0.6, 0.06), rp + Vector3(0.8, 0.6, 0.06), rp + Vector3(0.85, 1.6, 0.06), rp + Vector3(-0.85, 1.6, 0.06))
	_quad(hide, rp + Vector3(0.8, 0.6, 0.04), rp + Vector3(-0.8, 0.6, 0.04), rp + Vector3(-0.85, 1.6, 0.04), rp + Vector3(0.85, 1.6, 0.04))
	_add_mesh(hide, _mat(7, Color(0.55, 0.40, 0.27)), self)
	# горшки у мазанок
	var sp := _new_st()
	for i in 6:
		var a := rng.randf() * TAU
		var p := Vector2(-9.0, -5.0) + Vector2(cos(a), sin(a)) * rng.randf_range(3.0, 3.6)
		var c := Vector3(p.x, ground_h(p.x, p.y), p.y)
		var s := rng.randf_range(0.18, 0.3)
		_ring(sp, c, s * 0.7, s, s * 0.9, 9)
		_ring(sp, c + Vector3(0, s * 0.9, 0), s, s * 0.55, s * 0.6, 9)
	_add_mesh(sp, _mat(0, Color(0.85, 0.6, 0.45)), self)
	# валуны
	var sb := _new_st()
	for i in 14:
		var a := rng.randf() * TAU
		var r := rng.randf_range(14.0, 30.0)
		var p := Vector2(cos(a), sin(a)) * r
		var s := rng.randf_range(0.25, 0.8)
		_ring(sb, Vector3(p.x, ground_h(p.x, p.y) - s * 0.3, p.y), s, s * 0.35, s * 0.9, 8, 0.25, i)
	_add_mesh(sb, _mat(5), self)


## Жители: простые фигуры (тело, голова, руки) в домотканой одежде — пока заглушки.
func _build_people() -> void:
	var cloth := [Color(0.45, 0.36, 0.26), Color(0.52, 0.47, 0.38), Color(0.36, 0.33, 0.28), Color(0.50, 0.30, 0.22), Color(0.40, 0.42, 0.34)]
	var spots := [
		[Vector2(-1.6, -0.2), 0.0], [Vector2(2.0, -2.6), 2.0], [Vector2(1.6, 0.8), 3.6], [Vector2(-6.5, -2.5), 1.0],
		[Vector2(6.0, 2.0), 4.2], [Vector2(-15.0, 1.5), 0.5], [Vector2(-4.0, 5.5), 2.2]
	]
	for i in spots.size():
		var p: Vector2 = spots[i][0]
		var node := Node3D.new()
		node.position = Vector3(p.x, ground_h(p.x, p.y), p.y)
		node.rotation.y = spots[i][1]
		var s := rng.randf_range(0.9, 1.05)
		node.scale = Vector3(s, s, s)
		add_child(node)
		var body := _new_st()
		_ring(body, Vector3.ZERO, 0.26, 0.2, 0.75, 10, 0.03, i)  # рубаха до колен
		_ring(body, Vector3(0, 0.75, 0), 0.2, 0.17, 0.62, 10, 0.02, i + 1)
		_ring(body, Vector3(0, 1.37, 0), 0.17, 0.06, 0.08, 10)
		_add_mesh(body, _mat(7, cloth[i % cloth.size()]), node)
		var head := _new_st()
		_ring(head, Vector3(0, 1.45, 0), 0.09, 0.12, 0.1, 10)
		_ring(head, Vector3(0, 1.55, 0), 0.12, 0.1, 0.1, 10)
		_ring(head, Vector3(0, 1.65, 0), 0.1, 0.0, 0.08, 10)
		_add_mesh(head, _mat(8, Color(0.72, 0.52, 0.40)), node)
		var hair := _new_st()
		_ring(hair, Vector3(0, 1.62, 0), 0.115, 0.0, 0.13, 10)
		_add_mesh(hair, _mat(8, Color(0.25, 0.18, 0.12)), node)
		var arms := _new_st()
		for sgn in [-1.0, 1.0]:
			_box(arms, Vector3(-0.05, 0.75, 0.2 * sgn - 0.05), Vector3(0.05, 1.32, 0.2 * sgn + 0.05))
		_add_mesh(arms, _mat(7, cloth[(i + 2) % cloth.size()].darkened(0.1)), node)


# --- трава и лес ----------------------------------------------------------


func _grass_tuft_mesh(blades: int, height: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for b in blades:
		var a := r.randf() * TAU
		var off := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.0, 0.12)
		var lean := Vector3(cos(a), 0, sin(a)) * r.randf_range(0.08, 0.25)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.032
		var h := height * r.randf_range(0.6, 1.1)
		var mid := off + lean * 0.4 + Vector3(0, h * 0.55, 0)
		var tip := off + lean + Vector3(0, h, 0)
		var n := Vector3(cos(a), 0.4, sin(a)).normalized()
		var v := [
			[off - side, Vector2(0, 0)], [off + side, Vector2(1, 0)],
			[mid - side * 0.6, Vector2(0, 0.55)], [mid + side * 0.6, Vector2(1, 0.55)], [tip, Vector2(0.5, 1.0)]
		]
		for i in [0, 2, 1, 1, 2, 3, 2, 4, 3]:
			st.set_normal(n)
			st.set_uv(v[i][1])
			st.add_vertex(v[i][0])
	return st.commit()


func _build_grass() -> void:
	var trs: Array[Transform3D] = []
	var custom := PackedColorArray()
	var dry_noise := FastNoiseLite.new()
	dry_noise.seed = 21
	dry_noise.frequency = 0.05
	var z := -GRASS_RADIUS
	while z < GRASS_RADIUS:
		var x := -GRASS_RADIUS
		while x < GRASS_RADIUS:
			var px := x + rng.randf_range(-0.5, 0.5) * GRASS_SPACING
			var pz := z + rng.randf_range(-0.5, 0.5) * GRASS_SPACING
			x += GRASS_SPACING
			if px * px + pz * pz > GRASS_RADIUS * GRASS_RADIUS:
				continue
			var m := _mask_at(px, pz)
			var bare := maxf(m.r * 1.3, m.g * 2.0) + m.b
			if rng.randf() < bare:
				continue
			# пучки выше и гуще вдали от жилья
			var tall := smoothstep(8.0, 22.0, Vector2(px, pz).length())
			var s := rng.randf_range(0.6, 1.0) * lerpf(0.55, 1.25, tall) * (1.0 - m.r * 0.5)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.2), s))
			trs.append(Transform3D(basis, Vector3(px, ground_h(px, pz) - 0.02, pz)))
			var dry := clampf(dry_noise.get_noise_2d(px, pz) * 0.6 + 0.35, 0.0, 1.0)
			custom.append(Color(dry, rng.randf(), rng.randf()))
		z += GRASS_SPACING
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _grass_tuft_mesh(10, 0.55)
	mm.instance_count = trs.size()
	for i in trs.size():
		mm.set_instance_transform(i, trs[i])
		mm.set_instance_custom_data(i, custom[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass"
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/grass.gdshader")
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	stats["grass_tufts"] = trs.size()


func _build_forest() -> void:
	var con: Array[Transform3D] = []
	var con_t := PackedColorArray()
	var brd: Array[Transform3D] = []
	var brd_t := PackedColorArray()
	var bush: Array[Transform3D] = []
	var bush_t := PackedColorArray()
	var tries := 0
	while con.size() + brd.size() < FOREST_TREES and tries < FOREST_TREES * 6:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(FOREST_RADIUS_MIN, FOREST_RADIUS_MAX)
		# опушка неровная: лес ближе подходит с севера и востока
		r += sin(a * 3.0 + 1.0) * 5.0 - cos(a) * 4.0
		var p := Vector2(cos(a), sin(a)) * r
		if _mask_at(p.x, p.y).r > 0.3:
			continue
		# поляна со стороны камеры (юго-запад), чтобы лес не заслонял поселение
		if absf(angle_difference(a, CLEARING_DIR)) < CLEARING_HALF and r < FOREST_RADIUS_MAX + 6.0:
			continue
		var h := rng.randf_range(9.0, 15.0) * lerpf(0.7, 1.0, smoothstep(FOREST_RADIUS_MIN, FOREST_RADIUS_MIN + 8.0, r))
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(h, h, h) * Vector3(rng.randf_range(0.85, 1.15), 1.0, rng.randf_range(0.85, 1.15)))
		var tr := Transform3D(basis, Vector3(p.x, ground_h(p.x, p.y) - 0.1, p.y))
		var tint := Color(0.5 + rng.randf_range(-0.06, 0.06), 0.5 + rng.randf_range(-0.05, 0.05), 0.5 + rng.randf_range(-0.05, 0.03))
		if rng.randf() < 0.45:
			con.append(tr)
			con_t.append(tint)
		else:
			if rng.randf() < 0.07:
				tint = Color(0.66, 0.55, 0.34)
			brd.append(tr)
			brd_t.append(tint)
	# кусты по опушке и у плетней
	for i in BUSHES:
		var a := rng.randf() * TAU
		var r := rng.randf_range(18.0, FOREST_RADIUS_MIN + 2.0)
		var p := Vector2(cos(a), sin(a)) * r
		if _mask_at(p.x, p.y).r > 0.2:
			continue
		var s := rng.randf_range(1.6, 2.8)
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s, s * 1.3))
		bush.append(Transform3D(basis, Vector3(p.x, ground_h(p.x, p.y) - 0.45 * s, p.y)))
		bush_t.append(Color(0.5 + rng.randf_range(-0.05, 0.05), 0.48 + rng.randf_range(-0.04, 0.06), 0.5))
	_add_mm("Conifers", Meshes.conifer_mesh(11, 6, 10), con, con_t, 1.2)
	_add_mm("Broadleaf", Meshes.broadleaf_mesh(12, 7, 6, 10), brd, brd_t, 1.0)
	_add_mm("Bushes", Meshes.broadleaf_mesh(13, 4, 5, 9), bush, bush_t, 1.0)
	stats["trees"] = con.size() + brd.size()


func _add_mm(node_name: String, mesh: Mesh, trs: Array[Transform3D], tints: PackedColorArray, model_h: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = trs.size()
	for i in trs.size():
		mm.set_instance_transform(i, trs[i])
		mm.set_instance_custom_data(i, tints[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	mat.set_shader_parameter("model_height", model_h)
	mat.set_shader_parameter("wind_strength", 0.01)
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("leaf_detail", 1.0)
	mmi.material_override = mat
	add_child(mmi)

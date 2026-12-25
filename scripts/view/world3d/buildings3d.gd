extends RefCounted
## Постройки вблизи (#230; перенесено из пробы 3D, probe3d/scripts/settlement.gd после #220): мазанка
## и плетёная хижина на глиняном цоколе с соломенной конической крышей, сруб с двускатной кровлей, землянка,
## шалаш из жердей под корой и лапником, амбар на столбах. Крыши с толщиной, провисом между стропилами и
## буграми снопов; материалы — buildings.gdshader (виды 0–10, фото CC0 — Photo.build_arrays()).
##
## Вид постройки — по эпохе общины (kinds_for): ранние — землянка и шалаш; земледельцы — мазанки, плетёные
## хижины и амбары; позже — и срубы. Ночью (night = true до add) дверные проёмы светятся очагом изнутри.
##
## Постройки складываются в части по материалу: одна часть (ArrayMesh) на материал на всё поселение —
## мало вызовов отрисовки. Размеры — в метрах пробы (дом ≈ 5 м); масштаб и место задаёт transform в add().
## Только отображение. Подключение к сцене поселения вблизи — scripts/view/world3d (см. PR #230).

const SHADER := preload("res://assets/shaders/world3d/buildings.gdshader")
const Photo = preload("res://scripts/view/world3d/photo.gd")

const ROUND := "round"
const WATTLE := "wattle"
const LONG := "long"
const PIT := "pit"
const SHELTER := "shelter"
const GRANARY := "granary"
const ALL := [ROUND, WATTLE, LONG, PIT, SHELTER, GRANARY]
## Эпохи, когда уже строят срубы (после земледельцев).
const LATE_ERAS := ["chiefdom", "early_state", "state", "copper", "bronze"]
## Крыши (#220): провис между стропилами, неровность снопов, толщина свеса.
const ROOF_SAG := 0.12
const ROOF_LUMPS := 0.06
const ROOF_THICK := 0.28
## Виды материалов (kind в buildings.gdshader).
const M_CLAY := 0
const M_THATCH := 1
const M_LOGS := 2
const M_PLANKS := 3
const M_SOD := 4
const M_STONE := 5
const M_WATTLE := 6
const M_BARK := 9
const M_FIRE := 10
const FIRE_TINT := Color(1.0, 0.5, 0.2)

static var _mats := {}

var night := false  # ночь: проёмы светятся (задать до add)
var parts := {}  # "вид|цвет" → {"kind": int, "tint": Color, "st": SurfaceTool}
var _lump := FastNoiseLite.new()


func _init(seed_value := 1) -> void:
	_lump.seed = seed_value + 17
	_lump.frequency = 1.3
	_lump.fractal_octaves = 2


## Виды построек общины по эпохе: era — эпоха (Community.era), settled — осела (земледельцы).
static func kinds_for(era: String, settled: bool) -> Array:
	if not settled:
		return [PIT, SHELTER] if era != "clan" else [SHELTER, SHELTER, PIT]
	if era in LATE_ERAS:
		return [ROUND, WATTLE, LONG, LONG, GRANARY]
	return [ROUND, WATTLE, ROUND, GRANARY]


## Поставить постройку вида kind; xf — место, поворот и масштаб; seed_i — неровности (постоянный у дома).
func add(kind: String, xf: Transform3D, seed_i: int) -> void:
	match kind:
		ROUND:
			_round_house(xf, seed_i, false)
		WATTLE:
			_round_house(xf, seed_i, true)
		LONG:
			_long_house(xf)
		PIT:
			_pit_house(xf, seed_i)
		SHELTER:
			_shelter(xf, seed_i)
		GRANARY:
			_granary(xf, seed_i)
		_:
			push_error("buildings3d: нет постройки %s" % kind)


## Части: [{"mesh": ArrayMesh, "kind": int, "tint": Color}] — по одной на материал.
func meshes() -> Array:
	var res: Array = []
	for key in parts:
		var p: Dictionary = parts[key]
		var st: SurfaceTool = p.st
		res.append({"mesh": st.commit(), "kind": p.kind, "tint": p.tint})
	return res


## Треугольников во всех частях.
func triangles() -> int:
	var n := 0
	for p in meshes():
		var m: ArrayMesh = p.mesh
		for s in m.get_surface_count():
			n += m.surface_get_array_len(s) / 3
	return n


## Материал вида kind с оттенком tint (общий для всех поселений).
static func material(kind: int, tint: Color, noise: Texture2D) -> ShaderMaterial:
	var key := "%d_%s" % [kind, tint.to_html()]
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("noise_tex", noise)
	var arrays := Photo.build_arrays()
	m.set_shader_parameter("bld_albedo", arrays[0])
	m.set_shader_parameter("bld_normal", arrays[1])
	_mats[key] = m
	return m


## Забыть материалы (тесты).
static func clear_cache() -> void:
	_mats.clear()


## Часть материала kind/tint: сюда дописывается геометрия.
func _part(kind: int, tint := Color(1, 1, 1)) -> SurfaceTool:
	var key := "%d|%s" % [kind, tint.to_html()]
	if not parts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		parts[key] = {"kind": kind, "tint": tint, "st": st}
	return parts[key].st


static func _new_st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


## Переложить временную геометрию st в часть kind/tint со сдвигом xf.
func _put(st: SurfaceTool, xf: Transform3D, kind: int, tint := Color(1, 1, 1)) -> void:
	_part(kind, tint).append_from(st.commit(), 0, xf)


## Проём: днём — тёмные доски, ночью — светится очагом изнутри (вид 10).
func _door_put(st: SurfaceTool, xf: Transform3D, day_tint: Color) -> void:
	if night:
		_put(st, xf, M_FIRE, FIRE_TINT)
	else:
		_put(st, xf, M_PLANKS, day_tint)


# --- примитивы (как в пробе) ----------------------------------------------


static func _ring(
	st: SurfaceTool,
	base: Vector3,
	r0: float,
	r1: float,
	h: float,
	sides: int,
	wobble := 0.0,
	seed_value := 0,
	a0 := 0.0,
	a1 := TAU
) -> void:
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
		var verts := [
			[b0, n0, Vector2(t0 * circ, 0)],
			[u0, n0, Vector2(t0 * circ, 1)],
			[b1, n1, Vector2(t1 * circ, 0)],
			[b1, n1, Vector2(t1 * circ, 0)],
			[u0, n0, Vector2(t0 * circ, 1)],
			[u1, n1, Vector2(t1 * circ, 1)],
		]
		# порядок вершин: снаружи — по часовой (лицевая сторона в Godot)
		for v in [verts[0], verts[2], verts[1], verts[3], verts[5], verts[4]]:
			st.set_normal(v[1])
			st.set_uv(v[2])
			st.add_vertex(v[0])


## Купол (холм землянки): кольца по профилю четверти круга, неровность края общая для всех колец.
static func _dome(
	st: SurfaceTool, base: Vector3, r: float, h: float, rings: int, sides: int, wobble: float, seed_value: int
) -> void:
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
			var up_a := Vector3(0, ya, 0)
			var up_b := Vector3(0, yb, 0)
			var v := [
				[base + d0 * ra * jit[s] + up_a, (d0 * cos(a0) * h + Vector3(0, sin(a0) * r, 0)).normalized()],
				[base + d1 * ra * jit[s1] + up_a, (d1 * cos(a0) * h + Vector3(0, sin(a0) * r, 0)).normalized()],
				[base + d0 * rb * jit[s] + up_b, (d0 * cos(a1) * h + Vector3(0, sin(a1) * r, 0)).normalized()],
				[base + d1 * rb * jit[s1] + up_b, (d1 * cos(a1) * h + Vector3(0, sin(a1) * r, 0)).normalized()],
			]
			var uvs := [
				Vector2(t0 * r, float(k) / rings),
				Vector2(t1 * r, float(k) / rings),
				Vector2(t0 * r, float(k + 1) / rings),
				Vector2(t1 * r, float(k + 1) / rings),
			]
			for i in [0, 1, 2, 1, 3, 2]:
				st.set_normal(v[i][1])
				st.set_uv(uvs[i])
				st.add_vertex(v[i][0])


## Плоский четырёхугольник a-b-c-d (по часовой с лицевой стороны), UV — в метрах.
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
		Vector3(lo.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, hi.z),
		Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
	]
	_quad(st, p[0], p[1], p[5], p[4], uv_scale)
	_quad(st, p[2], p[3], p[7], p[6], uv_scale)
	_quad(st, p[3], p[0], p[4], p[7], uv_scale)
	_quad(st, p[1], p[2], p[6], p[5], uv_scale)
	_quad(st, p[4], p[5], p[6], p[7], uv_scale)


## Тело вращения по профилю (r, y) снизу вверх: плавные нормали, UV.x — по окружности (метры), UV.y — доля
## длины профиля (uv_y.x…uv_y.y); arc — дуга (от, до), радианы. wobble — разброс радиуса по углу,
## lumps — бугры шума (снопы, лепка), sag — провис между стропилами (rafters штук).
func _lathe(
	st: SurfaceTool,
	profile: PackedVector2Array,
	sides: int,
	seed_value: int,
	wobble := 0.0,
	lumps := 0.0,
	sag := 0.0,
	rafters := 0,
	arc := Vector2(0.0, TAU),
	uv_y := Vector2(0.0, 1.0)
) -> void:
	var a0 := arc.x
	var a1 := arc.y
	var uv_y0 := uv_y.x
	var uv_y1 := uv_y.y
	var r_rng := RandomNumberGenerator.new()
	r_rng.seed = seed_value
	var jit := PackedFloat32Array()
	for k in sides + 1:
		jit.append(1.0 + r_rng.randf_range(-wobble, wobble))
	if is_equal_approx(a1 - a0, TAU):
		jit[sides] = jit[0]
	var lens := PackedFloat32Array([0.0])
	for i in range(1, profile.size()):
		lens.append(lens[i - 1] + profile[i].distance_to(profile[i - 1]))
	var total := maxf(lens[lens.size() - 1], 0.001)
	var r_max := 0.0
	for q in profile:
		r_max = maxf(r_max, q.x)
	var pn: Array[Vector2] = []
	for i in profile.size():
		var d := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		pn.append(Vector2(d.y, -d.x).normalized())
	var grid: Array = []
	for i in profile.size():
		var row: Array = []
		var t := lens[i] / total
		for k in sides + 1:
			var ang := lerpf(a0, a1, float(k) / sides)
			var dir := Vector3(cos(ang), 0, sin(ang))
			var r := profile[i].x * jit[k]
			if rafters > 0:
				r -= sag * (1.0 - absf(cos(ang * rafters * 0.5))) * sin(PI * clampf(t, 0.0, 1.0))
			var pos := dir * r + Vector3(0, profile[i].y, 0)
			if lumps > 0.0 and profile[i].x > 0.05:
				r += _lump.get_noise_3d(pos.x, pos.y * 2.0, pos.z) * lumps
				pos = dir * r + Vector3(0, profile[i].y, 0)
			var nrm := (dir * pn[i].x + Vector3(0, pn[i].y, 0)).normalized()
			row.append([pos, nrm, Vector2(ang * r_max, lerpf(uv_y0, uv_y1, t))])
		grid.append(row)
	for i in profile.size() - 1:
		for k in sides:
			for v in [grid[i][k], grid[i][k + 1], grid[i + 1][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])


## Коническая соломенная крыша с толщиной: исподний свес → нижний срез снопов → выпуклый скат с провисом
## между стропилами → «шапка» из перевязанного пучка.
func _thatch_cone(
	st: SurfaceTool, r_wall: float, y_wall: float, overhang: float, height: float, seed_value: int
) -> void:
	var re := r_wall + overhang
	var ye := y_wall - overhang * 0.6
	var prof := PackedVector2Array(
		[
			Vector2(r_wall - 0.08, y_wall + 0.12),
			Vector2(re - 0.05, ye - ROOF_THICK * 0.5),
			Vector2(re + 0.06, ye - ROOF_THICK * 0.2),
			Vector2(re, ye + ROOF_THICK * 0.4),
		]
	)
	var top := Vector2(0.42, y_wall + height)
	var start := prof[prof.size() - 1]
	for k in range(1, 8):
		var t := k / 8.0
		var q := start.lerp(top, t)
		q.x += sin(PI * t) * 0.12
		prof.append(q)
	prof.append(top)
	prof.append(Vector2(0.5, y_wall + height + 0.15))
	prof.append(Vector2(0.3, y_wall + height + 0.5))
	prof.append(Vector2(0.0, y_wall + height + 0.62))
	_lathe(st, prof, 40, seed_value, 0.025, ROOF_LUMPS, ROOF_SAG, 10, Vector2(0.0, TAU), Vector2(-0.12, 1.0))


## Скат соломенной кровли между карнизом (e0–e1) и коньком (r0–r1): провис посередине, бугры снопов,
## торец по карнизу. UV.y: 0 у карниза, 1 у конька (меньше 0 — тёмный срез в шейдере).
func _thatch_slope(
	st: SurfaceTool, e0: Vector3, e1: Vector3, r0: Vector3, r1: Vector3, outward: Vector3, flip: bool
) -> void:
	var nu := 16
	var nv := 7
	var pts: Array = []
	var base_n := (e1 - e0).cross(r0 - e0).normalized()
	if base_n.dot(outward) < 0.0:
		base_n = -base_n
	var length := e0.distance_to(e1)
	for j in nv + 1:
		var row: Array = []
		var v := float(j) / nv
		for i in nu + 1:
			var u := float(i) / nu
			var p := e0.lerp(e1, u).lerp(r0.lerp(r1, u), v)
			var off := -ROOF_SAG * 1.4 * sin(PI * v) * (0.5 + 0.5 * sin(PI * u))
			off += _lump.get_noise_3d(p.x, p.y * 2.0, p.z) * ROOF_LUMPS
			if j == 0:
				off = 0.0
			p += base_n * off
			row.append([p, Vector2(u * length, v)])
		pts.append(row)
	var order := [0, 2, 1, 0, 3, 2] if not flip else [0, 1, 2, 0, 2, 3]
	for j in nv:
		for i in nu:
			var q := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
			var qa: Vector3 = q[0][0]
			var qb: Vector3 = q[1][0]
			var qd: Vector3 = q[3][0]
			var nrm := (qb - qa).cross(qd - qa).normalized()
			if nrm.dot(outward) < 0.0:
				nrm = -nrm
			for k in order:
				st.set_normal(nrm)
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	var down := Vector3(0, -ROOF_THICK, 0)
	var fn := (outward + Vector3(0, -0.3, 0)).normalized()
	var face := [
		[e0 + down - outward * 0.05, Vector2(0, -0.12)],
		[e1 + down - outward * 0.05, Vector2(length, -0.12)],
		[e1, Vector2(length, 0)],
		[e0, Vector2(0, 0)],
	]
	for k in order:
		st.set_normal(fn)
		st.set_uv(face[k][1])
		st.add_vertex(face[k][0])


# --- постройки ------------------------------------------------------------


## Круглая хижина: мазанка (гладкая глина) или плетёная (плетень на глиняном цоколе, крыша круче и выше).
func _round_house(xf: Transform3D, seed_i: int, wattle: bool) -> void:
	var r := 2.6 if not wattle else 2.3
	var wall_h := 1.75 if not wattle else 1.7
	var door := 0.55 if not wattle else 0.5  # половина угла проёма двери (рад), дверь смотрит в +x
	var st := _new_st()
	if wattle:
		var plinth := PackedVector2Array([Vector2(r + 0.12, -0.1), Vector2(r + 0.08, 0.35), Vector2(r + 0.02, 0.5)])
		_lathe(st, plinth, 28, seed_i, 0.02, 0.03, 0.0, 0, Vector2(door, TAU - door), Vector2(0.0, 0.25))
		_put(st, xf, M_CLAY)
		st = _new_st()
		_lathe(
			st,
			PackedVector2Array([Vector2(r + 0.02, 0.45), Vector2(r, wall_h + 0.1)]),
			28,
			seed_i,
			0.015,
			0.0,
			0.0,
			0,
			Vector2(door, TAU - door)
		)
		_put(st, xf, M_WATTLE)
	else:
		var wall := PackedVector2Array(
			[
				Vector2(r + 0.08, -0.1),
				Vector2(r + 0.04, 0.25),
				Vector2(r, wall_h * 0.6),
				Vector2(r * 0.985, wall_h + 0.1)
			]
		)
		_lathe(st, wall, 28, seed_i, 0.02, 0.035, 0.0, 0, Vector2(door, TAU - door))
		_put(st, xf, M_CLAY)
	var dx := r * cos(door) - 0.05
	var dz := r * sin(door)
	var st2 := _new_st()
	_quad(st2, Vector3(dx, 0, -dz), Vector3(dx, 0, dz), Vector3(dx, wall_h, dz), Vector3(dx, wall_h, -dz))
	_door_put(st2, xf, Color(0.25, 0.2, 0.16))
	var st3 := _new_st()
	_box(st3, Vector3(dx - 0.1, 0, -dz - 0.12), Vector3(dx + 0.12, wall_h + 0.1, -dz + 0.05))
	_box(st3, Vector3(dx - 0.1, 0, dz - 0.05), Vector3(dx + 0.12, wall_h + 0.1, dz + 0.12))
	_box(st3, Vector3(dx - 0.1, wall_h - 0.05, -dz - 0.15), Vector3(dx + 0.14, wall_h + 0.12, dz + 0.15))
	_put(st3, xf, M_LOGS, Color(0.8, 0.75, 0.7))
	var st4 := _new_st()
	if wattle:
		_thatch_cone(st4, r, wall_h, 0.6, 3.2, seed_i + 5)
	else:
		_thatch_cone(st4, r, wall_h, 0.8, 2.75, seed_i + 5)
	_put(st4, xf, M_THATCH)


## Сруб с двускатной соломенной кровлей, фронтоны из досок, конёк — жгут соломы под жердями.
func _long_house(xf: Transform3D) -> void:
	var hw := 2.0
	var hl := 3.4
	var wh := 1.9
	var ridge := 4.3
	var o := 0.6
	var st := _new_st()
	_box(st, Vector3(-hl, 0, -hw), Vector3(hl, wh, hw), Vector2(1.0 / 2.0, 1.0 / 1.9))
	_put(st, xf, M_LOGS)
	var stg := _new_st()
	for sgn in [-1.0, 1.0]:
		var x: float = hl * sgn
		var nrm := Vector3(sgn, 0, 0)
		for v in [
			[Vector3(x, wh, -hw * sgn), Vector2(0, 0)],
			[Vector3(x, wh, hw * sgn), Vector2(1, 0)],
			[Vector3(x, ridge - 0.2, 0), Vector2(0.5, 1)],
		]:
			stg.set_normal(nrm)
			stg.set_uv(v[1])
			stg.add_vertex(v[0])
	_put(stg, xf, M_PLANKS, Color(0.9, 0.85, 0.8))
	var st_r := _new_st()
	for sgn in [-1.0, 1.0]:
		var e0 := Vector3(-hl - o, wh - 0.35, (hw + o) * sgn)
		var e1 := Vector3(hl + o, wh - 0.35, (hw + o) * sgn)
		_thatch_slope(st_r, e0, e1, Vector3(-hl - o, ridge, 0), Vector3(hl + o, ridge, 0), Vector3(0, 0, sgn), sgn < 0)
	# торцы кровли над фронтонами: видна толщина снопов
	for sx in [-1.0, 1.0]:
		var x: float = (hl + o) * sx
		for sz in [-1.0, 1.0]:
			var e := Vector3(x, wh - 0.35, (hw + o) * sz)
			var rr := Vector3(x, ridge, 0)
			var dn := Vector3(0, -ROOF_THICK, 0)
			var tri := [
				[e, Vector2(0, 0)], [rr, Vector2(1, 0)], [rr + dn, Vector2(1, -0.12)], [e + dn, Vector2(0, -0.12)]
			]
			var order := [0, 1, 2, 0, 2, 3] if (sx * sz) > 0.0 else [0, 2, 1, 0, 3, 2]
			for k in order:
				st_r.set_normal(Vector3(sx, 0, 0))
				st_r.set_uv(tri[k][1])
				st_r.add_vertex(tri[k][0])
	_put(st_r, xf, M_THATCH)
	var stk := _new_st()
	_box(stk, Vector3(-hl - o, ridge - 0.12, -0.2), Vector3(hl + o, ridge + 0.14, 0.2))
	_put(stk, xf, M_THATCH, Color(0.8, 0.75, 0.7))
	var stp := _new_st()
	for k in 5:
		var x := lerpf(-hl - o + 0.4, hl + o - 0.4, k / 4.0)
		var lst := _new_st()
		_ring(lst, Vector3(0, -0.6, 0), 0.05, 0.05, 1.2, 6)
		stp.append_from(lst.commit(), 0, Transform3D(Basis(Vector3(1, 0, 0), PI * 0.5), Vector3(x, ridge + 0.1, 0)))
	_put(stp, xf, M_LOGS, Color(0.75, 0.68, 0.6))
	var std := _new_st()
	_box(std, Vector3(hl - 0.02, 0, -0.5), Vector3(hl + 0.06, 1.5, 0.5))
	_door_put(std, xf, Color(0.6, 0.5, 0.45))


## Шалаш (ранняя эпоха): конус жердей, крытый корой и лапником; концы жердей торчат над верхом.
func _shelter(xf: Transform3D, seed_i: int) -> void:
	var r := 1.9
	var h := 3.0
	var door := 0.42
	var prof := PackedVector2Array(
		[Vector2(r + 0.05, -0.1), Vector2(r * 0.66, h * 0.33), Vector2(r * 0.33, h * 0.66), Vector2(0.12, h * 0.96)]
	)
	var st := _new_st()
	_lathe(st, prof, 18, seed_i, 0.08, 0.08, 0.06, 9, Vector2(door, TAU - door))
	_put(st, xf, M_BARK)
	var sp := _new_st()
	var p_rng := RandomNumberGenerator.new()
	p_rng.seed = seed_i
	for k in 11:
		var a := TAU * k / 11.0 + p_rng.randf_range(-0.1, 0.1)
		var foot := Vector3(cos(a) * (r + 0.1), -0.1, sin(a) * (r + 0.1))
		var tip := Vector3(cos(a + 2.5) * 0.25, h + p_rng.randf_range(0.25, 0.55), sin(a + 2.5) * 0.25)
		var axis := tip - foot
		var lst := _new_st()
		_ring(lst, Vector3.ZERO, 0.04, 0.025, axis.length(), 5)
		var y := axis.normalized()
		var x := y.cross(Vector3(0, 0, 1)).normalized() if absf(y.z) < 0.9 else y.cross(Vector3(1, 0, 0)).normalized()
		sp.append_from(lst.commit(), 0, Transform3D(Basis(x, y, x.cross(y)), foot))
	_put(sp, xf, M_LOGS, Color(0.55, 0.48, 0.42))
	var sd := _new_st()
	var dx := r * cos(door) * 0.9
	var dz := r * sin(door) * 0.9
	_quad(
		sd, Vector3(dx, -0.05, -dz), Vector3(dx, -0.05, dz), Vector3(0.6, 1.4, dz * 0.3), Vector3(0.6, 1.4, -dz * 0.3)
	)
	_door_put(sd, xf, Color(0.18, 0.14, 0.11))


## Амбар на столбах: четыре столба с каменными «грибками» от мышей, настил, плетёный короб под глиной,
## низкая соломенная шапка.
func _granary(xf: Transform3D, seed_i: int) -> void:
	var posts := [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)]
	var st := _new_st()
	for c in posts:
		_ring(st, Vector3(c.x, -0.1, c.y), 0.11, 0.09, 1.0, 7, 0.05, seed_i)
	_box(st, Vector3(-1.15, 0.9, -1.15), Vector3(1.15, 1.02, 1.15), Vector2(0.6, 0.6))
	_put(st, xf, M_LOGS, Color(0.85, 0.78, 0.7))
	var ss := _new_st()
	for c in posts:
		_ring(ss, Vector3(c.x, 0.78, c.y), 0.1, 0.26, 0.12, 9)
	_put(ss, xf, M_STONE)
	var sb := _new_st()
	_lathe(sb, PackedVector2Array([Vector2(0.95, 1.0), Vector2(1.02, 1.6), Vector2(0.98, 2.2)]), 22, seed_i, 0.02)
	_put(sb, xf, M_WATTLE)
	var sc := _new_st()
	_lathe(
		sc,
		PackedVector2Array([Vector2(0.96, 1.0), Vector2(1.0, 1.35)]),
		22,
		seed_i,
		0.02,
		0.02,
		0.0,
		0,
		Vector2(0.0, TAU),
		Vector2(0.0, 0.2)
	)
	_put(sc, xf, M_CLAY)
	var sr := _new_st()
	_thatch_cone(sr, 0.98, 2.15, 0.5, 1.35, seed_i + 3)
	_put(sr, xf, M_THATCH, Color(1.04, 1.0, 0.95))


## Землянка: низкий холм дёрна с входом из жердей.
func _pit_house(xf: Transform3D, seed_i: int) -> void:
	var st := _new_st()
	_dome(st, Vector3(0, -0.15, 0), 3.0, 1.35, 6, 24, 0.07, seed_i)
	_put(st, xf, M_SOD)
	var ste := _new_st()
	_box(ste, Vector3(2.0, 0, -0.55), Vector3(3.2, 0.12, 0.55))
	_box(ste, Vector3(2.6, 0, -0.62), Vector3(2.75, 1.15, -0.48))
	_box(ste, Vector3(2.6, 0, 0.48), Vector3(2.75, 1.15, 0.62))
	_box(ste, Vector3(2.0, 1.05, -0.7), Vector3(2.8, 1.2, 0.7))
	_put(ste, xf, M_LOGS, Color(0.85, 0.8, 0.75))

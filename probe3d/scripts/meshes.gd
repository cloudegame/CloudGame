extends RefCounted
## Процедурные модели пробы 3D: рельеф, лента реки, деревья, домики-макеты.
## Цвет вершины: rgb — цвет, a — «листва» (1) или ствол/дерево (0) — см. shaders/foliage.gdshader.

const TRUNK := Color(0.30, 0.22, 0.15, 0.0)
const PINE_GREEN := Color(0.15, 0.25, 0.13, 1.0)
const LEAF_GREEN := Color(0.21, 0.32, 0.12, 1.0)


## Сетка рельефа из карты высот (нормали — по разностям соседних высот).
static func terrain_mesh(gen: RefCounted, step: int = 1) -> ArrayMesh:
	var size: int = gen.SIZE
	var n := size / step + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(n * n)
	norms.resize(n * n)
	uvs.resize(n * n)
	for j in n:
		for i in n:
			var x := i * step
			var z := j * step
			var k := j * n + i
			verts[k] = Vector3(x, gen.heights[gen.idx(x, z)], z)
			norms[k] = gen.normal_at(x, z)
			uvs[k] = Vector2(float(x) / size, float(z) / size)
	var ind := PackedInt32Array()
	ind.resize((n - 1) * (n - 1) * 6)
	var p := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			var b := a + 1
			var c := a + n
			var d := c + 1
			ind[p] = a
			ind[p + 1] = b
			ind[p + 2] = c
			ind[p + 3] = b
			ind[p + 4] = d
			ind[p + 5] = c
			p += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh


## Лента реки по точкам русла: UV.x поперёк, UV.y — пройденные метры.
static func river_mesh(points: Array[Vector3], widths: PackedFloat32Array, extra: float = 1.6) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dist := 0.0
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var prev_d := 0.0
	for k in points.size():
		var a := points[maxi(k - 1, 0)]
		var b := points[mini(k + 1, points.size() - 1)]
		var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var side := Vector3(-dir.z, 0.0, dir.x)
		var w := widths[k] + extra
		var c := points[k] + Vector3(0, 0.02, 0)
		var l := c - side * w
		var r := c + side * w
		if k > 0:
			dist += points[k].distance_to(points[k - 1])
			st.set_normal(Vector3.UP)
			_quad(st, prev_l, prev_r, l, r, prev_d, dist)
		prev_l = l
		prev_r = r
		prev_d = dist
	return st.commit()


static func _quad(st: SurfaceTool, l0: Vector3, r0: Vector3, l1: Vector3, r1: Vector3, d0: float, d1: float) -> void:
	st.set_uv(Vector2(0, d0))
	st.add_vertex(l0)
	st.set_uv(Vector2(1, d0))
	st.add_vertex(r0)
	st.set_uv(Vector2(0, d1))
	st.add_vertex(l1)
	st.set_uv(Vector2(1, d0))
	st.add_vertex(r0)
	st.set_uv(Vector2(1, d1))
	st.add_vertex(r1)
	st.set_uv(Vector2(0, d1))
	st.add_vertex(l1)


## Конус (или усечённый конус) в SurfaceTool. Нормали «пушистые»: наклонены наружу сильнее,
## чтобы хвоя и листва освещались мягко, без граней.
static func _cone(
	st: SurfaceTool,
	base: Vector3,
	r0: float,
	r1: float,
	h: float,
	sides: int,
	col: Color,
	soft: bool,
	jitter: float = 0.0,
	rng: RandomNumberGenerator = null
) -> void:
	var top := base + Vector3(0, h, 0)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var j0 := 1.0
		var j1 := 1.0
		if rng != null and jitter > 0.0:
			j0 = 1.0 + rng.randf_range(-jitter, jitter)
			j1 = j0
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0 := base + d0 * r0 * j0
		var b1 := base + d1 * r0 * j1
		var t0 := top + d0 * r1
		var t1 := top + d1 * r1
		var up := 0.6 if soft else (r0 - r1) / maxf(h, 0.001)
		var n0 := (d0 + Vector3(0, up, 0)).normalized()
		var n1 := (d1 + Vector3(0, up, 0)).normalized()
		var nt := Vector3.UP if soft and r1 < 0.01 else ((d0 + d1) * 0.5 + Vector3(0, up, 0)).normalized()
		st.set_color(col)
		st.set_normal(n0)
		st.add_vertex(b0)
		st.set_normal(nt if r1 < 0.01 else n0)
		st.add_vertex(t0)
		st.set_normal(n1)
		st.add_vertex(b1)
		if r1 >= 0.01:
			st.set_normal(n1)
			st.add_vertex(b1)
			st.set_normal(n0)
			st.add_vertex(t0)
			st.set_normal(n1)
			st.add_vertex(t1)
		# дно конуса (для крон, видимых снизу) не нужно: камера всегда сверху


## Кривоватая сфера-«клубок» листвы: нормали от центра (мягкий свет), радиус чуть дрожит.
static func _blob(st: SurfaceTool, center: Vector3, radius: Vector3, col: Color, rng: RandomNumberGenerator, rings: int = 5, segs: int = 8) -> void:
	var pts := []
	for r in rings + 1:
		var row := []
		var v := float(r) / rings
		var phi := PI * v
		for s in segs:
			var th := TAU * s / segs
			var d := Vector3(sin(phi) * cos(th), cos(phi), sin(phi) * sin(th))
			var j := 1.0 + rng.randf_range(-0.12, 0.12) if r > 0 and r < rings else 1.0
			row.append(d * j)
		pts.append(row)
	for r in rings:
		for s in segs:
			var s1 := (s + 1) % segs
			var q := [pts[r][s], pts[r][s1], pts[r + 1][s], pts[r + 1][s1]]
			var tri := [[0, 2, 1], [1, 2, 3]]
			for t in tri:
				for vi in t:
					var d: Vector3 = q[vi]
					st.set_color(col)
					st.set_normal((d + Vector3(0, 0.35, 0)).normalized())
					st.add_vertex(center + d * radius)


## Ель: ствол и несколько ярусов хвои. Высота модели ≈ 1 (масштаб — в MultiMesh).
static func conifer_mesh(seed_value: int, tiers: int = 3, sides: int = 7) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, Vector3.ZERO, 0.045, 0.03, 0.3, 5, TRUNK, false)
	var y := 0.16
	for t in tiers:
		var k := float(t) / tiers
		var r := lerpf(0.34, 0.12, k)
		var h := lerpf(0.42, 0.34, k)
		var c := PINE_GREEN.lightened(k * 0.12)
		c.a = 1.0
		_cone(st, Vector3(0, y, 0), r, 0.0, h, sides, c, true, 0.1, rng)
		y += h * 0.55
	return st.commit()


## Лиственное дерево: ствол и 3–4 клубка кроны.
static func broadleaf_mesh(seed_value: int, blobs: int = 4, rings: int = 4, segs: int = 7) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cone(st, Vector3.ZERO, 0.05, 0.035, 0.45, 5, TRUNK, false)
	for b in blobs:
		var off := Vector3(rng.randf_range(-0.14, 0.14), rng.randf_range(0.0, 0.18), rng.randf_range(-0.14, 0.14))
		if b == 0:
			off = Vector3(0, 0.12, 0)
		var r := rng.randf_range(0.2, 0.28)
		var c := LEAF_GREEN.lightened(rng.randf_range(-0.05, 0.08))
		c.a = 1.0
		_blob(st, Vector3(0, 0.55, 0) + off, Vector3(r, r * 0.85, r), c, rng, rings, segs)
	return st.commit()


## Домик-макет для среднего масштаба: стены, двускатная соломенная крыша. Высота ≈ 1.
static func mini_house_mesh(roof_col: Color, wall_col: Color) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.5
	var d := 0.8
	var wh := 0.45
	var rh := 0.95
	wall_col.a = 0.0
	roof_col.a = 0.0
	_box(st, Vector3(-w, 0, -d), Vector3(w, wh, d), wall_col)
	var o := 0.12  # свес крыши
	var a := Vector3(-w - o, wh - 0.05, -d - o)
	var b := Vector3(w + o, wh - 0.05, -d - o)
	var c := Vector3(0, rh, -d - o)
	var a2 := Vector3(-w - o, wh - 0.05, d + o)
	var b2 := Vector3(w + o, wh - 0.05, d + o)
	var c2 := Vector3(0, rh, d + o)
	_tri_quad(st, a, c, a2, c2, roof_col)
	_tri_quad(st, c, b, c2, b2, roof_col)
	# фронтоны
	var gable := wall_col.darkened(0.15)
	_tri(st, a, b, c, gable, Vector3(0, 0, -1))
	_tri(st, b2, a2, c2, gable, Vector3(0, 0, 1))
	return st.commit()


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color, nrm: Vector3) -> void:
	st.set_color(col)
	st.set_normal(nrm)
	st.add_vertex(a)
	st.add_vertex(c)
	st.add_vertex(b)


## Наклонный прямоугольник a-b (низ), c-d (верх), нормаль — по плоскости.
static func _tri_quad(st: SurfaceTool, a: Vector3, b: Vector3, a2: Vector3, b2: Vector3, col: Color) -> void:
	var nrm := (b - a).cross(a2 - a).normalized()
	if nrm.y < 0:
		nrm = -nrm
	st.set_color(col)
	st.set_normal(nrm)
	for v in [a, a2, b, b, a2, b2]:
		st.add_vertex(v)


static func _box(st: SurfaceTool, lo: Vector3, hi: Vector3, col: Color) -> void:
	var faces := [
		[Vector3(1, 0, 0), [Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, lo.y, hi.z)]],
		[Vector3(-1, 0, 0), [Vector3(lo.x, lo.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, lo.y, lo.z)]],
		[Vector3(0, 0, 1), [Vector3(hi.x, lo.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z), Vector3(lo.x, lo.y, hi.z)]],
		[Vector3(0, 0, -1), [Vector3(lo.x, lo.y, lo.z), Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, lo.y, lo.z)]],
		[Vector3(0, 1, 0), [Vector3(lo.x, hi.y, lo.z), Vector3(lo.x, hi.y, hi.z), Vector3(hi.x, hi.y, hi.z), Vector3(hi.x, hi.y, lo.z)]],
	]
	for f in faces:
		var nrm: Vector3 = f[0]
		var q: Array = f[1]
		st.set_color(col)
		st.set_normal(nrm)
		for i in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[i])

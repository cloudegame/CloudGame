extends RefCounted
## Процедурные модели пробы 3D: рельеф, лента реки, домики-макеты (деревья — scripts/trees.gd).
## Цвет вершины: rgb — цвет, a — «листва» (1) или ствол/дерево (0) — см. shaders/foliage.gdshader.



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
	# обе стороны (порядок обхода разный у скатов и фронтонов, а модель видна и вблизи — #181)
	for v in [a, c, b, a, b, c]:
		st.add_vertex(v)


## Наклонный прямоугольник a-b (низ), c-d (верх), нормаль — по плоскости.
static func _tri_quad(st: SurfaceTool, a: Vector3, b: Vector3, a2: Vector3, b2: Vector3, col: Color) -> void:
	var nrm := (b - a).cross(a2 - a).normalized()
	if nrm.y < 0:
		nrm = -nrm
	st.set_color(col)
	st.set_normal(nrm)
	for v in [a, a2, b, b, a2, b2, a, b, a2, b, b2, a2]:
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

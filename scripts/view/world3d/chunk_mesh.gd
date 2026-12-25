extends RefCounted
## Сетки куска 3D-карты (#217): рельеф по сетке высот (relief.gd, build_grid) с «юбкой» по краю (у соседей
## другой детализации нет щелей), ленты рек, вода озёр. Только массивы (Mesh.ARRAY_*): считаются в потоке,
## ArrayMesh из них собирает world3d_view.gd в главном потоке. Вершины — относительно угла куска.

const Relief = preload("res://scripts/view/world3d/relief.gd")

const SKIRT_BASE := 2.0  # глубина юбки: база + шаг сетки × SKIRT_STEP
const SKIRT_STEP := 1.5
const RIVER_EXTRA := 1.6  # лента реки шире русла на столько с каждой стороны (край прячет прозрачность)
const RIVER_LIFT := 0.02
## Дальние куски без русел: лента реки чуть выше и шире, чтобы река не тонула в грубом рельефе.
const FAR_RIVER_LIFT := [0.0, 0.0, 0.3, 2.5, 5.0]
const FAR_RIVER_WIDEN := [1.0, 1.0, 1.0, 1.6, 2.4]
const LAKE_LIFT := 0.0


## Массивы сетки рельефа по сетке высот grid (с полосой в одну вершину вокруг): вершины, нормали, индексы;
## цвет вершин — маски эрозии гор (grid.ero: R промоины, G осыпи, B кривизна — для terrain.gdshader).
static func terrain_arrays(grid: Dictionary) -> Array:
	var n: int = grid.n
	var m := n + 2
	var step: float = grid.step
	var hs: PackedFloat32Array = grid.heights
	var skirt := SKIRT_BASE + step * SKIRT_STEP
	var border := (n - 1) * 4
	var ero: PackedColorArray = grid.get("ero", PackedColorArray())
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n + border)
	norms.resize(n * n + border)
	cols.resize(n * n + border)
	cols.fill(Color(0.0, 0.0, 0.5))
	for j in n:
		for i in n:
			var g := (j + 1) * m + (i + 1)
			var k := j * n + i
			verts[k] = Vector3(i * step, hs[g], j * step)
			if not ero.is_empty():
				cols[k] = ero[g]
			norms[k] = Vector3(hs[g - 1] - hs[g + 1], 2.0 * step, hs[g - m] - hs[g + m]).normalized()
	var ind := PackedInt32Array()
	ind.resize((n - 1) * (n - 1) * 6 + border * 12)
	var p := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			ind[p] = a
			ind[p + 1] = a + 1
			ind[p + 2] = a + n
			ind[p + 3] = a + 1
			ind[p + 4] = a + n + 1
			ind[p + 5] = a + n
			p += 6
	# юбка: вершины края по кругу, опущенные вниз; полоса между краем и юбкой
	var ring := PackedInt32Array()
	for i in n - 1:
		ring.append(i)  # верх (z = 0), слева направо
	for j in n - 1:
		ring.append(j * n + n - 1)  # правый край, сверху вниз
	for i in range(n - 1, 0, -1):
		ring.append((n - 1) * n + i)  # низ, справа налево
	for j in range(n - 1, 0, -1):
		ring.append(j * n)  # левый край, снизу вверх
	var base := n * n
	for r in ring.size():
		var v := verts[ring[r]]
		verts[base + r] = Vector3(v.x, v.y - skirt, v.z)
		norms[base + r] = norms[ring[r]]
		cols[base + r] = cols[ring[r]]
	for r in ring.size():
		var r2 := (r + 1) % ring.size()
		var a := ring[r]
		var b := ring[r2]
		var a2 := base + r
		var b2 := base + r2
		# юбка видна с обеих сторон (дёшево: полоса по краю), так обход неважен
		for t in [a, a2, b, b, a2, b2, a, b, a2, b, b2, a2]:
			ind[p] = t
			p += 1
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = ind
	return arr


## Высота сетки куска в точке (x, z) относительно угла куска — билинейно.
static func grid_height(grid: Dictionary, x: float, z: float) -> float:
	var n: int = grid.n
	var m := n + 2
	var step: float = grid.step
	var hs: PackedFloat32Array = grid.heights
	var gx := clampf(x / step + 1.0, 0.0, m - 1.001)
	var gz := clampf(z / step + 1.0, 0.0, m - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var i := iz * m + ix
	return lerpf(lerpf(hs[i], hs[i + 1], fx), lerpf(hs[i + m], hs[i + m + 1], fx), fz)


## Нормаль сетки куска в ближней вершине.
static func grid_normal(grid: Dictionary, x: float, z: float) -> Vector3:
	var n: int = grid.n
	var m := n + 2
	var step: float = grid.step
	var hs: PackedFloat32Array = grid.heights
	var ix := clampi(roundi(x / step) + 1, 1, m - 2)
	var iz := clampi(roundi(z / step) + 1, 1, m - 2)
	var g := iz * m + ix
	return Vector3(hs[g - 1] - hs[g + 1], 2.0 * step, hs[g - m] - hs[g + m]).normalized()


## Расстояние до оси реки (в ширинах) в ближней вершине; большое число — реки рядом нет.
static func grid_river_dist(grid: Dictionary, x: float, z: float) -> float:
	var rd: PackedFloat32Array = grid.river_dist
	if rd.is_empty():
		return 1.0e6
	var n: int = grid.n
	var m := n + 2
	var step: float = grid.step
	var ix := clampi(roundi(x / step) + 1, 0, m - 1)
	var iz := clampi(roundi(z / step) + 1, 0, m - 1)
	return rd[iz * m + ix]


## Ленты рек куска: отрезки рек, середина которых в куске. UV.x — поперёк (0…1), UV.y — единицы пути от истока.
## Пусто — рек нет.
static func river_arrays(relief: Relief, cx: int, cz: int, lod: int) -> Array:
	var segs: PackedInt32Array = relief.river_segments.get(Vector2i(cx, cz), PackedInt32Array())
	if segs.is_empty():
		return []
	var origin := Vector3(cx * Relief.CHUNK, 0.0, cz * Relief.CHUNK)
	var rect := Rect2(origin.x, origin.z, Relief.CHUNK, Relief.CHUNK)
	var lift: float = FAR_RIVER_LIFT[lod]
	var widen: float = FAR_RIVER_WIDEN[lod]
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	for s in range(0, segs.size(), 2):
		var r: Dictionary = relief.rivers[segs[s]]
		var k := segs[s + 1]
		var pts: PackedVector3Array = r.points
		var ws: PackedFloat32Array = r.widths
		var a := pts[k]
		var b := pts[k + 1]
		var mid := (a + b) * 0.5
		if not rect.has_point(Vector2(mid.x, mid.z)):
			continue  # отрезок рисует кусок, где его середина (без двойных лент на стыке)
		var la := _river_side(pts, k)
		var lb := _river_side(pts, k + 1)
		var wa := (ws[k] + RIVER_EXTRA) * widen
		var wb := (ws[k + 1] + RIVER_EXTRA) * widen
		var up := Vector3(0.0, RIVER_LIFT + lift, 0.0)
		var pa := a - origin + up
		var pb := b - origin + up
		# пройденные единицы от истока (одинаково в соседних кусках): течение в шейдере — в единицах пути
		var along: PackedFloat32Array = r.get("along", PackedFloat32Array())
		var da := along[k] if k < along.size() else float(k) * 2.0
		var db := along[k + 1] if k + 1 < along.size() else float(k + 1) * 2.0
		var quad := [
			[pa - la * wa, Vector2(0, da)],
			[pa + la * wa, Vector2(1, da)],
			[pb - lb * wb, Vector2(0, db)],
			[pa + la * wa, Vector2(1, da)],
			[pb + lb * wb, Vector2(1, db)],
			[pb - lb * wb, Vector2(0, db)],
		]
		for q in quad:
			verts.append(q[0])
			uvs.append(q[1])
	if verts.is_empty():
		return []
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	return arr


## Поперечное направление реки в точке k (по соседним точкам, одинаково в соседних кусках).
static func _river_side(pts: PackedVector3Array, k: int) -> Vector3:
	var a := pts[maxi(k - 1, 0)]
	var b := pts[mini(k + 1, pts.size() - 1)]
	var dir := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	return Vector3(-dir.z, 0.0, dir.x)


## Вода озёр куска: квадраты по клеткам — клетка озера и соседние с ней (берег рельефа проходит внутри,
## край воды прячет рельеф выше уровня). Уровень — уровень озера. Пусто — озёр нет.
static func lake_arrays(relief: Relief, cx: int, cz: int) -> Array:
	if not _lake_near(relief, cx, cz):
		return []
	var verts := PackedVector3Array()
	var w := relief.width
	var h := relief.height
	for lz in Relief.CHUNK_CELLS:
		for lx in Relief.CHUNK_CELLS:
			var cell := Vector2i(cx * Relief.CHUNK_CELLS + lx, cz * Relief.CHUNK_CELLS + lz)
			if cell.x >= w or cell.y >= h:
				continue
			var level := Relief.NO_LAKE
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var q := cell + Vector2i(dx, dz)
					if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h:
						continue
					var i := q.y * w + q.x
					if relief.lake[i] > 0.0:
						level = maxf(level, relief.lake_level[i])
			if level <= Relief.NO_LAKE:
				continue
			var x0 := lx * Relief.CELL
			var z0 := lz * Relief.CELL
			var y := level + LAKE_LIFT
			var a := Vector3(x0, y, z0)
			var b := Vector3(x0 + Relief.CELL, y, z0)
			var c2 := Vector3(x0, y, z0 + Relief.CELL)
			var d := Vector3(x0 + Relief.CELL, y, z0 + Relief.CELL)
			verts.append_array(PackedVector3Array([a, b, c2, b, d, c2]))
	if verts.is_empty():
		return []
	var norms := PackedVector3Array()
	norms.resize(verts.size())
	norms.fill(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	return arr


## Озеро у края соседнего куска (его половина клетки заходит в этот кусок).
static func _lake_near(relief: Relief, cx: int, cz: int) -> bool:
	var x0 := cx * Relief.CHUNK_CELLS - 1
	var z0 := cz * Relief.CHUNK_CELLS - 1
	for z in range(z0, z0 + Relief.CHUNK_CELLS + 2):
		for x in range(x0, x0 + Relief.CHUNK_CELLS + 2):
			if x >= 0 and z >= 0 and x < relief.width and z < relief.height and relief.lake[z * relief.width + x] > 0.0:
				return true
	return false

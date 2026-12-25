extends RefCounted
## Генерация куска мира для пробы 3D: карта высот, река, маски леса, лугов и полей.
## Всё детерминировано по seed (FastNoiseLite с заданным seed, RandomNumberGenerator с seed).
## Координаты: x — восток, z — юг; море на юге и юго-западе, горы на севере.

const SIZE := 256  # клеток по стороне (метров в «макетных» единицах)
const MASK_RES := 512  # разрешение текстуры масок
const SEA_DEPTH := 7.0
const MOUNTAIN_HEIGHT := 48.0
const SMOOTH_PASSES := 1  # сглаживание шума до эрозии
## Эрозия (#198): капли воды размывают склоны и уносят грунт вниз (промоины, конусы выноса),
## осыпание (термическая эрозия) срезает слишком крутые места — горы без острых игл.
const EROSION_DROPS := 70000  # #220: больше капель — глубже промоины и ущелья в горах
const EROSION_STEPS := 40
const EROSION_INERTIA := 0.3  # насколько капля держит направление
const EROSION_CAPACITY := 1.2  # сколько грунта уносит капля (от скорости и уклона)
const EROSION_RADIUS := 2  # радиус кисти размыва, клеток
const EROSION_MIN_SLOPE := 0.02
const EROSION_ERODE := 0.35
const EROSION_DEPOSIT := 0.25
const EROSION_EVAPORATE := 0.025
const EROSION_GRAVITY := 4.0
const EROSION_MIN_START := 2.0  # капли падают только на сушу выше этой высоты
const EROSION_PLAIN := 2.5  # ниже — размыва нет, выше нарастает за 4 единицы высоты
const CURVATURE_GAIN := 0.09  # кривизна рельефа → маска гребней и ложбин
const THERMAL_PASSES := 30
const THERMAL_TALUS := 0.85  # предельная разница высот соседних клеток (≈40°), выше — осыпается
const THERMAL_RATE := 0.5
const PLAIN_HILLS := 3.2
const RIVER_DEPTH := 1.3
const RIVER_SOURCE := Vector2(152.0, 62.0)
const SETTLEMENT_POS := Vector2(118.0, 168.0)
const SETTLEMENT_CLEARING := 13.0  # вокруг поселения леса нет (вырублен)
## Кусок настоящего мира (#181): высоты клеток мира (≈ −0.3…1, 0 — уровень моря) → высоты рельефа.
const WORLD_LAND_SCALE := 10.0  # высота равнин на единицу высоты мира
const WORLD_MOUNT_FROM := 0.22  # с какой высоты мира начинаются горы
const WORLD_MOUNT_FULL := 0.6
const WORLD_MOUNT_BASE := 12.0  # подъём горной страны
const WORLD_RIDGE := 40.0  # хребты и пики поверх подъёма
const WORLD_COAST := 3.0  # «сушность» на единицу высоты мира (как резко берег уходит в глубину)
const WORLD_COAST_WARP := 3.5  # изгибы берега, клеток рельефа
const WORLD_FOREST_SHIFT := 0.6
const WORLD_RIVER_WIDTH := Vector2(0.45, 0.95)  # ширина реки: база и прибавка на единицу ширины в мире
const WORLD_RIVER_MEANDER := 3.2  # размах излучин, клеток рельефа
const RIVER_SUBDIV := 3  # сглаживание ломаной русла (срезание углов)
## #220: исток реки — ниже гребней: верховье, где вода ниже земли больше чем на столько, отрезается
## (иначе русло прорезает хребет отвесной щелью)
const RIVER_MAX_CUT := 2.2
const RIVER_MAX_SLOPE := 0.22  # круче (падение на единицу пути) — уже не река, а водопад по склону: верховье отрезается
const RIVER_TRIM_ABOVE := 10.0  # обрезаем только в горах; через низкие холмы река прорезает долину
const RIVER_HEAD_NARROW := 24  # первые точки после истока — ручей: ширина растёт от 40 % до полной
## Верхняя граница леса (#220): выше — альпийские луга, скалы и снег; неровная по шуму
const TREELINE := Vector2(19.0, 27.0)

var seed_value := 1
var settlement_pos := SETTLEMENT_POS
## Кусок настоящего мира (#181): данные из tests/export_region_3d.gd основного проекта; пусто — придуманный рельеф.
var world := {}
var rivers: Array = []  # все реки: {"points": Array[Vector3], "widths": PackedFloat32Array}; первая — главная
var heights := PackedFloat32Array()  # (SIZE+1)^2
var river_points: Array[Vector3] = []  # точки русла: x, высота поверхности воды, z
var river_widths: PackedFloat32Array = PackedFloat32Array()
var river_dist := PackedFloat32Array()  # расстояние до оси реки для каждой вершины
var mask_image: Image  # R — лес, G — сырость у реки, B — тропы, A — поле
var field_image: Image  # цвет поля (RGB)
var erosion_image: Image  # R — промоины (сколько воды стекло), G — осыпи и нанос; (SIZE+1)^2
var erosion_ms := 0
var rng := RandomNumberGenerator.new()

var _n_continent := FastNoiseLite.new()
var _n_ridge := FastNoiseLite.new()
var _n_hills := FastNoiseLite.new()
var _n_forest := FastNoiseLite.new()
var _n_warp := FastNoiseLite.new()


func _init(p_seed: int = 1) -> void:
	seed_value = p_seed
	rng.seed = p_seed
	_setup_noise(_n_continent, p_seed, 0.006, 4)
	_setup_noise(_n_ridge, p_seed + 11, 0.011, 5)
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_setup_noise(_n_hills, p_seed + 23, 0.03, 3)
	_setup_noise(_n_forest, p_seed + 37, 0.035, 4)
	_setup_noise(_n_warp, p_seed + 51, 0.05, 2)


func _setup_noise(n: FastNoiseLite, s: int, freq: float, octaves: int) -> void:
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves


func generate() -> void:
	if world.is_empty():
		_build_heights()
		_trace_river()
	else:
		_build_heights_world()
		_trace_rivers_world()
	_trim_river_heads()
	_carve_rivers()
	_build_masks()


func idx(x: int, z: int) -> int:
	return z * (SIZE + 1) + x


## Высота в любой точке (билинейно).
func height_at(x: float, z: float) -> float:
	x = clampf(x, 0.0, SIZE - 0.001)
	z = clampf(z, 0.0, SIZE - 0.001)
	var ix := int(x)
	var iz := int(z)
	var fx := x - ix
	var fz := z - iz
	var h00 := heights[idx(ix, iz)]
	var h10 := heights[idx(ix + 1, iz)]
	var h01 := heights[idx(ix, iz + 1)]
	var h11 := heights[idx(ix + 1, iz + 1)]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func normal_at(x: float, z: float) -> Vector3:
	var hl := height_at(x - 1.0, z)
	var hr := height_at(x + 1.0, z)
	var hu := height_at(x, z - 1.0)
	var hd := height_at(x, z + 1.0)
	return Vector3(hl - hr, 2.0, hu - hd).normalized()


## «Сушность» точки: < 0 — море, > 0 — суша.
func land_value(x: float, z: float) -> float:
	var fz := z / SIZE
	var fx := x / SIZE
	var e := 0.78 - fz * 1.05
	e += _n_continent.get_noise_2d(x, z) * 0.32
	# залив на западе
	e -= smoothstep(0.32, 0.0, fx) * 0.22 * smoothstep(0.35, 0.75, fz)
	# мыс на юго-востоке
	e += exp(-pow((fx - 0.78) / 0.09, 2.0)) * smoothstep(0.55, 0.85, fz) * 0.22
	# край куска мира уходит в море (чтобы не было обрыва у границы сетки)
	var edge := minf(minf(fx, 1.0 - fx), minf(fz, 1.0 - fz))
	e -= pow(smoothstep(0.3, 0.0, edge + _n_warp.get_noise_2d(x * 0.4, z * 0.4) * 0.07), 1.6) * 1.7
	return e


## Загрузить кусок мира из JSON (tests/export_region_3d.gd); вызвать до generate().
func load_world(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("probe3d: нет файла мира %s" % path)
		return false
	var data = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		push_error("probe3d: файл мира %s не читается" % path)
		return false
	world = data
	var cell := float(SIZE) / int(world.size)
	settlement_pos = Vector2(world.settlement.x + 0.5, world.settlement.y + 0.5) * cell
	return true


## Значение поля клеток мира (heights, forest, owner…) в точке рельефа: кубическая интерполяция по центрам клеток.
func world_value(key: String, x: float, z: float) -> float:
	var n: int = int(world.size)
	var arr: Array = world[key]
	var cell := float(SIZE) / n
	var gx := x / cell - 0.5
	var gz := z / cell - 0.5
	var ix := int(floor(gx))
	var iz := int(floor(gz))
	var fx := gx - ix
	var fz := gz - iz
	var rows := PackedFloat32Array()
	rows.resize(4)
	for j in 4:
		var cz := clampi(iz - 1 + j, 0, n - 1)
		var p := PackedFloat32Array()
		p.resize(4)
		for i in 4:
			p[i] = float(arr[cz * n + clampi(ix - 1 + i, 0, n - 1)])
		rows[j] = _cubic(p[0], p[1], p[2], p[3], fx)
	return _cubic(rows[0], rows[1], rows[2], rows[3], fz)


var _grids := {}


## То же поле, но из готовой сетки (SIZE+1)² с билинейной выборкой — для частых запросов (маски).
func world_grid_at(key: String, x: float, z: float) -> float:
	if not _grids.has(key):
		var g := PackedFloat32Array()
		g.resize((SIZE + 1) * (SIZE + 1))
		for gz in SIZE + 1:
			for gx in SIZE + 1:
				g[idx(gx, gz)] = world_value(key, gx, gz)
		_grids[key] = g
	var arr: PackedFloat32Array = _grids[key]
	x = clampf(x, 0.0, SIZE - 0.001)
	z = clampf(z, 0.0, SIZE - 0.001)
	var ix := int(x)
	var iz := int(z)
	var fx := x - ix
	var fz := z - iz
	var a := lerpf(arr[idx(ix, iz)], arr[idx(ix + 1, iz)], fx)
	var b := lerpf(arr[idx(ix, iz + 1)], arr[idx(ix + 1, iz + 1)], fx)
	return lerpf(a, b, fz)


static func _cubic(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	return p1 + 0.5 * t * (p2 - p0 + t * (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3 + t * (3.0 * (p1 - p2) + p3 - p0)))


## Рельеф по клеткам мира: берег — линия нулевой высоты (с изгибами шума), горы — там, где мир высокий,
## поверх — холмы и хребты шума; край куска уходит в море, как у придуманного рельефа.
func _build_heights_world() -> void:
	heights.resize((SIZE + 1) * (SIZE + 1))
	for z in SIZE + 1:
		for x in SIZE + 1:
			var wx := x + _n_warp.get_noise_2d(x * 0.7, z * 0.7) * WORLD_COAST_WARP
			var wz := z + _n_warp.get_noise_2d(x * 0.7 + 300.0, z * 0.7) * WORLD_COAST_WARP
			var wh := world_value("heights", wx, wz)
			var e := wh * WORLD_COAST + _n_continent.get_noise_2d(x, z) * 0.05
			var fx := float(x) / SIZE
			var fz := float(z) / SIZE
			var edge := minf(minf(fx, 1.0 - fx), minf(fz, 1.0 - fz))
			e -= pow(smoothstep(0.12, 0.0, edge + _n_warp.get_noise_2d(x * 0.25, z * 0.25) * 0.07), 1.6) * 1.7
			var mount := smoothstep(WORLD_MOUNT_FROM, WORLD_MOUNT_FULL, wh + _n_warp.get_noise_2d(x, z) * 0.06)
			var ridge := pow(_n_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 1.25)
			var hills := (_n_hills.get_noise_2d(x, z) * 0.5 + 0.5) * PLAIN_HILLS
			var land_h := 0.8 + hills * smoothstep(0.0, 0.25, e) + maxf(wh, 0.0) * WORLD_LAND_SCALE
			land_h += mount * (WORLD_MOUNT_BASE + ridge * WORLD_RIDGE) * smoothstep(0.0, 0.35, e)
			land_h += smoothstep(0.0, 0.1, e) * 1.6
			var sea_h := -SEA_DEPTH * pow(smoothstep(0.0, -0.3, e), 1.5) - 0.5
			heights[idx(x, z)] = lerpf(sea_h, land_h, smoothstep(-0.02, 0.05, e))
	for pass_i in SMOOTH_PASSES:
		_smooth()
	var t0 := Time.get_ticks_msec()
	_erode()
	erosion_ms = Time.get_ticks_msec() - t0


## Реки мира: ломаные по клеткам → сглаженные излучистые русла; уровень воды не растёт вниз по течению.
## Главная — с самым большим расходом (самая широкая в устье).
func _trace_rivers_world() -> void:
	rivers.clear()
	var cell := float(SIZE) / int(world.size)
	for line in world.rivers:
		var pts: Array[Vector2] = []
		var wid := PackedFloat32Array()
		for c in line:
			pts.append(Vector2(c[0] + 0.5, c[1] + 0.5) * cell)
			wid.append(float(c[2]))
		for k in RIVER_SUBDIV:
			var np: Array[Vector2] = [pts[0]]
			var nw := PackedFloat32Array([wid[0]])
			for i in pts.size() - 1:
				np.append(pts[i].lerp(pts[i + 1], 0.25))
				np.append(pts[i].lerp(pts[i + 1], 0.75))
				nw.append(lerpf(wid[i], wid[i + 1], 0.25))
				nw.append(lerpf(wid[i], wid[i + 1], 0.75))
			np.append(pts[pts.size() - 1])
			nw.append(wid[wid.size() - 1])
			pts = np
			wid = nw
		var points: Array[Vector3] = []
		var widths := PackedFloat32Array()
		var level := INF
		var started := false
		for i in pts.size():
			var p := pts[i]
			var dir := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := Vector2(-dir.y, dir.x)
			p += side * _n_warp.get_noise_2d(p.x * 0.9, p.y * 0.9) * WORLD_RIVER_MEANDER
			var h := height_at(p.x, p.y)
			if not started:
				if h < 0.3:
					continue  # река входит в кусок из-за края (там море) — начинаем на суше
				started = true
				level = h
			level = minf(level - 0.03, h)
			points.append(Vector3(p.x, maxf(level, 0.02), p.y))
			widths.append(WORLD_RIVER_WIDTH.x + wid[i] * WORLD_RIVER_WIDTH.y)
			if h < 0.1:
				break
		if points.size() >= 3:
			rivers.append({"points": points, "widths": widths, "flow": widths[widths.size() - 1]})
	rivers.sort_custom(func(a, b): return a.flow > b.flow)
	if not rivers.is_empty():
		river_points = rivers[0].points
		river_widths = rivers[0].widths


func _build_heights() -> void:
	heights.resize((SIZE + 1) * (SIZE + 1))
	for z in SIZE + 1:
		for x in SIZE + 1:
			var e := land_value(x, z)
			var fz := float(z) / SIZE
			var mount_mask := smoothstep(0.55, 0.12, fz + _n_warp.get_noise_2d(x, z) * 0.12)
			var ridge := (_n_ridge.get_noise_2d(x, z) * 0.5 + 0.5)
			ridge = pow(ridge, 1.25)
			var hills := (_n_hills.get_noise_2d(x, z) * 0.5 + 0.5) * PLAIN_HILLS
			var land_h := 0.8 + hills * smoothstep(0.0, 0.25, e) + ridge * MOUNTAIN_HEIGHT * mount_mask * smoothstep(0.0, 0.35, e)
			land_h += smoothstep(0.0, 0.6, e) * 4.0 + smoothstep(0.0, 0.1, e) * 1.6
			var sea_h := -SEA_DEPTH * pow(smoothstep(0.0, -0.3, e), 1.5) - 0.5
			var h := lerpf(sea_h, land_h, smoothstep(-0.02, 0.05, e))
			heights[idx(x, z)] = h
	for pass_i in SMOOTH_PASSES:
		_smooth()
	var t0 := Time.get_ticks_msec()
	_erode()
	erosion_ms = Time.get_ticks_msec() - t0


func _smooth() -> void:
	var src := heights.duplicate()
	for z in range(1, SIZE):
		for x in range(1, SIZE):
			var i := idx(x, z)
			var s := src[i] * 4.0 + src[i - 1] + src[i + 1] + src[i - SIZE - 1] + src[i + SIZE + 1]
			heights[i] = s / 8.0


## Эрозия: сначала осыпание крутых мест, потом капли (размыв и нанос), потом снова осыпание
## и лёгкое сглаживание. Пишет erosion_image для шейдера рельефа.
func _erode() -> void:
	var n := SIZE + 1
	var flow := PackedFloat32Array()
	flow.resize(n * n)
	flow.fill(0.0)
	var depo := PackedFloat32Array()
	depo.resize(n * n)
	depo.fill(0.0)
	_thermal(THERMAL_PASSES / 2, depo)
	var h := heights
	# кисть размыва: клетки в круге, вес убывает к краю, сумма весов = 1
	var brush_off := PackedInt32Array()
	var brush_w := PackedFloat32Array()
	var wsum := 0.0
	for oz in range(-EROSION_RADIUS, EROSION_RADIUS + 1):
		for ox in range(-EROSION_RADIUS, EROSION_RADIUS + 1):
			var r := sqrt(ox * ox + oz * oz)
			if r <= EROSION_RADIUS:
				brush_off.append(oz * n + ox)
				brush_w.append(1.0 - r / (EROSION_RADIUS + 1.0))
				wsum += 1.0 - r / (EROSION_RADIUS + 1.0)
	for k in brush_w.size():
		brush_w[k] /= wsum
	var erng := RandomNumberGenerator.new()
	erng.seed = seed_value * 7717 + 1
	for d in EROSION_DROPS:
		var px := erng.randf_range(1.0, SIZE - 2.0)
		var pz := erng.randf_range(1.0, SIZE - 2.0)
		var tries := 0
		while h[int(pz) * n + int(px)] < EROSION_MIN_START and tries < 20:
			px = erng.randf_range(1.0, SIZE - 2.0)
			pz = erng.randf_range(1.0, SIZE - 2.0)
			tries += 1
		if tries >= 20:
			continue
		var dx := 0.0
		var dz := 0.0
		var speed := 1.0
		var water := 1.0
		var sed := 0.0
		for step in EROSION_STEPS:
			var ix := int(px)
			var iz := int(pz)
			var fx := px - ix
			var fz := pz - iz
			var i00 := iz * n + ix
			var h00 := h[i00]
			var h10 := h[i00 + 1]
			var h01 := h[i00 + n]
			var h11 := h[i00 + n + 1]
			var gx := (h10 - h00) * (1.0 - fz) + (h11 - h01) * fz
			var gz := (h01 - h00) * (1.0 - fx) + (h11 - h10) * fx
			var hcur := lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)
			dx = dx * EROSION_INERTIA - gx * (1.0 - EROSION_INERTIA)
			dz = dz * EROSION_INERTIA - gz * (1.0 - EROSION_INERTIA)
			var len := sqrt(dx * dx + dz * dz)
			if len < 0.0001:
				var a := erng.randf() * TAU
				dx = cos(a)
				dz = sin(a)
			else:
				dx /= len
				dz /= len
			var nx := px + dx
			var nz := pz + dz
			if nx < 1.0 or nz < 1.0 or nx >= SIZE - 1.0 or nz >= SIZE - 1.0:
				break
			var jx := int(nx)
			var jz := int(nz)
			var gfx := nx - jx
			var gfz := nz - jz
			var j00 := jz * n + jx
			var hnew := lerpf(lerpf(h[j00], h[j00 + 1], gfx), lerpf(h[j00 + n], h[j00 + n + 1], gfx), gfz)
			var dh := hnew - hcur
			var cap := maxf(-dh, EROSION_MIN_SLOPE) * speed * water * EROSION_CAPACITY
			var w00 := (1.0 - fx) * (1.0 - fz)
			var w10 := fx * (1.0 - fz)
			var w01 := (1.0 - fx) * fz
			var w11 := fx * fz
			if sed > cap or dh > 0.0:
				# нанос: в ямку — сколько нужно, чтобы её заполнить, иначе — излишек
				var amount := minf(dh, sed) if dh > 0.0 else (sed - cap) * EROSION_DEPOSIT
				sed -= amount
				h[i00] += amount * w00
				h[i00 + 1] += amount * w10
				h[i00 + n] += amount * w01
				h[i00 + n + 1] += amount * w11
				depo[i00] += amount
			else:
				# размыв кистью радиуса EROSION_RADIUS (иначе капли роют острые ямки и иглы)
				# равнины почти не размываются (иначе низины у моря уходят под песок)
				var amount := minf((cap - sed) * EROSION_ERODE, -dh) * clampf((hcur - EROSION_PLAIN) / 4.0, 0.0, 1.0)
				sed += amount
				var cx := int(px + 0.5)
				var cz := int(pz + 0.5)
				if cx < EROSION_RADIUS or cz < EROSION_RADIUS or cx > SIZE - EROSION_RADIUS or cz > SIZE - EROSION_RADIUS:
					break
				var ci := cz * n + cx
				for k in brush_off.size():
					h[ci + brush_off[k]] -= amount * brush_w[k]
			flow[i00] += water
			speed = sqrt(maxf(0.0, speed * speed - dh * EROSION_GRAVITY))
			water *= 1.0 - EROSION_EVAPORATE
			px = nx
			pz = nz
			if hnew < 0.3:
				break
	heights = h
	_thermal(THERMAL_PASSES - THERMAL_PASSES / 2, depo)
	_smooth()
	# маска для шейдера: промоины — по логарифму стока, осыпи — по наносу,
	# B — кривизна (#220): > 0,5 — ложбины и кары (тень, снег держится), < 0,5 — гребни и рёбра (светлее)
	erosion_image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	var hh := heights
	for z in n:
		for x in n:
			var i := z * n + x
			var f := clampf(log(1.0 + flow[i]) / 4.0 - 0.15, 0.0, 1.0)
			var g := clampf(depo[i] * 2.5, 0.0, 1.0)
			var c := 0.5
			if x >= 2 and z >= 2 and x < n - 2 and z < n - 2:
				var lap := hh[i - 2] + hh[i + 2] + hh[i - 2 * n] + hh[i + 2 * n] - 4.0 * hh[i]
				c = clampf(0.5 + lap * CURVATURE_GAIN, 0.0, 1.0)
			erosion_image.set_pixel(x, z, Color(f, g, c, 1.0))


## Осыпание: где сосед ниже больше чем на THERMAL_TALUS, часть грунта сползает к нему (копится в depo).
func _thermal(passes: int, depo: PackedFloat32Array) -> void:
	var n := SIZE + 1
	var offs := [-1, 1, -n, n]
	for p in passes:
		var src := heights.duplicate()
		var h := heights
		for z in range(1, SIZE):
			for x in range(1, SIZE):
				var i := z * n + x
				var hi := src[i]
				if hi < 0.5:
					continue
				for o in offs:
					var diff: float = hi - src[i + o]
					if diff > THERMAL_TALUS:
						var mv: float = (diff - THERMAL_TALUS) * THERMAL_RATE * 0.25
						h[i] -= mv
						h[i + o] += mv
						depo[i + o] += mv
		heights = h


## Русло: извилистая линия от гор к морю, высота воды не растёт вниз по течению.
func _trace_river() -> void:
	river_points.clear()
	river_widths.clear()
	var p := RIVER_SOURCE
	var dir := Vector2(0.15, 1.0).normalized()
	var step := 1.5
	var level := height_at(p.x, p.y)
	var i := 0
	while i < 400:
		# меандры: направление слегка поворачивает по шуму, тянется на юг
		var turn := _n_warp.get_noise_2d(p.x * 1.7, p.y * 1.7) * 0.9
		dir = dir.rotated(turn * 0.25).lerp(Vector2(0.0, 1.0), 0.08).normalized()
		p += dir * step
		var h := height_at(p.x, p.y)
		level = minf(level - 0.04, h)
		var t := clampf(float(i) / 140.0, 0.0, 1.0)
		river_points.append(Vector3(p.x, maxf(level, 0.02), p.y))
		river_widths.append(lerpf(0.7, 2.2, t))
		if h < 0.1:
			break
		i += 1
	# сглаживаем уровень воды (без подъёмов)
	for k in range(1, river_points.size()):
		var a := river_points[k - 1]
		var b := river_points[k]
		if b.y > a.y:
			b.y = a.y
			river_points[k] = b
	rivers = [{"points": river_points, "widths": river_widths}]


## Отрезать верховья рек, где уровень воды глубоко под землёй (русло шло бы щелью сквозь хребет):
## река начинается после последней такой точки — как родник у подножия.
func _trim_river_heads() -> void:
	var kept: Array = []
	for r in rivers:
		var pts: Array[Vector3] = r.points
		var start := 0
		for k in pts.size():
			var ground := height_at(pts[k].x, pts[k].z)
			if ground < RIVER_TRIM_ABOVE:
				continue
			if ground - pts[k].y > RIVER_MAX_CUT:
				start = k + 1
			if k >= 3:
				var run := Vector2(pts[k].x - pts[k - 3].x, pts[k].z - pts[k - 3].z).length()
				if (pts[k - 3].y - pts[k].y) / maxf(run, 0.01) > RIVER_MAX_SLOPE:
					start = k + 1
		if pts.size() - start < 4:
			continue
		var np: Array[Vector3] = []
		var nw := PackedFloat32Array()
		for k in range(start, pts.size()):
			np.append(pts[k])
			nw.append(r.widths[k] * lerpf(0.4, 1.0, clampf(float(k - start) / RIVER_HEAD_NARROW, 0.0, 1.0)))
		r.points = np
		r.widths = nw
		kept.append(r)
	rivers = kept
	if not rivers.is_empty():
		river_points = rivers[0].points
		river_widths = rivers[0].widths


## Русла всех рек в рельефе: дно, берега; river_dist — расстояние до ближайшей оси (в ширинах реки).
func _carve_rivers() -> void:
	river_dist.resize(heights.size())
	river_dist.fill(1.0e6)
	var bed := PackedFloat32Array()
	bed.resize(heights.size())
	bed.fill(0.0)
	var reach := 9
	var segs: Array = []
	for r in rivers:
		var pts: Array[Vector3] = r.points
		for k in pts.size() - 1:
			segs.append([pts[k], pts[k + 1], r.widths[k]])
	for sg in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var a2 := Vector2(a.x, a.z)
		var b2 := Vector2(b.x, b.z)
		var w: float = sg[2]
		for z in range(int(a.z) - reach, int(a.z) + reach + 1):
			if z < 0 or z > SIZE:
				continue
			for x in range(int(a.x) - reach, int(a.x) + reach + 1):
				if x < 0 or x > SIZE:
					continue
				var q := Vector2(x, z)
				var ab := b2 - a2
				var tt := clampf((q - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
				var d := q.distance_to(a2 + ab * tt) / w
				var id := idx(x, z)
				if d < river_dist[id]:
					river_dist[id] = d
					bed[id] = lerpf(a.y, b.y, tt)
	for id in heights.size():
		var d := river_dist[id]
		if d > 2.6:
			continue
		var water := bed[id]
		var bottom := water - RIVER_DEPTH * (1.0 - smoothstep(0.0, 1.0, d) * 0.7)
		var h := heights[id]
		# берег: от дна до чуть выше воды, дальше — исходный рельеф
		var bank := lerpf(bottom, water + 0.35, smoothstep(0.6, 1.3, d))
		var carved := minf(h, bank)
		heights[id] = lerpf(carved, h, smoothstep(1.3, 2.6, d)) if h > bank else h


func _build_masks() -> void:
	mask_image = Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_RGBA8)
	field_image = Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_RGBA8)
	field_image.fill(Color(0.5, 0.45, 0.3, 1.0))
	var scale := float(SIZE) / MASK_RES
	# поля: лоскуты вокруг поселения, повернуты по долине
	var fields := _make_fields()
	for py in MASK_RES:
		for px in MASK_RES:
			var x := (px + 0.5) * scale
			var z := (py + 0.5) * scale
			var h := height_at(x, z)
			var n := normal_at(x, z)
			var slope := 1.0 - n.y
			var rd := _river_dist_at(x, z)
			var forest := _n_forest.get_noise_2d(x, z) * 0.5 + 0.5
			if not world.is_empty():
				# лесистость клеток мира сдвигает порог: густой лес — почти сплошной, степь — редкие рощи
				forest += (world_grid_at("forest", x, z) - 0.5) * WORLD_FOREST_SHIFT
			forest = smoothstep(0.47, 0.6, forest)
			var tl := lerpf(TREELINE.x, TREELINE.y, _n_hills.get_noise_2d(x * 2.0, z * 2.0) * 0.5 + 0.5)
			forest *= smoothstep(0.6, 1.6, h) * smoothstep(tl + 2.0, tl - 3.0, h) * smoothstep(0.55, 0.35, slope)
			forest *= smoothstep(1.2, 2.5, rd)
			forest *= smoothstep(SETTLEMENT_CLEARING * 0.7, SETTLEMENT_CLEARING, Vector2(x, z).distance_to(settlement_pos))
			var wet := smoothstep(4.0, 1.2, rd) * smoothstep(-0.2, 0.4, h)
			var field := 0.0
			var fcol := Color(0, 0, 0)
			var sp := Vector2(x, z)
			if sp.distance_to(settlement_pos) < 48.0:
				for f in fields:
					var local: Vector2 = (sp - f.center).rotated(-f.angle)
					if absf(local.x) < f.half.x and absf(local.y) < f.half.y:
						field = 1.0
						fcol = f.color
						break
			field *= smoothstep(1.3, 2.4, rd) * smoothstep(0.3, 0.9, h) * smoothstep(0.25, 0.12, slope)
			if field > 0.0:
				forest = 0.0
			# тропа от поселения вдоль реки и к морю
			var path := _path_mask(sp)
			mask_image.set_pixel(px, py, Color(forest, wet, path, field))
			if field > 0.0:
				field_image.set_pixel(px, py, fcol)


func _river_dist_at(x: float, z: float) -> float:
	var ix := clampi(int(round(x)), 0, SIZE)
	var iz := clampi(int(round(z)), 0, SIZE)
	return river_dist[idx(ix, iz)]


var _paths: Array = []


func _path_mask(p: Vector2) -> float:
	if _paths.is_empty():
		_paths = [
			[settlement_pos, settlement_pos + Vector2(-50, 40)],
			[settlement_pos, settlement_pos + Vector2(30, -55)],
			[settlement_pos, settlement_pos + Vector2(60, 25)],
		]
	var best := 99.0
	for seg in _paths:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var c := a + ab * t
		# лёгкий изгиб тропы
		var d := p.distance_to(c) + _n_warp.get_noise_2d(p.x * 3.0, p.y * 3.0) * 0.6
		best = minf(best, d)
	return smoothstep(0.75, 0.25, best)


func _make_fields() -> Array:
	var out := []
	var palette := [
		Color(0.78, 0.66, 0.36),  # спелая рожь
		Color(0.70, 0.62, 0.30),
		Color(0.47, 0.55, 0.25),  # всходы
		Color(0.55, 0.42, 0.28),  # пашня
		Color(0.62, 0.58, 0.32),
		Color(0.42, 0.50, 0.24),
	]
	var count := 34
	var tries := 0
	while out.size() < count and tries < 600:
		tries += 1
		var ang := rng.randf_range(-0.5, 0.5) + 0.35
		var c := settlement_pos + Vector2(rng.randf_range(-40, 40), rng.randf_range(-36, 36))
		if c.distance_to(settlement_pos) < 9.0 or c.distance_to(settlement_pos) > 44.0:
			continue
		if height_at(c.x, c.y) < 0.6 or _river_dist_at(c.x, c.y) < 2.5:
			continue
		var half := Vector2(rng.randf_range(2.0, 4.2), rng.randf_range(3.5, 7.5))
		var col: Color = palette[rng.randi() % palette.size()]
		col = col.lightened(rng.randf_range(-0.06, 0.06))
		# не накладываем лоскуты друг на друга слишком сильно
		var ok := true
		for f in out:
			if f.center.distance_to(c) < (f.half.x + half.x) * 0.9:
				ok = false
				break
		if ok:
			out.append({"center": c, "half": half, "angle": ang, "color": col})
	return out

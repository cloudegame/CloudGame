extends RefCounted
## Рельеф 3D-карты мира (#217) прямо по клеткам GameWorld.map — без выгрузки в файл, как в пробе 3D (#181),
## только на весь мир и кусками. Клетка мира = CELL единиц рельефа (как в пробе: 8).
##
## Высота точки: высота клеток мира (кубический B-сплайн по центрам клеток, со сдвигом шумом — изрезанный берег)
## задаёт берег (линия нулевой высоты), равнины и горную страну; поверх — холмы и хребты шума (формулы пробы
## terrain_gen.gd, без дорогой эрозии). Озёра — чаша ниже уровня озера, реки — русла по линиям рек карты
## (MapData.rivers: сток генератора, сглаженный), уровень воды не растёт вниз по течению.
##
## Горы (#230): эрозия по плиткам (erosion3d.gd — промоины, осыпи, кривизна для шейдера) у ближних кусков;
## верховья рек, которые шли бы щелью сквозь хребет, отрезаются (как _trim_river_heads пробы); граница леса
## и снега — по широте и холоду клетки (treeline, snow_line — общие формулы с terrain.gdshader).
##
## После setup() объект только читается: куски строятся в потоках (WorkerThreadPool) — build_grid() и
## деревья (forest3d.gd) не меняют его переменных; кэш плиток эрозии охраняет Mutex (erosion3d.gd).
## Только отображение: мир (scripts/sim) не меняется.

const Erosion3D = preload("res://scripts/view/world3d/erosion3d.gd")

const CELL := 8.0  # единиц рельефа на клетку мира
const CHUNK_CELLS := 16  # сторона куска в клетках
const CHUNK := CELL * CHUNK_CELLS  # сторона куска в единицах
## Ступени детализации (LOD): шаг сетки рельефа куска в единицах. 0 — ближняя (с руслами рек и деревьями).
const LOD_STEPS := [1.0, 2.0, 4.0, 8.0, 16.0]
const CARVE_MAX_LOD := 2  # русла рек прорезаются в кусках до этой детализации (дальше реки тоньше шага)
const EROSION_MAX_LOD := 2  # эрозия гор — у кусков до этой детализации (дальше промоины тоньше шага)

## Высоты — как в пробе (terrain_gen.gd, _build_heights_world), высота мира — над уровнем моря.
const SEA_DEPTH := 7.0
const LAND_SCALE := 10.0  # высота равнин на единицу высоты мира
const MOUNT_FROM := 0.22  # с какой высоты мира начинаются горы
const MOUNT_FULL := 0.6
const MOUNT_BASE := 12.0  # подъём горной страны
const RIDGE := 40.0  # хребты и пики поверх подъёма
const COAST := 3.0  # «сушность» на единицу высоты мира (как резко берег уходит в глубину)
const COAST_WARP := 3.5  # изгибы берега, единиц
const PLAIN_HILLS := 3.2
## Озёра: чаша глубиной LAKE_DEPTH под уровнем озера; берег вокруг — не ниже уровня + LAKE_RIM.
const LAKE_DEPTH := 1.8
const LAKE_RIM := 0.5
const LAKE_SHORE := Vector2(0.08, 0.36)  # берег опускается до LAKE_RIM над водой при такой доле озера под точкой
const LAKE_BOWL := 0.6  # с такой доли — дно чаши (край воды — lake_edge в lake.gdshader, 0.42…0.5)
const LAKE_NEAR := 2  # клеток вокруг озера, где берег знает уровень озера
const NO_LAKE := -1000.0
## Реки (как в пробе): ширина = база + ширина в мире (доли клетки) × прибавка; русло глубиной RIVER_DEPTH.
const RIVER_WIDTH := Vector2(0.45, 0.95)
const RIVER_DEPTH := 1.3
const RIVER_DROP := 0.03  # уровень воды падает хотя бы на столько за точку русла
const RIVER_REACH := 2.6  # русло и берега — на столько ширин от оси
const RIVER_END_HEIGHT := 0.1  # река кончается, где рельеф ниже этого (море)
## Верховья рек в горах (#230, как _trim_river_heads пробы): где вода глубже RIVER_MAX_CUT под землёй (русло
## шло бы щелью сквозь хребет) или падает круче RIVER_MAX_SLOPE (водопад по склону), река отрезается —
## начинается ниже, как родник у подножия; первые RIVER_HEAD_NARROW единиц пути — ручей (уже).
const RIVER_MAX_CUT := 2.2
const RIVER_MAX_SLOPE := 0.22
const RIVER_TRIM_ABOVE := 10.0  # обрезаем только в горах; через низкие холмы река прорезает долину
const RIVER_HEAD_NARROW := 40.0
const RIVER_HEAD_WIDTH := 0.4  # ширина у истока — доля полной
## Граница леса и снега (#230): в тёплых низких широтах выше, в холодных и у полюсов ниже (единицы высоты).
const TREELINE_WARM := 34.0
const TREELINE_COLD := 20.0
const TREELINE_SPREAD := 6.0  # неровность границы леса (шум), единиц
const SNOW_WARM := 54.0
const SNOW_COLD := 36.0
## Лес (общая формула с шейдером рельефа — terrain.gdshader, forest_mask): шум + сдвиг лесистостью клетки.
const FOREST_NOISE_SIZE := 512  # сторона бесшовной картинки шума леса
const FOREST_NOISE_FREQ := 0.011  # частота шума на пиксель картинки
const FOREST_NOISE_UNITS := 160.0  # картинка шума леса укладывается на столько единиц рельефа
const FOREST_SHIFT := 0.6
const FOREST_EDGE := Vector2(0.47, 0.6)  # порог шума: ниже — поляна, выше — сплошной лес

## Каналы картинки клеток cell_tex (RGBA8, читают шейдер и деревья): R лес, G сырость, B сухость, A холод.
## Сухость и холод по биомам генератора (WorldMap.BIOME_*).
const DRY_BY_BIOME := {5: 0.35, 6: 0.75, 12: 0.55, 13: 1.0}  # степь, полупустыня, саванна, жаркая пустыня
const COLD_BY_BIOME := {1: 0.65, 2: 0.4, 8: 0.25, 9: 1.0}  # тундра, тайга, горы, снега
const WET_SWAMP := 1.0
const WET_RIVER := 0.5
const WET_JUNGLE := 0.4
const WET_MOISTURE := 0.3

var width := 0  # клеток
var height := 0
var seed_value := 1
var size_units := Vector2.ZERO  # размер мира в единицах
var chunks := Vector2i.ZERO  # кусков по сторонам
var wh := PackedFloat32Array()  # высота клетки над уровнем моря
var lake := PackedFloat32Array()  # 1 — клетка озера
var lake_level := PackedFloat32Array()  # уровень ближнего озера (у клеток озера и LAKE_NEAR вокруг), иначе NO_LAKE
var cells := PackedByteArray()  # cell_tex: RGBA на клетку
var forest_noise := PackedByteArray()  # R-канал картинки шума леса (FOREST_NOISE_SIZE²)
var forest_noise_image: Image
## Реки: точки (x, уровень воды, z) и полуширина русла (единицы) — по рекам; отрезки — по кускам.
var rivers: Array = []  # {"points": PackedVector3Array, "widths": PackedFloat32Array, "along": PackedFloat32Array}
var river_segments := {}  # Vector2i куска → PackedInt32Array: [река, точка, река, точка, …] отрезков рядом
var setup_ms := 0
var erosion := Erosion3D.new()

var _n_continent := FastNoiseLite.new()
var _n_ridge := FastNoiseLite.new()
var _n_hills := FastNoiseLite.new()
var _n_warp := FastNoiseLite.new()


## Данные мира: map — WorldMap, sea_level — уровень моря мира, river_lines/river_widths — MapData.rivers и
## MapData.river_widths (клетки). Пустые реки — без рек (тесты).
func setup(map, sea_level: float, p_seed: int, river_lines: Array = [], river_widths: Array = []) -> void:
	var t0 := Time.get_ticks_msec()
	width = map.width
	height = map.height
	seed_value = p_seed
	size_units = Vector2(width, height) * CELL
	chunks = Vector2i(ceili(float(width) / CHUNK_CELLS), ceili(float(height) / CHUNK_CELLS))
	_setup_noise(_n_continent, p_seed, 0.006, 4)
	_setup_noise(_n_ridge, p_seed + 11, 0.011, 5)
	_n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_setup_noise(_n_hills, p_seed + 23, 0.03, 3)
	_setup_noise(_n_warp, p_seed + 51, 0.05, 2)
	var n: int = width * height
	wh.resize(n)
	lake.resize(n)
	cells.resize(n * 4)
	for i in n:
		wh[i] = map.heights[i] - sea_level
		var water: int = map.water[i]
		var is_lake: bool = (water & map.WATER_LAKE) != 0
		lake[i] = 1.0 if is_lake else 0.0
		var b: int = map.biome[i]
		var sea: bool = (water & map.WATER_SEA) != 0
		cells[i * 4] = 0 if sea or is_lake else int(clampf(map.forest[i], 0.0, 1.0) * 255.0)
		var wet: float = map.moisture[i] * WET_MOISTURE
		if b == map.BIOME_SWAMP:
			wet = WET_SWAMP
		elif b == map.BIOME_JUNGLE:
			wet = maxf(wet, WET_JUNGLE)
		if (water & map.WATER_RIVER) != 0:
			wet = maxf(wet, WET_RIVER)
		cells[i * 4 + 1] = int(clampf(wet, 0.0, 1.0) * 255.0)
		cells[i * 4 + 2] = int(float(DRY_BY_BIOME.get(b, 0.0)) * 255.0)
		cells[i * 4 + 3] = int(float(COLD_BY_BIOME.get(b, 0.0)) * 255.0)
	_build_forest_noise()
	_build_lake_levels(map)
	_build_rivers(river_lines, river_widths)
	erosion.setup(self)
	setup_ms = Time.get_ticks_msec() - t0


static func _setup_noise(nz: FastNoiseLite, s: int, freq: float, octaves: int) -> void:
	nz.seed = s
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.frequency = freq
	nz.fractal_type = FastNoiseLite.FRACTAL_FBM
	nz.fractal_octaves = octaves


## Картинка клеток для шейдера рельефа (R лес, G сырость, B сухость, A холод).
func cell_image() -> Image:
	return Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, cells)


func _build_forest_noise() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = seed_value + 37
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = FOREST_NOISE_FREQ
	fn.fractal_octaves = 4
	var img := fn.get_seamless_image(FOREST_NOISE_SIZE, FOREST_NOISE_SIZE)
	img.convert(Image.FORMAT_RGBA8)
	forest_noise_image = img
	var data := img.get_data()
	forest_noise.resize(FOREST_NOISE_SIZE * FOREST_NOISE_SIZE)
	for i in forest_noise.size():
		forest_noise[i] = data[i * 4]


## Шум леса в точке (как texture(forest_noise, p / FOREST_NOISE_UNITS).r с линейным фильтром).
func forest_noise_at(x: float, z: float) -> float:
	var s := float(FOREST_NOISE_SIZE)
	var u := x / FOREST_NOISE_UNITS * s - 0.5
	var v := z / FOREST_NOISE_UNITS * s - 0.5
	var ix := floori(u)
	var iz := floori(v)
	var fx := u - ix
	var fz := v - iz
	var x0 := posmod(ix, FOREST_NOISE_SIZE)
	var x1 := posmod(ix + 1, FOREST_NOISE_SIZE)
	var z0 := posmod(iz, FOREST_NOISE_SIZE) * FOREST_NOISE_SIZE
	var z1 := posmod(iz + 1, FOREST_NOISE_SIZE) * FOREST_NOISE_SIZE
	var a := lerpf(forest_noise[z0 + x0], forest_noise[z0 + x1], fx)
	var b := lerpf(forest_noise[z1 + x0], forest_noise[z1 + x1], fx)
	return lerpf(a, b, fz) / 255.0


## Канал картинки клеток (0 лес, 1 сырость, 2 сухость, 3 холод) в точке: B-сплайн, как в шейдере.
func cell_value(channel: int, x: float, z: float) -> float:
	var sx := x / CELL - 0.5
	var sz := z / CELL - 0.5
	var ix := floori(sx)
	var iz := floori(sz)
	var wx := _weights(sx - ix)
	var wz := _weights(sz - iz)
	var sum := 0.0
	for j in 4:
		var cz := clampi(iz - 1 + j, 0, height - 1) * width
		var row := 0.0
		for i in 4:
			row += cells[(cz + clampi(ix - 1 + i, 0, width - 1)) * 4 + channel] * wx[i]
		sum += row * wz[j]
	return sum / 255.0


## Лесистость точки 0…1 (та же формула, что forest_mask в terrain.gdshader): h — высота, slope — 1 − нормаль.y.
func forest_mask(x: float, z: float, h: float, slope: float) -> float:
	var f := forest_noise_at(x, z) + (cell_value(0, x, z) - 0.5) * FOREST_SHIFT
	f = smoothstep(FOREST_EDGE.x, FOREST_EDGE.y, f)
	var tl := treeline(x, z)
	return f * smoothstep(0.6, 1.6, h) * smoothstep(tl + 3.0, tl - 3.0, h) * smoothstep(0.55, 0.35, slope)


## Холод места 0…1 (#230): холод биома клетки или широта (к полюсам холоднее) — что больше.
func coldness(x: float, z: float) -> float:
	var lat := absf(z / maxf(size_units.y, 1.0) - 0.5) * 2.0
	return maxf(cell_value(3, x, z), smoothstep(0.45, 0.95, lat))


## Граница леса (единицы высоты) в точке; та же формула — в terrain.gdshader.
func treeline(x: float, z: float) -> float:
	var wobble := (forest_noise_at(x * 0.37 + 53.0, z * 0.37 + 17.0) - 0.5) * 2.0 * TREELINE_SPREAD
	return lerpf(TREELINE_WARM, TREELINE_COLD, coldness(x, z)) + wobble


## Снеговая линия (единицы высоты) в точке — та же формула, что в terrain.gdshader.
func snow_line(x: float, z: float) -> float:
	return lerpf(SNOW_WARM, SNOW_COLD, coldness(x, z))


## Веса кубического B-сплайна (как map_bspline_weights в map_smooth.gdshaderinc).
static func _weights(f: float) -> PackedFloat32Array:
	var f2 := f * f
	var f3 := f2 * f
	var u := 1.0 - f
	return PackedFloat32Array(
		[u * u * u / 6.0, (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0, (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0, f3 / 6.0]
	)


## Поле клеток arr в точке (единицы рельефа): B-сплайн по центрам клеток.
func _sample(arr: PackedFloat32Array, x: float, z: float) -> float:
	var sx := x / CELL - 0.5
	var sz := z / CELL - 0.5
	var ix := floori(sx)
	var iz := floori(sz)
	var fx := sx - ix
	var fz := sz - iz
	# веса inline (горячее место: вызывается на каждую вершину)
	var fx2 := fx * fx
	var fx3 := fx2 * fx
	var ux := 1.0 - fx
	var wx0 := ux * ux * ux / 6.0
	var wx1 := (4.0 - 6.0 * fx2 + 3.0 * fx3) / 6.0
	var wx2 := (1.0 + 3.0 * fx + 3.0 * fx2 - 3.0 * fx3) / 6.0
	var wx3 := fx3 / 6.0
	var fz2 := fz * fz
	var fz3 := fz2 * fz
	var uz := 1.0 - fz
	var wz0 := uz * uz * uz / 6.0
	var wz1 := (4.0 - 6.0 * fz2 + 3.0 * fz3) / 6.0
	var wz2 := (1.0 + 3.0 * fz + 3.0 * fz2 - 3.0 * fz3) / 6.0
	var wz3 := fz3 / 6.0
	var x0 := clampi(ix - 1, 0, width - 1)
	var x1 := clampi(ix, 0, width - 1)
	var x2 := clampi(ix + 1, 0, width - 1)
	var x3 := clampi(ix + 2, 0, width - 1)
	var r0 := clampi(iz - 1, 0, height - 1) * width
	var r1 := clampi(iz, 0, height - 1) * width
	var r2 := clampi(iz + 1, 0, height - 1) * width
	var r3 := clampi(iz + 2, 0, height - 1) * width
	var sum := (arr[r0 + x0] * wx0 + arr[r0 + x1] * wx1 + arr[r0 + x2] * wx2 + arr[r0 + x3] * wx3) * wz0
	sum += (arr[r1 + x0] * wx0 + arr[r1 + x1] * wx1 + arr[r1 + x2] * wx2 + arr[r1 + x3] * wx3) * wz1
	sum += (arr[r2 + x0] * wx0 + arr[r2 + x1] * wx1 + arr[r2 + x2] * wx2 + arr[r2 + x3] * wx3) * wz2
	sum += (arr[r3 + x0] * wx0 + arr[r3 + x1] * wx1 + arr[r3 + x2] * wx2 + arr[r3 + x3] * wx3) * wz3
	return sum


## Уровень ближнего озера в точке (по клетке) или NO_LAKE.
func _lake_level_at(x: float, z: float) -> float:
	var cx := clampi(int(x / CELL), 0, width - 1)
	var cz := clampi(int(z / CELL), 0, height - 1)
	return lake_level[cz * width + cx]


## Высота рельефа в точке без русел рек (единицы; 0 — уровень моря).
func base_height(x: float, z: float) -> float:
	var wx := x + _n_warp.get_noise_2d(x * 0.7, z * 0.7) * COAST_WARP
	var wz := z + _n_warp.get_noise_2d(x * 0.7 + 300.0, z * 0.7) * COAST_WARP
	var v := _sample(wh, wx, wz)
	var e := v * COAST + _n_continent.get_noise_2d(x, z) * 0.05
	var sea_h := -SEA_DEPTH * pow(smoothstep(0.0, -0.3, e), 1.5) - 0.5
	var h := sea_h
	if e > -0.02:
		var mount := smoothstep(MOUNT_FROM, MOUNT_FULL, v + _n_warp.get_noise_2d(x, z) * 0.06)
		var hills := (_n_hills.get_noise_2d(x, z) * 0.5 + 0.5) * PLAIN_HILLS
		var land_h := 0.8 + hills * smoothstep(0.0, 0.25, e) + maxf(v, 0.0) * LAND_SCALE
		if mount > 0.0:
			var ridge := pow(_n_ridge.get_noise_2d(x, z) * 0.5 + 0.5, 1.25)
			land_h += mount * (MOUNT_BASE + ridge * RIDGE) * smoothstep(0.0, 0.35, e)
		land_h += smoothstep(0.0, 0.1, e) * 1.6
		h = lerpf(sea_h, land_h, smoothstep(-0.02, 0.05, e))
	# озеро — без сдвига шумом: вода (chunk_mesh.gd, на клетку шире озера) всегда в пределах берега,
	# который знает уровень (B-сплайн дотягивается на полторы клетки от края озера)
	var lvl := _lake_level_at(x, z)
	if lvl > NO_LAKE:
		var k := _sample(lake, x, z)
		if k > 0.0001:
			# сначала берег спускается к уровню чуть выше воды (склон — вне воды), потом — чаша: так вода
			# встречает берег у края по карте озёр при любой высоте суши, а не «лесенкой» по сетке на крутом склоне
			var rim := lvl + LAKE_RIM
			h = lerpf(maxf(h, rim), rim, smoothstep(LAKE_SHORE.x, LAKE_SHORE.y, k))
			h = lerpf(h, lvl - LAKE_DEPTH, smoothstep(LAKE_SHORE.y, LAKE_BOWL, k))
	return h


## Уровни озёр: у каждого озера — самая низкая высота суши под его клетками (чаша — ниже);
## клетки вокруг озера (LAKE_NEAR) знают уровень, чтобы берег не опускался ниже воды.
func _build_lake_levels(map) -> void:
	lake_level.resize(width * height)
	lake_level.fill(NO_LAKE)
	for lk in map.lakes:
		var lc: PackedInt32Array = lk["cells"]
		var lvl := INF
		for c in lc:
			var v := maxf(wh[c], 0.0)
			lvl = minf(lvl, 0.8 + 1.6 + v * LAND_SCALE + smoothstep(MOUNT_FROM, MOUNT_FULL, v) * MOUNT_BASE)
		if lvl == INF:
			continue
		for c in lc:
			var cx: int = c % width
			var cz: int = c / width
			for dz in range(-LAKE_NEAR, LAKE_NEAR + 1):
				for dx in range(-LAKE_NEAR, LAKE_NEAR + 1):
					var x := cx + dx
					var z := cz + dz
					if x < 0 or z < 0 or x >= width or z >= height:
						continue
					var j := z * width + x
					lake_level[j] = maxf(lake_level[j], lvl)


## Русла: линии рек карты (клетки) → точки в единицах с уровнем воды (не растёт вниз по течению),
## отрезки раскладываются по кускам (с запасом на берега).
func _build_rivers(lines: Array, widths_list: Array) -> void:
	rivers.clear()
	river_segments.clear()
	for r in lines.size():
		var line: PackedVector2Array = lines[r]
		var wl: PackedFloat32Array = widths_list[r] if r < widths_list.size() else PackedFloat32Array()
		var pts := PackedVector3Array()
		var wid := PackedFloat32Array()
		var level := INF
		for k in line.size():
			var p := line[k] * CELL
			var h := base_height(p.x, p.y)
			if pts.is_empty() and h < RIVER_END_HEIGHT * 3.0:
				continue  # начало реки в море или озере — пропускаем
			level = minf(level - RIVER_DROP, h)
			var cw := wl[k] if k < wl.size() else 0.3
			pts.append(Vector3(p.x, maxf(level, 0.02), p.y))
			wid.append(RIVER_WIDTH.x + cw * RIVER_WIDTH.y)
			if h < RIVER_END_HEIGHT:
				break
		var trimmed := trim_head(pts, wid)
		pts = trimmed[0]
		wid = trimmed[1]
		if pts.size() < 3:
			continue
		var along := PackedFloat32Array([0.0])  # пройденные единицы от истока (UV.y ленты реки)
		for k in range(1, pts.size()):
			along.append(along[k - 1] + Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).length())
		var id := rivers.size()
		rivers.append({"points": pts, "widths": wid, "along": along})
		for k in pts.size() - 1:
			var a := pts[k]
			var b := pts[k + 1]
			var reach := maxf(wid[k], wid[k + 1]) * RIVER_REACH + LOD_STEPS[0]
			var lo := Vector2i(floori((minf(a.x, b.x) - reach) / CHUNK), floori((minf(a.z, b.z) - reach) / CHUNK))
			var hi := Vector2i(floori((maxf(a.x, b.x) + reach) / CHUNK), floori((maxf(a.z, b.z) + reach) / CHUNK))
			for cz in range(lo.y, hi.y + 1):
				for cx in range(lo.x, hi.x + 1):
					var key := Vector2i(cx, cz)
					if not river_segments.has(key):
						river_segments[key] = PackedInt32Array()
					var arr: PackedInt32Array = river_segments[key]
					arr.append(id)
					arr.append(k)
					river_segments[key] = arr


## Верховье реки (как _trim_river_heads пробы): река начинается после последней точки в горах, где вода
## глубже RIVER_MAX_CUT под землёй или падает круче RIVER_MAX_SLOPE; у истока — ручей (уже).
## Возвращает [точки, ширины] (пустые — река целиком была бы щелью в горах).
func trim_head(pts: PackedVector3Array, wid: PackedFloat32Array) -> Array:
	var start := 0
	for k in pts.size():
		var ground := base_height(pts[k].x, pts[k].z)
		if ground < RIVER_TRIM_ABOVE:
			continue
		if ground - pts[k].y > RIVER_MAX_CUT:
			start = k + 1
		if k >= 3:
			var run := Vector2(pts[k].x - pts[k - 3].x, pts[k].z - pts[k - 3].z).length()
			if (pts[k - 3].y - pts[k].y) / maxf(run, 0.01) > RIVER_MAX_SLOPE:
				start = k + 1
	if start == 0:
		return [pts, wid]
	if pts.size() - start < 3:
		return [PackedVector3Array(), PackedFloat32Array()]
	var np := PackedVector3Array()
	var nw := PackedFloat32Array()
	var path := 0.0
	for k in range(start, pts.size()):
		if k > start:
			path += Vector2(pts[k].x - pts[k - 1].x, pts[k].z - pts[k - 1].z).length()
		np.append(pts[k])
		nw.append(wid[k] * lerpf(RIVER_HEAD_WIDTH, 1.0, clampf(path / RIVER_HEAD_NARROW, 0.0, 1.0)))
	return [np, nw]


## Сетка высот куска (cx, cz) с шагом LOD_STEPS[lod]: (n + 2)² значений с полосой в одну вершину вокруг
## (для нормалей без швов), n = CHUNK / шаг + 1. Возвращает {"n", "step", "heights", "river_dist", "ero"}:
## river_dist — расстояние до оси ближней реки в её ширинах (для деревьев), только у ближних кусков;
## ero — маски эрозии по вершинам (R промоины, G осыпи, B кривизна; erosion3d.gd), у дальних кусков — ровно.
func build_grid(cx: int, cz: int, lod: int) -> Dictionary:
	var step: float = LOD_STEPS[lod]
	var n := int(CHUNK / step) + 1
	var m := n + 2
	var x0 := cx * CHUNK - step
	var z0 := cz * CHUNK - step
	var hs := PackedFloat32Array()
	hs.resize(m * m)
	for j in m:
		for i in m:
			hs[j * m + i] = base_height(x0 + i * step, z0 + j * step)
	var ero := PackedColorArray()
	ero.resize(m * m)
	ero.fill(Color(0.0, 0.0, 0.5))
	if lod <= EROSION_MAX_LOD:
		var tiles := erosion.tiles_near(cx, cz)
		var any := false
		for t in tiles.values():
			any = any or not t.is_empty()
		if any:
			var out := PackedFloat32Array([0.0, 0.0, 0.0, 0.5])
			for j in m:
				for i in m:
					erosion.sample(tiles, x0 + i * step, z0 + j * step, out)
					hs[j * m + i] += out[0]
					ero[j * m + i] = Color(out[1], out[2], out[3])
	var rd := PackedFloat32Array()
	if lod <= CARVE_MAX_LOD:
		rd = _carve(hs, m, x0, z0, step, Vector2i(cx, cz))
	return {
		"n": n, "step": step, "heights": hs, "river_dist": rd, "ero": ero, "origin": Vector2(cx * CHUNK, cz * CHUNK)
	}


## Русла рек в сетке куска (как _carve_rivers пробы): дно, берега. Возвращает расстояние до оси (в ширинах).
func _carve(hs: PackedFloat32Array, m: int, x0: float, z0: float, step: float, key: Vector2i) -> PackedFloat32Array:
	var dist := PackedFloat32Array()
	dist.resize(m * m)
	dist.fill(1.0e6)
	var segs: PackedInt32Array = river_segments.get(key, PackedInt32Array())
	if segs.is_empty():
		return dist
	var bed := PackedFloat32Array()
	bed.resize(m * m)
	for s in range(0, segs.size(), 2):
		var r: Dictionary = rivers[segs[s]]
		var k := segs[s + 1]
		var pts: PackedVector3Array = r.points
		var a := pts[k]
		var b := pts[k + 1]
		var w: float = maxf(r.widths[k], r.widths[k + 1])
		var reach := w * RIVER_REACH + step
		var a2 := Vector2(a.x, a.z)
		var ab := Vector2(b.x, b.z) - a2
		var len2 := maxf(ab.length_squared(), 0.0001)
		var i0 := maxi(0, floori((minf(a.x, b.x) - reach - x0) / step))
		var i1 := mini(m - 1, ceili((maxf(a.x, b.x) + reach - x0) / step))
		var j0 := maxi(0, floori((minf(a.z, b.z) - reach - z0) / step))
		var j1 := mini(m - 1, ceili((maxf(a.z, b.z) + reach - z0) / step))
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var q := Vector2(x0 + i * step, z0 + j * step)
				var tt := clampf((q - a2).dot(ab) / len2, 0.0, 1.0)
				var d := q.distance_to(a2 + ab * tt) / w
				var id := j * m + i
				if d < dist[id]:
					dist[id] = d
					bed[id] = lerpf(a.y, b.y, tt)
	for id in hs.size():
		var d := dist[id]
		if d > RIVER_REACH:
			continue
		var water := bed[id]
		var bottom := water - RIVER_DEPTH * (1.0 - smoothstep(0.0, 1.0, d) * 0.7)
		var h := hs[id]
		var bank := lerpf(bottom, water + 0.35, smoothstep(0.6, 1.3, d))
		if h > bank:
			hs[id] = lerpf(minf(h, bank), h, smoothstep(1.3, RIVER_REACH, d))
	return dist


## Доля озера под точкой 0…1 (B-сплайн по клеткам, как берег озёр).
func lake_at(x: float, z: float) -> float:
	return _sample(lake, x, z)


## Расстояние от точки до оси ближней реки в её ширинах (как _carve, без сетки куска); 1e6 — рек рядом нет.
func river_dist_at(x: float, z: float) -> float:
	var segs: PackedInt32Array = river_segments.get(Vector2i(floori(x / CHUNK), floori(z / CHUNK)), PackedInt32Array())
	var best := 1.0e6
	var q := Vector2(x, z)
	for s in range(0, segs.size(), 2):
		var r: Dictionary = rivers[segs[s]]
		var k := segs[s + 1]
		var pts: PackedVector3Array = r.points
		var a := Vector2(pts[k].x, pts[k].z)
		var ab := Vector2(pts[k + 1].x, pts[k + 1].z) - a
		var tt := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var w: float = maxf(r.widths[k], r.widths[k + 1])
		best = minf(best, q.distance_to(a + ab * tt) / w)
	return best


## Ключи кусков, в которых есть озёра (для воды озёр).
func chunk_has_lake(cx: int, cz: int) -> bool:
	for z in range(cz * CHUNK_CELLS, mini((cz + 1) * CHUNK_CELLS, height)):
		for x in range(cx * CHUNK_CELLS, mini((cx + 1) * CHUNK_CELLS, width)):
			if lake[z * width + x] > 0.0:
				return true
	return false


## Клетка мира под точкой (единицы) или (-1, -1) за краем мира.
func cell_at(x: float, z: float) -> Vector2i:
	var c := Vector2i(floori(x / CELL), floori(z / CELL))
	if c.x < 0 or c.y < 0 or c.x >= width or c.y >= height:
		return Vector2i(-1, -1)
	return c

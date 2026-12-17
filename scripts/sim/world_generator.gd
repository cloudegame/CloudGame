extends RefCounted
## Генератор мира (этап B): континенты, острова, рельеф с горными хребтами, климат, реки, озёра, биомы.
## Порядок: рельеф и континенты (здесь) → климат (climate.gd) → реки и озёра (hydrology.gd)
## → биомы, лесистость, плодородие (biomes.gd) → список географических объектов
## → моря и заливы, подписи и названия на древнем языке (geo_names.gd, seas.gd).
## Случайность только из rng мира: одинаковые параметры → одинаковый мир. Без узлов Godot.

const Climate = preload("res://scripts/sim/climate.gd")
const Hydrology = preload("res://scripts/sim/hydrology.gd")
const Biomes = preload("res://scripts/sim/biomes.gd")
const GeoNames = preload("res://scripts/sim/geo_names.gd")
const RegionCenter = preload("res://scripts/sim/region_center.gd")

# --- Суша и море ---
const LAND_FRACTION := 0.34  # доля суши при уровне моря 0 (на Земле около 0.29)
const SEA_LEVEL_LAND_EFFECT := 0.4  # уровень моря выше на 0.1 → суши меньше на 4%
const MIN_LAND_FRACTION := 0.08
const MAX_LAND_FRACTION := 0.7
const CONTINENT_SHARE := 0.9  # какая доля суши приходится на континенты (остальное — острова)
const EDGE_FALLOFF := 0.16  # доля меньшей стороны карты у края, где суша уходит в море
const EDGE_DEPTH := 1.4  # насколько сильно опускаем край карты

# --- Форма континентов ---
const CONTINENT_SIZE_SPREAD := 0.25  # размеры континентов отличаются до ±25%
const CONTINENT_MAX_ASPECT := 1.8  # насколько континент может быть вытянут
const CONTINENT_CANDIDATES := 24  # попыток выбрать место для центра (берём самое далёкое от других)
const WARP_FREQUENCY := 2.5  # искажение формы: «пятен» по ширине карты
const WARP_STRENGTH := 0.45  # сила искажения в долях радиуса континента
const COAST_FREQUENCY := 7.0  # извилистость берегов: «пятен» по ширине карты
const COAST_OCTAVES := 5
const COAST_NOISE := 0.42  # вклад шума берегов (заливы, полуострова)
const STRAIT_WIDTH := 0.14  # ширина пролива между континентами (в единицах поля формы)
const STRAIT_DEPTH := 3.0  # пролив гарантированно морской

# --- Острова и архипелаги ---
const ARCHIPELAGO_PER_CELLS := 9000  # один архипелаг на столько клеток карты
const ISLANDS_PER_ARCHIPELAGO := Vector2i(2, 6)
const ISLAND_RADIUS := Vector2(2.0, 6.0)  # радиус острова в клетках
const ISLAND_SPREAD := 14.0  # разброс островов вокруг центра архипелага, клеток
const ISLAND_HEIGHT := 0.9

# --- Рельеф суши (высота над морем от 0 до 1) ---
const LOWLAND_SCALE := 0.32  # вклад «тела» континента: внутренние равнины выше прибрежных
const COAST_PLAIN_CELLS := 6.0  # на столько клеток от моря тянется низкая прибрежная равнина
const HILLS_FREQUENCY := 10.0
const HILLS_SCALE := 0.1  # холмы и увалы
const RANGES_PER_CONTINENT := Vector2i(2, 4)  # горных хребтов на континент (у больших — больше)
const RANGE_LENGTH := Vector2(0.7, 1.5)  # длина хребта в долях радиуса континента
const RANGE_WIDTH := Vector2(9.0, 16.0)  # полуширина хребта с предгорьями, клеток
const RANGE_TURN := 0.025  # насколько хребет изгибается на каждом шаге, радиан
const RANGE_STEP := 2.0  # шаг по хребту, клеток
const MOUNTAIN_SCALE := 0.95  # высота хребтов
const RIDGE_FREQUENCY := 16.0  # вершины и седловины вдоль хребта
const ENCLOSED_WATER_DEPTH := 0.06  # глубина низин, где вода окружена сушей (будущие озёра)
const MIN_LAND_ELEVATION := 0.004

# --- Глубина моря (от 0 у берега до 1 в самой глубокой части) ---
const SHELF_CELLS := 5.0  # ширина мелководного шельфа
const SHELF_DEPTH := 0.12
const DEEP_SEA_CELLS := 16.0  # за столько клеток от берега дно опускается до глубины
const SEA_FLOOR_NOISE := 0.08

const NEIGHBORS_4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const NEIGHBORS_8 := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1)
]

var map
var params
var rng: RandomNumberGenerator
var w: int
var h: int
var n: int

## Промежуточные данные, которые нужны следующим шагам.
var raw := PackedFloat32Array()  # «поле суши» до порога
var owner := PackedByteArray()  # чьей зоне (номер континента - 1) принадлежит клетка
var ocean := PackedByteArray()  # 1 — открытое море (связано с краем карты)
var elevation := PackedFloat32Array()  # высота над морем 0…1 у суши, < 0 у воды
var dist_to_ocean := PackedInt32Array()  # у суши: клеток до моря; у моря: клеток до суши
var continents: Array = []  # {center, radius, ...}
var ranges: Array = []  # хребты: {continent, points}
var flow_order := PackedInt32Array()  # клетки суши в порядке от моря вверх по течению
var _strait_gap := PackedFloat32Array()  # разница двух сильнейших полей континентов
var _threshold := 0.0
var _raw_max := 1.0
var _raw_min := -1.0


static func generate(m, p, r: RandomNumberGenerator) -> void:
	var g = load("res://scripts/sim/world_generator.gd").new()
	g.run(m, p, r)


func run(m, p, r: RandomNumberGenerator) -> void:
	map = m
	params = p
	rng = r
	w = map.width
	h = map.height
	n = w * h
	_place_continents()
	_build_raw_field()
	_add_islands()
	_apply_straits_and_edges()
	_cut_land()
	_label_continents()
	_build_elevation()
	Climate.generate(self)
	Hydrology.generate(self)
	Biomes.generate(self)
	_collect_features()
	GeoNames.generate(self)


## Низкочастотный шум с зерном из rng мира.
func make_noise(freq_per_width: float, octaves: int, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var nz := FastNoiseLite.new()
	nz.noise_type = kind
	nz.seed = rng.randi()
	nz.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	nz.fractal_octaves = maxi(octaves, 1)
	nz.frequency = freq_per_width / float(maxi(w, 1))
	return nz


# ---------------------------------------------------------------- континенты


func _target_land_fraction() -> float:
	return clampf(LAND_FRACTION - params.sea_level * SEA_LEVEL_LAND_EFFECT, MIN_LAND_FRACTION, MAX_LAND_FRACTION)


## Центры и размеры континентов: каждый следующий ставим как можно дальше от уже поставленных.
func _place_continents() -> void:
	var count: int = params.continents
	var land_cells := _target_land_fraction() * n * CONTINENT_SHARE
	var base_r := sqrt(land_cells / float(count) / PI)
	var margin := Vector2(minf(base_r * 1.1, w * 0.3), minf(base_r * 0.9, h * 0.3))
	for k in count:
		var best := Vector2(w * 0.5, h * 0.5)
		var best_score := -INF
		var tries := 1 if count == 1 else CONTINENT_CANDIDATES
		for t in tries:
			var c := Vector2(rng.randf_range(margin.x, w - margin.x), rng.randf_range(margin.y, h - margin.y))
			if count == 1:
				# Один континент — примерно в середине карты.
				c = Vector2(w * 0.5 + rng.randf_range(-0.06, 0.06) * w, h * 0.5 + rng.randf_range(-0.06, 0.06) * h)
			var score := INF
			for other in continents:
				score = minf(score, c.distance_to(other["center"]) / (other["radius"] + base_r))
			if score > best_score:
				best_score = score
				best = c
		var aspect := rng.randf_range(1.0, CONTINENT_MAX_ASPECT)
		var radius := base_r * rng.randf_range(1.0 - CONTINENT_SIZE_SPREAD, 1.0 + CONTINENT_SIZE_SPREAD)
		# Карта вдвое шире, чем высока, поэтому континенты чаще вытянуты с запада на восток.
		var angle := rng.randf_range(-0.6, 0.6) if rng.randf() < 0.75 else rng.randf_range(0.6, PI - 0.6)
		(
			continents
			. append(
				{
					"center": best,
					"radius": radius,
					"a": radius * sqrt(aspect),  # полуось вдоль направления
					"b": radius / sqrt(aspect),  # поперёк
					"cos": cos(angle),
					"sin": sin(angle),
				}
			)
		)


## Поле формы: у каждого континента 1 в центре и 0 на краю эллипса (с искажением шумом).
## raw — самое сильное поле плюс шум берегов; owner — чей континент сильнее.
func _build_raw_field() -> void:
	raw.resize(n)
	owner.resize(n)
	var second := PackedFloat32Array()
	second.resize(n)
	var warp_x := make_noise(WARP_FREQUENCY, 3)
	var warp_y := make_noise(WARP_FREQUENCY, 3)
	var coast := make_noise(COAST_FREQUENCY, COAST_OCTAVES)
	var mean_r := 0.0
	for c in continents:
		mean_r += c["radius"]
	mean_r /= float(continents.size())
	var warp := WARP_STRENGTH * mean_r
	var count := continents.size()
	for y in h:
		for x in w:
			var i := y * w + x
			var px := x + warp_x.get_noise_2d(x, y) * warp
			var py := y + warp_y.get_noise_2d(x, y) * warp
			var f1 := -INF
			var f2 := -INF
			var o := 0
			for k in count:
				var c: Dictionary = continents[k]
				var dx: float = px - c["center"].x
				var dy: float = py - c["center"].y
				var u: float = (dx * c["cos"] + dy * c["sin"]) / c["a"]
				var v: float = (-dx * c["sin"] + dy * c["cos"]) / c["b"]
				var f := 1.0 - sqrt(u * u + v * v)
				if f > f1:
					f2 = f1
					f1 = f
					o = k
				elif f > f2:
					f2 = f
			raw[i] = f1 + coast.get_noise_2d(x, y) * COAST_NOISE
			owner[i] = o
			second[i] = f1 - f2 if count > 1 else INF
	# Запомним разницу двух сильнейших полей: там, где она мала, пройдёт пролив.
	_strait_gap = second


## Архипелаги в открытом море: группы маленьких островов.
func _add_islands() -> void:
	var groups := maxi(1, n / ARCHIPELAGO_PER_CELLS)
	for gi in groups:
		var center := Vector2i.ZERO
		var found := false
		for t in 20:
			center = Vector2i(rng.randi_range(0, w - 1), rng.randi_range(0, h - 1))
			if raw[center.y * w + center.x] < -0.15:
				found = true
				break
		if not found:
			continue
		var islands := rng.randi_range(ISLANDS_PER_ARCHIPELAGO.x, ISLANDS_PER_ARCHIPELAGO.y)
		for k in islands:
			var c := Vector2(center) + Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * ISLAND_SPREAD
			var r := rng.randf_range(ISLAND_RADIUS.x, ISLAND_RADIUS.y)
			_stamp_island(c, r)


func _stamp_island(c: Vector2, r: float) -> void:
	var x0 := maxi(0, int(c.x - r))
	var x1 := mini(w - 1, int(c.x + r) + 1)
	var y0 := maxi(0, int(c.y - r))
	var y1 := mini(h - 1, int(c.y + r) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x, y).distance_to(c) / r
			if d < 1.0:
				var i := y * w + x
				raw[i] = maxf(raw[i], raw[i] + (1.0 - d) * ISLAND_HEIGHT)


## Проливы между континентами и море у краёв карты.
func _apply_straits_and_edges() -> void:
	var edge_cells := maxf(1.0, EDGE_FALLOFF * mini(w, h))
	for y in h:
		var ey := clampf(mini(y, h - 1 - y) / edge_cells, 0.0, 1.0)
		for x in w:
			var i := y * w + x
			var ex := clampf(mini(x, w - 1 - x) / edge_cells, 0.0, 1.0)
			var e := minf(ex, ey)
			raw[i] -= (1.0 - e) * (1.0 - e) * EDGE_DEPTH
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				raw[i] = -EDGE_DEPTH  # самый край — всегда море
			var gap := _strait_gap[i]
			if gap < STRAIT_WIDTH:
				raw[i] -= (1.0 - gap / STRAIT_WIDTH) * STRAIT_DEPTH


## Порог «суша/вода» так, чтобы суши было ровно столько, сколько задано; открытое море — вода,
## связанная с краем карты. Вода, окружённая сушей, — низина (там могут быть озёра).
func _cut_land() -> void:
	var sorted := raw.duplicate()
	sorted.sort()
	var land_cells := int(round(_target_land_fraction() * n))
	var threshold: float = sorted[clampi(n - land_cells, 0, n - 1)]
	_threshold = threshold
	_raw_max = sorted[n - 1]
	_raw_min = sorted[0]
	ocean.resize(n)
	ocean.fill(0)
	var queue := PackedInt32Array()
	for x in w:
		for y in [0, h - 1]:
			var i: int = y * w + x
			if ocean[i] == 0 and raw[i] < threshold:
				ocean[i] = 1
				queue.append(i)
	for y in h:
		for x in [0, w - 1]:
			var i: int = y * w + x
			if ocean[i] == 0 and raw[i] < threshold:
				ocean[i] = 1
				queue.append(i)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var cx := c % w
		var cy := c / w
		for d in NEIGHBORS_4:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if ocean[ni] == 0 and raw[ni] < threshold:
				ocean[ni] = 1
				queue.append(ni)


## Массивы суши (всё, что не открытое море) по 8 соседям. Самый большой массив в зоне континента —
## сам континент, остальные — острова. Так число континентов всегда равно параметру.
func _label_continents() -> void:
	var comp := PackedInt32Array()
	comp.resize(n)
	comp.fill(-1)
	var comps: Array = []  # {size, votes: PackedInt32Array, cells_start}
	var queue := PackedInt32Array()
	queue.resize(n)
	for start in n:
		if ocean[start] == 1 or comp[start] >= 0:
			continue
		var id := comps.size()
		var votes := PackedInt32Array()
		votes.resize(continents.size())
		var head := 0
		var tail := 0
		queue[tail] = start
		tail += 1
		comp[start] = id
		while head < tail:
			var c := queue[head]
			head += 1
			votes[owner[c]] += 1
			var cx := c % w
			var cy := c / w
			for d in NEIGHBORS_8:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if ocean[ni] == 0 and comp[ni] < 0:
					comp[ni] = id
					queue[tail] = ni
					tail += 1
		var best := 0
		for k in votes.size():
			if votes[k] > votes[best]:
				best = k
		comps.append({"size": tail, "owner": best})
	# Для каждого континента — самый большой массив в его зоне.
	var chosen := PackedInt32Array()
	chosen.resize(continents.size())
	chosen.fill(-1)
	for id in comps.size():
		var o: int = comps[id]["owner"]
		if chosen[o] < 0 or comps[id]["size"] > comps[chosen[o]]["size"]:
			chosen[o] = id
	var comp_to_continent := PackedInt32Array()
	comp_to_continent.resize(comps.size())
	comp_to_continent.fill(map.ISLAND)
	for k in chosen.size():
		if chosen[k] >= 0:
			comp_to_continent[chosen[k]] = k + 1
	for i in n:
		map.continent[i] = map.CONTINENT_NONE if comp[i] < 0 else comp_to_continent[comp[i]]


# ---------------------------------------------------------------- рельеф


## Расстояние в клетках (по 8 соседям): у суши — до открытого моря, у моря — до суши.
func _distance_to_coast() -> void:
	dist_to_ocean.resize(n)
	dist_to_ocean.fill(-1)
	var queue := PackedInt32Array()
	queue.resize(n)
	var tail := 0
	# Источники — клетки по обе стороны берега.
	for i in n:
		var cx := i % w
		var cy := i / w
		for d in NEIGHBORS_8:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			if ocean[ny * w + nx] != ocean[i]:
				dist_to_ocean[i] = 1
				queue[tail] = i
				tail += 1
				break
	var head := 0
	while head < tail:
		var c := queue[head]
		head += 1
		var cx := c % w
		var cy := c / w
		for d in NEIGHBORS_8:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if dist_to_ocean[ni] < 0 and ocean[ni] == ocean[c]:
				dist_to_ocean[ni] = dist_to_ocean[c] + 1
				queue[tail] = ni
				tail += 1
	for i in n:
		if dist_to_ocean[i] < 0:
			dist_to_ocean[i] = maxi(w, h)  # нет берега вовсе (вырожденный мир)


## Горные хребты: вытянутые изогнутые цепи внутри каждого континента.
func _build_ranges() -> PackedFloat32Array:
	var ridge := PackedFloat32Array()
	ridge.resize(n)
	var mean_r := 0.0
	for c in continents:
		mean_r += c["radius"]
	mean_r /= float(continents.size())
	for k in continents.size():
		var c: Dictionary = continents[k]
		var count := rng.randi_range(RANGES_PER_CONTINENT.x, RANGES_PER_CONTINENT.y)
		if c["radius"] < mean_r * 0.85:
			count = maxi(1, count - 1)
		for r in count:
			var points := PackedVector2Array()
			var along: float = rng.randf_range(-0.5, 0.5) * c["a"]
			var across: float = rng.randf_range(-0.5, 0.5) * c["b"]
			var pos: Vector2 = (
				Vector2(c["center"]) + Vector2(c["cos"], c["sin"]) * along + Vector2(-c["sin"], c["cos"]) * across
			)
			# Хребты чаще идут вдоль континента, но не всегда.
			var dir: float = atan2(c["sin"], c["cos"]) + rng.randf_range(-0.5, 0.5)
			var length: float = rng.randf_range(RANGE_LENGTH.x, RANGE_LENGTH.y) * c["radius"]
			var half_width: float = rng.randf_range(RANGE_WIDTH.x, RANGE_WIDTH.y) * clampf(c["radius"] / 80.0, 0.5, 1.3)
			pos -= Vector2(cos(dir), sin(dir)) * length * 0.5
			var steps := int(length / RANGE_STEP)
			var turn := 0.0
			for s in steps + 1:
				points.append(pos)
				var t := float(s) / float(maxi(steps, 1))
				# К концам хребет ниже и уже.
				var taper := 0.45 + 0.55 * sin(t * PI)
				_stamp_ridge(ridge, pos, half_width * (0.6 + 0.4 * taper), taper)
				turn = clampf(turn + rng.randf_range(-RANGE_TURN, RANGE_TURN), -RANGE_TURN * 1.5, RANGE_TURN * 1.5)
				dir += turn
				pos += Vector2(cos(dir), sin(dir)) * RANGE_STEP
			ranges.append({"continent": k + 1, "points": points})
	return ridge


func _stamp_ridge(ridge: PackedFloat32Array, c: Vector2, r: float, peak: float) -> void:
	var x0 := maxi(0, int(c.x - r))
	var x1 := mini(w - 1, int(c.x + r) + 1)
	var y0 := maxi(0, int(c.y - r))
	var y1 := mini(h - 1, int(c.y + r) + 1)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x, y).distance_to(c) / r
			if d < 1.0:
				var v := pow(1.0 - d, 1.2) * peak
				var i := y * w + x
				if v > ridge[i]:
					ridge[i] = v


## Высота суши 0…1: тело континента + хребты + холмы; у моря — глубина по удалённости от берега.
## Итоговая высота в map.heights сдвинута относительно уровня моря params.sea_level.
func _build_elevation() -> void:
	_distance_to_coast()
	var ridge := _build_ranges()
	var hills := make_noise(HILLS_FREQUENCY, 4)
	var peaks := make_noise(RIDGE_FREQUENCY, 3)
	peaks.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	var floor_noise := make_noise(COAST_FREQUENCY, 2)
	var sea: float = params.sea_level
	var land_span := maxf(_raw_max - _threshold, 0.001)
	var water_span := maxf(_threshold - _raw_min, 0.001)
	elevation.resize(n)
	for y in h:
		for x in w:
			var i := y * w + x
			var e: float
			if ocean[i] == 1:
				var d := float(dist_to_ocean[i])
				e = -(
					SHELF_DEPTH * minf(d / SHELF_CELLS, 1.0)
					+ (1.0 - SHELF_DEPTH) * smoothstep(SHELF_CELLS, DEEP_SEA_CELLS, d)
				)
				e += floor_noise.get_noise_2d(x, y) * SEA_FLOOR_NOISE * smoothstep(0.0, SHELF_CELLS, d)
				e = clampf(e, -1.0, -MIN_LAND_ELEVATION)
				map.heights[i] = sea + e * (1.0 + sea)
			elif raw[i] < _threshold:
				# Вода, окружённая сушей: низина ниже уровня моря.
				e = -ENCLOSED_WATER_DEPTH * (0.3 + 0.7 * (_threshold - raw[i]) / water_span * 4.0)
				e = clampf(e, -ENCLOSED_WATER_DEPTH * 3.0, -MIN_LAND_ELEVATION)
				map.heights[i] = sea + e * (1.0 + sea)
			else:
				var body := clampf((raw[i] - _threshold) / land_span, 0.0, 1.0)
				var coastal := smoothstep(0.0, COAST_PLAIN_CELLS, float(dist_to_ocean[i]))
				var crest := peaks.get_noise_2d(x, y) * 0.5 + 0.5
				var mountain := pow(ridge[i], 0.8) * (0.2 + 0.8 * crest * crest)
				var hill := (hills.get_noise_2d(x, y) * 0.5 + 0.5) * HILLS_SCALE
				e = (
					(body * LOWLAND_SCALE + hill) * (0.25 + 0.75 * coastal)
					+ mountain * MOUNTAIN_SCALE * (0.5 + 0.5 * coastal)
				)
				e = clampf(e, MIN_LAND_ELEVATION, 1.0)
				map.heights[i] = sea + e * (1.0 - sea)
			elevation[i] = e
			map.water[i] = map.WATER_SEA if ocean[i] == 1 else map.WATER_NONE


# ---------------------------------------------------------------- объекты


## Континенты, хребты, реки и озёра с местом под название.
func _collect_features() -> void:
	var sums := []
	var comps := []
	for k in continents.size():
		sums.append([Vector2.ZERO, 0])
		comps.append(PackedInt32Array())
	for i in n:
		var c: int = map.continent[i]
		if c != map.CONTINENT_NONE and c != map.ISLAND:
			sums[c - 1][0] += Vector2(i % w, i / w)
			sums[c - 1][1] += 1
			if (map.water[i] & (map.WATER_LAKE | map.WATER_SEA)) == 0:
				comps[c - 1].append(i)  # подпись — на суше, не на озере
	for k in continents.size():
		var cells: int = sums[k][1]
		var center: Vector2 = sums[k][0] / float(maxi(cells, 1))
		var feature := {
			"kind": "continent", "id": k + 1, "cells": cells, "center": Vector2i(center.round()), "name": ""
		}
		# Подпись — в самой глубокой клетке суши: у изогнутого материка центр тяжести лежит на озере или в море (#64).
		if not comps[k].is_empty():
			feature["label"] = RegionCenter.deepest_cell(comps[k], w)
		map.features.append(feature)
	for r in ranges:
		# Только часть хребта, которая на суше.
		var pts := PackedVector2Array()
		for p in r["points"]:
			var x := clampi(int(p.x), 0, w - 1)
			var y := clampi(int(p.y), 0, h - 1)
			if ocean[y * w + x] == 0:
				pts.append(p)
		if pts.size() >= 2:
			map.features.append({"kind": "range", "continent": r["continent"], "points": pts, "name": ""})
	map.features.append_array(Hydrology.collect_features(self))

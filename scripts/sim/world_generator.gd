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
# Размеры: один крупный материк и меньшие (доля площади, а не радиус — как у Земли, разница в разы).
const CONTINENT_SMALL_SHARE := Vector2(0.2, 0.75)  # площадь остальных континентов к самому большому
const CONTINENT_MAX_ASPECT := 1.8  # насколько континент может быть вытянут
const EDGE_MARGIN := 0.6  # центр континента дальше от края на такую долю полосы EDGE_FALLOFF
const CONTINENT_CANDIDATES := 24  # попыток выбрать место для центра (берём самое далёкое от других)
# Искажение формы и извилистость берегов считаются от размера континентов, а не от ширины карты:
# у мелких континентов изгибов столько же, сколько у крупных.
const WARP_WAVELENGTH := 2.2  # длина «волны» крупного искажения в радиусах среднего континента
const WARP_STRENGTH := 0.45  # сила искажения в долях радиуса континента
const DETAIL_WARP_WAVELENGTH := 0.55  # мелкое искажение: изгибы берега, мысы
const DETAIL_WARP_STRENGTH := 0.12
const COAST_WAVELENGTH := 0.75  # шум берегов (заливы, полуострова), в радиусах
const COAST_OCTAVES := 5
const COAST_NOISE := 0.42  # вклад шума берегов
# «Доли» континента (полуострова и выступы) и «вырезы» (заливы и внутренние моря) — в координатах
# эллипса континента: 1.0 — его край.
const LOBES := Vector2i(1, 3)  # долей-полуостровов на континент
const LOBE_DISTANCE := Vector2(0.6, 1.0)  # центр доли от центра континента
const LOBE_RADIUS := Vector2(0.25, 0.42)  # поперечный радиус доли
const LOBE_ASPECT := Vector2(1.2, 2.0)  # доля вытянута наружу, как полуостров
const LOBE_TRIES := 6  # попыток направить долю так, чтобы она не легла на соседний континент
const LOBE_CLEARANCE := 1.25  # конец доли не ближе стольких радиусов соседа от его центра
const LOBE_PEAK := 0.75  # высота поля в центре доли (у самого континента 1.0)
const GULFS := Vector2i(1, 3)  # вытянутых заливов на континент
const GULF_DISTANCE := Vector2(0.75, 1.05)  # центр залива от центра континента
const GULF_LENGTH := Vector2(0.28, 0.5)  # полудлина залива (вглубь суши)
const GULF_WIDTH := Vector2(0.09, 0.2)  # полуширина залива
const GULF_DEPTH := 1.6  # насколько залив опускает поле (больше — точно море)
const INNER_SEA_CHANCE := 0.4  # доля континентов с внутренним морем
const INNER_SEA_DISTANCE := Vector2(0.3, 0.55)
const INNER_SEA_RADIUS := Vector2(0.17, 0.27)
const INNER_SEA_CHANNEL := Vector2(0.035, 0.06)  # полуширина пролива из внутреннего моря в океан
const CUT_REACH := 1.7  # дальше этого от центра (в координатах эллипса) вырезов нет: их не считаем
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
const ENCLOSED_RIM := 0.012  # низины, где вода окружена сушей (будущие озёра): высота у края, у дна — минимум
const MIN_LAND_ELEVATION := 0.004

# --- Глубина моря (от 0 у берега до 1 в самой глубокой части) ---
const SHELF_CELLS := 5.0  # ширина мелководного шельфа
const SHELF_DEPTH := 0.12
const DEEP_SEA_CELLS := 16.0  # за столько клеток от берега дно опускается до глубины
const SEA_FLOOR_NOISE := 0.08
const SEA_FLOOR_FREQUENCY := 7.0  # неровности дна: «пятен» по ширине карты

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
var _mean_radius := 1.0  # средний радиус континента в клетках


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


## Центры и размеры континентов: первый — самый крупный, каждый следующий ставим как можно дальше
## от уже поставленных. У каждого — доли-полуострова и вырезы-заливы.
func _place_continents() -> void:
	var count: int = params.continents
	var land_cells := _target_land_fraction() * n * CONTINENT_SHARE
	var shares := PackedFloat32Array()
	var total := 0.0
	for k in count:
		var s := 1.0 if k == 0 else rng.randf_range(CONTINENT_SMALL_SHARE.x, CONTINENT_SMALL_SHARE.y)
		shares.append(s)
		total += s
	var mean_r := sqrt(land_cells / float(count) / PI)
	# Не ставим континент в полосу у края карты, где суша уходит в море: иначе мелкий съёживается.
	var edge := EDGE_FALLOFF * mini(w, h) * EDGE_MARGIN
	for k in count:
		var radius := sqrt(land_cells * shares[k] / total / PI)
		var margin := Vector2(minf(radius * 1.1 + edge, w * 0.3), minf(radius * 0.9 + edge, h * 0.3))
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
				score = minf(score, c.distance_to(other["center"]) / (other["radius"] + radius))
			if score > best_score:
				best_score = score
				best = c
		var aspect := rng.randf_range(1.0, CONTINENT_MAX_ASPECT)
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
					"cuts": _make_cuts(),
				}
			)
		)
	_mean_radius = mean_r
	for k in count:
		continents[k]["lobes"] = _make_lobes(k)


## Доли континента: эллипсы, вытянутые наружу. Каждые 7 чисел — центр (u, v), направление (cos, sin),
## полуоси вдоль и поперёк, расстояние центра доли от центра континента.
## Долю, которая легла бы на соседний континент, поворачиваем или убираем.
func _make_lobes(k: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := rng.randi_range(LOBES.x, LOBES.y)
	var base := rng.randf() * TAU
	for j in count:
		var dist := rng.randf_range(LOBE_DISTANCE.x, LOBE_DISTANCE.y)
		var r := rng.randf_range(LOBE_RADIUS.x, LOBE_RADIUS.y)
		var aspect := rng.randf_range(LOBE_ASPECT.x, LOBE_ASPECT.y)
		var bend := rng.randf_range(-0.5, 0.5)
		# Доли расходятся в разные стороны, а не кучей.
		var dir := base + TAU * float(j) / float(count) + rng.randf_range(-0.6, 0.6)
		for t in LOBE_TRIES:
			var turn := dir + bend
			var tip_u := cos(dir) * dist + cos(turn) * r * aspect
			var tip_v := sin(dir) * dist + sin(turn) * r * aspect
			if _lobe_clear(k, tip_u, tip_v):
				var lobe := [cos(dir) * dist, sin(dir) * dist, cos(turn), sin(turn), r * aspect, r, dist]
				out.append_array(lobe)
				break
			dir += TAU / float(LOBE_TRIES)
	return out


## Точка (u, v) эллипса континента k не лежит на соседних континентах.
func _lobe_clear(k: int, u: float, v: float) -> bool:
	var c: Dictionary = continents[k]
	var p: Vector2 = c["center"] + Vector2(c["cos"], c["sin"]) * u * c["a"] + Vector2(-c["sin"], c["cos"]) * v * c["b"]
	for o in continents.size():
		if o != k and p.distance_to(continents[o]["center"]) < continents[o]["radius"] * LOBE_CLEARANCE:
			return false
	return true


## Вырезы: вытянутые заливы с края внутрь и (иногда) внутреннее море с узким проливом в океан.
## Формат как у долей + глубина выреза (7 чисел).
func _make_cuts() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := rng.randi_range(GULFS.x, GULFS.y)
	for k in count:
		var dir := rng.randf() * TAU
		var dist := rng.randf_range(GULF_DISTANCE.x, GULF_DISTANCE.y)
		var turn := dir + rng.randf_range(-0.35, 0.35)
		var length := rng.randf_range(GULF_LENGTH.x, GULF_LENGTH.y)
		var width := rng.randf_range(GULF_WIDTH.x, GULF_WIDTH.y)
		out.append_array([cos(dir) * dist, sin(dir) * dist, cos(turn), sin(turn), length, width, GULF_DEPTH])
	if rng.randf() < INNER_SEA_CHANCE:
		var dir := rng.randf() * TAU
		var dist := rng.randf_range(INNER_SEA_DISTANCE.x, INNER_SEA_DISTANCE.y)
		var r := rng.randf_range(INNER_SEA_RADIUS.x, INNER_SEA_RADIUS.y)
		var cu := cos(dir)
		var sv := sin(dir)
		out.append_array([cu * dist, sv * dist, cu, sv, r * 1.3, r, GULF_DEPTH])
		# Пролив от моря до берега: узкий длинный вырез по тому же направлению.
		var mid := (dist + 1.15) * 0.5
		var half := (1.15 - dist) * 0.5 + 0.05
		var width := rng.randf_range(INNER_SEA_CHANNEL.x, INNER_SEA_CHANNEL.y)
		out.append_array([cu * mid, sv * mid, cu, sv, half, width, GULF_DEPTH])
	return out


## Насколько вырезы (заливы, внутреннее море) опускают поле континента в точке (u, v) его эллипса.
static func _cuts_depth(cuts: PackedFloat32Array, u: float, v: float) -> float:
	var out := 0.0
	for j in range(0, cuts.size(), 7):
		var du := u - cuts[j]
		var dv := v - cuts[j + 1]
		var a := (du * cuts[j + 2] + dv * cuts[j + 3]) / cuts[j + 4]
		var b := (-du * cuts[j + 3] + dv * cuts[j + 2]) / cuts[j + 5]
		var d := a * a + b * b
		if d < 1.0:
			var t := 1.0 - sqrt(d)
			out += t * (2.0 - t) * cuts[j + 6]  # плавно к краю выреза, круто к середине
	return out


## Поле формы: у каждого континента 1 в центре и 0 на краю (эллипс с долями и вырезами, искажённый шумом).
## raw — самое сильное поле плюс шум берегов; owner — чей континент сильнее.
func _build_raw_field() -> void:
	raw.resize(n)
	owner.resize(n)
	var second := PackedFloat32Array()
	second.resize(n)
	var mean_r := _mean_radius
	var warp_x := make_noise(w / (mean_r * WARP_WAVELENGTH), 3)
	var warp_y := make_noise(w / (mean_r * WARP_WAVELENGTH), 3)
	var detail_x := make_noise(w / (mean_r * DETAIL_WARP_WAVELENGTH), 2)
	var detail_y := make_noise(w / (mean_r * DETAIL_WARP_WAVELENGTH), 2)
	var coast := make_noise(w / (mean_r * COAST_WAVELENGTH), COAST_OCTAVES)
	var warp := WARP_STRENGTH * mean_r
	var detail := DETAIL_WARP_STRENGTH * mean_r
	var count := continents.size()
	# Числа континентов — в плоских массивах: в цикле по клеткам это заметно быстрее словарей.
	var geo := PackedFloat32Array()  # по 6 чисел: центр x, y, cos, sin, 1/a, 1/b
	var lobes: Array[PackedFloat32Array] = []
	var cuts: Array[PackedFloat32Array] = []
	for c in continents:
		geo.append_array([c["center"].x, c["center"].y, c["cos"], c["sin"], 1.0 / c["a"], 1.0 / c["b"]])
		lobes.append(c["lobes"])
		cuts.append(c["cuts"])
	var cut_reach2 := CUT_REACH * CUT_REACH
	for y in h:
		for x in w:
			var i := y * w + x
			var px := x + warp_x.get_noise_2d(x, y) * warp + detail_x.get_noise_2d(x, y) * detail
			var py := y + warp_y.get_noise_2d(x, y) * warp + detail_y.get_noise_2d(x, y) * detail
			var f1 := -INF
			var f2 := -INF
			var o := 0
			for k in count:
				var g := k * 6
				var dx: float = px - geo[g]
				var dy: float = py - geo[g + 1]
				var u: float = (dx * geo[g + 2] + dy * geo[g + 3]) * geo[g + 4]
				var v: float = (-dx * geo[g + 3] + dy * geo[g + 2]) * geo[g + 5]
				var d2 := u * u + v * v
				var f := 1.0 - sqrt(d2)
				var lb: PackedFloat32Array = lobes[k]
				var r := 1.0 - f
				for j in range(0, lb.size(), 7):
					# Дешёвая оценка сверху: доля не выше PEAK·(1 − (r − |центр доли|) / длинная полуось).
					if LOBE_PEAK * (1.0 - (r - lb[j + 6]) / lb[j + 4]) <= f:
						continue
					var du := u - lb[j]
					var dv := v - lb[j + 1]
					var la := (du * lb[j + 2] + dv * lb[j + 3]) / lb[j + 4]
					var lc := (-du * lb[j + 3] + dv * lb[j + 2]) / lb[j + 5]
					var lf := (1.0 - sqrt(la * la + lc * lc)) * LOBE_PEAK
					if lf > f:
						f = lf
				if d2 < cut_reach2:
					f -= _cuts_depth(cuts[k], u, v)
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
## Пролив — где поля двух континентов почти равны или где у соседней клетки другой хозяин:
## у крутых вырезов поле меняется скачком, и «почти равных» клеток на границе может не оказаться.
func _apply_straits_and_edges() -> void:
	var edge_cells := maxf(1.0, EDGE_FALLOFF * mini(w, h))
	var multi := continents.size() > 1
	for y in h:
		var ey := clampf(mini(y, h - 1 - y) / edge_cells, 0.0, 1.0)
		for x in w:
			var i := y * w + x
			var ex := clampf(mini(x, w - 1 - x) / edge_cells, 0.0, 1.0)
			var e := minf(ex, ey)
			raw[i] -= (1.0 - e) * (1.0 - e) * EDGE_DEPTH
			var gap := _strait_gap[i]
			if multi and _owner_border(x, y, i):
				gap = 0.0
			if gap < STRAIT_WIDTH:
				raw[i] -= (1.0 - gap / STRAIT_WIDTH) * STRAIT_DEPTH
	# Самый край — всегда море: ниже любой другой клетки (проливы и вырезы опускают поле глубже EDGE_DEPTH).
	var lowest := -EDGE_DEPTH
	for i in n:
		lowest = minf(lowest, raw[i])
	for x in w:
		raw[x] = lowest - 0.01
		raw[(h - 1) * w + x] = lowest - 0.01
	for y in h:
		raw[y * w] = lowest - 0.01
		raw[y * w + w - 1] = lowest - 0.01


## У клетки есть сосед (по 4 сторонам) из зоны другого континента.
func _owner_border(x: int, y: int, i: int) -> bool:
	var o := owner[i]
	return (
		(x > 0 and owner[i - 1] != o)
		or (x < w - 1 and owner[i + 1] != o)
		or (y > 0 and owner[i - w] != o)
		or (y < h - 1 and owner[i + w] != o)
	)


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
	var floor_noise := make_noise(SEA_FLOOR_FREQUENCY, 2)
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
				# Вода, окружённая сушей (например, внутреннее море, чей пролив закрылся): низина чуть выше
				# уровня моря, глубже к середине. Ниже моря её нельзя: вблизи такая суша рисуется морем.
				var depth := clampf((_threshold - raw[i]) / water_span * 4.0, 0.0, 1.0)
				e = MIN_LAND_ELEVATION + ENCLOSED_RIM * (1.0 - depth)
				map.heights[i] = sea + e * (1.0 - sea)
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

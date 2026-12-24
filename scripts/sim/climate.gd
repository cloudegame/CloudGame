extends RefCounted
## Климат мира: температура и влажность клеток.
## Мир — вся планета: верх карты — северный полюс (−90°), низ — южный (+90°), экватор посередине.
##
## Как считается (#197: раньше влажность шла по строкам карты, и биомы ложились прямыми полосами):
## 1. Широта «гуляет»: пояса изгибает крупный шум (LAT_WOBBLE), границы поясов — не по линейке.
## 2. Ветер — поле на грубой сетке (клетка CELL×CELL): пассаты до ~28° дуют с востока к экватору,
##    западные ветры в умеренных широтах — к полюсу, у полюсов — снова восточные (WIND_EAST, WIND_POLEWARD).
##    Направление плавно меняется с широтой и поворачивается шумом.
## 3. Ветер переносит по этому полю три величины: влагу, «морскость» воздуха (насколько он морской)
##    и поправку тёплых и холодных течений. Над морем воздух набирает влагу (у холодных течений — меньше),
##    над сушей теряет её с дождями, на подъёме перед горами — сильнее; за хребтом — «дождевая тень».
##    Чем дальше от моря по ветру, тем суше и тем континентальнее климат.
## 4. Течения: у западных берегов материков в тропиках — холодные (сухие берега, туманные пустыни),
##    в умеренных широтах — тёплые; у восточных — наоборот.
## 5. Температура — широта + высота + течения у берегов + континентальность в глубине суши:
##    изотермы гнутся вдоль берегов и вокруг гор.
## 6. Сухой пояс у ±26° (нисходящий воздух) пятнами: сильнее у холодных течений и в глубине суши,
##    слабее у тёплых; экваториальные ливни тоже пятнами и слабее там, куда воздух пришёл сухим.
## Плавные поля считаются на грубой сетке и растягиваются на клетки карты (Image.resize), поверх —
## высота, наветренные склоны, близость моря и мелкий шум (рваные края переходов между биомами).
## Без узлов Godot, случайность — шум с зерном из rng мира.

const TEMP_POLE := -24.0  # °C на уровне моря у полюса
const TEMP_EQUATOR := 27.0  # °C на уровне моря на экваторе
const TEMP_LAPSE := 30.0  # на сколько °C холоднее на максимальной высоте
const TEMP_NOISE := 3.0  # случайные отклонения температуры, °C
const TEMP_NOISE_FREQUENCY := 3.5
const TEMP_DETAIL := 1.5  # мелкий шум температуры, °C: рваные края между тайгой и тундрой и т. п.

## Пояса влажности: [широта °, множитель влажности]; между точками — плавный переход.
## Сухой пояс у ±26° — нисходящий воздух (там дождей мало при любом ветре).
const MOISTURE_BELTS := [
	[0.0, 1.45],  # экватор: влажно круглый год
	[8.0, 1.3],
	[18.0, 0.75],
	[26.0, 0.45],  # сухой пояс (пустыни)
	[34.0, 0.65],
	[45.0, 0.95],  # умеренные широты: влажно
	[58.0, 1.0],
	[70.0, 0.8],
	[90.0, 0.55],  # холодный воздух у полюсов сух
]
## Сухой пояс (нисходящий воздух) не везде одинаков: в глубине суши он действует на DRY_BELT_STRENGTH,
## у холодного течения сильнее (на DRY_BELT_CURRENT за 1 °C холода), у тёплого слабее, но не меньше DRY_BELT_MIN.
const DRY_BELT_STRENGTH := 1.0
const DRY_BELT_CURRENT := 0.15
const DRY_BELT_MIN := 0.15
const DRY_BELT_VARIATION := 0.5  # сила пояса меняется по шуму на ±это (пятна пустынь и влажных субтропиков)
const DRY_BELT_WOBBLE := 14.0  # и сам пояс сдвигается по тому же шуму на ±градусов
const DRY_BELT_FREQUENCY := 4.0
## Границы поясов не по линейке: широта для поясов, ветров и температуры сдвигается крупным шумом
## до ±LAT_WOBBLE градусов (LAT_WOBBLE_FREQUENCY — «волн» на ширину карты).
const LAT_WOBBLE := 10.0
const LAT_WOBBLE_FREQUENCY := 2.2

# --- Ветер ---
## Ветер к востоку по широте [|широта|, сила]: пассаты с востока до ~28°, западные ветры 30–62°,
## у полюсов снова восточные. Между точками — плавно.
const WIND_EAST := [
	[0.0, -0.8],
	[15.0, -1.0],
	[24.0, -0.7],
	[30.0, 0.0],
	[38.0, 0.8],
	[48.0, 1.0],
	[58.0, 0.6],
	[64.0, 0.0],
	[75.0, -0.6],
	[90.0, -0.4]
]
## Ветер к полюсу по широте: пассаты дуют к экватору, западные ветры — к полюсу, полярные — к экватору.
const WIND_POLEWARD := [[0.0, 0.0], [14.0, -0.45], [30.0, 0.0], [45.0, 0.35], [60.0, 0.0], [75.0, -0.3], [90.0, 0.0]]
const WIND_TURN := 0.6  # поворот ветра шумом, радиан (до ±35°)
const WIND_TURN_FREQUENCY := 3.0
const WIND_MIN := 0.05  # ветер не бывает совсем нулевым (деление на сумму составляющих)

# --- Перенос влаги (на грубой сетке) ---
const CELL := 4  # клетка грубой сетки, клеток карты (для карт уже 256 — меньше, см. _cell_size)
const COARSE_MIN_WIDTH := 64  # грубая сетка не уже стольких клеток
const SWEEP_ROUNDS := 2  # проходов по сетке в четырёх направлениях (поле успевает установиться)
const OCEAN_RECHARGE := 0.12  # сколько влаги воздух набирает над морем за клетку карты (доля до полной)
const LAND_RAIN := 0.01  # доля влаги, которая выпадает дождём над каждой клеткой суши
const OROGRAPHIC_RAIN := 7.0  # во сколько раз сильнее дождь на подъёме (на единицу высоты)
const RAIN_RECYCLE := 0.68  # часть выпавшего дождя испаряется обратно (леса, реки)
const MARITIME_CELLS := 30.0  # за столько клеток суши по ветру воздух теряет «морскость» в e раз
const MARITIME_BLOCK := 6.0  # горы на пути ветра отсекают морской воздух сильнее (на единицу подъёма)

# --- Течения ---
const CURRENT_REACH := 7  # на сколько клеток грубой сетки от берега в море действует течение
## Поправка температуры моря у западного берега материка (°C): [широта, °C] — холодное течение в тропиках,
## тёплое в умеренных широтах. У восточного берега — EAST_COAST_CURRENT.
const WEST_COAST_CURRENT := [
	[0.0, -1.0], [12.0, -4.0], [26.0, -5.0], [38.0, -1.0], [48.0, 3.0], [60.0, 4.0], [75.0, 0.0]
]
const EAST_COAST_CURRENT := [[0.0, 1.0], [15.0, 3.0], [30.0, 3.0], [42.0, 0.0], [52.0, -2.0], [65.0, -3.0], [80.0, 0.0]]
const CURRENT_MOISTURE := 0.12  # холодное море на 1 °C даёт воздуху на столько меньше влаги (от полной)
const CURRENT_MIX := 0.35  # насколько воздух над морем перенимает поправку течения за клетку карты

# --- Континентальность ---
## Сдвиг температуры в глубине суши (°C) по широте: летняя жара в субтропиках, суровые зимы на севере.
const CONTINENTAL_SHIFT := [[0.0, 0.0], [25.0, 0.0], [40.0, 0.0], [55.0, -4.0], [70.0, -5.0], [90.0, -3.0]]

# --- Влажность клетки карты ---
const OROGRAPHIC_BONUS := 5.0  # влажность наветренного склона выше на подъём по ветру × это число
const COAST_MOISTURE := 0.45  # влажность у самого моря (на любом берегу; у холодных течений — меньше)
const COAST_MOISTURE_CELLS := 7.0  # на сколько клеток вглубь действует близость моря
## Экваториальные ливни (зона сходимости пассатов): у экватора дождь идёт и в глубине материка,
## даже когда ветер с моря уже высох. Влажность не ниже CONVECTIVE_MOISTURE на экваторе,
## к CONVECTIVE_LAT этот «пол» сходит на нет.
const CONVECTIVE_MOISTURE := 0.55
const CONVECTIVE_FULL_LAT := 6.0  # до этой широты ливни в полную силу
const CONVECTIVE_LAT := 22.0
const CONVECTIVE_VARIATION := 0.5  # ливни сильнее или слабее по шуму на ±эту долю
const CONVECTIVE_FREQUENCY := 3.0
const CONVECTIVE_FROM_AIR := 0.4  # если воздух пришёл сухим (глубь материка), ливни слабее на эту долю
const MOISTURE_NOISE := 0.12  # пятна влажности крупные
const MOISTURE_NOISE_FREQUENCY := 6.0
const MOISTURE_DETAIL := 0.06  # и мелкие — рваные края переходов между биомами
const MOISTURE_DETAIL_FREQUENCY := 32.0
const BLUR_RADIUS := 2  # сглаживание влажности
const RNG_DRAWS := 3  # сколько чисел климат берёт из rng мира (как до #197)


## Широта строки карты, градусы: −90 у верхнего края (север), +90 у нижнего (юг), 0 — экватор.
static func latitude(y: int, h: int) -> float:
	return (float(y) + 0.5) / float(maxi(h, 1)) * 180.0 - 90.0


## Месяц сезона для широты lat (градусы, как у latitude): на юге (lat > 0) времена года на полгода
## позже севера — январь юга по погоде как июль севера. m и ответ — 1…12. Таблицы по месяцам
## (зима, рождения) записаны для севера и читаются по этому месяцу.
static func season_month(m: int, lat: float) -> int:
	if lat <= 0.0:
		return m
	return (m + 5) % 12 + 1


## Температура на уровне моря по широте, °C.
static func sea_level_temperature(lat: float) -> float:
	return lerpf(TEMP_POLE, TEMP_EQUATOR, cos(deg_to_rad(lat)))


## Значение кусочно-плавной таблицы [[|широта|, значение], …] на широте lat.
static func table_at(pts: Array, lat: float) -> float:
	var a := absf(lat)
	for k in range(1, pts.size()):
		if a <= pts[k][0]:
			var t: float = (a - pts[k - 1][0]) / (pts[k][0] - pts[k - 1][0])
			return lerpf(pts[k - 1][1], pts[k][1], smoothstep(0.0, 1.0, t))
	return pts[pts.size() - 1][1]


## Множитель влажности пояса по широте (MOISTURE_BELTS).
static func belt_moisture(lat: float) -> float:
	return table_at(MOISTURE_BELTS, lat)


## Множитель влажности пояса с поправкой на течения: сухие пояса (множитель < 1) сильнее всего
## у холодных течений (западные берега материков), слабее у тёплых (восточные берега — влажные субтропики),
## в глубине суши — DRY_BELT_STRENGTH. sea_anom — поправка течения в воздухе, °C.
## patch — шум −1…1: в одних краях пояс сильнее (пустыни), в других слабее.
static func dry_belt(lat: float, sea_anom: float, patch := 0.0) -> float:
	var b := belt_moisture(lat + patch * DRY_BELT_WOBBLE)
	if b >= 1.0:
		return b
	var k := DRY_BELT_STRENGTH + patch * DRY_BELT_VARIATION - sea_anom * DRY_BELT_CURRENT
	k = clampf(k, DRY_BELT_MIN, 1.0)
	return 1.0 - (1.0 - b) * k


## Ветер на широте lat (без поворота шумом): x — на восток, y — на юг (вниз по карте).
static func wind(lat: float) -> Vector2:
	var east := table_at(WIND_EAST, lat)
	var poleward := table_at(WIND_POLEWARD, lat)
	# Север — вверху карты: к полюсу на севере — вверх (y < 0), на юге — вниз.
	return Vector2(east, poleward if lat > 0.0 else -poleward)


## Ветер с запада (true) или с востока (false) на этой широте.
static func westerly(lat: float) -> bool:
	return wind(lat).x > 0.0


## Шум с зерном seed_value, как у генератора (make_noise): частота — «пятен» на ширину карты.
static func _noise(g, seed_value: int, freq_per_width: float, octaves: int) -> FastNoiseLite:
	var nz := FastNoiseLite.new()
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	nz.seed = seed_value
	nz.fractal_type = FastNoiseLite.FRACTAL_FBM if octaves > 1 else FastNoiseLite.FRACTAL_NONE
	nz.fractal_octaves = maxi(octaves, 1)
	nz.frequency = freq_per_width / float(maxi(g.w, 1))
	return nz


## Размер клетки грубой сетки для карты шириной w.
static func _cell_size(w: int) -> int:
	return clampi(w / COARSE_MIN_WIDTH, 1, CELL)


static func generate(g) -> void:
	# Из rng мира берём столько же чисел, сколько до #197 (RNG_DRAWS): шумов теперь больше, но их зёрна
	# выводятся из этих чисел. Так случайность остальной генерации (реки, люди) не сдвигается из-за климата.
	var seeds: Array = []
	for k in RNG_DRAWS:
		seeds.append(g.rng.randi())
	var nz := {
		"lat": _noise(g, seeds[0], LAT_WOBBLE_FREQUENCY, 2),
		"turn": _noise(g, hash([seeds[0], 1]), WIND_TURN_FREQUENCY, 2),
		"temp": _noise(g, seeds[1], TEMP_NOISE_FREQUENCY, 2),
		"tdetail": _noise(g, hash([seeds[1], 1]), MOISTURE_DETAIL_FREQUENCY, 2),
		"wet": _noise(g, seeds[2], MOISTURE_NOISE_FREQUENCY, 3),
		"detail": _noise(g, hash([seeds[2], 1]), MOISTURE_DETAIL_FREQUENCY, 2),
		"belt": _noise(g, hash([seeds[2], 2]), DRY_BELT_FREQUENCY, 2),
		"rain": _noise(g, hash([seeds[2], 3]), CONVECTIVE_FREQUENCY, 2),
	}
	var coarse = load("res://scripts/sim/climate_grid.gd").new(g, _cell_size(g.w), nz["lat"], nz["turn"])
	coarse.transport()
	_fill_cells(g, coarse, nz)


## Плавные поля на грубой сетке (дёшево, потом растягиваются на клетки карты): температура на уровне
## моря с течениями и континентальностью, множитель сухого пояса, «пол» экваториальных ливней и крупный шум
## влажности. Возвращает {имя: массив сетки}.
static func _coarse_fields(coarse, nz: Dictionary) -> Dictionary:
	var lat_noise: FastNoiseLite = nz["lat"]
	var temp_noise: FastNoiseLite = nz["temp"]
	var wet_noise: FastNoiseLite = nz["wet"]
	var belt_noise: FastNoiseLite = nz["belt"]
	var rain_noise: FastNoiseLite = nz["rain"]
	var cw: int = coarse.cw
	var ch: int = coarse.ch
	var c: int = coarse.c
	var h: int = coarse.h
	var base_t := PackedFloat32Array()
	var belt := PackedFloat32Array()
	var conv := PackedFloat32Array()
	var noise := PackedFloat32Array()
	base_t.resize(cw * ch)
	belt.resize(cw * ch)
	conv.resize(cw * ch)
	noise.resize(cw * ch)
	for cy in ch:
		var fy := (float(cy) + 0.5) * c - 0.5
		var lat0 := latitude(int(fy), h)
		for cx in cw:
			var k := cy * cw + cx
			var fx := (float(cx) + 0.5) * c - 0.5
			var lat: float = lat0 + lat_noise.get_noise_2d(fx, fy) * LAT_WOBBLE
			var mar: float = coarse.mar[k]
			var sea_anom: float = mar * coarse.anom[k]
			var t := sea_level_temperature(lat) + temp_noise.get_noise_2d(fx, fy) * TEMP_NOISE
			base_t[k] = t + sea_anom + (1.0 - mar) * table_at(CONTINENTAL_SHIFT, lat)
			var patch := belt_noise.get_noise_2d(fx, fy)
			belt[k] = dry_belt(lat, sea_anom, patch)
			var rain_lat := absf(lat + patch * DRY_BELT_WOBBLE)
			var cv := CONVECTIVE_MOISTURE * (1.0 - smoothstep(CONVECTIVE_FULL_LAT, CONVECTIVE_LAT, rain_lat))
			cv *= 1.0 + rain_noise.get_noise_2d(fx, fy) * CONVECTIVE_VARIATION
			conv[k] = cv * lerpf(1.0 - CONVECTIVE_FROM_AIR, 1.0, minf(coarse.q[k] * 2.0, 1.0))
			noise[k] = wet_noise.get_noise_2d(fx, fy) * MOISTURE_NOISE
	return {"base_t": base_t, "belt": belt, "conv": conv, "noise": noise}


## Клетки карты: поля грубой сетки, растянутые плавно, + высота, наветренные склоны, берег и мелкий шум.
static func _fill_cells(g, coarse, nz: Dictionary) -> void:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var elev: PackedFloat32Array = g.elevation
	var dist: PackedInt32Array = g.dist_to_ocean
	var ocean: PackedByteArray = g.ocean
	var f := _coarse_fields(coarse, nz)
	var base_t: PackedFloat32Array = coarse.upsample(f["base_t"])
	var belt: PackedFloat32Array = coarse.upsample(f["belt"])
	var conv: PackedFloat32Array = coarse.upsample(f["conv"])
	var noise: PackedFloat32Array = coarse.upsample(f["noise"])
	var q: PackedFloat32Array = coarse.upsample(coarse.q)
	var anom: PackedFloat32Array = coarse.upsample(coarse.anom)
	var wu: PackedFloat32Array = coarse.upsample(coarse.wu)
	var wv: PackedFloat32Array = coarse.upsample(coarse.wv)
	var cw: int = coarse.cw * coarse.c  # ширина растянутых полей
	var detail_noise: FastNoiseLite = nz["detail"]
	var tdetail_noise: FastNoiseLite = nz["tdetail"]
	var wet := PackedFloat32Array()
	wet.resize(w * h)
	for y in h:
		for x in w:
			var i := y * w + x
			var j := y * cw + x
			var e := maxf(elev[i], 0.0)
			var t: float = base_t[j] - e * TEMP_LAPSE + tdetail_noise.get_noise_2d(x, y) * TEMP_DETAIL
			map.temperature[i] = t
			var m: float = q[j]
			if ocean[i] == 0:
				# Подъём по ветру на этой клетке: наветренный склон влажнее.
				var gx := maxf(elev[mini(x + 1, w - 1) + y * w], 0.0) - maxf(elev[maxi(x - 1, 0) + y * w], 0.0)
				var gy := maxf(elev[x + mini(y + 1, h - 1) * w], 0.0) - maxf(elev[x + maxi(y - 1, 0) * w], 0.0)
				var rise := maxf((gx * wu[j] + gy * wv[j]) * 0.5, 0.0)
				var coast := COAST_MOISTURE * exp(-float(dist[i] - 1) / COAST_MOISTURE_CELLS)
				coast *= clampf(1.0 + anom[j] * CURRENT_MOISTURE, 0.3, 1.2)
				m = maxf(m * (1.0 + OROGRAPHIC_BONUS * rise), coast)
			wet[i] = maxf(m * belt[j], conv[j]) + noise[j]
	_blur(wet, w, h, BLUR_RADIUS)
	# Мелкий шум — после сглаживания: края переходов между биомами рваные, а не по плавной линии.
	for y in h:
		for x in w:
			var i := y * w + x
			var d := detail_noise.get_noise_2d(x, y) * MOISTURE_DETAIL
			map.moisture[i] = clampf(wet[i] + d, 0.0, 1.0)


## Сглаживание скользящим средним по строкам и столбцам (быстро на любом размере).
static func _blur(a: PackedFloat32Array, w: int, h: int, r: int) -> void:
	if r <= 0:
		return
	var tmp := PackedFloat32Array()
	tmp.resize(maxi(w, h))
	for y in h:
		var row := y * w
		var sum := 0.0
		var cnt := 0
		for x in range(0, mini(r, w - 1) + 1):
			sum += a[row + x]
			cnt += 1
		for x in w:
			tmp[x] = sum / float(cnt)
			var add := x + r + 1
			if add < w:
				sum += a[row + add]
				cnt += 1
			var rem := x - r
			if rem >= 0:
				sum -= a[row + rem]
				cnt -= 1
		for x in w:
			a[row + x] = tmp[x]
	for x in w:
		var sum := 0.0
		var cnt := 0
		for y in range(0, mini(r, h - 1) + 1):
			sum += a[y * w + x]
			cnt += 1
		for y in h:
			tmp[y] = sum / float(cnt)
			var add := y + r + 1
			if add < h:
				sum += a[add * w + x]
				cnt += 1
			var rem := y - r
			if rem >= 0:
				sum -= a[rem * w + x]
				cnt -= 1
		for y in h:
			a[y * w + x] = tmp[y]

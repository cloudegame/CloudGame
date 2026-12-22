extends RefCounted
## Климат мира: температура и влажность клеток.
## Мир — вся планета: верх карты — северный полюс (−90°), низ — южный (+90°), экватор посередине.
## Температура — от широты (косинус) и высоты.
## Влажность — пояса как на Земле (влажный экватор, сухие пояса у ±25–30°, влажные умеренные широты,
## сухие полярные области) и преобладающие ветры по поясам: пассаты с востока у экватора, западные ветры
## в умеренных широтах, восточные у полюсов. Ветер несёт влагу с моря: над морем набирает, над сушей
## теряет с дождями, перед горами проливается сильнее, а за хребтом остаётся сухая «дождевая тень».
## Плюс близость моря. Без узлов Godot.

const TEMP_POLE := -24.0  # °C на уровне моря у полюса
const TEMP_EQUATOR := 27.0  # °C на уровне моря на экваторе
const TEMP_LAPSE := 30.0  # на сколько °C холоднее на максимальной высоте
const TEMP_NOISE := 4.0  # случайные отклонения температуры, °C
const TEMP_NOISE_FREQUENCY := 3.5

## Пояса влажности: [широта °, множитель влажности]; между точками — плавный переход.
const MOISTURE_BELTS := [
	[0.0, 1.45],  # экватор: влажно круглый год
	[8.0, 1.3],
	[18.0, 0.7],
	[26.0, 0.4],  # сухой пояс (пустыни)
	[34.0, 0.62],
	[45.0, 0.95],  # умеренные широты: влажно
	[58.0, 1.0],
	[70.0, 0.8],
	[90.0, 0.55],  # холодный воздух у полюсов сух
]
## Преобладающие ветры: до TRADE_WINDS_LAT — пассаты с востока, до POLAR_EASTERLIES_LAT — западные ветры,
## дальше — снова восточные. На границах поясов ветер слабый, их сглаживает размытие влажности.
const TRADE_WINDS_LAT := 30.0
const POLAR_EASTERLIES_LAT := 60.0

## Экваториальные ливни (зона сходимости пассатов): у экватора дождь идёт и в глубине материка,
## даже когда ветер с моря уже высох. Влажность не ниже CONVECTIVE_MOISTURE на экваторе,
## к CONVECTIVE_LAT этот «пол» сходит на нет.
const CONVECTIVE_MOISTURE := 0.55
const CONVECTIVE_FULL_LAT := 6.0  # до этой широты ливни в полную силу
const CONVECTIVE_LAT := 22.0
## Границы поясов не по линейке: широта для поясов влажности сдвигается шумом до ±LAT_WOBBLE градусов.
const LAT_WOBBLE := 7.0
const LAT_WOBBLE_FREQUENCY := 2.5
const OCEAN_RECHARGE := 0.12  # сколько влаги воздух набирает над морем за клетку (доля до полной)
const LAND_RAIN := 0.01  # доля влаги, которая выпадает дождём над каждой клеткой суши
const OROGRAPHIC_RAIN := 7.0  # во сколько раз сильнее дождь на подъёме (на единицу высоты)
const RAIN_RECYCLE := 0.55  # часть выпавшего дождя испаряется обратно (леса, реки)
const OROGRAPHIC_BONUS := 5.0  # влажность наветренного склона выше на подъём × это число
const COAST_MOISTURE := 0.55  # влажность у самого моря (на любом берегу)
const COAST_MOISTURE_CELLS := 9.0  # на сколько клеток вглубь действует близость моря
const MOISTURE_NOISE := 0.15
const MOISTURE_NOISE_FREQUENCY := 6.0
const BLUR_RADIUS := 3  # сглаживание влажности (ветер не строго вдоль широты)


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


## Множитель влажности пояса по широте (MOISTURE_BELTS).
static func belt_moisture(lat: float) -> float:
	var a := absf(lat)
	var pts: Array = MOISTURE_BELTS
	for k in range(1, pts.size()):
		if a <= pts[k][0]:
			var t: float = (a - pts[k - 1][0]) / (pts[k][0] - pts[k - 1][0])
			return lerpf(pts[k - 1][1], pts[k][1], smoothstep(0.0, 1.0, t))
	return pts[pts.size() - 1][1]


## Ветер с запада (true) или с востока (false) на этой широте.
static func westerly(lat: float) -> bool:
	var a := absf(lat)
	return a >= TRADE_WINDS_LAT and a < POLAR_EASTERLIES_LAT


static func generate(g) -> void:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var temp_noise = g.make_noise(TEMP_NOISE_FREQUENCY, 2)
	var wet_noise = g.make_noise(MOISTURE_NOISE_FREQUENCY, 3)
	var lat_noise = g.make_noise(LAT_WOBBLE_FREQUENCY, 2)
	var elev: PackedFloat32Array = g.elevation
	var ocean: PackedByteArray = g.ocean
	var dist: PackedInt32Array = g.dist_to_ocean
	var wet := PackedFloat32Array()
	wet.resize(w * h)
	for y in h:
		var lat := latitude(y, h)
		var lat_temp := sea_level_temperature(lat)
		var from_west := westerly(lat)
		var air := 1.0
		var prev_e := 0.0
		for k in w:
			# Идём по строке туда, куда дует ветер: с запада на восток или с востока на запад.
			var x: int = k if from_west else w - 1 - k
			var i := y * w + x
			var e := maxf(elev[i], 0.0)
			map.temperature[i] = lat_temp + temp_noise.get_noise_2d(x, y) * TEMP_NOISE - e * TEMP_LAPSE
			var m: float
			if ocean[i] == 1:
				air = lerpf(air, 1.0, OCEAN_RECHARGE)
				m = air
			else:
				var rise := maxf(e - prev_e, 0.0)
				var rain := minf(air * (LAND_RAIN + OROGRAPHIC_RAIN * rise), air)
				air -= rain * (1.0 - RAIN_RECYCLE)
				var coast := COAST_MOISTURE * exp(-float(dist[i] - 1) / COAST_MOISTURE_CELLS)
				m = maxf(air * (1.0 + OROGRAPHIC_BONUS * rise), coast)
			prev_e = e
			var lat_w: float = lat + lat_noise.get_noise_2d(x, y) * LAT_WOBBLE
			var convective := CONVECTIVE_MOISTURE * (1.0 - smoothstep(CONVECTIVE_FULL_LAT, CONVECTIVE_LAT, absf(lat_w)))
			wet[i] = maxf(m * belt_moisture(lat_w), convective) + wet_noise.get_noise_2d(x, y) * MOISTURE_NOISE
	_blur(wet, w, h, BLUR_RADIUS)
	for i in w * h:
		map.moisture[i] = clampf(wet[i], 0.0, 1.0)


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

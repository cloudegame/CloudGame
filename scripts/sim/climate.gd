extends RefCounted
## Климат мира: температура и влажность клеток.
## Температура — от широты (север холодный, юг жаркий) и высоты.
## Влажность — ветер с запада несёт влагу с моря: над морем набирает, над сушей теряет с дождями,
## перед горами проливается сильнее, а за хребтом остаётся сухая «дождевая тень».
## Плюс близость моря и сухой пояс на юге (как субтропики Земли). Без узлов Godot.

const TEMP_NORTH := -14.0          # °C на уровне моря у северного края
const TEMP_SOUTH := 27.0           # °C на уровне моря у южного края
const TEMP_LAPSE := 30.0           # на сколько °C холоднее на максимальной высоте
const TEMP_NOISE := 4.0            # случайные отклонения температуры, °C
const TEMP_NOISE_FREQUENCY := 3.5

const OCEAN_RECHARGE := 0.12       # сколько влаги воздух набирает над морем за клетку (доля до полной)
const LAND_RAIN := 0.01           # доля влаги, которая выпадает дождём над каждой клеткой суши
const OROGRAPHIC_RAIN := 7.0       # во сколько раз сильнее дождь на подъёме (на единицу высоты)
const RAIN_RECYCLE := 0.55         # часть выпавшего дождя испаряется обратно (леса, реки)
const OROGRAPHIC_BONUS := 5.0      # влажность наветренного склона выше на подъём × это число
const COAST_MOISTURE := 0.55       # влажность у самого моря (на любом берегу)
const COAST_MOISTURE_CELLS := 9.0  # на сколько клеток вглубь действует близость моря
const SOUTH_DRY_START := 0.62      # с этой доли высоты карты (от севера) начинается сухой пояс
const SOUTH_DRY := 0.5             # насколько суше у самого южного края
const NORTH_DRY := 0.8             # холодный воздух на крайнем севере суше
const MOISTURE_NOISE := 0.15
const MOISTURE_NOISE_FREQUENCY := 6.0
const BLUR_RADIUS := 3             # сглаживание влажности (ветер не строго с запада)


static func generate(g) -> void:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var temp_noise = g.make_noise(TEMP_NOISE_FREQUENCY, 2)
	var wet_noise = g.make_noise(MOISTURE_NOISE_FREQUENCY, 3)
	var elev: PackedFloat32Array = g.elevation
	var ocean: PackedByteArray = g.ocean
	var dist: PackedInt32Array = g.dist_to_ocean
	var wet := PackedFloat32Array()
	wet.resize(w * h)
	for y in h:
		var fy := float(y) / float(maxi(h - 1, 1))
		var lat_temp := lerpf(TEMP_NORTH, TEMP_SOUTH, fy)
		var lat_dry := 1.0 - SOUTH_DRY * smoothstep(SOUTH_DRY_START, 1.0, fy)
		lat_dry *= lerpf(NORTH_DRY, 1.0, smoothstep(0.0, 0.2, fy))
		var air := 1.0
		var prev_e := 0.0
		for x in w:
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
			wet[i] = m * lat_dry + wet_noise.get_noise_2d(x, y) * MOISTURE_NOISE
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

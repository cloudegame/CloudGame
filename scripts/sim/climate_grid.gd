extends RefCounted
## Грубая сетка климата (climate.gd): ветер, течения и перенос по ветру влаги, «морскости» воздуха
## и поправки течений. Отдельный файл, чтобы звать функции climate.gd (широта, ветер, таблицы). Без узлов Godot.

const Climate = preload("res://scripts/sim/climate.gd")

var c := 1  # клеток карты в клетке сетки
var cw := 0
var ch := 0
var w := 0  # размер карты
var h := 0
var sea := PackedByteArray()  # 1 — клетка сетки в основном море
var cur := PackedFloat32Array()  # поправка течения у моря, °C
var wu := PackedFloat32Array()  # ветер (единичный вектор)
var wv := PackedFloat32Array()
var up_x := PackedInt32Array()  # клетка сетки, откуда дует ветер по x (−1 — край, оттуда море)
var up_y := PackedInt32Array()
var wx := PackedFloat32Array()  # доля воздуха, пришедшего по x (по y — 1 − wx)
var rise := PackedFloat32Array()  # подъём по ветру, единиц высоты на клетку сетки
var q := PackedFloat32Array()  # влага воздуха 0…1
var mar := PackedFloat32Array()  # «морскость» воздуха 0…1
var anom := PackedFloat32Array()  # поправка течений, которую несёт воздух, °C


func _init(g, cell: int, lat_noise, turn_noise) -> void:
	c = cell
	w = g.w
	h = g.h
	cw = ceili(float(w) / c)
	ch = ceili(float(h) / c)
	var n := cw * ch
	var elev := PackedFloat32Array()
	# Packed-массивы копируются по значению, поэтому размер задаём каждому отдельно.
	sea.resize(n)
	up_x.resize(n)
	up_y.resize(n)
	cur.resize(n)
	wu.resize(n)
	wv.resize(n)
	wx.resize(n)
	rise.resize(n)
	q.resize(n)
	mar.resize(n)
	anom.resize(n)
	elev.resize(n)
	# Средняя высота суши и доля моря в каждой клетке сетки.
	for cy in ch:
		for cx in cw:
			var k := cy * cw + cx
			var sea_n := 0
			var cnt := 0
			var e_sum := 0.0
			for y in range(cy * c, mini(cy * c + c, h)):
				for x in range(cx * c, mini(cx * c + c, w)):
					var i: int = y * w + x
					cnt += 1
					if g.ocean[i] == 1:
						sea_n += 1
					else:
						e_sum += maxf(g.elevation[i], 0.0)
			sea[k] = 1 if sea_n * 2 >= cnt else 0
			elev[k] = e_sum / float(cnt)
	# Ветер: по широте (с изгибом поясов) и повёрнутый шумом.
	for cy in ch:
		for cx in cw:
			var k := cy * cw + cx
			var fx := float(cx * c) + 0.5 * c
			var fy := float(cy * c) + 0.5 * c
			var lat: float = Climate.latitude(int(fy), h) + lat_noise.get_noise_2d(fx, fy) * Climate.LAT_WOBBLE
			var v: Vector2 = Climate.wind(lat).rotated(turn_noise.get_noise_2d(fx, fy) * Climate.WIND_TURN)
			if v.length() < Climate.WIND_MIN:
				v = Vector2(Climate.WIND_MIN, 0.0)
			var ax := absf(v.x)
			var ay := absf(v.y)
			wx[k] = ax / (ax + ay)
			var d := v.normalized()
			wu[k] = d.x
			wv[k] = d.y
			var ux := cx - (1 if v.x > 0.0 else -1)
			var uy := cy - (1 if v.y > 0.0 else -1)
			up_x[k] = cy * cw + ux if ux >= 0 and ux < cw else -1
			up_y[k] = uy * cw + cx if uy >= 0 and uy < ch else -1
	for k in n:
		var e_up := 0.0
		e_up += wx[k] * (elev[up_x[k]] if up_x[k] >= 0 else 0.0)
		e_up += (1.0 - wx[k]) * (elev[up_y[k]] if up_y[k] >= 0 else 0.0)
		rise[k] = maxf(elev[k] - e_up, 0.0)
		q[k] = 1.0
		mar[k] = 1.0
	_currents()


## Течения: у моря рядом с западным или восточным берегом материка — поправка температуры.
func _currents() -> void:
	for cy in ch:
		var lat: float = Climate.latitude(int((cy + 0.5) * c), h)
		var west_coast: float = Climate.table_at(Climate.WEST_COAST_CURRENT, lat)
		var east_coast: float = Climate.table_at(Climate.EAST_COAST_CURRENT, lat)
		# Расстояние до суши к востоку (мы у западного берега) и к западу (у восточного).
		var to_east := PackedInt32Array()
		to_east.resize(cw)
		var d := Climate.CURRENT_REACH + 1
		for cx in range(cw - 1, -1, -1):
			d = 0 if sea[cy * cw + cx] == 0 else mini(d + 1, Climate.CURRENT_REACH + 1)
			to_east[cx] = d
		d = Climate.CURRENT_REACH + 1
		for cx in cw:
			var k := cy * cw + cx
			d = 0 if sea[k] == 0 else mini(d + 1, Climate.CURRENT_REACH + 1)
			if sea[k] == 0:
				continue
			var a := 0.0
			if to_east[cx] <= Climate.CURRENT_REACH:
				a += west_coast * (1.0 - float(to_east[cx] - 1) / Climate.CURRENT_REACH)
			if d <= Climate.CURRENT_REACH:
				a += east_coast * (1.0 - float(d - 1) / Climate.CURRENT_REACH)
			cur[k] = a


## Перенос по ветру: несколько проходов по сетке в четырёх направлениях (Гаусс — Зейдель),
## каждая клетка берёт воздух у соседей с наветренной стороны.
func transport() -> void:
	var recharge := 1.0 - pow(1.0 - Climate.OCEAN_RECHARGE, c)
	var cur_mix := 1.0 - pow(1.0 - Climate.CURRENT_MIX, c)
	var land_rain := Climate.LAND_RAIN * c
	var mar_decay := exp(-float(c) / Climate.MARITIME_CELLS)
	for r in Climate.SWEEP_ROUNDS:
		for dir in 4:
			var xs := range(cw) if dir % 2 == 0 else range(cw - 1, -1, -1)
			var ys := range(ch) if dir < 2 else range(ch - 1, -1, -1)
			for cy in ys:
				for cx in xs:
					var k: int = cy * cw + cx
					var a: float = wx[k]
					var kx: int = up_x[k]
					var ky: int = up_y[k]
					var q_in: float = a * (q[kx] if kx >= 0 else 1.0) + (1.0 - a) * (q[ky] if ky >= 0 else 1.0)
					var m_in: float = a * (mar[kx] if kx >= 0 else 1.0) + (1.0 - a) * (mar[ky] if ky >= 0 else 1.0)
					var t_in: float = a * (anom[kx] if kx >= 0 else 0.0) + (1.0 - a) * (anom[ky] if ky >= 0 else 0.0)
					if sea[k] == 1:
						var target := clampf(1.0 + cur[k] * Climate.CURRENT_MOISTURE, 0.3, 1.2)
						q[k] = lerpf(q_in, target, recharge)
						mar[k] = 1.0
						anom[k] = lerpf(t_in, cur[k], cur_mix)
					else:
						var rain := q_in * minf(land_rain + Climate.OROGRAPHIC_RAIN * rise[k], 1.0)
						q[k] = q_in - rain * (1.0 - Climate.RAIN_RECYCLE)
						mar[k] = m_in * mar_decay * exp(-rise[k] * Climate.MARITIME_BLOCK)
						anom[k] = t_in


## Поле сетки, плавно растянутое до клеток карты: ширина cw × c, высота ch × c.
func upsample(a: PackedFloat32Array) -> PackedFloat32Array:
	var img := Image.create_from_data(cw, ch, false, Image.FORMAT_RF, a.to_byte_array())
	img.resize(cw * c, ch * c, Image.INTERPOLATE_BILINEAR)
	return img.get_data().to_float32_array()

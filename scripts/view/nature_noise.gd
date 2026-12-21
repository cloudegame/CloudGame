extends RefCounted
## Те же функции шума, что в assets/shaders/noise.gdshaderinc, но на GDScript.
## Нужны, чтобы деревья и трава (спрайты) стояли ровно там, где шейдер рисует лес и траву:
## шейдер и код считают одни и те же пятна по одним и тем же формулам.
## Если меняешь формулу здесь — поменяй и в шейдере (и наоборот).


static func _fract(x: float) -> float:
	return x - floorf(x)


static func hash12(x: float, y: float) -> float:
	var ax := _fract(x * 0.1031)
	var ay := _fract(y * 0.1031)
	var az := ax
	var d := ax * (ay + 33.33) + ay * (az + 33.33) + az * (ax + 33.33)
	ax += d
	ay += d
	az += d
	return _fract((ax + ay) * az)


## Гладкий value-шум, значения 0..1.
## hash12 четырёх углов вписан прямо сюда (те же действия, то же число): вызов функции в GDScript дорогой,
## а шум считается в тысячах точек при построении местности (форма озёр, #79).
static func value(x: float, y: float) -> float:
	var ix := floorf(x)
	var iy := floorf(y)
	var fx := x - ix
	var fy := y - iy
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uy := fy * fy * (3.0 - 2.0 * fy)
	var hx0 := ix * 0.1031
	hx0 -= floorf(hx0)
	var hx1 := (ix + 1.0) * 0.1031
	hx1 -= floorf(hx1)
	var hy0 := iy * 0.1031
	hy0 -= floorf(hy0)
	var hy1 := (iy + 1.0) * 0.1031
	hy1 -= floorf(hy1)
	# hash12 = fract(((ax + d) + (ay + d)) × (ax + d)), d = ax(ay + 33.33) + ay(ax + 33.33) + ax(ax + 33.33)
	var d := hx0 * (hy0 + 33.33) + hy0 * (hx0 + 33.33) + hx0 * (hx0 + 33.33)
	var sx := hx0 + d
	var a := (sx + (hy0 + d)) * sx
	a -= floorf(a)
	d = hx1 * (hy0 + 33.33) + hy0 * (hx1 + 33.33) + hx1 * (hx1 + 33.33)
	sx = hx1 + d
	var b := (sx + (hy0 + d)) * sx
	b -= floorf(b)
	d = hx0 * (hy1 + 33.33) + hy1 * (hx0 + 33.33) + hx0 * (hx0 + 33.33)
	sx = hx0 + d
	var c := (sx + (hy1 + d)) * sx
	c -= floorf(c)
	d = hx1 * (hy1 + 33.33) + hy1 * (hx1 + 33.33) + hx1 * (hx1 + 33.33)
	sx = hx1 + d
	var e := (sx + (hy1 + d)) * sx
	e -= floorf(e)
	return lerpf(lerpf(a, b, ux), lerpf(c, e, ux), uy)


static func fbm3(x: float, y: float) -> float:
	var s := value(x, y) * 0.5714
	s += value(x * 2.03 + 11.7, y * 2.03 + 11.7) * 0.2857
	s += value(x * 4.11 + 5.3, y * 4.11 + 5.3) * 0.1429
	return s


static func fbm4(x: float, y: float) -> float:
	var s := value(x, y) * 0.5333
	s += value(x * 2.03 + 11.7, y * 2.03 + 11.7) * 0.2667
	s += value(x * 4.11 + 5.3, y * 4.11 + 5.3) * 0.1333
	s += value(x * 8.07 + 23.1, y * 8.07 + 23.1) * 0.0667
	return s

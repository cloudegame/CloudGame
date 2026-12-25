extends RefCounted
## Постройки-макеты поселений 3D-карты мира (#218; по образцу домика-макета пробы 3D, probe3d/scripts/meshes.gd):
## шалаш, хижина из шкур (чум), полуземлянка, мазанка с соломенной крышей, дом правителя, шатёр вождя,
## кол частокола, знамя, тотем. Простые многогранники с цветом вершин: на масштабе региона домик — несколько
## пикселей, важны силуэт и цвет. Части цвета государства (полотнище знамени, полоса шатра, ленты тотема) —
## альфа вершины = 1: цвет берёт шейдер props.gdshader из цвета вершины (STATE_TINT подменяет settlements3d.gd).
##
## Модели — массивы [вершины, нормали, цвета] (PackedVector3Array, PackedVector3Array, PackedColorArray),
## общие на все поселения (кэш); поселение складывает их со сдвигом и поворотом в один меш (settlements3d.gd).
## Высота модели ≈ 1 единица (клетка мира — 8 единиц).

const SHELTER := "shelter"
const HIDE_TENT := "hide_tent"
const PIT_HOUSE := "pit_house"
const MAZANKA := "mazanka"
const CHIEF_HOUSE := "chief_house"
const BIG_TENT := "big_tent"
const POST := "post"
const BANNER := "banner"
const TOTEM := "totem"

## Цвета (линейные доли, как в пробе); альфа 0 — свой цвет, альфа 1 — цвет государства (STATE_TINT).
const BRANCH := Color(0.44, 0.37, 0.24, 0.0)  # шалаш: кора и лапник
const BRANCH_DARK := Color(0.22, 0.24, 0.14, 0.0)
const HIDE := Color(0.60, 0.48, 0.34, 0.0)  # шкуры
const HIDE_DARK := Color(0.30, 0.22, 0.15, 0.0)
const SOD := Color(0.36, 0.34, 0.20, 0.0)  # дёрн полуземлянки
const EARTH := Color(0.40, 0.31, 0.21, 0.0)
const CLAY := Color(0.56, 0.47, 0.34, 0.0)  # стены мазанки
const THATCH := Color(0.42, 0.30, 0.12, 0.0)  # солома
const LOG := Color(0.42, 0.31, 0.21, 0.0)  # бревна
const LOG_DARK := Color(0.28, 0.20, 0.13, 0.0)
const POLE := Color(0.30, 0.22, 0.14, 0.0)
const DOOR := Color(0.12, 0.09, 0.07, 0.0)
const STATE_TINT := Color(1, 1, 1, 1)  # альфа 1 — часть цвета государства

static var _cache := {}


## Модель вида kind: [вершины, нормали, цвета].
static func model(kind: String) -> Array:
	if not _cache.has(kind):
		var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		match kind:
			SHELTER:
				_shelter(b)
			HIDE_TENT:
				_cone(b, Vector3.ZERO, 0.55, 1.15, 7, HIDE, HIDE_DARK)
				_door(b, Vector3(0, 0, 0.5), 0.16, 0.34, Vector3(0, 0, 1))
			PIT_HOUSE:
				_frustum(b, 0.85, 0.35, 0.42, 6, SOD, EARTH)
				_box(b, Vector3(-0.17, 0.0, 0.62), Vector3(0.17, 0.28, 0.95), EARTH)
			MAZANKA:
				_house(b, Vector3(0.5, 0.45, 0.8), 0.95, CLAY, THATCH)
			CHIEF_HOUSE:
				_house(b, Vector3(0.85, 0.7, 1.3), 1.55, LOG, LOG_DARK.lerp(THATCH, 0.5))
			BIG_TENT:
				_cone(b, Vector3.ZERO, 1.0, 1.9, 10, HIDE, STATE_TINT, 0.55)
				_door(b, Vector3(0, 0, 0.92), 0.25, 0.55, Vector3(0, 0, 1))
			POST:
				_box(b, Vector3(-0.07, 0.0, -0.07), Vector3(0.07, 0.75, 0.07), LOG)
				_cone(b, Vector3(0, 0.75, 0), 0.1, 0.16, 4, LOG_DARK, LOG_DARK)
			BANNER:
				_box(b, Vector3(-0.04, 0.0, -0.04), Vector3(0.04, 2.3, 0.04), POLE)
				_flag(b, Vector3(0.04, 1.55, 0.0), Vector2(0.9, 0.6))
			TOTEM:
				_box(b, Vector3(-0.1, 0.0, -0.1), Vector3(0.1, 1.8, 0.1), LOG_DARK)
				_box(b, Vector3(-0.13, 1.2, -0.13), Vector3(0.13, 1.4, 0.13), STATE_TINT)
				_box(b, Vector3(-0.13, 0.7, -0.13), Vector3(0.13, 0.85, 0.13), STATE_TINT)
				_cone(b, Vector3(0, 1.8, 0), 0.2, 0.3, 4, LOG, LOG)
		_cache[kind] = b
	return _cache[kind]


## Число треугольников модели (для замера и тестов).
static func triangles(kind: String) -> int:
	return (model(kind)[0] as PackedVector3Array).size() / 3


## Треугольник с нормалью n (наружу): порядок вершин — по часовой стрелке снаружи (лицевая сторона в Godot).
static func _tri(b: Array, p0: Vector3, p1: Vector3, p2: Vector3, n: Vector3, col: Color) -> void:
	if (p1 - p0).cross(p2 - p0).dot(n) > 0.0:
		var t := p1
		p1 = p2
		p2 = t
	for p in [p0, p1, p2]:
		b[0].append(p)
		b[1].append(n)
		b[2].append(col)


## Четырёхугольник p0-p1-p2-p3 (по кругу), нормаль n.
static func _quad(b: Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, n: Vector3, col: Color) -> void:
	_tri(b, p0, p1, p2, n, col)
	_tri(b, p0, p2, p3, n, col)


## Коробка без дна.
static func _box(b: Array, lo: Vector3, hi: Vector3, col: Color) -> void:
	var c := [
		Vector3(lo.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, hi.z),
		Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z),
	]
	var side := col.darkened(0.12)
	_quad(b, c[0], c[1], c[5], c[4], Vector3(0, 0, -1), side)
	_quad(b, c[1], c[2], c[6], c[5], Vector3(1, 0, 0), col)
	_quad(b, c[2], c[3], c[7], c[6], Vector3(0, 0, 1), col)
	_quad(b, c[3], c[0], c[4], c[7], Vector3(-1, 0, 0), side)
	_quad(b, c[4], c[5], c[6], c[7], Vector3.UP, col.lightened(0.05))


## Конус (шатёр, чум): основание радиуса r в base, вершина на высоте h; band — доля высоты снизу,
## окрашенная col_band (полоса), выше — col; верхушка — тёмные жерди.
static func _cone(
	b: Array, base: Vector3, r: float, h: float, sides: int, col: Color, col_band: Color, band := 0.0
) -> void:
	var top := base + Vector3(0, h, 0)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var p0 := base + Vector3(cos(a0) * r, 0, sin(a0) * r)
		var p1 := base + Vector3(cos(a1) * r, 0, sin(a1) * r)
		var mid := (a0 + a1) * 0.5
		var n := Vector3(cos(mid) * h, r, sin(mid) * h).normalized()
		var shade := col.darkened(0.08 * (s % 2))
		if band > 0.0:
			var q0 := p0.lerp(top, band)
			var q1 := p1.lerp(top, band)
			_quad(b, p0, p1, q1, q0, n, col_band)
			_tri(b, q0, q1, top, n, shade)
		else:
			_tri(b, p0, p1, top, n, shade)
	# жерди над верхушкой (чум, шатёр)
	_tri(
		b,
		top + Vector3(-0.05, -0.1, 0),
		top + Vector3(0.05, -0.1, 0),
		top + Vector3(0.12, 0.22, 0.02),
		Vector3(0, 0, 1),
		POLE
	)
	_tri(
		b,
		top + Vector3(0, -0.1, -0.05),
		top + Vector3(0, -0.1, 0.05),
		top + Vector3(-0.1, 0.2, -0.08),
		Vector3(1, 0, 0),
		POLE
	)


## Усечённая пирамида (полуземлянка): радиус низа r0, верха r1, высота h.
static func _frustum(b: Array, r0: float, r1: float, h: float, sides: int, col: Color, col_top: Color) -> void:
	var top := Vector3(0, h, 0)
	for s in sides:
		var a0 := TAU * s / sides
		var a1 := TAU * (s + 1) / sides
		var p0 := Vector3(cos(a0) * r0, 0, sin(a0) * r0)
		var p1 := Vector3(cos(a1) * r0, 0, sin(a1) * r0)
		var q0 := Vector3(cos(a0) * r1, h, sin(a0) * r1)
		var q1 := Vector3(cos(a1) * r1, h, sin(a1) * r1)
		var mid := (a0 + a1) * 0.5
		var n := Vector3(cos(mid) * h, r0 - r1, sin(mid) * h).normalized()
		_quad(b, p0, p1, q1, q0, n, col.darkened(0.06 * (s % 2)))
		_tri(b, q0, q1, top + Vector3(0, 0.08, 0), Vector3.UP, col_top)


## Шалаш: двускатный навес до земли (кора и лапник), торцы — тёмные.
static func _shelter(b: Array) -> void:
	var w := 0.5
	var d := 0.6
	var h := 0.8
	var l0 := Vector3(-w, 0, -d)
	var r0 := Vector3(w, 0, -d)
	var l1 := Vector3(-w, 0, d)
	var r1 := Vector3(w, 0, d)
	var t0 := Vector3(0, h, -d - 0.08)
	var t1 := Vector3(0, h, d + 0.08)
	_quad(b, l0, t0, t1, l1, Vector3(-h, w, 0).normalized(), BRANCH)
	_quad(b, r0, r1, t1, t0, Vector3(h, w, 0).normalized(), BRANCH.darkened(0.1))
	_tri(b, l0, r0, t0, Vector3(0, 0, -1), BRANCH_DARK)
	_tri(b, l1, r1, t1, Vector3(0, 0, 1), DOOR)


## Дом: стены half (полуширина, высота стен, полудлина), крыша до высоты roof_h со свесом; дверь спереди.
static func _house(b: Array, half: Vector3, roof_h: float, wall: Color, roof: Color) -> void:
	_box(b, Vector3(-half.x, 0, -half.z), Vector3(half.x, half.y, half.z), wall)
	var o := half.x * 0.24
	var y0 := half.y - 0.05
	var a := Vector3(-half.x - o, y0, -half.z - o)
	var bb := Vector3(half.x + o, y0, -half.z - o)
	var c := Vector3(0, roof_h, -half.z - o)
	var a2 := Vector3(-half.x - o, y0, half.z + o)
	var b2 := Vector3(half.x + o, y0, half.z + o)
	var c2 := Vector3(0, roof_h, half.z + o)
	var rise := roof_h - y0
	_quad(b, a, c, c2, a2, Vector3(-rise, half.x + o, 0).normalized(), roof)
	_quad(b, bb, b2, c2, c, Vector3(rise, half.x + o, 0).normalized(), roof.darkened(0.12))
	# низ крыши (виден снизу у свеса) и фронтоны
	_quad(b, a, a2, b2, bb, Vector3.DOWN, roof.darkened(0.35))
	var gable := wall.darkened(0.15)
	_tri(
		b,
		Vector3(-half.x, y0, -half.z),
		Vector3(half.x, y0, -half.z),
		Vector3(0, roof_h - o, -half.z),
		Vector3(0, 0, -1),
		gable
	)
	_tri(
		b,
		Vector3(-half.x, y0, half.z),
		Vector3(half.x, y0, half.z),
		Vector3(0, roof_h - o, half.z),
		Vector3(0, 0, 1),
		gable
	)
	_door(b, Vector3(half.x, 0, 0), half.z * 0.22, half.y * 0.75, Vector3(1, 0, 0))


## Тёмный проём двери в точке p (низ по середине) с нормалью n.
static func _door(b: Array, p: Vector3, half_w: float, h: float, n: Vector3) -> void:
	var side := Vector3.UP.cross(n).normalized() * half_w
	var q := p + n * 0.02
	_quad(b, q - side, q + side, q + side + Vector3(0, h, 0), q - side + Vector3(0, h, 0), n, DOOR)


## Полотнище знамени (обе стороны) цвета государства: от древка в p вдоль x, размер size.
static func _flag(b: Array, p: Vector3, size: Vector2) -> void:
	var p1 := p + Vector3(size.x, -0.08, 0)
	var p2 := p + Vector3(size.x, size.y - 0.08, 0)
	var p3 := p + Vector3(0, size.y, 0)
	_quad(b, p, p1, p2, p3, Vector3(0, 0, 1), STATE_TINT)
	_quad(b, p, p1, p2, p3, Vector3(0, 0, -1), STATE_TINT)

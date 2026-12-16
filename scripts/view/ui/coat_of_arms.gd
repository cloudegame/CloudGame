extends Control
## Генерируемый герб или флаг государства (задача #33, художник). Только отображение.
## Один и тот же seed всегда даёт один и тот же герб (своя RandomNumberGenerator, не мировая).
##
## Использование:
##   var arms := CoatOfArms.new()
##   arms.setup(state_seed, state_color)   # state_color — цвет государства на политической карте (необязательно)
##   arms.shape = CoatOfArms.Shape.FLAG    # флаг вместо щита
##   arms.custom_minimum_size = Vector2(64, 76)
## Правило геральдики: металл (золото, серебро) кладётся на цвет и наоборот — так герб читается издалека.

enum Shape { SHIELD, FLAG }
enum Division { PLAIN, PALE, FESS, BEND, CHEVRON, QUARTERLY, BORDURE }
enum Charge { NONE, SUN, STAR, FIR, MOUNTAIN, WAVES, TOWER, EAR, ANTLERS }

const METALS := [Color("d9a948"), Color("e8e2d0")]  # золото, серебро
const TINCTURES := [
	Color("a8322a"),  # червлень
	Color("2f5d8a"),  # лазурь
	Color("3f6e3a"),  # зелень
	Color("2e2a28"),  # чернь
	Color("6a3d6e"),  # пурпур
	Color("8a5a2b"),  # бурый (природный цвет)
]
const OUTLINE := Color("2a1d12")
const OUTLINE_WIDTH := 2.0
const HIGHLIGHT := Color(1, 0.97, 0.88, 0.35)  # блик сверху-слева
const SHADE := Color(0.05, 0.03, 0.08, 0.28)  # тень справа-снизу
const DROP_SHADOW := Color(0.05, 0.03, 0.08, 0.3)
const DROP_OFFSET := Vector2(2, 3)
const LIGHT_WIDTH := 0.06  # ширина блика и тени (доля ширины щита)
const BORDURE_WIDTH := 0.12  # ширина каймы (доля ширины щита)
const CURVE_STEPS := 18  # точек на скруглённых частях контура
const FLAG_WAVE := 0.06  # глубина волны флага (доля высоты)
# Башня с зубцами: контур в долях размера фигуры.
const TOWER_SHAPE := [
	Vector2(-0.55, 0.9),
	Vector2(-0.55, -0.6),
	Vector2(-0.75, -0.6),
	Vector2(-0.75, -1.0),
	Vector2(-0.4, -1.0),
	Vector2(-0.4, -0.8),
	Vector2(-0.15, -0.8),
	Vector2(-0.15, -1.0),
	Vector2(0.15, -1.0),
	Vector2(0.15, -0.8),
	Vector2(0.4, -0.8),
	Vector2(0.4, -1.0),
	Vector2(0.75, -1.0),
	Vector2(0.75, -0.6),
	Vector2(0.55, -0.6),
	Vector2(0.55, 0.9),
]
# Гора: вершины в долях размера фигуры.
const MOUNTAIN_SHAPE := [
	Vector2(-1.2, 0.7),
	Vector2(-0.3, -0.8),
	Vector2(0.15, -0.1),
	Vector2(0.55, -0.5),
	Vector2(1.2, 0.7),
]

var shape: Shape = Shape.SHIELD:
	set(v):
		shape = v
		queue_redraw()
var arms := {}


func _init() -> void:
	if arms.is_empty():
		setup(0)


## Сгенерировать герб по seed. Если задан state_color, главный цвет поля — ближайший к нему геральдический
## (герб «узнаётся» по цвету государства на политической карте).
func setup(seed_value: int, state_color := Color(0, 0, 0, 0)) -> void:
	arms = generate(seed_value, state_color)
	queue_redraw()


static func generate(seed_value: int, state_color := Color(0, 0, 0, 0)) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value)
	var color: Color = TINCTURES[rng.randi() % TINCTURES.size()]
	if state_color.a > 0.0:
		color = _nearest_tincture(state_color)
	var metal: Color = METALS[rng.randi() % METALS.size()]
	var division: int = rng.randi() % Division.size()
	var charge: int = 1 + rng.randi() % (Charge.size() - 1)
	# Иногда поле — металл, а фигура — цвет (обратное сочетание).
	var field_is_metal := rng.randf() < 0.3
	var second: Color = TINCTURES[rng.randi() % TINCTURES.size()]
	if second == color:
		second = TINCTURES[(TINCTURES.find(color) + 1) % TINCTURES.size()]
	return {
		"field": metal if field_is_metal else color,
		"second": second if field_is_metal else metal,
		"division": division,
		"charge": charge,
		"charge_color": color if field_is_metal else metal,
		"metal": metal,
	}


static func _nearest_tincture(c: Color) -> Color:
	var best: Color = TINCTURES[0]
	var best_d := INF
	for t in TINCTURES:
		var d := Vector3(t.r - c.r, t.g - c.g, t.b - c.b).length_squared() + absf(t.h - c.h) * 0.5
		if d < best_d:
			best_d = d
			best = t
	return best


func _draw() -> void:
	var outline := _outline(size)
	if outline.size() < 3:
		return
	var shadow := PackedVector2Array()
	for p in outline:
		shadow.append(p + DROP_OFFSET)
	draw_colored_polygon(shadow, DROP_SHADOW)
	if int(arms.division) == Division.BORDURE:
		# Кайма: всё поле второго цвета, внутри — главное поле.
		draw_colored_polygon(outline, arms.second)
		var inner := Geometry2D.offset_polygon(outline, -_bounds(outline).size.x * BORDURE_WIDTH)
		if not inner.is_empty():
			draw_colored_polygon(inner[0], arms.field)
	else:
		draw_colored_polygon(outline, arms.field)
		for poly in _division_polys(outline):
			draw_colored_polygon(poly, arms.second)
	_draw_charge(outline)
	_draw_light(outline)
	var closed := outline.duplicate()
	closed.append(outline[0])
	draw_polyline(closed, OUTLINE, OUTLINE_WIDTH, true)


## Контур щита (классический «французский»: прямой верх, скруглённый низ с остриём) или флага с волной.
func _outline(s: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var inset := OUTLINE_WIDTH
	var w := s.x - inset * 2 - DROP_OFFSET.x
	var h := s.y - inset * 2 - DROP_OFFSET.y
	var o := Vector2(inset, inset)
	if w <= 4 or h <= 4:
		return pts
	if shape == Shape.FLAG:
		# Древко слева, полотнище колышется: верх и низ — волна, правый край — «ласточкин хвост».
		for i in CURVE_STEPS + 1:
			var t := float(i) / CURVE_STEPS
			pts.append(o + Vector2(t * w, sin(t * TAU) * FLAG_WAVE * h))
		pts.append(o + Vector2(w * 0.86, h * 0.5))
		for i in CURVE_STEPS + 1:
			var t := 1.0 - float(i) / CURVE_STEPS
			pts.append(o + Vector2(t * w, h + sin(t * TAU) * FLAG_WAVE * h - FLAG_WAVE * h))
		return pts
	pts.append(o)
	pts.append(o + Vector2(w, 0))
	pts.append(o + Vector2(w, h * 0.55))
	# Правая дуга к острию, затем левая.
	for i in range(1, CURVE_STEPS + 1):
		var t := float(i) / CURVE_STEPS
		var a := Vector2(w, h * 0.55)
		var c := Vector2(w, h * 0.86)
		var b := Vector2(w * 0.5, h)
		pts.append(o + a.lerp(c, t).lerp(c.lerp(b, t), t))
	for i in range(1, CURVE_STEPS):
		var t := float(i) / CURVE_STEPS
		var a := Vector2(w * 0.5, h)
		var c := Vector2(0, h * 0.86)
		var b := Vector2(0, h * 0.55)
		pts.append(o + a.lerp(c, t).lerp(c.lerp(b, t), t))
	pts.append(o + Vector2(0, h * 0.55))
	return pts


## Части поля второго цвета (пересечение контура с полуплоскостями деления).
func _division_polys(outline: PackedVector2Array) -> Array:
	var r := _bounds(outline)
	var p := r.position
	var e := r.end
	var m := r.get_center()
	var cut := PackedVector2Array()
	match int(arms.division):
		Division.PALE:  # рассечён: правая половина
			cut = _rect(Vector2(m.x, p.y - 9), Vector2(e.x - m.x + 18, r.size.y + 18))
		Division.FESS:  # пересечён: нижняя половина
			cut = _rect(Vector2(p.x - 9, m.y), Vector2(r.size.x + 18, e.y - m.y + 9))
		Division.BEND:  # скошен справа: от левого верха к правому низу
			cut = PackedVector2Array([p - Vector2(9, 9), Vector2(e.x + 9, p.y - 9), e + Vector2(9, 9)])
		Division.CHEVRON:  # стропило: полоса-«домик» от нижних углов к середине верха
			var apex := Vector2(m.x, p.y + r.size.y * 0.25)
			var foot := p.y + r.size.y * 0.85
			var bw := r.size.y * 0.2
			cut = PackedVector2Array([Vector2(p.x - 9, foot), apex, Vector2(e.x + 9, foot)])
			cut.append_array([Vector2(e.x + 9, foot + bw), apex + Vector2(0, bw), Vector2(p.x - 9, foot + bw)])
		Division.QUARTERLY:  # четверочастный: правый верх и левый низ
			var q1 := _rect(Vector2(m.x, p.y - 9), Vector2(e.x - m.x + 9, m.y - p.y + 9))
			var q2 := _rect(Vector2(p.x - 9, m.y), Vector2(m.x - p.x + 9, e.y - m.y + 9))
			return Geometry2D.intersect_polygons(outline, q1) + Geometry2D.intersect_polygons(outline, q2)
		_:
			return []
	return Geometry2D.intersect_polygons(outline, cut)


static func _bounds(pts: PackedVector2Array) -> Rect2:
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## Блик по левому-верхнему краю и тень по правому-нижнему (свет сверху-слева, как во всей игре):
## контур минус тот же контур, сдвинутый на ширину блика, — узкий серп вдоль края.
func _draw_light(outline: PackedVector2Array) -> void:
	var d := maxf(1.5, _bounds(outline).size.x * LIGHT_WIDTH)
	for poly in Geometry2D.clip_polygons(outline, _shift(outline, Vector2(d, d))):
		if not Geometry2D.is_polygon_clockwise(poly):
			draw_colored_polygon(poly, HIGHLIGHT)
	for poly in Geometry2D.clip_polygons(outline, _shift(outline, Vector2(-d, -d))):
		if not Geometry2D.is_polygon_clockwise(poly):
			draw_colored_polygon(poly, SHADE)


static func _shift(poly: PackedVector2Array, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(p + d)
	return out


## Фигура в центре поля (в «сердце» щита). Цвет — charge_color, тёмная обводка.
func _draw_charge(outline: PackedVector2Array) -> void:
	var r := _bounds(outline)
	var c := r.get_center() - Vector2(0, r.size.y * 0.05)
	if shape == Shape.FLAG:
		c = Vector2(r.position.x + r.size.x * 0.36, r.get_center().y)
	var u := minf(r.size.x, r.size.y) * 0.3  # единица размера фигуры
	var col: Color = arms.charge_color
	# Каждая фигура обведена тонкой тёмной линией: на делённом поле она читается на обоих цветах.
	match int(arms.charge):
		Charge.SUN:
			for i in 12:
				var a := TAU * i / 12.0
				var dir := Vector2(cos(a), sin(a))
				var ray := PackedVector2Array([c + dir * u * 1.15, c + dir.rotated(0.22) * u * 0.6])
				ray.append(c + dir.rotated(-0.22) * u * 0.6)
				_poly(ray, col)
			_circle(c, u * 0.6, col)
		Charge.STAR:
			var star := PackedVector2Array()
			for i in 16:
				var a := TAU * i / 16.0 - PI / 2
				star.append(c + Vector2(cos(a), sin(a)) * (u if i % 2 == 0 else u * 0.45))
			_poly(star, col)
		Charge.FIR:
			for k in 3:
				var top := c + Vector2(0, -u * 1.1 + k * u * 0.55)
				var half := u * (0.45 + k * 0.2)
				_poly(PackedVector2Array([top, top + Vector2(half, u * 0.75), top + Vector2(-half, u * 0.75)]), col)
			_poly(_rect(c + Vector2(-u * 0.12, u * 0.75), Vector2(u * 0.24, u * 0.4)), col)
		Charge.MOUNTAIN:
			var peaks := PackedVector2Array()
			for k in MOUNTAIN_SHAPE:
				peaks.append(c + k * u)
			_poly(peaks, col)
		Charge.WAVES:
			for k in 3:
				var band := PackedVector2Array()
				var y0 := c.y - u * 0.7 + k * u * 0.6
				for i in 13:
					band.append(Vector2(c.x - u * 1.1 + i * u * 2.2 / 12.0, y0 + sin(i * PI / 3.0) * u * 0.12))
				for i in range(12, -1, -1):
					var x := c.x - u * 1.1 + i * u * 2.2 / 12.0
					band.append(Vector2(x, y0 + u * 0.26 + sin(i * PI / 3.0) * u * 0.12))
				_poly(band, col)
		Charge.TOWER:
			var base := PackedVector2Array()
			for k in TOWER_SHAPE:
				base.append(c + k * u)
			_poly(base, col)
			draw_colored_polygon(_rect(c + Vector2(-u * 0.18, u * 0.35), Vector2(u * 0.36, u * 0.55)), OUTLINE)
		Charge.EAR:
			_poly(_rect(c + Vector2(-u * 0.05, -u * 0.4), Vector2(u * 0.1, u * 1.4)), col)
			for k in 4:
				for side in [-1, 1]:
					var p := c + Vector2(side * u * 0.22, -u * 0.75 + k * u * 0.33)
					_poly(_ellipse(p, Vector2(u * 0.16, u * 0.3), side * 0.5), col)
			_poly(_ellipse(c + Vector2(0, -u * 1.0), Vector2(u * 0.14, u * 0.28), 0.0), col)
		Charge.ANTLERS:
			for side in [-1, 1]:
				var line := PackedVector2Array([c + Vector2(side * u * 0.15, u * 0.7)])
				line.append(c + Vector2(side * u * 0.6, -u * 0.1))
				line.append(c + Vector2(side * u * 0.75, -u * 1.0))
				draw_polyline(line, OUTLINE, u * 0.32 + 2, true)
				draw_polyline(line, col, u * 0.32, true)
				for k in 2:
					var from := line[1].lerp(line[2], 0.3 + k * 0.4)
					var to := from + Vector2(-side * u * 0.45, -u * 0.25)
					draw_line(from, to, OUTLINE, u * 0.24 + 2, true)
					draw_line(from, to, col, u * 0.24, true)


func _poly(poly: PackedVector2Array, col: Color) -> void:
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_colored_polygon(poly, col)
	draw_polyline(closed, OUTLINE, 1.2, true)


func _circle(c: Vector2, r: float, col: Color) -> void:
	draw_circle(c, r, col)
	draw_arc(c, r, 0, TAU, 32, OUTLINE, 1.2, true)


static func _rect(p: Vector2, s: Vector2) -> PackedVector2Array:
	return PackedVector2Array([p, p + Vector2(s.x, 0), p + s, p + Vector2(0, s.y)])


static func _ellipse(c: Vector2, r: Vector2, angle: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 14:
		var a := TAU * i / 14.0
		pts.append(c + Vector2(cos(a) * r.x, sin(a) * r.y).rotated(angle))
	return pts

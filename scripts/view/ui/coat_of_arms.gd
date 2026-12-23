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
##
## Ранние эпохи (союз племён, первые государства, этап H): знак рода вместо щита —
##   arms.setup_early(state_seed, state_color)  # тотемный знак (волк, медведь, олень, птица, рыба, змея,
##                                              # солнце-колесо, спираль, ладонь, зигзаг-вода), простые фигуры
##   arms.shape = CoatOfArms.Shape.HIDE         # знак охрой на растянутой шкуре (по умолчанию для ранних)
##   arms.shape = CoatOfArms.Shape.STANDARD     # полотнище цвета государства на древке с перекладиной
## Краски первых эпох — природные: охра, сажа, мел, цвет шкуры; на знамени — цвет государства и мел/сажа.

enum Shape { SHIELD, FLAG, HIDE, STANDARD }
enum Division { PLAIN, PALE, FESS, BEND, CHEVRON, QUARTERLY, BORDURE }
enum Charge { NONE, SUN, STAR, FIR, MOUNTAIN, WAVES, TOWER, EAR, ANTLERS }
enum Totem { WOLF, BEAR, DEER, BIRD, FISH, SNAKE, SUN_WHEEL, SPIRAL, HAND, ZIGZAG }  # знаки рода ранних эпох

const METALS := [Color("d9a948"), Color("e8e2d0")]  # золото, серебро
const TINCTURES := [
	Color("a8322a"),  # червлень
	Color("2f5d8a"),  # лазурь
	Color("3f6e3a"),  # зелень
	Color("2e2a28"),  # чернь
	Color("6a3d6e"),  # пурпур
	Color("8a5a2b"),  # бурый (природный цвет)
]
## Ранние эпохи: тотемные знаки рода и природные краски.
const HIDE_COLORS := [Color("c4a47a"), Color("b8946a"), Color("d2b48a"), Color("a8865e")]  # светлые шкуры
const HIDE_LINE := Color("4a3624")
const HIDE_SPOT := Color(0.3, 0.2, 0.12, 0.12)  # пятна выделки на шкуре
const EARLY_PAINTS := [Color("b5452f"), Color("2e2622"), Color("8a3a22")]  # охра, сажа, тёмная охра — по шкуре
const CHALK := Color("ece4cc")  # мел — знак на тёмном полотнище
const SOOT := Color("2e2622")  # сажа — знак на светлом полотнище
const POLE := Color("8a6040")
const POLE_LINE := Color("3f2a1b")
const PAINT_ALPHA := 0.93  # краска на шкуре чуть просвечивает
const HIDE_SPOTS := 7
const HIDE_DOTS := 22  # точки-узор по краю шкуры
const STANDARD_FRINGE := 7  # кистей внизу полотнища
const STANDARD_LIGHT := 0.55  # светлее этой яркости полотнище — знак сажей, темнее — мелом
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


## Знак рода ранних эпох по seed: тотем, краска, узор по краю. Если щит/флаг не заданы — шкура.
func setup_early(seed_value: int, state_color := Color(0, 0, 0, 0)) -> void:
	arms = generate_early(seed_value, state_color)
	if shape == Shape.SHIELD:
		shape = Shape.HIDE
	queue_redraw()


static func generate_early(seed_value: int, state_color := Color(0, 0, 0, 0)) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(seed_value) ^ 0x5157
	var cloth: Color = state_color if state_color.a > 0.0 else TINCTURES[rng.randi() % TINCTURES.size()]
	var paint: Color = EARLY_PAINTS[rng.randi() % EARLY_PAINTS.size()]
	# На знамени знак — мелом на тёмном полотнище, сажей на светлом.
	var sign_color := SOOT if cloth.get_luminance() > STANDARD_LIGHT else CHALK
	return {
		"era": "early",
		"totem": rng.randi() % Totem.size(),
		"hide": HIDE_COLORS[rng.randi() % HIDE_COLORS.size()],
		"paint": paint,
		"cloth": cloth,
		"sign": sign_color,
		"border": rng.randi() % 3,  # узор по краю: 0 — точки, 1 — зигзаг, 2 — без узора
		"mirror": rng.randf() < 0.5,  # зверь смотрит влево или вправо
		"spots_seed": rng.randi(),
	}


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
	if arms.get("era", "") == "early":
		_draw_early(outline)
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
	if shape == Shape.HIDE:
		return _hide_outline(o, Vector2(w, h))
	if shape == Shape.STANDARD:
		return _standard_outline(o, Vector2(w, h))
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


# ---------- Ранние эпохи: знак рода на шкуре или на знамени ----------


## Растянутая шкура: овал с четырьмя лапами, шеей и хвостом; край чуть неровный (своя случайность герба).
func _hide_outline(o: Vector2, s: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arms.get("spots_seed", 1))
	var c := o + s * 0.5
	var n := 72
	for i in n:
		var a := TAU * i / n
		var r := 0.78
		# лапы по диагоналям, шея сверху, хвост снизу, «талия» по бокам
		for leg in [-0.7, -2.45, 0.7, 2.45]:
			r += 0.3 * exp(-pow(_angle_diff(a, leg) / 0.16, 2.0))
		r += 0.16 * exp(-pow(_angle_diff(a, -PI / 2) / 0.22, 2.0))
		r += 0.14 * exp(-pow(_angle_diff(a, PI / 2) / 0.12, 2.0))
		r -= 0.1 * exp(-pow(_angle_diff(a, 0.0) / 0.35, 2.0)) + 0.1 * exp(-pow(_angle_diff(a, PI) / 0.35, 2.0))
		r += rng.randf_range(-0.015, 0.015)
		pts.append(c + Vector2(cos(a), sin(a)) * s * 0.5 * r / 1.08)
	return pts


static func _angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


## Знамя: полотнище висит с перекладины, низ — три языка. Древко и перекладина рисуются отдельно.
func _standard_outline(o: Vector2, s: Vector2) -> PackedVector2Array:
	var top := o.y + s.y * 0.16
	var left := o.x + s.x * 0.18
	var right := o.x + s.x * 0.82
	var bottom := o.y + s.y * 0.8
	var tongue := s.y * 0.1
	var pts := PackedVector2Array([Vector2(left, top), Vector2(right, top)])
	pts.append(Vector2(right, bottom - tongue))
	var wdt := right - left
	for k in 3:
		var x0 := right - wdt * k / 3.0
		var x1 := right - wdt * (k + 1) / 3.0
		pts.append(Vector2((x0 + x1) * 0.5, bottom + (tongue * 0.3 if k == 1 else 0.0)))
		pts.append(Vector2(x1, bottom - tongue))
	return pts


func _draw_early(outline: PackedVector2Array) -> void:
	var r := _bounds(outline)
	var shadow := PackedVector2Array()
	for p in outline:
		shadow.append(p + DROP_OFFSET)
	var sign_col: Color = arms.paint
	if shape == Shape.STANDARD:
		_draw_pole(r)
		draw_colored_polygon(shadow, DROP_SHADOW)
		draw_colored_polygon(outline, arms.cloth)
		sign_col = arms.sign
		# кайма-полоса вверху полотнища
		var band := Rect2(r.position, Vector2(r.size.x, r.size.y * 0.1))
		draw_rect(band, Color(sign_col, 0.85))
	else:
		draw_colored_polygon(shadow, DROP_SHADOW)
		var field: Color = arms.hide if shape == Shape.HIDE else arms.cloth
		draw_colored_polygon(outline, field)
		if shape == Shape.HIDE:
			_draw_hide_spots(r)
		else:
			sign_col = arms.sign
	if shape == Shape.HIDE:
		_draw_hide_border(outline, r)
	_draw_totem(r, Color(sign_col, PAINT_ALPHA if shape == Shape.HIDE else 1.0))
	_draw_light(outline)
	var closed := outline.duplicate()
	closed.append(outline[0])
	draw_polyline(closed, HIDE_LINE if shape == Shape.HIDE else OUTLINE, OUTLINE_WIDTH, true)
	if shape == Shape.STANDARD:
		_draw_fringe(r)
		_draw_crossbar(r)


## Пятна выделки на шкуре — мягкие овалы чуть темнее.
func _draw_hide_spots(r: Rect2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(arms.spots_seed)
	for i in HIDE_SPOTS:
		var p := r.position + r.size * Vector2(rng.randf_range(0.25, 0.75), rng.randf_range(0.2, 0.8))
		var e := r.size * Vector2(rng.randf_range(0.05, 0.12), rng.randf_range(0.04, 0.08))
		draw_colored_polygon(_ellipse(p, e, rng.randf_range(-0.6, 0.6)), HIDE_SPOT)


## Узор по краю шкуры: точки или зигзаг краской, чуть внутри контура.
func _draw_hide_border(outline: PackedVector2Array, r: Rect2) -> void:
	var kind := int(arms.border)
	if kind == 2:
		return
	var inner := Geometry2D.offset_polygon(outline, -r.size.x * 0.1)
	if inner.is_empty():
		return
	var ring: PackedVector2Array = inner[0]
	var col := Color(arms.paint, 0.85)
	var dot := maxf(1.0, r.size.x * 0.022)
	var step := maxi(1, int(float(ring.size()) / HIDE_DOTS))
	if kind == 0:
		for i in range(0, ring.size(), step):
			draw_circle(ring[i], dot, col)
		return
	var zig := PackedVector2Array()
	var c := r.get_center()
	var odd := false
	for i in range(0, ring.size(), step):
		var p := ring[i]
		zig.append(c + (p - c) * (0.9 if odd else 1.0))
		odd = not odd
	zig.append(zig[0])
	draw_polyline(zig, col, dot * 0.9, true)


## Древко знамени (вертикальный шест через всю высоту) с навершием-диском.
func _draw_pole(r: Rect2) -> void:
	var x := r.get_center().x
	var top := r.position.y - r.size.y * 0.24
	var bottom := r.end.y + r.size.y * 0.24
	var w := maxf(2.0, r.size.x * 0.06)
	draw_line(Vector2(x, top) + DROP_OFFSET, Vector2(x, bottom) + DROP_OFFSET, DROP_SHADOW, w)
	draw_line(Vector2(x, top), Vector2(x, bottom), POLE_LINE, w + 2.0)
	draw_line(Vector2(x, top), Vector2(x, bottom), POLE, w)
	draw_circle(Vector2(x, top), w * 1.3, METALS[0])
	draw_arc(Vector2(x, top), w * 1.3, 0.0, TAU, 16, POLE_LINE, 1.0, true)


func _draw_crossbar(r: Rect2) -> void:
	var y := r.position.y
	var w := maxf(2.0, r.size.x * 0.05)
	var a := Vector2(r.position.x - r.size.x * 0.1, y)
	var b := Vector2(r.end.x + r.size.x * 0.1, y)
	draw_line(a, b, POLE_LINE, w + 2.0, true)
	draw_line(a, b, POLE, w, true)


## Кисти по низу полотнища.
func _draw_fringe(r: Rect2) -> void:
	var flen := r.size.y * 0.1
	for i in STANDARD_FRINGE:
		var x := r.position.x + r.size.x * (i + 0.5) / STANDARD_FRINGE
		var y := r.end.y - r.size.y * 0.1
		# только там, где низ полотнища (языки): кисти короткие, тем же цветом, что знак
		draw_line(Vector2(x, y), Vector2(x, y + flen), Color(arms.sign, 0.9), maxf(1.0, r.size.x * 0.025), true)


## Тотемный знак рода в середине поля. Краска без чернильной обводки (нарисовано по шкуре/ткани),
## у краёв чуть темнее — мазок.
func _draw_totem(r: Rect2, col: Color) -> void:
	var c := r.get_center()
	if shape == Shape.STANDARD:
		c.y -= r.size.y * 0.02
	var u := minf(r.size.x, r.size.y) * (0.26 if shape == Shape.STANDARD else 0.3)
	var m := -1.0 if arms.mirror else 1.0
	var edge := Color(col.darkened(0.3), col.a)
	match int(arms.totem):
		Totem.WOLF:
			# голова волка в профиль: уши, вытянутая морда, открытая пасть
			var head := [
				Vector2(-0.9, 0.7),
				Vector2(-0.85, -0.1),
				Vector2(-0.55, -0.5),
				Vector2(-0.5, -1.05),
				Vector2(-0.2, -0.62),
				Vector2(0.0, -0.66),
				Vector2(0.15, -1.0),
				Vector2(0.32, -0.5),
				Vector2(1.0, -0.12),
				Vector2(1.05, 0.05),
				Vector2(0.45, 0.12),
				Vector2(0.85, 0.34),
				Vector2(0.3, 0.38),
				Vector2(-0.2, 0.75),
			]
			_paint(_shape_pts(head, c, u, m), col, edge)
			draw_circle(c + Vector2(0.18 * m, -0.3) * u, u * 0.08, _field_color())
		Totem.BEAR:
			# след медвежьей лапы: подушка и пять пальцев с когтями
			_paint(_ellipse(c + Vector2(0, 0.25) * u, Vector2(0.62, 0.5) * u, 0.0), col, edge)
			for i in 5:
				var a := -PI / 2 + (i - 2) * 0.42
				var p := c + Vector2(cos(a) * 0.82, sin(a) * 0.82 + 0.05) * u
				_paint(_ellipse(p, Vector2(0.15, 0.2) * u, a + PI / 2), col, edge)
				var tip := c + Vector2(cos(a) * 1.18, sin(a) * 1.18 + 0.05) * u
				var side := Vector2(cos(a + PI / 2), sin(a + PI / 2)) * u * 0.07
				_paint(PackedVector2Array([p + side, tip, p - side]), col, edge)
		Totem.DEER:
			# голова оленя анфас с ветвистыми рогами
			var muzzle := PackedVector2Array([c + Vector2(-0.3, -0.1) * u, c + Vector2(0.3, -0.1) * u])
			muzzle.append(c + Vector2(0, 0.9) * u)
			_paint(muzzle, col, edge)
			for side in [-1.0, 1.0]:
				_paint(_ellipse(c + Vector2(side * 0.42, -0.12) * u, Vector2(0.2, 0.09) * u, side * 0.5), col, edge)
				var base := c + Vector2(side * 0.18, -0.2) * u
				var mid := c + Vector2(side * 0.55, -0.7) * u
				var top := c + Vector2(side * 0.5, -1.15) * u
				for seg in [[base, mid], [mid, top], [mid, mid + Vector2(side * 0.4, -0.15) * u]]:
					draw_line(seg[0], seg[1], col, u * 0.13, true)
				var low := base.lerp(mid, 0.5)
				var high := mid.lerp(top, 0.5)
				draw_line(low, low + Vector2(-side * 0.05, -0.35) * u, col, u * 0.11, true)
				draw_line(high, high + Vector2(side * 0.3, -0.1) * u, col, u * 0.1, true)
		Totem.BIRD:
			# птица с раскрытыми крыльями (вид спереди), голова в профиль
			_paint(_ellipse(c + Vector2(0, 0.15) * u, Vector2(0.22, 0.48) * u, 0.0), col, edge)
			_paint(_ellipse(c + Vector2(0.04 * m, -0.42) * u, Vector2(0.16, 0.15) * u, 0.0), col, edge)
			var beak := [Vector2(0.15, -0.46), Vector2(0.42, -0.38), Vector2(0.14, -0.34)]
			_paint(_shape_pts(beak, c, u, m), col, edge)
			for side in [-1.0, 1.0]:
				var wing := PackedVector2Array([c + Vector2(side * 0.15, -0.1) * u, c + Vector2(side * 0.7, -0.5) * u])
				wing.append(c + Vector2(side * 1.15, -0.62) * u)
				for k in 4:
					var x := 1.15 - k * 0.22
					wing.append(c + Vector2(side * (x - 0.04), -0.32 + k * 0.1) * u)
					wing.append(c + Vector2(side * (x - 0.16), -0.42 + k * 0.12) * u)
				wing.append(c + Vector2(side * 0.18, 0.2) * u)
				_paint(_ccw(wing), col, edge)
			var tail := [Vector2(-0.12, 0.55), Vector2(0.12, 0.55), Vector2(0.3, 1.0), Vector2(-0.3, 1.0)]
			_paint(_shape_pts(tail, c, u, 1.0), col, edge)
		Totem.FISH:
			_paint(_ellipse(c + Vector2(-0.1 * m, 0) * u, Vector2(0.75, 0.36) * u, 0.0), col, edge)
			_paint(_shape_pts([Vector2(0.55, 0), Vector2(1.05, -0.4), Vector2(1.0, 0.4)], c, u, m), col, edge)
			var bg := _field_color()
			draw_circle(c + Vector2(-0.55 * m, -0.08) * u, u * 0.08, bg)
			for k in 3:
				var x := (-0.2 + k * 0.22) * m
				var scale_w := maxf(1.0, u * 0.05)
				draw_arc(c + Vector2(x, 0) * u, u * 0.18, -PI / 2.5, PI / 2.5, 6, Color(bg, 0.7), scale_w, true)
		Totem.SNAKE:
			var pts := PackedVector2Array()
			for i in 25:
				var t := float(i) / 24.0
				pts.append(c + Vector2((t * 2.0 - 1.0) * m, sin(t * TAU * 1.25) * 0.38) * u)
			draw_polyline(pts, edge, u * 0.26 + 1.5, true)
			draw_polyline(pts, col, u * 0.26, true)
			draw_circle(pts[pts.size() - 1], u * 0.19, col)
		Totem.SUN_WHEEL:
			draw_arc(c, u * 0.62, 0.0, TAU, 32, col, u * 0.2, true)
			for i in 4:
				var a := TAU * i / 4.0
				draw_line(c, c + Vector2(cos(a), sin(a)) * u * 0.6, col, u * 0.14, true)
			for i in 8:
				var a := TAU * i / 8.0 + PI / 8.0
				var d := Vector2(cos(a), sin(a))
				draw_line(c + d * u * 0.84, c + d * u * 1.12, col, u * 0.12, true)
			draw_circle(c, u * 0.15, col)
		Totem.SPIRAL:
			var sp := PackedVector2Array()
			for i in 60:
				var t := float(i) / 59.0
				var a := t * TAU * 2.4
				sp.append(c + Vector2(cos(a) * m, sin(a)) * u * (0.12 + t * 0.95))
			draw_polyline(sp, col, u * 0.17, true)
		Totem.HAND:
			# отпечаток ладони — как на стенах пещер
			_paint(_ellipse(c + Vector2(0, 0.3) * u, Vector2(0.48, 0.52) * u, 0.0), col, edge)
			# пальцы: [x основания, длина, наклон]; последний — большой палец сбоку
			var fingers := [[-0.42, 0.5, -0.25], [-0.2, 0.75, -0.08], [0.05, 0.8, 0.0], [0.3, 0.7, 0.1]]
			fingers.append([0.5, 0.45, 0.6])
			for i in fingers.size():
				var fg: Array = fingers[i]
				var base := c + (Vector2(0.45, 0.3) if i == 4 else Vector2(fg[0], -0.1)) * u
				var dir := Vector2(sin(fg[2]), -cos(fg[2]))
				draw_line(base, base + dir * fg[1] * u, col, u * 0.22, true)
				draw_circle(base + dir * fg[1] * u, u * 0.11, col)
		Totem.ZIGZAG:
			# вода и горы: три зигзага
			for row in 3:
				var zz := PackedVector2Array()
				for i in 7:
					var y := -0.55 + row * 0.55 + (0.0 if i % 2 == 0 else -0.28)
					zz.append(c + Vector2(-0.95 + i * 0.317, y) * u)
				draw_polyline(zz, col, u * 0.15, true)


## Цвет поля под знаком (шкура или полотнище): им «выбиты» глаз зверя и чешуя рыбы.
func _field_color() -> Color:
	return arms.hide if shape == Shape.HIDE else arms.cloth


## Залитый знак с краем-мазком на тон темнее.
func _paint(poly: PackedVector2Array, col: Color, edge: Color) -> void:
	if poly.size() < 3:
		return
	draw_colored_polygon(poly, col)
	var closed := poly.duplicate()
	closed.append(poly[0])
	draw_polyline(closed, edge, 1.0, true)


## Точки фигуры (в единицах u) в поле: со сдвигом в c и отражением по x (m = −1).
func _shape_pts(src: Array, c: Vector2, u: float, m: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for p in src:
		pts.append(c + Vector2(p.x * m, p.y) * u)
	return _ccw(pts)


## Многоугольник с обходом в одну сторону: после отражения по x обход меняется, а заливке он безразличен,
## но для обводки и clip нужен один порядок.
static func _ccw(pts: PackedVector2Array) -> PackedVector2Array:
	if Geometry2D.is_polygon_clockwise(pts):
		pts.reverse()
	return pts

extends RefCounted
## Значки столиц и поселений на карте мира (этап H, художник). Только отображение.
## Рисуют на любом CanvasItem вокруг точки (0, 0) в пикселях экрана: вызывающий заранее ставит
## draw_set_transform_matrix() с масштабом 1/zoom (как подписи карты), поэтому значок одного размера на любом масштабе.
##
## Использование (в _draw или в функции draw-узла):
##   MapMarks.draw_capital(canvas, state_color, MapMarks.Capital.STATE)   # столица раннего государства
##   MapMarks.draw_capital(canvas, state_color, MapMarks.Capital.CHIEFDOM)  # ставка вождя (союз племён)
##   MapMarks.draw_settlement(canvas, MapMarks.settlement_tier(population))  # поселение по численности
##
## Стиль — как у подписей карты: бумага #f6eed9, чернила #2e2a24, мягкая тень вправо-вниз.
## Столица — кольцо частокола (зубцы-брёвна по кругу) с полем цвета государства; ставка вождя — шатёр цвета
## государства в бумажном кружке. Поселения — четыре размера: стоянка, деревня, большое село, город.

enum Capital { CHIEFDOM, STATE }

const COLOR_PAPER := Color("f6eed9")
const COLOR_INK := Color("2e2a24")
const COLOR_SHADOW := Color(0, 0, 0, 0.25)
const SHADOW_OFFSET := Vector2(1.0, 1.5)

# Столица раннего государства: радиусы в пикселях экрана.
const CAPITAL_R := 7.0  # бумажный круг
const CAPITAL_STAKES := 14  # зубцов частокола по кругу
const CAPITAL_STAKE_LEN := 2.6
const CAPITAL_RING_W := 1.6
const CAPITAL_FIELD_R := 4.0  # поле цвета государства внутри
const CAPITAL_DARKEN := 0.2  # насколько затемнить цвет государства (на бумаге светлые цвета бледнеют)
# Ставка вождя: шатёр в кружке.
const CHIEF_R := 6.5
const CHIEF_TENT := Vector2(4.2, 5.2)  # полуширина и высота шатра

## Поселения: [радиус бумаги, радиус чернил, кольцо (0 — нет), точка внутри (0 — нет)] по размеру 0–3.
const SETTLEMENT_STYLE := [
	[3.0, 1.9, 0.0, 0.0],  # 0 — стоянка, хутор: маленькая точка
	[3.6, 2.4, 0.0, 0.0],  # 1 — деревня: точка в светлом кольце (как город лаборатории карты)
	[4.6, 3.6, 1.3, 1.5],  # 2 — большое село: чернильное кольцо с точкой
	[5.6, 4.6, 1.5, 2.2],  # 3 — город: кольцо толще, крупная точка, засечки-ворота
]
## Численность, с которой поселение рисуется следующим размером (стоянка → деревня → село → город).
const SETTLEMENT_TIERS := [60, 250, 800]
const RING_POINTS := 28


## Размер значка поселения (0–3) по численности.
static func settlement_tier(population: int) -> int:
	var tier := 0
	for limit in SETTLEMENT_TIERS:
		if population >= limit:
			tier += 1
	return tier


## Столица: kind — Capital.STATE (кольцо частокола) или Capital.CHIEFDOM (шатёр вождя).
static func draw_capital(c: CanvasItem, color: Color, kind := Capital.STATE) -> void:
	var field := color.darkened(CAPITAL_DARKEN)
	if kind == Capital.CHIEFDOM:
		c.draw_circle(SHADOW_OFFSET, CHIEF_R + 0.5, COLOR_SHADOW)
		c.draw_circle(Vector2.ZERO, CHIEF_R, COLOR_PAPER)
		c.draw_arc(Vector2.ZERO, CHIEF_R - 0.5, 0.0, TAU, RING_POINTS, COLOR_INK, 1.4, true)
		var w := CHIEF_TENT.x
		var h := CHIEF_TENT.y
		var tent := PackedVector2Array([Vector2(0, -h * 0.62), Vector2(w, h * 0.42), Vector2(-w, h * 0.42)])
		c.draw_colored_polygon(tent, field)
		var outline := tent.duplicate()
		outline.append(tent[0])
		c.draw_polyline(outline, COLOR_INK, 1.1, true)
		# жерди над шатром и вход
		c.draw_line(Vector2(0, -h * 0.62), Vector2(-1.2, -h * 0.95), COLOR_INK, 1.0, true)
		c.draw_line(Vector2(0, -h * 0.62), Vector2(1.2, -h * 0.95), COLOR_INK, 1.0, true)
		c.draw_line(Vector2(0, h * 0.42), Vector2(0, h * 0.02), COLOR_PAPER, 1.2, true)
		return
	# Кольцо частокола: тень, бумажный круг, зубцы-брёвна наружу, чернильное кольцо, поле цвета государства.
	var outer := CAPITAL_R + CAPITAL_STAKE_LEN * 0.6
	c.draw_circle(SHADOW_OFFSET, outer, COLOR_SHADOW)
	c.draw_circle(Vector2.ZERO, outer, COLOR_PAPER)
	for i in CAPITAL_STAKES:
		var a := TAU * i / CAPITAL_STAKES
		var dir := Vector2(cos(a), sin(a))
		var side := dir.orthogonal() * 0.95
		var base := dir * (CAPITAL_R - 0.6)
		var tip := dir * (CAPITAL_R + CAPITAL_STAKE_LEN)
		c.draw_colored_polygon(PackedVector2Array([base + side, tip, base - side]), COLOR_INK)
	c.draw_arc(Vector2.ZERO, CAPITAL_R - 0.6, 0.0, TAU, RING_POINTS, COLOR_INK, CAPITAL_RING_W, true)
	c.draw_circle(Vector2.ZERO, CAPITAL_R - 1.4, COLOR_PAPER)
	c.draw_circle(Vector2.ZERO, CAPITAL_FIELD_R, field)
	c.draw_arc(Vector2.ZERO, CAPITAL_FIELD_R, 0.0, TAU, RING_POINTS, field.darkened(0.45), 0.9, true)
	# блик сверху-слева на поле
	c.draw_arc(Vector2.ZERO, CAPITAL_FIELD_R - 1.2, PI * 1.05, PI * 1.45, 8, Color(1, 1, 1, 0.45), 1.0, true)


## Поселение размера tier (0 — стоянка, 1 — деревня, 2 — большое село, 3 — город).
static func draw_settlement(c: CanvasItem, tier: int) -> void:
	var st: Array = SETTLEMENT_STYLE[clampi(tier, 0, SETTLEMENT_STYLE.size() - 1)]
	var paper: float = st[0]
	var ink: float = st[1]
	var ring: float = st[2]
	var dot: float = st[3]
	if tier >= 2:
		c.draw_circle(SHADOW_OFFSET * 0.7, paper, COLOR_SHADOW)
	c.draw_circle(Vector2.ZERO, paper, COLOR_PAPER)
	if ring <= 0.0:
		c.draw_circle(Vector2.ZERO, ink, COLOR_INK)
		return
	c.draw_arc(Vector2.ZERO, ink - ring * 0.5, 0.0, TAU, RING_POINTS, COLOR_INK, ring, true)
	c.draw_circle(Vector2.ZERO, dot, COLOR_INK)
	if tier >= 3:
		# город: четыре засечки-ворота наружу
		for i in 4:
			var dir := Vector2.RIGHT.rotated(TAU * i / 4.0 + PI / 4.0)
			c.draw_line(dir * (ink - 0.2), dir * (paper + 0.8), COLOR_INK, 1.2, true)

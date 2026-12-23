extends Node2D
## Люди на карте мира (этап G1, #100). Только отображение: читает world.people.
##
## Каждая живая родовая община — значок на месте стоянки (шатёр и костёр в круге цвета народа),
## под значком — численность. Значок всегда ICON_PX на экране, на любом масштабе.
## Община недавно перекочевала (в этом или прошлом году) — пунктир от старой стоянки к новой (#101).
## Голодная община — значок с красным краем.
## Осевшая община (земледельцы, G3) — на значке дом-мазанка вместо шатра, под числом — имя поселения.
## Клик по значку открывает карточку общины (I1, #150, info_card.gd): поселения — у осевшей, рода — у кочевой
## (численность, еда, эпоха, занятия, культура, вера, технологии, летопись). На политической карте клик по землям
## государства (state_at) открывает карточку государства. Клик мимо — закрывает.
## Значок рисуется кодом; когда художник нарисует значок стоянки для карты, его можно подставить в _draw_icon.

const InfoCard = preload("res://scripts/view/ui/info_card.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const State = preload("res://scripts/sim/people/state.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")

## Слой карточки общины: выше подписей и значков карты (у них слой 1, #114).
const CARD_LAYER := 2
const ICON_PX := 26.0  # значок на экране
const ICON_FONT := 12  # число под значком
const ICON_TEXT := Color("fff4d6")
const ICON_OUTLINE := Color(0, 0, 0, 0.8)
const ICON_OUTLINE_PX := 3
const RIM := Color("2e2418")  # тёмный обод, как у значков зверей
const PAPER := Color("f1e4c2")  # светлое поле внутри
const TENT := Color("6b4a2a")  # шатёр из шкур
const TENT_DARK := Color("3a2a1a")
const WALL := Color("d9c39a")  # стены мазанки (глина)
const ROOF := Color("8a6a2e")  # соломенная кровля
const FIRE := Color("e0702a")
const FIRE_CORE := Color("ffd27a")
const SHADOW := Color(0.11, 0.16, 0.25, 0.35)
const SELECT_RING := Color("ffd98a")
## Политическая карта (MapMarks): кольцо выбранной общины, название поселения под значком / над столицей.
const MARK_SELECT_R := 11.0
const MARK_NAME_BELOW := 14.0
const MARK_CAPITAL_NAME := Vector2(0, -18)
const HUNGRY_RING := Color("d8342a")  # голодная община (сытость ниже HUNGRY_SATIETY)
const HUNGRY_SATIETY := 0.9
const TRAIL := Color(1.0, 0.96, 0.84, 0.85)  # пунктир кочевья
const TRAIL_PX := 2.0  # толщина на экране
const TRAIL_DASH_PX := 6.0
const TRAIL_YEARS := 1  # пунктир виден столько лет после перехода (и в год перехода)
## Цвет кольца народа (по номеру народа, по кругу).
const PEOPLE_COLORS := [
	Color("a8322a"),
	Color("2f5d8a"),
	Color("6a3d6e"),
	Color("3f6e3a"),
	Color("a8792a"),
	Color("2e6e6a"),
]
## Вблизи значки гаснут, когда проступает местность: там видны сами стоянки (camp_layer.gd, #116).
## С такой прозрачности значки занимают место, и подписи их обходят (#119).
const RESERVE_ALPHA := 0.3
## Стоянка вблизи (#130): площадка — круг радиусом CAMP_RADIUS_CELLS клеток мира (поляна стоянки
## CampLayer.CLEAR_CAMP в пикселях местности), сплюснутый по высоте, как круг жилищ (CampLayer.RING_SQUASH).
## Клик по любому месту площадки выбирает общину; выбранная стоянка обведена кольцом.
const CAMP_RADIUS_CELLS := 3.0
const CAMP_SQUASH := 0.78
const CAMP_RING_PX := 2.5  # толщина кольца выбранной стоянки на экране
const CAMP_RING_DASHES := 24  # кольцо — пунктир из стольких штрихов…
const CAMP_RING_SEG := 2  # …по столько отрезков в штрихе

var world
var cell_px := 8.0
## Политическая карта (#154): общины — значками MapMarks художника: столицы — частокол (раннее государство)
## или шатёр вождя (союз племён) цвета государства, остальные — по численности (стоянка, деревня, село, город).
var political := false:
	set(v):
		political = v
		_sync_marks()
var selected = null  # выбранная община (Community) или null
var selected_state = null  # государство, чья карточка открыта (State), или null
## Государство под точкой мира (пиксели) или null — задаёт world_view (только на политической карте).
var state_at := Callable()
var card: InfoCard  # карточка общины, поселения или государства (I1)
## Рисует ли кольцо выбранной общины слой стоянок под постройками (CampLayer.ring_drawn): тогда здесь — нет.
var ring_below := Callable()
var _view := Rect2()
var _zoom := 1.0
var _alpha := 1.0
var _blend := 0.0  # сколько видно местности (0…1): вблизи — стоянки вместо значков
var _marks: Node2D  # значки политической карты (MapMarks)


func setup(w, world_cell_px: float) -> void:
	world = w
	cell_px = world_cell_px
	var layer := CanvasLayer.new()
	layer.layer = CARD_LAYER
	add_child(layer)
	card = InfoCard.new()
	card.closed.connect(func(): select(null))
	card.state_requested.connect(select_state)
	card.community_requested.connect(select)
	layer.add_child(card)
	# Значки политической карты — свой узел: его прозрачность (modulate) не задевает кольцо и пунктир кочевья.
	_marks = Node2D.new()
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


## Камера сдвинулась: перерисовать значки. blend — сколько видно местности (0…1).
func update_view(view: Rect2, z: float, blend: float) -> void:
	_view = view
	_zoom = z
	_alpha = 1.0 - blend
	_blend = blend
	if (selected != null or selected_state != null) and not card.refresh():
		select(null)  # община угасла или государство исчезло: карточку закрываем
	queue_redraw()
	_sync_marks()


## Узел значков политической карты: виден в политическом режиме, пока значки не погасли; прозрачность — _alpha.
func _sync_marks() -> void:
	if _marks == null:
		return
	_marks.visible = political and _alpha > 0.0
	_marks.modulate = Color(1, 1, 1, _alpha)
	if _marks.visible:
		_marks.queue_redraw()


## Центр значка общины в пикселях мира.
func icon_center(c) -> Vector2:
	return (Vector2(c.cell) + Vector2(0.5, 0.5)) * cell_px


## Община под точкой pos (пиксели мира) на масштабе z или null: по значку, а когда видна местность —
## по всей площадке стоянки (сплюснутый круг CAMP_RADIUS_CELLS). Из нескольких — ближайшая.
func community_at(pos: Vector2, z: float):
	var r := ICON_PX * 0.5 / maxf(z, 0.001)
	if _blend > 0.0:
		r = maxf(r, CAMP_RADIUS_CELLS * cell_px)
	var best = null
	var best_d := r * r
	for c in world.people.alive_communities():
		var off := pos - icon_center(c)
		if _blend > 0.0:
			off.y /= CAMP_SQUASH  # площадка ниже, чем шире
		var d := off.length_squared()
		if d <= best_d:
			best_d = d
			best = c
	return best


## Прямоугольники значков общин с числом под ними на экране (view — преобразование камеры) —
## их место занято для подписей карты (#119).
func icon_rects(view: Transform2D, screen: Rect2) -> Array:
	var out: Array = []
	if _alpha < RESERVE_ALPHA:
		return out  # значки погасли: на местности видны стоянки
	var font := ThemeDB.fallback_font
	var h := ICON_PX + font.get_height(ICON_FONT)
	var area := screen.grow(ICON_PX * 2.0)
	var capitals := _capitals() if political else {}
	for c in world.people.alive_communities():
		var p: Vector2 = view * icon_center(c)
		if not area.has_point(p):
			continue
		if political:
			out.append_array(_mark_rects(c, p, capitals.has(c.id), font))
			continue
		var tw := font.get_string_size(str(c.headcount()), HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT).x
		var hh := h
		if c.settlement != null:
			tw = maxf(tw, font.get_string_size(c.settlement.name, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT).x)
			hh += font.get_height(ICON_FONT)
		var w := maxf(ICON_PX, tw)
		out.append(Rect2(p.x - w * 0.5, p.y - ICON_PX * 0.5, w, hh))
	return out


## Самая большая живая община (для кадра --focus=people).
func largest():
	var best = null
	for c in world.people.alive_communities():
		if best == null or c.size() > best.size():
			best = c
	return best


## Прямоугольник карточки на экране (пустой, если карточка скрыта).
func card_rect() -> Rect2:
	return card.rect() if card != null else Rect2()


## Выбрать общину (показать её карточку) или снять выбор (null — карточка закрывается).
func select(c) -> void:
	selected = c
	selected_state = null
	if c != null:
		card.show_community(world, c)
	else:
		card.hide_card()
	queue_redraw()


## Открыть карточку государства s (выбор общины снимается); null — закрыть.
func select_state(s) -> void:
	if s == null:
		select(null)
		return
	selected = null
	selected_state = s
	card.show_state(world, s)
	queue_redraw()


## Клик в точке мира pos: община под ним, иначе государство (на политической карте), иначе — закрыть карточку.
func click_at(pos: Vector2) -> void:
	var c = community_at(pos, _zoom)
	if c != null:
		select(c)
		return
	var s = state_at.call(pos) if state_at.is_valid() else null
	if s != null:
		select_state(s)
	else:
		select(null)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		click_at(get_global_mouse_position())


## --------------------------------------------------------------- значки


func _draw() -> void:
	var k := 1.0 / maxf(_zoom, 0.001)  # пиксель экрана в пикселях мира
	if _blend > 0.0 and selected != null and selected.alive:
		# Вблизи значков нет: выбранная стоянка обведена, её кочевье видно.
		if has_trail(selected):
			_draw_trail(selected, k, _blend)
		if not (ring_below.is_valid() and ring_below.call(selected)):
			_draw_camp_ring(selected, k, _blend)
	if _alpha <= 0.0:
		return
	_sync_marks()
	if political:
		return  # значки — в узле _marks (_draw_marks)
	var font := ThemeDB.fallback_font
	var area := _view.grow(ICON_PX * k * 2.0)
	for c in world.people.alive_communities():
		if has_trail(c) and not (_blend > 0.0 and c == selected):
			_draw_trail(c, k, _alpha)
	for c in world.people.alive_communities():
		var center := icon_center(c)
		if not area.has_point(center):
			continue
		draw_set_transform(center, 0.0, Vector2(k, k))
		_draw_icon(c, c == selected)
		var text := str(c.headcount())
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT)
		var base := Vector2(-size.x * 0.5, ICON_PX * 0.5 + font.get_ascent(ICON_FONT))
		var outline := Color(ICON_OUTLINE, ICON_OUTLINE.a * _alpha)
		draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ICON_OUTLINE_PX, outline)
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, Color(ICON_TEXT, _alpha))
		if c.settlement != null:
			var sname: String = c.settlement.name
			var nsize := font.get_string_size(sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT)
			var nbase := base + Vector2((size.x - nsize.x) * 0.5, font.get_height(ICON_FONT))
			draw_string_outline(font, nbase, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ICON_OUTLINE_PX, outline)
			draw_string(font, nbase, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, Color(ICON_TEXT, _alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Значки политической карты (MapMarks): столица — значок государства и название поселения над ним
## (MARK_CAPITAL_NAME), остальные — по численности, название поселения под значком. Рисует узел _marks,
## прозрачность — его modulate (_sync_marks).
func _draw_marks() -> void:
	var m := _marks
	var k := 1.0 / maxf(_zoom, 0.001)
	var area := _view.grow(ICON_PX * k * 2.0)
	var capitals := _capitals()
	var font := ThemeDB.fallback_font
	var outline := Color(MapMarks.COLOR_PAPER, 0.85)
	for c in world.people.alive_communities():
		var center := icon_center(c)
		if not area.has_point(center):
			continue
		m.draw_set_transform(center, 0.0, Vector2(k, k))
		if c == selected:
			m.draw_circle(Vector2.ZERO, MARK_SELECT_R, SELECT_RING)
		var s = capitals.get(c.id)
		var base := Vector2(0, MARK_NAME_BELOW)
		if s != null:
			var kind := MapMarks.Capital.STATE if s.kind == State.KIND_EARLY else MapMarks.Capital.CHIEFDOM
			MapMarks.draw_capital(m, StateLayer.color_of(s), kind)
			base = MARK_CAPITAL_NAME
		else:
			MapMarks.draw_settlement(m, MapMarks.settlement_tier(c.headcount()))
		if c.settlement == null:
			continue
		var sname: String = c.settlement.name
		var nsize := font.get_string_size(sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT)
		var nb := base + Vector2(-nsize.x * 0.5, font.get_ascent(ICON_FONT) * 0.5)
		m.draw_string_outline(font, nb, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ICON_OUTLINE_PX, outline)
		m.draw_string(font, nb, sname, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, MapMarks.COLOR_INK)
	m.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Столицы живых государств: id рода → государство.
func _capitals() -> Dictionary:
	var out := {}
	var st = world.get("states")
	if st != null:
		for s in st.alive_states():
			out[s.capital_id] = s
	return out


## Место значка политической карты общины c на экране (p — его середина) и её подписи: у столицы — над значком.
func _mark_rects(c, p: Vector2, capital: bool, font: Font) -> Array:
	var r := MARK_SELECT_R
	var out: Array = [Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0)]
	if c.settlement != null:
		var base: Vector2 = MARK_CAPITAL_NAME if capital else Vector2(0, MARK_NAME_BELOW)
		var nsize := font.get_string_size(c.settlement.name, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT)
		var fh := font.get_height(ICON_FONT)
		out.append(Rect2(p + base - Vector2(nsize.x * 0.5, fh * 0.5), Vector2(nsize.x, fh)))
	return out


## Видно ли кочевье общины: переходила недавно (в этом или прошлом году).
func has_trail(c) -> bool:
	return c.prev_cell.x >= 0 and world.people.year - c.moved_year <= TRAIL_YEARS


## Пунктир от старой стоянки к новой (в пикселях мира; k — пиксель экрана; alpha — прозрачность).
func _draw_trail(c, k: float, alpha: float) -> void:
	var a := icon_center_cell(c.prev_cell)
	var b := icon_center(c)
	var len := a.distance_to(b)
	if len <= 0.0:
		return
	var dash := TRAIL_DASH_PX * k
	var n := mini(int(len / dash), 400)
	var points := PackedVector2Array()
	for j in range(0, n, 2):
		points.append(a.lerp(b, float(j) / n))
		points.append(a.lerp(b, float(j + 1) / n))
	if points.is_empty():
		return
	draw_multiline(points, Color(TRAIL, TRAIL.a * alpha), TRAIL_PX * k)
	draw_circle(a, 2.5 * k, Color(TRAIL, TRAIL.a * alpha))  # старая стоянка — точка


## Кольцо выбранной стоянки вблизи: пунктирный сплюснутый круг по краю площадки (пиксели мира).
func _draw_camp_ring(c, k: float, alpha: float) -> void:
	var center := icon_center(c)
	var r := CAMP_RADIUS_CELLS * cell_px
	var points := PackedVector2Array()
	var total := float(CAMP_RING_DASHES * CAMP_RING_SEG * 2)  # отрезков по кругу: штрихи и промежутки
	for d in CAMP_RING_DASHES:
		for q in CAMP_RING_SEG:
			var a0 := TAU * (d * CAMP_RING_SEG * 2 + q) / total
			var a1 := TAU * (d * CAMP_RING_SEG * 2 + q + 1) / total
			points.append(center + Vector2(cos(a0), sin(a0) * CAMP_SQUASH) * r)
			points.append(center + Vector2(cos(a1), sin(a1) * CAMP_SQUASH) * r)
	var outline := Color(RIM, 0.6 * alpha)
	draw_multiline(points, outline, (CAMP_RING_PX + 2.0) * k)
	draw_multiline(points, Color(SELECT_RING, alpha), CAMP_RING_PX * k)


## Центр клетки в пикселях мира.
func icon_center_cell(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_px


## Значок общины c в координатах экрана вокруг (0, 0) (draw_icon).
func _draw_icon(c, is_selected: bool) -> void:
	var people_color: Color = PEOPLE_COLORS[c.people_id % PEOPLE_COLORS.size()]
	draw_icon(self, people_color, c.settlement != null, c.satiety < HUNGRY_SATIETY, is_selected, _alpha)


## Значок общины на холсте ci вокруг (0, 0) в пикселях экрана: тень, обод (красный — голодает), кольцо цвета
## народа, светлое поле, шатёр (мазанка — у осевшей), костёр. Тот же значок — в легенде карты (I1).
static func draw_icon(
	ci: CanvasItem, people_color: Color, settled: bool, hungry: bool, is_selected: bool, a: float
) -> void:
	var r := ICON_PX * 0.5
	if is_selected:
		ci.draw_circle(Vector2.ZERO, r + 3.0, Color(SELECT_RING, a))
	ci.draw_circle(Vector2(0.6, 0.8), r, Color(SHADOW, SHADOW.a * a))
	ci.draw_circle(Vector2.ZERO, r, Color(HUNGRY_RING if hungry else RIM, a))
	ci.draw_circle(Vector2.ZERO, r - 1.0, Color(people_color, a))
	ci.draw_circle(Vector2.ZERO, r - 3.5, Color(PAPER, a))
	var s := r / 13.0
	if settled:
		_draw_house(ci, s, a)
	else:
		_draw_tent(ci, s, a)
	# Костёр справа у входа.
	ci.draw_circle(Vector2(7.5, 4) * s, 2.6 * s, Color(FIRE, a))
	ci.draw_circle(Vector2(7.5, 4.4) * s, 1.3 * s, Color(FIRE_CORE, a))


## Шатёр родовой общины: треугольник с тёмным входом и жердями (s — масштаб, a — прозрачность).
static func _draw_tent(ci: CanvasItem, s: float, a: float) -> void:
	var tent := PackedVector2Array([Vector2(-7, 5) * s, Vector2(-0.5, -7) * s, Vector2(6, 5) * s])
	ci.draw_colored_polygon(tent, Color(TENT, a))
	var door := PackedVector2Array([Vector2(-2, 5) * s, Vector2(-0.5, 0) * s, Vector2(1, 5) * s])
	ci.draw_colored_polygon(door, Color(TENT_DARK, a))
	ci.draw_line(Vector2(-0.5, -7) * s, Vector2(-2.5, -9.5) * s, Color(TENT_DARK, a), 1.2)
	ci.draw_line(Vector2(-0.5, -7) * s, Vector2(1.5, -9.5) * s, Color(TENT_DARK, a), 1.2)


## Мазанка осевшей общины: глиняные стены, соломенная кровля, тёмная дверь.
static func _draw_house(ci: CanvasItem, s: float, a: float) -> void:
	ci.draw_rect(Rect2(Vector2(-6.5, -1) * s, Vector2(12, 6) * s), Color(WALL, a))
	var roof := PackedVector2Array([Vector2(-8.5, -0.5) * s, Vector2(-0.5, -8) * s, Vector2(7.5, -0.5) * s])
	ci.draw_colored_polygon(roof, Color(ROOF, a))
	ci.draw_rect(Rect2(Vector2(-2, 1) * s, Vector2(3, 4) * s), Color(TENT_DARK, a))

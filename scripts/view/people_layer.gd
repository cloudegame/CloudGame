extends Node2D
## Люди на карте мира (этап G1, #100). Только отображение: читает world.people.
##
## Каждая живая родовая община — значок на месте стоянки (шатёр и костёр в круге цвета народа),
## под значком — численность. Значок всегда ICON_PX на экране, на любом масштабе.
## Община недавно перекочевала (в этом или прошлом году) — пунктир от старой стоянки к новой (#101).
## Голодная община — значок с красным краем.
## Осевшая община (земледельцы, G3) — на значке дом-мазанка вместо шатра, под числом — имя поселения.
## Клик по значку открывает карточку общины (имя рода, народ и язык, численность по возрастам, еда,
## технологии; G4 — занятия, культура, вера, обмен и последние события летописи),
## клик мимо значков — закрывает. Пока карточка простая; полные карточки — этап I.
## Значок рисуется кодом; когда художник нарисует значок стоянки для карты, его можно подставить в _draw_icon.

const UI_THEME := preload("res://assets/ui/observer_theme.tres")
const Tech = preload("res://scripts/sim/people/tech.gd")
const Society = preload("res://scripts/sim/people/society.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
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
const CARD_POS := Vector2(16, 80)  # карточка: левый верхний угол на экране
const CARD_WIDTH := 360.0  # шире — меньше переносов: карточка с G4 должна влезать в 720 пикселей высоты
const CARD_CHRONICLE := 3  # в карточке — столько последних событий летописи общины

var world
var cell_px := 8.0
## Политическая карта (#154): общины — значками MapMarks художника: столицы — частокол (раннее государство)
## или шатёр вождя (союз племён) цвета государства, остальные — по численности (стоянка, деревня, село, город).
var political := false:
	set(v):
		political = v
		_sync_marks()
var selected = null  # выбранная община (Community) или null
## Рисует ли кольцо выбранной общины слой стоянок под постройками (CampLayer.ring_drawn): тогда здесь — нет.
var ring_below := Callable()
var _view := Rect2()
var _zoom := 1.0
var _alpha := 1.0
var _blend := 0.0  # сколько видно местности (0…1): вблизи — стоянки вместо значков
var _marks: Node2D  # значки политической карты (MapMarks)
var _card: PanelContainer
var _card_title: Label
var _card_sub: Label
var _card_facts: GridContainer
var _card_techs: Label  # технологии общины (G3) — строкой под таблицей, с переносом
var _card_society: Label  # занятия, культура, вера, обмен (G4) — строками с переносом
var _card_chronicle: Label  # летопись общины (G4): последние события


func setup(w, world_cell_px: float) -> void:
	world = w
	cell_px = world_cell_px
	var layer := CanvasLayer.new()
	layer.layer = CARD_LAYER
	add_child(layer)
	_build_card(layer)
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
	if selected != null and not selected.alive:
		select(null)  # община угасла: карточку закрываем
	elif selected != null:
		_fill_card()  # численность меняется по годам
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


## Прямоугольник карточки общины на экране (пустой, если карточка скрыта).
func card_rect() -> Rect2:
	if _card == null or not _card.visible:
		return Rect2()
	return Rect2(_card.position, _card.size)


## Выбрать общину (показать карточку) или снять выбор (null).
func select(c) -> void:
	selected = c
	_card.visible = c != null
	if c != null:
		_fill_card()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		select(community_at(get_global_mouse_position(), _zoom))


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


## Значок в координатах экрана вокруг (0, 0): тень, обод, кольцо цвета народа, светлое поле, шатёр, костёр.
func _draw_icon(c, is_selected: bool) -> void:
	var r := ICON_PX * 0.5
	var a := _alpha
	if is_selected:
		draw_circle(Vector2.ZERO, r + 3.0, Color(SELECT_RING, a))
	draw_circle(Vector2(0.6, 0.8), r, Color(SHADOW, SHADOW.a * a))
	draw_circle(Vector2.ZERO, r, Color(HUNGRY_RING if c.satiety < HUNGRY_SATIETY else RIM, a))
	draw_circle(Vector2.ZERO, r - 1.0, Color(PEOPLE_COLORS[c.people_id % PEOPLE_COLORS.size()], a))
	draw_circle(Vector2.ZERO, r - 3.5, Color(PAPER, a))
	var s := r / 13.0
	if c.settlement != null:
		_draw_house(s, a)
	else:
		_draw_tent(s, a)
	# Костёр справа у входа.
	draw_circle(Vector2(7.5, 4) * s, 2.6 * s, Color(FIRE, a))
	draw_circle(Vector2(7.5, 4.4) * s, 1.3 * s, Color(FIRE_CORE, a))


## Шатёр родовой общины: треугольник с тёмным входом и жердями (s — масштаб, a — прозрачность).
func _draw_tent(s: float, a: float) -> void:
	var tent := PackedVector2Array([Vector2(-7, 5) * s, Vector2(-0.5, -7) * s, Vector2(6, 5) * s])
	draw_colored_polygon(tent, Color(TENT, a))
	var door := PackedVector2Array([Vector2(-2, 5) * s, Vector2(-0.5, 0) * s, Vector2(1, 5) * s])
	draw_colored_polygon(door, Color(TENT_DARK, a))
	draw_line(Vector2(-0.5, -7) * s, Vector2(-2.5, -9.5) * s, Color(TENT_DARK, a), 1.2)
	draw_line(Vector2(-0.5, -7) * s, Vector2(1.5, -9.5) * s, Color(TENT_DARK, a), 1.2)


## Мазанка осевшей общины: глиняные стены, соломенная кровля, тёмная дверь.
func _draw_house(s: float, a: float) -> void:
	draw_rect(Rect2(Vector2(-6.5, -1) * s, Vector2(12, 6) * s), Color(WALL, a))
	var roof := PackedVector2Array([Vector2(-8.5, -0.5) * s, Vector2(-0.5, -8) * s, Vector2(7.5, -0.5) * s])
	draw_colored_polygon(roof, Color(ROOF, a))
	draw_rect(Rect2(Vector2(-2, 1) * s, Vector2(3, 4) * s), Color(TENT_DARK, a))


## --------------------------------------------------------------- карточка


func _build_card(layer: CanvasLayer) -> void:
	_card = PanelContainer.new()
	_card.theme = UI_THEME
	_card.position = CARD_POS
	_card.custom_minimum_size = Vector2(CARD_WIDTH, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.visible = false
	layer.add_child(_card)
	var box := VBoxContainer.new()
	_card.add_child(box)
	_card_title = Label.new()
	_card_title.theme_type_variation = "CardTitle"
	box.add_child(_card_title)
	_card_sub = Label.new()
	_card_sub.theme_type_variation = "CardSubtitle"
	box.add_child(_card_sub)
	_card_facts = GridContainer.new()
	_card_facts.columns = 2
	box.add_child(_card_facts)
	_card_techs = Label.new()
	_card_techs.theme_type_variation = "FactValue"
	_card_techs.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_techs.custom_minimum_size.x = CARD_WIDTH
	box.add_child(_card_techs)
	_card_society = _wrap_label("FactValue")
	box.add_child(_card_society)
	var head := Label.new()
	head.theme_type_variation = "FactKey"
	head.text = "Летопись"
	box.add_child(head)
	_card_chronicle = _wrap_label("FactValue")
	box.add_child(_card_chronicle)


func _wrap_label(variation: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = CARD_WIDTH
	return l


func _fill_card() -> void:
	var c = selected
	var p = world.people
	_card_title.text = "Род " + c.name.trim_prefix("род ")
	# Язык — в подзаголовке, год основания — в летописи (карточка с G4 должна влезать по высоте).
	_card_sub.text = "%s, %s семья, народ %s" % [p.era_title(c), p.family_title(c), p.people_name(c)]
	var facts := [
		["Численность", people_text(c.headcount())],
		["Дети, взрослые, старики", "%d, %d, %d" % [round(c.children), round(c.adults), round(c.elders)]],
		["Сытость, силы", "%d%%, %d%%" % [round(c.satiety * 100.0), round(c.strength * 100.0)]],
		["Еда за месяц", food_text(c)],
		["Угодья кормят", people_text(int(round(c.capacity)))],
		["Умерло от голода", str(int(round(c.starved)))],
		["Кочевий", str(c.moves)],
	]
	if c.settlement != null:
		facts.append(["Поселение", settlement_text(c.settlement)])
	var labels := _card_facts.get_children()
	if labels.size() != facts.size() * 2:
		for l in labels:
			l.queue_free()
		labels = []
		for f in facts:
			for variation in ["FactKey", "FactValue"]:
				var l := Label.new()
				l.theme_type_variation = variation
				_card_facts.add_child(l)
				labels.append(l)
	for j in facts.size():
		labels[j * 2].text = facts[j][0]
		labels[j * 2 + 1].text = facts[j][1]
	_card_techs.text = "Технологии: " + tech_text(c)
	_card_society.text = (
		"\n"
		. join(
			[
				"Занятия: " + professions_text(c.professions),
				"Культура: " + culture_text(p.main_culture(c)),
				"Вера: " + faith_text(p.main_faith(c)),
				"Обмен за год: " + trade_text(c.last_trade),
			]
		)
	)
	_card_chronicle.text = chronicle_text(world.chronicle.of_community(c.id), CARD_CHRONICLE)


## «сбор 30, охота 8 из 40»: еда прошлого месяца в человеко-месяцах (сколько собрано, добыто, нужно).
## Осевшие (G3) — ещё и «поля 20» (урожай и скот).
static func food_text(c) -> String:
	var t := "сбор %d, охота %d" % [round(c.food_gathered), round(c.food_hunted)]
	if c.farms or c.herds:
		t += ", поля %d" % round(c.food_farmed)
	return t + " из %d" % round(c.food_need)


## Технологии общины через запятую, в порядке открытия: «огонь, собирательство, охота, гончарство».
static func tech_text(c) -> String:
	var names: PackedStringArray = []
	for id in c.techs:
		names.append(Tech.title(id))
	return ", ".join(names)


## «собиратели 70%, охотники 24%, гончары 6%»: занятия взрослых по убыванию доли.
static func professions_text(shares: Dictionary) -> String:
	var list: Array = []
	for id in shares:
		if round(shares[id] * 100.0) >= 1.0:
			list.append([shares[id], id])
	list.sort_custom(func(a, b): return a[0] > b[0])
	var parts: PackedStringArray = []
	for e in list:
		parts.append("%s %d%%" % [Society.title(e[1]), round(e[0] * 100.0)])
	return ", ".join(parts) if not parts.is_empty() else "—"


## «культура Арвата (сказители у костра, песни на закате)».
static func culture_text(cu) -> String:
	if cu == null:
		return "—"
	return "%s (%s)" % [cu.name, _titles(cu.traits)]


## «вера в Ораму — дух реки; жертвы огню».
static func faith_text(fa) -> String:
	if fa == null:
		return "—"
	var t: String = "%s — %s" % [fa.name, Society.title(fa.spirit)]
	if not fa.rites.is_empty():
		t += "; " + _titles(fa.rites)
	return t


static func _titles(ids: Array) -> String:
	var parts: PackedStringArray = []
	for id in ids:
		parts.append(Society.title(id))
	return ", ".join(parts)


## «еды получили 12, отдали 3; получили шкуры, горшки; соседи: род Ведомир, род Хадир» или «не было».
static func trade_text(t: Dictionary) -> String:
	var parts: PackedStringArray = []
	var got: float = t.get("in", 0.0)
	var gave: float = t.get("out", 0.0)
	if got >= 0.5 or gave >= 0.5:
		parts.append("еды получили %d, отдали %d" % [round(got), round(gave)])
	var goods: Dictionary = t.get("goods", {})
	if not goods.is_empty():
		parts.append("получили " + ", ".join(PackedStringArray(goods.keys())))
	var partners: Array = t.get("partners", [])
	if not partners.is_empty():
		parts.append("соседи: " + ", ".join(PackedStringArray(partners)))
	return "; ".join(parts) if not parts.is_empty() else "не было"


## Последние n событий летописи (новые снизу), каждое — строкой «Год 41: …».
static func chronicle_text(events: Array, n: int) -> String:
	if events.is_empty():
		return "—"
	var lines: PackedStringArray = []
	for e in events.slice(maxi(0, events.size() - n)):
		lines.append(Chronicle.text(e))
	return "\n".join(lines)


## «Ривохаваи, с 41 года, поля 66%»: поселение осевшей общины и состояние его полей.
static func settlement_text(s) -> String:
	return "%s, с %d года, поля %d%%" % [s.name, s.founded_year, round(s.soil * 100.0)]


## «1 человек», «3 человека», «25 человек».
static func people_text(n: int) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return "%d человека" % n
	return "%d человек" % n

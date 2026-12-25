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
## Значки и подписи не налезают друг на друга (#172, MarkLayout): значок, который лёг бы на более важный,
## на этом масштабе скрыт; подпись встаёт под значком, над ним или сбоку, а если места нет — скрыта.
## Подписи обходят и названия государств, и подписи катаклизмов (их места даёт world_view: layout_labels).

const InfoCard = preload("res://scripts/view/ui/info_card.gd")
const MarkLayout = preload("res://scripts/view/mark_layout.gd")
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
const MARK_PAD_PX := 1.5  # место точки поселения — чуть шире бумажного кружка (тень)
const MARK_SLACK_PX := 1.0  # точки политической карты могут касаться краями на столько пикселей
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
## Раскладка значков и подписей (#172), пересчитывается, когда сдвинулась камера или изменились общины.
var _lay_stamp: Array = []  # что было на экране при последней раскладке значков
var _lay_items: Array = []  # видимые значки по важности: {c, p — середина на экране, icon: Rect2, early: bool}
var _shown := {}  # id общины → true: значок виден
var _labels := {}  # id общины → Rect2 подписи на экране относительно середины значка
var _mark_rects: Array = []  # места видимых значков и подписей столиц и выбранной общины на экране
var _label_rects: Array = []  # места остальных видимых подписей на экране
var _avoid: Array = []  # места, которые подписи обходят: названия государств, подписи катаклизмов, панели
var _labels_dirty := true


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
	refresh_card()
	queue_redraw()
	_sync_marks()


## Открытая карточка — по свежим данным мира (и на 3D-карте, где значков нет).
func refresh_card() -> void:
	if (selected != null or selected_state != null) and not card.refresh():
		select(null)  # община угасла или государство исчезло: карточку закрываем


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
## Издалека значок, скрытый раскладкой (#172), не выбирается: щелчок попадает в видимый.
func community_at(pos: Vector2, z: float):
	var r := ICON_PX * 0.5 / maxf(z, 0.001)
	if _blend > 0.0:
		r = maxf(r, CAMP_RADIUS_CELLS * cell_px)
	var best = null
	var best_d := r * r
	var only_shown := _blend <= 0.0 and not _lay_stamp.is_empty()  # издалека — только видимые значки (#172)
	for c in world.people.alive_communities():
		if only_shown and not _shown.has(c.id) and c != selected:
			continue
		var off := pos - icon_center(c)
		if _blend > 0.0:
			off.y /= CAMP_SQUASH  # площадка ниже, чем шире
		var d := off.length_squared()
		if d <= best_d:
			best_d = d
			best = c
	return best


## Места видимых значков общин и их подписей на экране (view — преобразование камеры) —
## их место занято для подписей карты (#119). Значки, скрытые раскладкой (#172), места не занимают.
func icon_rects(view: Transform2D, screen: Rect2) -> Array:
	if _alpha < RESERVE_ALPHA:
		return []  # значки погасли: на местности видны стоянки
	layout_marks(view, screen)
	_layout_labels()
	return _mark_rects + _label_rects


## Места видимых значков и подписей столиц и выбранной общины на экране: их обходят названия государств
## и подписи катаклизмов (а остальные подписи поселений обходят уже их, layout_labels).
func mark_rects(view: Transform2D, screen: Rect2) -> Array:
	if _alpha < RESERVE_ALPHA:
		return []
	layout_marks(view, screen)
	return _mark_rects


## Подписи поселений обходят места avoid на экране (названия государств, подписи катаклизмов, панели).
func layout_labels(avoid: Array) -> void:
	if avoid != _avoid:
		_avoid = avoid
		_labels_dirty = true
	_layout_labels()


## Разложить значки при камере view на экране screen: какие видны (MarkLayout.place_icons), где подписи
## столиц и выбранной общины. Ничего не делает, если с прошлого раза ничего не изменилось.
func layout_marks(view: Transform2D, screen: Rect2) -> void:
	var alive: Array = world.people.alive_communities()
	var sum := 0
	for c in alive:
		sum += c.id * 7919 + c.headcount() * 31 + (1 if c.settlement != null else 0)
	var stamp := [view, screen, political, selected, alive.size(), sum, _capitals().keys()]
	if stamp == _lay_stamp:
		return
	_lay_stamp = stamp
	_labels_dirty = true
	var capitals := _capitals() if political else {}
	var area := screen.grow(ICON_PX * 2.0)
	var items: Array = []
	for c in alive:
		var p: Vector2 = view * icon_center(c)
		if area.has_point(p):
			items.append({"c": c, "p": p, "rank": _rank(c, capitals), "n": c.headcount()})
	items.sort_custom(
		func(a, b):
			if a["rank"] != b["rank"]:
				return a["rank"] < b["rank"]
			if a["n"] != b["n"]:
				return a["n"] > b["n"]
			return a["c"].id < b["c"].id
	)
	var icons: Array = []
	for it in items:
		var half := _mark_half(it["c"], capitals) if political else ICON_PX * 0.5
		it["icon"] = Rect2(it["p"] - Vector2(half, half), Vector2(half, half) * 2.0)
		icons.append(it["icon"])
	var forced := 0 if not items.is_empty() and items[0]["c"] == selected else -1
	var slack := MARK_SLACK_PX if political else MarkLayout.ICON_SLACK_PX
	var shown := MarkLayout.place_icons(icons, forced, slack)
	_lay_items = []
	_shown = {}
	_mark_rects = []
	for i in items.size():
		if shown[i]:
			var it: Dictionary = items[i]
			it["early"] = it["c"] == selected or capitals.has(it["c"].id)
			_lay_items.append(it)
			_shown[it["c"].id] = true
			_mark_rects.append(it["icon"])
	# Подписи столиц и выбранной общины — сразу: их место важнее названий государств.
	_labels = {}
	for it in _lay_items:
		if it["early"]:
			_place_label(it, capitals.has(it["c"].id), _mark_rects, true)


## Полуширина места значка политической карты на экране: столица и выбранная — с кольцом, остальные —
## по размеру точки поселения (MapMarks), чтобы мелкие точки не занимали лишнего места.
func _mark_half(c, capitals: Dictionary) -> float:
	if c == selected or capitals.has(c.id):
		return MARK_SELECT_R
	var tier := clampi(MapMarks.settlement_tier(c.headcount()), 0, MapMarks.SETTLEMENT_STYLE.size() - 1)
	return MapMarks.SETTLEMENT_STYLE[tier][0] + MARK_PAD_PX


## Важность общины для раскладки: меньше — важнее (выбранная, столица, поселение, стоянка).
func _rank(c, capitals: Dictionary) -> int:
	if c == selected:
		return 0
	if capitals.has(c.id):
		return 1
	return 2 if c.settlement != null else 3


## Подписи остальных видимых общин: обходят значки, подписи столиц, уже поставленные подписи и _avoid.
func _layout_labels() -> void:
	if not _labels_dirty:
		return
	_labels_dirty = false
	_label_rects = []
	queue_redraw()
	if _marks != null:
		_marks.queue_redraw()
	var taken: Array = _mark_rects + _avoid
	for it in _lay_items:
		if not it["early"]:
			_labels.erase(it["c"].id)
			var r = _place_label(it, false, taken, false)
			if r != null:
				_label_rects.append(r)


## Поставить подпись общины it (_lay_items) на первое свободное место вокруг значка; capital — подпись над
## значком столицы. Занятое место добавляется в taken. force — поставить на главное место, даже если всё занято
## (выбранная община). Место на экране или null, если подписи нет или ей нет места.
func _place_label(it: Dictionary, capital: bool, taken: Array, force: bool):
	var c = it["c"]
	var font := ThemeDB.fallback_font
	var fh := font.get_height(ICON_FONT)
	var size := Vector2.ZERO
	var first := Vector2.ZERO
	var half := ICON_PX * 0.5
	if political:
		if c.settlement == null:
			return null
		size = Vector2(_text_w(font, c.settlement.name), fh)
		first = MARK_CAPITAL_NAME if capital else Vector2(0, MARK_NAME_BELOW)
		half = MARK_SELECT_R
	else:
		var w := _text_w(font, str(c.headcount()))
		var lines := 1
		if c.settlement != null:
			w = maxf(w, _text_w(font, c.settlement.name))
			lines = 2
		size = Vector2(w, fh * lines)
		first = Vector2(0, ICON_PX * 0.5 + size.y * 0.5)
	var cands := MarkLayout.candidates(it["p"], first, size, half)
	var k := MarkLayout.pick(cands, taken, it["icon"])
	if k < 0:
		if not force:
			return null
		k = 0
	var r: Rect2 = cands[k]
	taken.append(r)
	_labels[c.id] = Rect2(r.position - it["p"], r.size)
	return r


static func _text_w(font: Font, text: String) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT).x


## Видна ли община на карте издалека (значок не скрыт раскладкой, #172).
func is_shown(c) -> bool:
	return _shown.has(c.id)


## Разложить значки и подписи по текущей камере (если раскладка устарела) — перед рисованием.
func _ensure_layout() -> void:
	if not is_inside_tree():
		return
	layout_marks(get_viewport().get_canvas_transform(), Rect2(Vector2.ZERO, get_viewport_rect().size))
	_layout_labels()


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
	_ensure_layout()
	var font := ThemeDB.fallback_font
	for c in world.people.alive_communities():
		if has_trail(c) and _visible(c) and not (_blend > 0.0 and c == selected):
			_draw_trail(c, k, _alpha)
	var fh := font.get_height(ICON_FONT)
	var outline := Color(ICON_OUTLINE, ICON_OUTLINE.a * _alpha)
	var ink := Color(ICON_TEXT, _alpha)
	for c in _visible_communities():
		var center := icon_center(c)
		draw_set_transform(center, 0.0, Vector2(k, k))
		_draw_icon(c, c == selected)
		if not _labels.has(c.id):
			continue  # подписи нет места на этом масштабе
		# Число, под ним — имя поселения; строки по середине места подписи (MarkLayout).
		var box: Rect2 = _labels[c.id]
		var lines := [str(c.headcount())]
		if c.settlement != null:
			lines.append(c.settlement.name)
		for i in lines.size():
			var text: String = lines[i]
			var tw := _text_w(font, text)
			var base := Vector2(box.get_center().x - tw * 0.5, box.position.y + font.get_ascent(ICON_FONT) + fh * i)
			draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ICON_OUTLINE_PX, outline)
			draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ink)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Значки политической карты (MapMarks): столица — значок государства и название поселения над ним
## (MARK_CAPITAL_NAME), остальные — по численности, название поселения под значком. Рисует узел _marks,
## прозрачность — его modulate (_sync_marks).
func _draw_marks() -> void:
	var m := _marks
	var k := 1.0 / maxf(_zoom, 0.001)
	_ensure_layout()
	var capitals := _capitals()
	var font := ThemeDB.fallback_font
	var outline := Color(MapMarks.COLOR_PAPER, 0.85)
	for c in _visible_communities():
		var center := icon_center(c)
		m.draw_set_transform(center, 0.0, Vector2(k, k))
		if c == selected:
			m.draw_circle(Vector2.ZERO, MARK_SELECT_R, SELECT_RING)
		var s = capitals.get(c.id)
		if s != null:
			var kind := MapMarks.Capital.STATE if s.kind == State.KIND_EARLY else MapMarks.Capital.CHIEFDOM
			MapMarks.draw_capital(m, StateLayer.color_of(s), kind)
		else:
			MapMarks.draw_settlement(m, MapMarks.settlement_tier(c.headcount()))
		if c.settlement == null or not _labels.has(c.id):
			continue
		var sname: String = c.settlement.name
		var mid: Vector2 = (_labels[c.id] as Rect2).get_center()
		var nb := mid + Vector2(-_text_w(font, sname) * 0.5, font.get_ascent(ICON_FONT) * 0.5)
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


## Общины, чьи значки видны (раскладка #172), в кадре; без раскладки (узел вне дерева) — все в кадре.
func _visible_communities() -> Array:
	var out: Array = []
	if not _lay_stamp.is_empty():
		for it in _lay_items:
			out.append(it["c"])
		out.reverse()  # важные рисуются последними — поверх
		return out
	var area := _view.grow(ICON_PX / maxf(_zoom, 0.001) * 2.0)
	for c in world.people.alive_communities():
		if area.has_point(icon_center(c)):
			out.append(c)
	return out


## Виден ли значок общины (для пунктира кочевья): без раскладки — да.
func _visible(c) -> bool:
	return _lay_stamp.is_empty() or _shown.has(c.id)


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

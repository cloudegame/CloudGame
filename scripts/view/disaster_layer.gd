extends Node2D
## Катаклизмы на карте мира (этап G2, #101). Только отображение: читает world.disasters.
##
## Засуха и холодная зима этого года — полупрозрачный круг над областью события с пунктирным краем
## и подписью («Засуха, год 12»). Подпись всегда одного размера на экране. Пока событий нет — пусто.
## Круги — под значками общин и зверей, над картой. Подписи — в узле label_node на слое экрана (если он задан),
## чтобы ночное затемнение карты их не гасило (#164).

const Disasters = preload("res://scripts/sim/disasters.gd")

const DROUGHT_FILL := Color(0.85, 0.55, 0.15, 0.24)
const DROUGHT_RIM := Color(0.7, 0.4, 0.08, 0.9)
const COLD_FILL := Color(0.72, 0.88, 1.0, 0.24)
const COLD_RIM := Color(0.45, 0.7, 0.95, 0.8)
const RIM_PX := 3.0  # толщина края на экране
const DASH_PX := 10.0  # длина штриха края на экране
const LABEL_FONT := 14
const LABEL_TEXT := Color("fff4d6")
const LABEL_OUTLINE := Color(0, 0, 0, 0.8)
const LABEL_OUTLINE_PX := 4
## Подпись не выше стольких пикселей экрана от верха кадра (там панель времени) и не ближе LABEL_MARGIN_PX к краям.
const LABEL_TOP_PX := 90.0
const LABEL_MARGIN_PX := 8.0
## Если место над кругом занято значками общин (#172) — подпись выше на столько строк, затем под кругом.
const LABEL_ALT_ROWS := [1, 2]
const LABEL_ROW_GAP_PX := 6.0
const SEGMENTS := 64  # штрихов на окружности не меньше
const SEGMENTS_MAX := 720  # и не больше (вблизи круг огромный)
## На местности (вблизи) круги бледнее, чтобы не закрывать землю.
const TERRAIN_ALPHA := 0.5

var world
var cell_px := 8.0
## Узел подписей в координатах экрана (на CanvasLayer, вне ночного затемнения). Без него подписи — в слое мира.
var label_node: Node2D
var _view := Rect2()
var _zoom := 1.0
var _alpha := 1.0
var _shown_year := -1
var _avoid: Array = []  # места на экране, которые подписи обходят: значки общин и подписи столиц (#172)
var _hidden: Array = []  # панели интерфейса на экране: под ними подпись не видно, туда её не ставить


## Подписи рисовать в узле node (координаты экрана) вместо слоя мира.
func set_label_node(node: Node2D) -> void:
	label_node = node
	label_node.draw.connect(_draw_screen_labels)


func setup(w, world_cell_px: float) -> void:
	world = w
	cell_px = world_cell_px


## Камера сдвинулась или прошёл день: перерисовать. blend — сколько видно местности (0…1).
func update_view(view: Rect2, z: float, blend: float) -> void:
	_view = view
	_zoom = z
	_alpha = lerpf(1.0, TERRAIN_ALPHA, blend)
	_shown_year = world.disasters.year
	queue_redraw()
	if label_node != null:
		label_node.queue_redraw()


## Места на экране, которые подписи событий обходят (значки общин и подписи столиц, #172);
## panels — панели интерфейса: под ними подпись не видно, туда она не встаёт никогда.
func set_avoid(rects: Array, panels: Array = []) -> void:
	if rects == _avoid and panels == _hidden:
		return
	_avoid = rects
	_hidden = panels
	queue_redraw()
	if label_node != null:
		label_node.queue_redraw()


## Текст подписи события.
static func label_text(e: Dictionary) -> String:
	return "%s, год %d" % [Disasters.TITLES.get(e["kind"], e["kind"]), e["year"]]


## Строка панели сведений: события года сгруппированы по виду, год один раз
## («Катаклизмы года 3: засуха ×2, холодная зима»). Пустая строка, если событий нет.
static func hud_text(events: Array) -> String:
	if events.is_empty():
		return ""
	var order: Array = []  # виды в порядке первого появления
	var counts := {}
	for e in events:
		var kind = e["kind"]
		if not counts.has(kind):
			order.append(kind)
			counts[kind] = 0
		counts[kind] += 1
	var parts: Array = []
	for kind in order:
		var title: String = str(Disasters.TITLES.get(kind, kind)).to_lower()
		parts.append(title if counts[kind] == 1 else "%s ×%d" % [title, counts[kind]])
	return "Катаклизмы года %d: %s" % [events[0]["year"], ", ".join(parts)]


## Центр и радиус события в пикселях мира.
func event_circle(e: Dictionary) -> Rect2:
	var center := (Vector2(e["x"], e["y"]) + Vector2(0.5, 0.5)) * cell_px
	var r: float = e["radius"] * cell_px
	return Rect2(center - Vector2(r, r), Vector2(r, r) * 2.0)


func _draw() -> void:
	if world == null:
		return
	var k := 1.0 / maxf(_zoom, 0.001)  # пиксель экрана в пикселях мира
	var font := ThemeDB.fallback_font
	for e in world.disasters.current():
		var box := event_circle(e)
		if not box.intersects(_view):
			continue
		var center := box.get_center()
		var r := box.size.x * 0.5
		var cold: bool = e["kind"] == Disasters.COLD_WINTER
		var fill: Color = COLD_FILL if cold else DROUGHT_FILL
		var rim: Color = COLD_RIM if cold else DROUGHT_RIM
		draw_circle(center, r, Color(fill, fill.a * _alpha))
		_draw_dashed_circle(center, r, Color(rim, rim.a * _alpha), RIM_PX * k, DASH_PX * k)
		if label_node == null:
			# Подпись над верхним краем круга, постоянного размера на экране.
			var text := label_text(e)
			var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT)
			draw_set_transform(_free_anchor(_canvas_view(), center, r, size), 0.0, Vector2(k, k))
			_draw_label(self, font, text, size)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Подписи событий в узле экрана: те же места, что в слое мира, но вне ночного затемнения.
func _draw_screen_labels() -> void:
	if world == null:
		return
	var view := label_node.get_viewport().get_canvas_transform()
	var font := ThemeDB.fallback_font
	for e in world.disasters.current():
		var box := event_circle(e)
		if not box.intersects(_view):
			continue
		var text := label_text(e)
		var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT)
		var anchor: Vector2 = view * _free_anchor(view, box.get_center(), box.size.x * 0.5, size)
		label_node.draw_set_transform(anchor.round(), 0.0, Vector2.ONE)
		_draw_label(label_node, font, text, size)
	label_node.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Строка подписи с обводкой: низ середины строки — в начале координат узла (с учётом его преобразования).
func _draw_label(node: CanvasItem, font: Font, text: String, size: Vector2) -> void:
	var base := Vector2(-size.x * 0.5, -4.0)
	var outline := Color(LABEL_OUTLINE, LABEL_OUTLINE.a * _alpha)
	node.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT, LABEL_OUTLINE_PX, outline)
	node.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT, Color(LABEL_TEXT, _alpha))


## Места подписей событий на экране (view — преобразование мира в экран): названия государств их обходят.
func label_rects(view: Transform2D) -> Array:
	var out: Array = []
	if world == null:
		return out
	var font := ThemeDB.fallback_font
	for e in world.disasters.current():
		var box := event_circle(e)
		if not box.intersects(_view):
			continue
		var size := font.get_string_size(label_text(e), HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FONT)
		var anchor: Vector2 = view * _free_anchor(view, box.get_center(), box.size.x * 0.5, size)
		out.append(_screen_rect(anchor, size))
	return out


## Место строки на экране: строка рисуется от anchor (экран) вверх (база на 4 пикселя выше), с обводкой.
static func _screen_rect(anchor: Vector2, size: Vector2) -> Rect2:
	var pad := float(LABEL_OUTLINE_PX)
	return Rect2(anchor - Vector2(size.x * 0.5 + pad, size.y + 4.0 + pad), size + Vector2(pad, pad) * 2.0)


## Где подпись события (пиксели мира, как label_anchor), чтобы она не легла на значки общин (#172):
## над кругом; занято — на строку-две выше; занято и там — под кругом. Место годится, только если подпись
## целиком в кадре (с отступами) и не под панелью интерфейса: край круга бывает за краем кадра.
## Нет свободного видимого места — первое видимое (подпись важнее значка под ней); нет и видимого —
## те же места, сдвинутые внутрь кадра. view — преобразование мира в экран, size — размер строки (пиксели экрана).
func _free_anchor(view: Transform2D, center: Vector2, r: float, size: Vector2) -> Vector2:
	var k := 1.0 / maxf(_zoom, 0.001)
	var first := label_anchor(center, r, size * k)
	var row := (size.y + LABEL_ROW_GAP_PX) * k
	var tries: Array = [first]
	for n in LABEL_ALT_ROWS:
		tries.append(first - Vector2(0, row * n))
	var below := Vector2(first.x, center.y + r + size.y * k + LABEL_ROW_GAP_PX * k)
	tries.append(below)
	tries.append(below + Vector2(0, row))
	var area := label_area(view)
	var inside_first := _shift_into(view, first, size, area)  # запасное место: над кругом, но внутри кадра
	for a in tries.duplicate():
		tries.append(_shift_into(view, a, size, area))
	var visible: Array = tries.filter(func(a): return _visible(_screen_rect(view * a, size), area))
	for a in visible:
		if not _hits(_screen_rect(view * a, size)):
			return a
	return visible[0] if not visible.is_empty() else inside_first


## Где на экране подпись события видна целиком: кадр без полосы панели времени сверху и узких полей по краям.
func label_area(view: Transform2D) -> Rect2:
	var p0: Vector2 = view * _view.position
	var frame := Rect2(p0, view * _view.end - p0).abs()
	var side := LABEL_MARGIN_PX - LABEL_OUTLINE_PX
	return frame.grow_individual(-side, -(LABEL_TOP_PX - 4.0 - LABEL_OUTLINE_PX), -side, -side)


## Подпись (место r на экране) видна: целиком в area и не под панелью интерфейса.
func _visible(r: Rect2, area: Rect2) -> bool:
	if not area.encloses(r):
		return false
	for p in _hidden:
		if r.intersects(p):
			return false
	return true


## Место подписи a (пиксели мира), сдвинутое так, чтобы строка была внутри area на экране.
func _shift_into(view: Transform2D, a: Vector2, size: Vector2, area: Rect2) -> Vector2:
	var s: Vector2 = view * a
	var r := _screen_rect(s, size)
	var d := Vector2.ZERO
	if r.size.x <= area.size.x:
		d.x = clampf(r.position.x, area.position.x, area.end.x - r.size.x) - r.position.x
	if r.size.y <= area.size.y:
		d.y = clampf(r.position.y, area.position.y, area.end.y - r.size.y) - r.position.y
	return view.affine_inverse() * (s + d)


func _hits(r: Rect2) -> bool:
	for o in _avoid:
		if r.intersects(o):
			return true
	return false


## Преобразование мира в экран для подписей в слое мира (вне дерева — без преобразования).
func _canvas_view() -> Transform2D:
	return get_viewport().get_canvas_transform() if is_inside_tree() else Transform2D()


## Где подпись события (низ середины строки, пиксели мира): над верхним краем круга; если край выше кадра —
## у верха кадра под панелью времени, но не ниже нижнего края круга. text_size — размер строки в пикселях мира.
func label_anchor(center: Vector2, r: float, text_size: Vector2) -> Vector2:
	var k := 1.0 / maxf(_zoom, 0.001)
	var top := _view.position.y + LABEL_TOP_PX * k + text_size.y
	var y := clampf(center.y - r, minf(top, center.y + r), center.y + r)
	var half := text_size.x * 0.5 + LABEL_MARGIN_PX * k
	var x := center.x
	if _view.size.x > text_size.x + LABEL_MARGIN_PX * k * 2.0:
		x = clampf(x, _view.position.x + half, _view.end.x - half)
	return Vector2(x, y)


## Пунктирная окружность: штрихи длиной dash через такой же промежуток.
func _draw_dashed_circle(center: Vector2, r: float, color: Color, width: float, dash: float) -> void:
	var steps := clampi(int(TAU * r / maxf(dash, 0.001)), SEGMENTS, SEGMENTS_MAX)
	steps += steps % 2
	var points := PackedVector2Array()
	for j in steps:
		if j % 2 == 1:
			continue
		var a0 := TAU * j / steps
		var a1 := TAU * (j + 1) / steps
		points.append(center + Vector2(cos(a0), sin(a0)) * r)
		points.append(center + Vector2(cos(a1), sin(a1)) * r)
	draw_multiline(points, color, width)

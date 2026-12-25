extends Control
## Плашки поселений на 3D-карте мира (#218): название на плашке цвета государства с флажком (как в пробе 3D),
## у столицы — значок столицы (MapMarks: частокол раннего государства, шатёр ставки вождя). В политическом
## режиме — как на 2D-политической карте: значки MapMarks на месте поселений и названия под ними.
## Рисуются в координатах экрана (постоянный размер) поверх 3D; места считает world3d_view.gd (проекция точки
## над поселением). Раскладка: по важности (столицы, потом по численности), плашка, налезающая на панели
## интерфейса, карточку или более важную плашку, скрыта. Клик по плашке выбирает общину (hit).

const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const FONT := preload("res://assets/ui/fonts/Lora-Italic-Variable.ttf")

const FONT_SIZE := 15
const PAD := Vector2(7, 3)  # поля плашки
const FLAG := 9.0  # флажок слева на плашке
const ICON_W := 18.0  # место значка столицы на плашке
const PLATE_ALPHA := 0.9
const PLATE_DARKEN := 0.3
const TEXT := Color(0.98, 0.94, 0.84)
const FLAG_COLOR := Color(0.93, 0.80, 0.34)
const STEM := Color(0.1, 0.08, 0.06, 0.55)  # тонкая черта от плашки к поселению
const GAP := 2.0  # плашки не ближе
const SELECT_RING := Color("ffd98a")  # обводка плашки выбранной общины (как кольцо выбора на 2D-карте)
## Политический режим: название под значком.
const MARK_NAME_BELOW := 9.0
const INK := Color("2e2a24")
const PAPER := Color("f6eed9")
const OUTLINE_PX := 4

## Плашка: {"community", "name", "color", "capital" (0 нет, 1 союз, 2 раннее государство), "tier", "rank",
## "ground": Vector2 (поселение на экране), "top": Vector2 (точка плашки на экране), "rect": Rect2}.
var shown: Array = []
var political := false
var selected = null  # выбранная община: её плашка обведена


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Разложить плашки entries (без "rect") в обход мест avoid (Rect2 экрана); political — режим карты.
func layout(entries: Array, avoid: Array, p_political: bool) -> void:
	political = p_political
	shown = arrange(entries, avoid, political)
	queue_redraw()


## Раскладка: по убыванию "rank"; плашка, задевающая avoid или уже поставленную, не показывается.
static func arrange(entries: Array, avoid: Array, pol: bool) -> Array:
	var list := entries.duplicate()
	list.sort_custom(func(a, b): return a.rank > b.rank)
	var taken: Array = avoid.duplicate()
	var out: Array = []
	for e in list:
		var r := plate_rect(e, pol)
		var free := true
		for t in taken:
			if (t as Rect2).grow(GAP).intersects(r):
				free = false
				break
		if not free:
			continue
		e["rect"] = r
		taken.append(r)
		out.append(e)
	return out


## Место плашки на экране.
static func plate_rect(e: Dictionary, pol: bool) -> Rect2:
	var text: String = e.name
	var tw := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x if text != "" else 0.0
	var fh := FONT.get_height(FONT_SIZE)
	if pol:
		var g: Vector2 = e.ground
		var icon := Rect2(g - Vector2(9, 9), Vector2(18, 18))
		if text == "":
			return icon
		return icon.merge(Rect2(g.x - tw * 0.5, g.y + MARK_NAME_BELOW, tw, fh))
	var lead := ICON_W if int(e.capital) > 0 else FLAG + 5.0
	var size := Vector2(lead + tw, fh) + PAD * 2.0
	var top: Vector2 = e.top
	return Rect2(top - Vector2(size.x * 0.5, size.y), size)


## Община, чья плашка под точкой экрана, или null.
func hit(pos: Vector2):
	for i in range(shown.size() - 1, -1, -1):
		if (shown[i].rect as Rect2).grow(2.0).has_point(pos):
			return shown[i].community
	return null


func _draw() -> void:
	for i in range(shown.size() - 1, -1, -1):  # важные — последними, поверх
		var e: Dictionary = shown[i]
		if political:
			_draw_mark(e)
		else:
			_draw_plate(e)


func _draw_plate(e: Dictionary) -> void:
	var r: Rect2 = e.rect
	var col: Color = e.color
	var g: Vector2 = e.ground
	draw_line(Vector2(r.get_center().x, r.end.y), g, STEM, 1.2, true)
	var plate := Color(col.darkened(PLATE_DARKEN), PLATE_ALPHA)
	draw_rect(Rect2(r.position + Vector2(1, 2), r.size), Color(0, 0, 0, 0.25))
	draw_rect(r, plate)
	draw_rect(r, col.darkened(0.6), false, 1.0)
	if e.community == selected and selected != null:
		draw_rect(r.grow(1.5), SELECT_RING, false, 2.0)
	var x := r.position.x + PAD.x
	var mid := r.position.y + r.size.y * 0.5
	if int(e.capital) > 0:
		draw_set_transform(Vector2(x + ICON_W * 0.45, mid), 0.0, Vector2(0.95, 0.95))
		MapMarks.draw_capital(self, col, MapMarks.Capital.STATE if int(e.capital) == 2 else MapMarks.Capital.CHIEFDOM)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		x += ICON_W
	else:
		draw_rect(Rect2(x, mid - FLAG * 0.5, FLAG, FLAG), FLAG_COLOR)
		draw_rect(Rect2(x, mid - FLAG * 0.5, FLAG, FLAG), col.darkened(0.5), false, 1.0)
		x += FLAG + 5.0
	var base := Vector2(x, mid + FONT.get_ascent(FONT_SIZE) * 0.5 - 2.0)
	draw_string(FONT, base, e.name, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT)


func _draw_mark(e: Dictionary) -> void:
	var g: Vector2 = e.ground
	draw_set_transform(g, 0.0, Vector2.ONE)
	if int(e.capital) > 0:
		MapMarks.draw_capital(
			self, e.color, MapMarks.Capital.STATE if int(e.capital) == 2 else MapMarks.Capital.CHIEFDOM
		)
	else:
		MapMarks.draw_settlement(self, int(e.tier))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var text: String = e.name
	if text == "":
		return
	var tw := FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var base := Vector2(g.x - tw * 0.5, g.y + MARK_NAME_BELOW + FONT.get_ascent(FONT_SIZE))
	draw_string_outline(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, OUTLINE_PX, Color(PAPER, 0.85))
	draw_string(FONT, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, INK)

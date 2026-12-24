extends PanelContainer
## Лента важных событий сбоку карты (#190): пергамент справа под переключателем карты. Шапка — «События»
## (свернуть / развернуть, клавиша E), кнопка «Списки» (окно государств, поселений, народов, клавиша O)
## и флажок «Пауза на событиях». Строка — значок, год и что случилось; клик — камера летит к месту.
## Только интерфейс: события отбирает scripts/view/event_feed.gd, перелёт и паузу делает карта (world_view.gd).

## Нажато событие ленты.
signal event_pressed(e: Dictionary)
## Нажата кнопка «Списки».
signal lists_pressed
## Включена или выключена «пауза на важных событиях».
signal pause_toggled(on: bool)

const CardKit = preload("res://scripts/view/ui/card_kit.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")

const WIDTH := 330.0
const ROWS_MAX_HEIGHT := 260.0  # список событий не выше стольких пикселей (дальше — прокрутка)
const ROWS_MIN_HEIGHT := 60.0  # меньше места на экране — список прячется, остаётся шапка
const ROWS_SHOWN := 30  # строк в ленте (остальное — в летописях карточек)
const ICON_PX := 18.0
const EMPTY_TEXT := "Пока ничего важного: государства, эпохи и катаклизмы появятся здесь."
const HOVER := Color(0.55, 0.42, 0.25, 0.16)  # подложка строки под мышью (бурые чернила, прозрачно)
const PAUSE_TIP := (
	"Ставить время на паузу, когда основано или распалось государство, сменился правитель" + " или началась новая эпоха"
)
const TITLE_TIP := "Свернуть или развернуть ленту (E)"
const LISTS_TIP := "Списки государств, поселений и народов (O)"

var title_button: Button
var lists_button: Button
var pause_check: CheckBox
var scroll: ScrollContainer
var rows: VBoxContainer
var collapsed := false
## Свёрнута картой на время (вблизи с открытой карточкой лента закрывала бы поселение); выбор игрока (collapsed)
## не меняется.
var auto_collapsed := false
var row_count := 0  # строк событий сейчас в ленте (для тестов)
var _shown_key := []  # какие события показаны (чтобы не перестраивать строки каждый кадр)
var _max_height := ROWS_MAX_HEIGHT


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = WIDTH
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	box.add_child(head)
	title_button = Button.new()
	title_button.text = "События"
	title_button.tooltip_text = TITLE_TIP
	title_button.focus_mode = Control.FOCUS_NONE
	title_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_button.pressed.connect(func(): set_collapsed(not is_folded()))
	head.add_child(title_button)
	lists_button = Button.new()
	lists_button.text = "Списки"
	lists_button.tooltip_text = LISTS_TIP
	lists_button.focus_mode = Control.FOCUS_NONE
	lists_button.pressed.connect(func(): lists_pressed.emit())
	head.add_child(lists_button)
	pause_check = CheckBox.new()
	pause_check.text = "Пауза на событиях"
	pause_check.tooltip_text = PAUSE_TIP
	pause_check.focus_mode = Control.FOCUS_NONE
	pause_check.toggled.connect(func(on: bool): pause_toggled.emit(on))
	box.add_child(pause_check)
	scroll = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 4)
	scroll.add_child(rows)
	set_events([])


## Показать события (новые первыми). Строки перестраиваются, только если список изменился.
func set_events(items: Array) -> void:
	var key: Array = []
	for k in mini(items.size(), ROWS_SHOWN):
		key.append(items[k].get("year", 0))
		key.append(items[k].get("kind", ""))
		key.append(items[k].get("community", 0))
	if key == _shown_key and rows.get_child_count() > 0:
		return
	_shown_key = key
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	row_count = 0
	if items.is_empty():
		rows.add_child(CardKit.label(EMPTY_TEXT, "ChronicleText", true))
	for k in mini(items.size(), ROWS_SHOWN):
		rows.add_child(_row(items[k]))
		row_count += 1
	scroll.scroll_vertical = 0
	_fit()


## Свернуть ленту до шапки (клавиша E) или развернуть.
func set_collapsed(v: bool) -> void:
	collapsed = v
	_apply_collapse()


## Свернуть ленту на время (карта: вблизи с открытой карточкой) или вернуть как было.
func set_auto_collapsed(v: bool) -> void:
	if v == auto_collapsed:
		return
	auto_collapsed = v
	_apply_collapse()


## Свёрнута ли лента сейчас (игроком или картой).
func is_folded() -> bool:
	return collapsed or auto_collapsed


func _apply_collapse() -> void:
	pause_check.visible = not is_folded()
	scroll.visible = not is_folded() and _max_height >= ROWS_MIN_HEIGHT
	reset_size()


## Сколько места по высоте у ленты на экране (вместе с шапкой): список событий ужимается под него.
func set_max_height(h: float) -> void:
	_max_height = h - _head_height()
	_fit()
	# Шапка и поля пергамента оценены заранее: если панель всё же выше места — ужать список на разницу.
	var over := get_combined_minimum_size().y - h
	if over > 0.0 and scroll.visible:
		_max_height -= over
		_fit()


func _fit() -> void:
	var want := minf(rows.get_combined_minimum_size().y, ROWS_MAX_HEIGHT)
	scroll.custom_minimum_size.y = clampf(want, 0.0, maxf(_max_height, 0.0))
	scroll.visible = not is_folded() and _max_height >= ROWS_MIN_HEIGHT
	reset_size()


func _head_height() -> float:
	var h := title_button.get_combined_minimum_size().y + 16.0  # шапка и поля пергамента
	if pause_check.visible:
		h += pause_check.get_combined_minimum_size().y + 6.0
	return h


## Строка события: значок, год киноварью и текст; вся строка — кнопка (клик — к месту события).
func _row(e: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	row.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	row.tooltip_text = "Показать на карте"
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 6)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(line)
	var ic := CardKit.icon(CardKit.event_icon_path(e), ICON_PX)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", -2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(col)
	var date := CardKit.label("Год %d" % e["year"], "ChronicleDate")
	date.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(date)
	var text := CardKit.label(CardKit.capitalized(Chronicle.what(e)), "ChronicleText", true)
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(text)
	row.gui_input.connect(_on_row_input.bind(e))
	row.mouse_entered.connect(func(): row.add_theme_stylebox_override("panel", _hover_box()))
	row.mouse_exited.connect(func(): row.add_theme_stylebox_override("panel", StyleBoxEmpty.new()))
	return row


func _on_row_input(event: InputEvent, e: Dictionary) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if is_inside_tree():
			accept_event()  # клик по строке не проходит на карту (не снимает выбор)
		event_pressed.emit(e)


static func _hover_box() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = HOVER
	b.set_corner_radius_all(4)
	return b

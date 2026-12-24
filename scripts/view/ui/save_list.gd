extends PanelContainer
## Список сохранений (#188): в главном меню («Загрузить») и в игре (кнопка «Загрузить»). Строка на сохранение —
## название слота, дата мира, seed, размер, когда сохранено; кнопки «Загрузить» и «Удалить».
## Сохранение другой версии формата показано с пояснением, загрузить его нельзя. Только интерфейс:
## файлы читает и удаляет save_slots.gd, мир грузит main.gd по сигналу load_requested.

## Выбрано сохранение: path — файл в папке сохранений.
signal load_requested(path: String)
## Нажата «Назад» / «Закрыть».
signal closed

const SaveSlots = preload("res://scripts/view/save_slots.gd")
const THEME := preload("res://assets/ui/observer_theme.tres")

const LIST_WIDTH := 560.0
const LIST_HEIGHT := 320.0
const EMPTY_TEXT := "Сохранений пока нет. В игре: F5 — быстрое сохранение, кнопка «Сохранить» — новое."
const LOADING_TEXT := "Загружаем мир…"
const CONFIRM_DELETE := "Точно удалить?"

var dir := SaveSlots.DIR
var rows: VBoxContainer
var status_label: Label
var close_button: Button
var load_buttons: Array[Button] = []  # кнопки «Загрузить» по строкам (для тестов и кадров)


func _init(close_text := "Назад") -> void:
	theme = THEME  # поверх карты список не внутри HUD — тема своя
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(LIST_WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.theme_type_variation = "CardTitle"
	title.text = "Сохранения"
	box.add_child(title)
	box.add_child(HSeparator.new())
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	rows = VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 8)
	scroll.add_child(rows)
	status_label = Label.new()
	status_label.theme_type_variation = "Caption"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(status_label)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(actions)
	close_button = Button.new()
	close_button.text = close_text
	close_button.pressed.connect(func() -> void: closed.emit())
	actions.add_child(close_button)


## Перечитать папку сохранений и показать список.
func refresh() -> void:
	for c in rows.get_children():
		rows.remove_child(c)
		c.queue_free()
	load_buttons.clear()
	status_label.text = ""
	var saves := SaveSlots.list(dir)
	if saves.is_empty():
		rows.add_child(_text(EMPTY_TEXT, "Caption"))
		return
	for meta in saves:
		rows.add_child(_row(meta))


## Показать сообщение (ошибка загрузки и т.п.).
func show_status(text: String) -> void:
	status_label.text = text


func _row(meta: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 0)
	info.add_child(_text(SaveSlots.slot_title(meta["slot"]), "FactKey"))
	info.add_child(_text(SaveSlots.describe(meta), "Caption"))
	row.add_child(info)
	var load_button := Button.new()
	load_button.text = "Загрузить"
	load_button.disabled = meta.has("error")
	load_button.pressed.connect(_on_load.bind(meta["path"]))
	row.add_child(load_button)
	load_buttons.append(load_button)
	var delete_button := Button.new()
	delete_button.text = "Удалить"
	delete_button.tooltip_text = "Удалить это сохранение"
	delete_button.pressed.connect(_on_delete.bind(meta["path"], delete_button))
	row.add_child(delete_button)
	return row


func _on_load(path: String) -> void:
	status_label.text = LOADING_TEXT
	load_requested.emit(path)


## Удаление — со второго нажатия: первое спрашивает «Точно удалить?».
func _on_delete(path: String, button: Button) -> void:
	if button.text != CONFIRM_DELETE:
		button.text = CONFIRM_DELETE
		return
	SaveSlots.delete(path)
	refresh()


static func _text(text: String, variation: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

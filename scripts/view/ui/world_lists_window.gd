extends PanelContainer
## Окно «Списки» (#190): государства, поселения и народы на вкладках; сортировка по численности, возрасту,
## эпохе и названию; поиск по названию. Клик по названию — камера летит к месту (карта закрывает окно).
## Только интерфейс: строки считает scripts/view/world_lists.gd.

## Нажата строка списка (row — строка WorldLists.rows).
signal row_pressed(row: Dictionary)
signal closed

const THEME := preload("res://assets/ui/observer_theme.tres")
const WorldLists = preload("res://scripts/view/world_lists.gd")
const CardKit = preload("res://scripts/view/ui/card_kit.gd")

const WIDTH := 760.0
const LIST_HEIGHT := 380.0
const ROWS_SHOWN := 200  # строк в списке не больше (дальше — «и ещё N», уточните поиском)
const NAME_WIDTH := 170.0
const NUM_WIDTH := 70.0
const ERA_WIDTH := 150.0
const INFO_WIDTH := 200.0
const EMPTY_TEXT := ["Государств пока нет.", "Поселений пока нет.", "Народов нет."]
const NOT_FOUND := "Ничего не нашлось."
const HEADERS := ["Название", "Людей", "Лет", "Эпоха", ""]
const INFO_HEADERS := ["Вид, столица", "Род, государство", "Языковая семья"]

var world
var tab := WorldLists.STATES
var sort := WorldLists.SORT_POP
var query := ""
var tabs: TabBar
var search: LineEdit
var sort_buttons: Array[Button] = []
var grid: GridContainer
var status_label: Label
var close_button: Button
var row_buttons: Array[LinkButton] = []  # кнопки-названия по строкам (для тестов и кадров)
var shown_rows: Array = []  # строки, показанные сейчас


func _init() -> void:
	theme = THEME  # поверх карты окно не внутри HUD — тема своя
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var title := Label.new()
	title.theme_type_variation = "CardTitle"
	title.text = "Списки мира"
	box.add_child(title)
	tabs = TabBar.new()
	for t in WorldLists.TAB_TITLES:
		tabs.add_tab(t)
	tabs.focus_mode = Control.FOCUS_NONE
	tabs.tab_changed.connect(set_tab)
	box.add_child(tabs)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	box.add_child(bar)
	search = LineEdit.new()
	search.placeholder_text = "Поиск по названию"
	search.clear_button_enabled = true
	search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search.text_changed.connect(set_query)
	bar.add_child(search)
	var sort_label := Label.new()
	sort_label.theme_type_variation = "Caption"
	sort_label.text = "Сортировка:"
	bar.add_child(sort_label)
	var group := ButtonGroup.new()
	for k in WorldLists.SORT_TITLES.size():
		var b := Button.new()
		b.text = WorldLists.SORT_TITLES[k]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = k == sort
		b.pressed.connect(set_sort.bind(k))
		bar.add_child(b)
		sort_buttons.append(b)
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	box.add_child(inset)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, LIST_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inset.add_child(scroll)
	grid = GridContainer.new()
	grid.columns = HEADERS.size()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 4)
	scroll.add_child(grid)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	status_label = Label.new()
	status_label.theme_type_variation = "Caption"
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(status_label)
	close_button = Button.new()
	close_button.text = "Закрыть"
	close_button.pressed.connect(func() -> void: closed.emit())
	actions.add_child(close_button)


## Показать списки мира w (перечитать строки).
func show_world(w) -> void:
	world = w
	refresh()


func set_tab(t: int) -> void:
	tab = t
	if tabs.current_tab != t:
		tabs.set_current_tab(t)
	refresh()


func set_sort(s: int) -> void:
	sort = s
	sort_buttons[s].set_pressed_no_signal(true)
	refresh()


func set_query(q: String) -> void:
	query = q
	if search.text != q:
		search.text = q
	refresh()


## Перестроить строки по вкладке, сортировке и поиску.
func refresh() -> void:
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	row_buttons.clear()
	shown_rows.clear()
	if world == null:
		return
	var list: Array = WorldLists.rows(world, tab, sort, query)
	for k in HEADERS.size():
		grid.add_child(_cell(HEADERS[k] if k < HEADERS.size() - 1 else INFO_HEADERS[tab], "FactKey", k))
	for k in mini(list.size(), ROWS_SHOWN):
		_add_row(list[k])
	if list.is_empty():
		status_label.text = NOT_FOUND if query.strip_edges() != "" else EMPTY_TEXT[tab]
	elif list.size() > ROWS_SHOWN:
		status_label.text = "Показано %d из %d — уточните поиском." % [ROWS_SHOWN, list.size()]
	else:
		status_label.text = "Всего: %d" % list.size()


func _add_row(r: Dictionary) -> void:
	shown_rows.append(r)
	# Название — ссылка киноварью, как имя государства в карточке поселения.
	var b := CardKit.link(r["name"])
	b.custom_minimum_size.x = NAME_WIDTH
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.tooltip_text = "Показать на карте"
	b.pressed.connect(func(): row_pressed.emit(r))
	grid.add_child(b)
	row_buttons.append(b)
	grid.add_child(_cell(str(r["pop"]), "FactValue", 1))
	grid.add_child(_cell(str(r["age"]), "FactValue", 2))
	grid.add_child(_cell(r["era_title"], "FactValue", 3))
	grid.add_child(_cell(r["info"], "Caption", 4))


static func _cell(text: String, variation: String, col: int) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	match col:
		0:
			l.custom_minimum_size.x = NAME_WIDTH
		1, 2:
			l.custom_minimum_size.x = NUM_WIDTH
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		3:
			l.custom_minimum_size.x = ERA_WIDTH
		_:
			l.custom_minimum_size.x = INFO_WIDTH
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

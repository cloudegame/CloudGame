extends Control
## Главное меню (#187): «Новый мир», «Загрузить», «Настройки», «Выход» и страница создания мира —
## seed (случайный по кнопке), число континентов, размер мира, «Скопировать seed», чтобы поделиться.
## Только интерфейс: параметры мира собирает new_world_setup.gd, мир создаёт main.gd по сигналу new_world.

## Игрок нажал «Создать мир»: params — словарь для GameWorld (seed, continents, width, height).
signal new_world(params: Dictionary)
## Нажата «Выход».
signal quit_requested
## Выбрано сохранение в списке «Загрузить» (#188): path — файл сохранения.
signal load_world(path: String)
## «Проверить производительность» в настройках (#233): открыть мир для теста и пролететь по нему.
signal perf_test_requested

const THEME := preload("res://assets/ui/observer_theme.tres")
const Setup = preload("res://scripts/view/ui/new_world_setup.gd")
const Settings = preload("res://scripts/view/settings.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const KeysWindow = preload("res://scripts/view/ui/keys_window.gd")
const SaveList = preload("res://scripts/view/ui/save_list.gd")
const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")

const COLOR_BACKGROUND := Color("0b1d33")  # как море за картой мира
const COLOR_GRID := Color(0.81, 0.9, 1.0, 0.07)  # градусная сетка старой карты на фоне
const COLOR_EQUATOR := Color(1.0, 0.85, 0.55, 0.12)
const GRID_STEP := 60.0  # шаг сетки фона, пикселей
const MENU_WIDTH := 300.0  # ширина столбца кнопок главного меню
const FORM_WIDTH := 460.0  # ширина листа «Новый мир»
## Название игры (#232, решение владельца 25.12): «Thousand Ages», в меню — вариант B «Атлас»:
## крупные заглавные с разрядкой.
const GAME_TITLE := "THOUSAND AGES"
const TITLE_SIZE := 52
const TITLE_SPACING := 12  # разрядка букв названия, пикселей
const COPIED_TEXT := "Скопировано: %s"
const LOAD_TIP := "Продолжить сохранённый мир"
const SETTINGS_TIP := "Звук, экран, клавиши, отчёт об ошибке"

var main_page: Control
var new_page: Control
var load_page: Control
var save_list: SaveList  # список сохранений на странице «Загрузить» (#188)
var settings_page: Control
var keys_page: Control
var settings_panel: SettingsPanel  # страница «Настройки» (#189)
var seed_edit: LineEdit
var continents_option: OptionButton
var size_option: OptionButton
var status_label: Label
var create_button: Button
var load_button: Button
var settings_button: Button
var rng := RandomNumberGenerator.new()  # только для кнопки «Случайный»; симуляцию не трогает


func _init() -> void:
	theme = THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	rng.randomize()
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)
	column.add_child(_build_title())
	main_page = _build_main_page()
	column.add_child(main_page)
	new_page = _build_new_page()
	column.add_child(new_page)
	load_page = _build_load_page()
	column.add_child(load_page)
	settings_page = _build_settings_page()
	column.add_child(settings_page)
	keys_page = _build_keys_page()
	column.add_child(keys_page)
	show_page("main")


## Показать страницу: "main" — кнопки меню, "new" — создание мира, "load" — список сохранений,
## "settings" — настройки, "keys" — клавиши.
func show_page(page: String) -> void:
	main_page.visible = page == "main"
	new_page.visible = page == "new"
	load_page.visible = page == "load"
	settings_page.visible = page == "settings"
	keys_page.visible = page == "keys"
	if page == "load":
		save_list.refresh()
	if page == "new":
		if seed_edit.text.strip_edges().is_empty():
			seed_edit.text = str(Setup.random_seed(rng))
		status_label.text = ""
		if is_inside_tree():
			seed_edit.grab_focus.call_deferred()


## Параметры мира по тому, что сейчас в полях. Пустой seed — случайный (и он же встаёт в поле).
func current_params() -> Dictionary:
	var seed_value := Setup.parse_seed(seed_edit.text)
	if seed_value < 0:
		seed_value = Setup.random_seed(rng)
		seed_edit.text = str(seed_value)
	return Setup.params(seed_value, continents_option.get_selected_id(), size_option.selected)


func _draw() -> void:
	# Фон — тёмное море со слабой градусной сеткой, как на старой карте; экватор чуть теплее.
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_BACKGROUND)
	var mid := size * 0.5
	var x := fposmod(mid.x, GRID_STEP)
	while x < size.x:
		draw_line(Vector2(x, 0), Vector2(x, size.y), COLOR_GRID, 1.0)
		x += GRID_STEP
	var y := fposmod(mid.y, GRID_STEP)
	while y < size.y:
		draw_line(Vector2(0, y), Vector2(size.x, y), COLOR_GRID, 1.0)
		y += GRID_STEP
	draw_line(Vector2(0, mid.y), Vector2(size.x, mid.y), COLOR_EQUATOR, 2.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _build_title() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var title := Label.new()
	title.theme_type_variation = "DateLabel"
	title.text = GAME_TITLE
	title.add_theme_font_size_override("font_size", TITLE_SIZE)
	var spaced := FontVariation.new()
	spaced.base_font = UiTheme.font(false, UiTheme.WEIGHT_SEMIBOLD)
	spaced.spacing_glyph = TITLE_SPACING
	title.add_theme_font_override("font", spaced)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := Label.new()
	sub.theme_type_variation = "WoodLabel"
	sub.text = "Мир живёт сам — вы наблюдаете"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.modulate = Color(1, 1, 1, 0.8)
	box.add_child(sub)
	return box


func _build_main_page() -> Control:
	var wrap := CenterContainer.new()
	var panel := PanelContainer.new()
	panel.theme_type_variation = "WoodPanel"
	wrap.add_child(panel)
	var list := VBoxContainer.new()
	list.custom_minimum_size = Vector2(MENU_WIDTH, 0)
	list.add_theme_constant_override("separation", 10)
	panel.add_child(list)
	var new_button := _menu_button(list, "Новый мир", "")
	new_button.pressed.connect(show_page.bind("new"))
	load_button = _menu_button(list, "Загрузить", LOAD_TIP)
	load_button.pressed.connect(show_page.bind("load"))
	settings_button = _menu_button(list, "Настройки", SETTINGS_TIP)
	settings_button.pressed.connect(show_page.bind("settings"))
	var quit_button := _menu_button(list, "Выход", "")
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	return wrap


func _menu_button(parent: Control, text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(0, 44)
	parent.add_child(b)
	return b


func _build_new_page() -> Control:
	var wrap := CenterContainer.new()
	var panel := PanelContainer.new()
	wrap.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(FORM_WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.theme_type_variation = "CardTitle"
	title.text = "Новый мир"
	box.add_child(title)
	var hint := Label.new()
	hint.theme_type_variation = "CardSubtitle"
	hint.text = "Один и тот же seed — один и тот же мир. Можно ввести число или слово."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	box.add_child(HSeparator.new())

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)

	grid.add_child(_key("Seed"))
	var seed_row := HBoxContainer.new()
	seed_row.add_theme_constant_override("separation", 6)
	seed_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(seed_row)
	seed_edit = LineEdit.new()
	seed_edit.placeholder_text = "число или слово"
	seed_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seed_edit.tooltip_text = "Вставьте сюда строку «поделиться» от друга — подставятся и континенты, и размер"
	seed_edit.text_submitted.connect(func(_t: String) -> void: _create())
	seed_edit.text_changed.connect(_on_seed_changed)
	seed_row.add_child(seed_edit)
	var random_button := Button.new()
	random_button.text = "Случайный"
	random_button.tooltip_text = "Новый случайный seed"
	random_button.pressed.connect(_randomize_seed)
	seed_row.add_child(random_button)

	grid.add_child(_key("Континентов"))
	continents_option = OptionButton.new()
	for n in range(Setup.CONTINENTS_MIN, Setup.CONTINENTS_MAX + 1):
		continents_option.add_item(Setup.continents_text(n), n)
	continents_option.selected = continents_option.get_item_index(Setup.DEFAULT_CONTINENTS)
	continents_option.tooltip_text = "Один большой материк с островами или несколько материков"
	grid.add_child(continents_option)

	grid.add_child(_key("Размер мира"))
	size_option = OptionButton.new()
	for s in Setup.SIZES:
		size_option.add_item("%s — %d×%d" % [s[0], s[1], s[2]])
	size_option.selected = Setup.DEFAULT_SIZE
	size_option.tooltip_text = "Большой мир живёт медленнее: в нём больше зверей, людей и государств"
	grid.add_child(size_option)

	box.add_child(HSeparator.new())
	var share_row := HBoxContainer.new()
	share_row.add_theme_constant_override("separation", 8)
	box.add_child(share_row)
	var copy_button := Button.new()
	copy_button.text = "Скопировать seed"
	copy_button.tooltip_text = "Скопировать строку с seed, континентами и размером, чтобы поделиться миром"
	copy_button.pressed.connect(_copy_seed)
	share_row.add_child(copy_button)
	status_label = Label.new()
	status_label.theme_type_variation = "Caption"
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	share_row.add_child(status_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(actions)
	var back := Button.new()
	back.text = "Назад"
	back.pressed.connect(show_page.bind("main"))
	actions.add_child(back)
	create_button = Button.new()
	create_button.text = "Создать мир"
	create_button.custom_minimum_size = Vector2(160, 0)
	create_button.pressed.connect(_create)
	actions.add_child(create_button)
	return wrap


func _build_load_page() -> Control:
	var wrap := CenterContainer.new()
	save_list = SaveList.new()
	save_list.closed.connect(show_page.bind("main"))
	save_list.load_requested.connect(func(path: String) -> void: load_world.emit(path))
	wrap.add_child(save_list)
	return wrap


## Мир из сохранения не загрузился: показать причину в списке.
func show_load_error(text: String) -> void:
	show_page("load")
	save_list.show_status(text)


func _build_settings_page() -> Control:
	var wrap := CenterContainer.new()
	settings_panel = SettingsPanel.new(Settings.current())
	settings_panel.closed.connect(show_page.bind("main"))
	settings_panel.keys_requested.connect(show_page.bind("keys"))
	settings_panel.perf_test_requested.connect(_on_perf_test)
	wrap.add_child(settings_panel)
	return wrap


func _build_keys_page() -> Control:
	var wrap := CenterContainer.new()
	var keys := KeysWindow.new()
	keys.closed.connect(show_page.bind("settings"))
	wrap.add_child(keys)
	return wrap


func _key(text: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "FactKey"
	l.text = text
	return l


func _randomize_seed() -> void:
	seed_edit.text = str(Setup.random_seed(rng))
	status_label.text = ""


## В поле вставили строку «поделиться» — разложить её по полям.
func _on_seed_changed(text: String) -> void:
	var shared := Setup.parse_share(text)
	if shared.is_empty():
		return
	seed_edit.text = str(shared["seed"])
	seed_edit.caret_column = seed_edit.text.length()
	if shared.has("continents"):
		continents_option.selected = continents_option.get_item_index(shared["continents"])
	if shared.has("size"):
		size_option.selected = shared["size"]
	status_label.text = "Подставлены seed, континенты и размер из строки"


func _copy_seed() -> void:
	var text := Setup.share_text(current_params())
	DisplayServer.clipboard_set(text)
	status_label.text = COPIED_TEXT % text


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and not main_page.visible:
		show_page("settings" if keys_page.visible else "main")
		get_viewport().set_input_as_handled()


func _create() -> void:
	var p := current_params()
	create_button.disabled = true
	status_label.text = "Создаём мир…"
	new_world.emit(p)


func _on_perf_test() -> void:
	settings_panel.perf_button.disabled = true
	settings_panel.report_status.text = "Готовим мир для проверки…"
	perf_test_requested.emit()

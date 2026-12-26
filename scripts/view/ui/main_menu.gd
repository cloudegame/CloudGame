extends Control
## Главное меню (#187, новый стиль — #226, вариант B «Атлас», docs/ui-style.md): текст прямо на живом мире.
## Слева — «THOUSAND AGES», линия латуни, курсивная строка; «Новый мир» крупнее остальных, под волосяной линией —
## «Продолжить» (последнее сохранение), «Загрузить», «Настройки», «Выход». Справа внизу — подпись места, как на
## листе атласа (место · народ · seed · годы истории) и строка события: их даёт фильм на фоне (menu_film.gd).
## «Новый мир», сохранения, настройки и клавиши открываются листом бумаги справа; меню остаётся слева, бледнее.
## Лист «Новый мир»: превью карты по seed (считается в потоке), поле seed, материки и размер — переключатели
## текстом, «поделиться seed», «Создать мир». Всё работает мышью и клавиатурой (стрелки, Tab, Enter, Esc).
## Только интерфейс: параметры мира собирает new_world_setup.gd, мир создаёт main.gd по сигналу new_world.

## Игрок нажал «Создать мир»: params — словарь для GameWorld (seed, continents, width, height).
signal new_world(params: Dictionary)
## Нажата «Выход».
signal quit_requested
## Выбрано сохранение в списке «Загрузить» или «Продолжить» (#188): path — файл сохранения.
signal load_world(path: String)
## «Проверить производительность» в настройках (#233): открыть мир для теста и пролететь по нему.
signal perf_test_requested

const THEME := preload("res://assets/ui/observer_theme.tres")
const Setup = preload("res://scripts/view/ui/new_world_setup.gd")
const Settings = preload("res://scripts/view/settings.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const KeysWindow = preload("res://scripts/view/ui/keys_window.gd")
const SaveList = preload("res://scripts/view/ui/save_list.gd")
const SaveSlots = preload("res://scripts/view/save_slots.gd")
const Style = preload("res://scripts/view/ui/menu_style.gd")
const Mock = preload("res://scripts/view/ui/menu_mockups.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")
const UiSounds = preload("res://scripts/view/audio/ui_sounds.gd")

## Название игры (#232, решение владельца 25.12): «Thousand Ages», вариант B — заглавные с разрядкой.
const GAME_TITLE := "THOUSAND AGES"
const SUBTITLE := "летопись мира, который живёт сам"
const COPIED_TEXT := "Скопировано: %s"
const CONTINUE_TIP := "Последнее сохранение: %s"
const NO_SAVES_TIP := "Сохранений пока нет"
## Движения (docs/ui-style.md): появление меню, смена страниц, подпись места.
const FADE_MENU := 0.6
const FADE_PAGE := 0.28
const FADE_CAPTION := 0.8
const DIM_UNDER_SHEET := 0.55  # меню слева, пока открыт лист
const PREVIEW_DELAY := 0.35  # превью карты строится через столько секунд после последней правки seed
const SHEET_TOP := 0.07  # лист: отступ сверху (доля высоты), высота листа «Новый мир»
const SHEET_HEIGHT := 0.86
const SHEET_RIGHT := 0.05  # отступ листа от правого края (доля ширины)
const PREVIEW_HEIGHT := 0.24  # превью карты не выше этой доли экрана (лист «Новый мир» помещается в 720 px)
const PLACE_WIDTH := 480.0  # ширина подписи места справа внизу

var main_page: Control  # столбец меню слева (виден всегда; под листом — бледнее)
var new_page: Control
var load_page: Control
var save_list: SaveList  # список сохранений на странице «Загрузить» (#188)
var settings_page: Control
var keys_page: Control
var settings_panel: SettingsPanel  # страница «Настройки» (#189)
var page := "main"
var seed_edit: LineEdit
var continents_toggles: Toggles
var size_toggles: Toggles
var status_label: Label
var create_button: Button
var new_button: Button
var continue_button: Button
var load_button: Button
var settings_button: Button
var quit_button: Button
var preview_rect: TextureRect
var preview_key := ""  # для каких seed и материков построено превью
var instant := false  # без растворений (кадр CI)
var film  # MenuFilm на фоне (main.gd): подпись места и годы истории
var sounds := UiSounds.new()
var continue_path := ""
var rng := RandomNumberGenerator.new()  # только для «другой seed»; симуляцию не трогает
var _title_box: Control
var _place_box: VBoxContainer
var _place_title: Label
var _place_sub: Label
var _place_event: Label
var _version: Label
var _paper := Style.paper_theme()
var _quiet := false  # фокус ставит программа — без звука наведения
var _preview_task := -1
var _preview_wait := -1.0
var _preview_result: Image
var _preview_result_key := ""
var _shown_years := -1
var _shot: Dictionary = {}


func _init() -> void:
	theme = THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rng.randomize()
	add_child(sounds)
	_title_box = _build_title()
	add_child(_title_box)
	main_page = _build_main_page()
	add_child(main_page)
	_build_place()
	new_page = _build_new_page()
	add_child(new_page)
	load_page = _build_load_page()
	add_child(load_page)
	settings_page = _build_settings_page()
	add_child(settings_page)
	keys_page = _build_keys_page()
	add_child(keys_page)
	for sheet in [load_page, settings_page, keys_page]:
		_wire_sounds(sheet)
	refresh_continue()
	show_page("main")


func _ready() -> void:
	_layout()
	_fade_in(self, FADE_MENU)
	_focus(continue_button if not continue_button.disabled else new_button)


## Показать страницу: "main" — только меню, "new" — лист создания мира, "load" — список сохранений,
## "settings" — настройки, "keys" — клавиши.
func show_page(p_page: String) -> void:
	var was := page
	page = p_page
	var sheets := {"new": new_page, "load": load_page, "settings": settings_page, "keys": keys_page}
	for key in sheets:
		sheets[key].visible = key == page
	main_page.modulate.a = 1.0 if page == "main" else DIM_UNDER_SHEET
	_title_box.modulate.a = main_page.modulate.a
	_place_box.visible = page == "main"
	new_button.selected = page == "new"
	load_button.selected = page == "load"
	settings_button.selected = page == "settings" or page == "keys"
	if page == "load":
		save_list.refresh()
	if page == "new":
		if seed_edit.text.strip_edges().is_empty():
			seed_edit.text = str(Setup.random_seed(rng))
		status_label.text = ""
		_schedule_preview(0.0)
	if is_inside_tree():
		_layout()
		if sheets.has(page) and page != was:
			_fade_in(sheets[page], FADE_PAGE)
		match page:
			"new":
				_focus(seed_edit)
			"load":
				_focus(save_list.load_buttons[0] if not save_list.load_buttons.is_empty() else save_list.close_button)
			"settings":
				_focus(settings_panel.close_button)
			"keys":
				pass
			_:
				_focus({"new": new_button, "load": load_button, "settings": settings_button}.get(was, new_button))


## Параметры мира по тому, что сейчас в полях. Пустой seed — случайный (и он же встаёт в поле).
func current_params() -> Dictionary:
	var seed_value := Setup.parse_seed(seed_edit.text)
	if seed_value < 0:
		seed_value = Setup.random_seed(rng)
		seed_edit.text = str(seed_value)
	return Setup.params(seed_value, continents_toggles.value(), size_toggles.selected)


## «Продолжить» — самое свежее сохранение, которое можно загрузить; нет таких — пункт неактивен.
func refresh_continue() -> void:
	continue_path = ""
	var tip := NO_SAVES_TIP
	for meta in SaveSlots.list():
		if not meta.has("error"):
			continue_path = meta["path"]
			tip = CONTINUE_TIP % SaveSlots.describe(meta)
			break
	continue_button.disabled = continue_path == ""
	continue_button.focus_mode = Control.FOCUS_NONE if continue_button.disabled else Control.FOCUS_ALL
	continue_button.mouse_default_cursor_shape = (
		Control.CURSOR_ARROW if continue_button.disabled else Control.CURSOR_POINTING_HAND
	)
	continue_button.tooltip_text = tip


# ---------------------------------------------------------------- раскладка


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and is_inside_tree():
		_layout()


## Раскладка по размеру окна (docs/ui-style.md, «Отступы»): левый край текста — 7,5 % ширины, меню кончается
## на 12 % высоты от низа; лист — 43 % ширины, прижат вправо.
func _layout() -> void:
	var s := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	var x := s.x * Mock.MARGIN_X
	_title_box.position = Vector2(x - 2, s.y * 0.2)
	main_page.size = main_page.get_combined_minimum_size()
	main_page.position = Vector2(
		x - Mock.HOVER_LINE - Mock.HOVER_LINE_GAP, s.y * (1.0 - Mock.MARGIN_BOTTOM) - main_page.size.y
	)
	var pw := s.x * Mock.PANEL_WIDTH
	new_page.custom_minimum_size = Vector2(pw, s.y * SHEET_HEIGHT)
	preview_rect.custom_minimum_size = Vector2(0, minf((pw - Style.SHEET_MARGIN_X * 2) * 0.5, s.y * PREVIEW_HEIGHT))
	for sheet in [new_page, load_page, settings_page, keys_page]:
		sheet.custom_minimum_size.x = pw
		sheet.size = sheet.get_combined_minimum_size()
		# высокий лист (настройки) поднимается, чтобы низ не уходил за край экрана
		var y := minf(s.y * SHEET_TOP, s.y - Mock.GRID * 2 - sheet.size.y)
		sheet.position = Vector2(s.x * (1.0 - SHEET_RIGHT) - sheet.size.x, maxf(Mock.GRID * 2, y))
	var w := PLACE_WIDTH
	_place_box.size = _place_box.get_combined_minimum_size()
	_place_box.position = Vector2(
		s.x * (1.0 - Mock.MARGIN_X * 0.6) - w, s.y * (1.0 - Mock.MARGIN_BOTTOM) - _place_box.size.y
	)
	_version.size = _version.get_combined_minimum_size()
	_version.position = Vector2(x, s.y - Mock.GRID * 5)


# ---------------------------------------------------------------- левая часть: название и пункты


func _build_title() -> Control:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", int(Mock.GRID * 1.5))
	var title := Style.world_label(
		GAME_TITLE,
		Style.font(Mock.FONT_TITLE, Mock.WGHT_TITLE_CAPS, Mock.TRACK_TITLE_CAPS),
		Mock.SIZE_TITLE_CAPS,
		Mock.INK
	)
	box.add_child(title)
	var rule := ColorRect.new()
	rule.color = Color(Mock.ACCENT, 0.7)
	rule.custom_minimum_size = Vector2(Mock.GRID * 5, 1)
	rule.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rule)
	box.add_child(Style.world_label(SUBTITLE, Style.italic_font(), Mock.SIZE_BODY + 1, Mock.INK_DIM))
	return box


func _build_main_page() -> Control:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", Mock.ITEM_GAP)
	new_button = _world_item(list, "Новый мир", Mock.SIZE_ITEM_MAIN)
	new_button.pressed.connect(show_page.bind("new"))
	var sep_wrap := MarginContainer.new()
	sep_wrap.add_theme_constant_override("margin_left", int(Mock.HOVER_LINE + Mock.HOVER_LINE_GAP))
	sep_wrap.add_theme_constant_override("margin_top", int(Mock.GRID * 1.5))
	sep_wrap.add_theme_constant_override("margin_bottom", int(Mock.GRID * 1.5))
	sep_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sep := ColorRect.new()
	sep.color = Color(Mock.INK, 0.22)
	sep.custom_minimum_size = Vector2(Mock.GRID * 22, 1)
	sep.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sep_wrap.add_child(sep)
	list.add_child(sep_wrap)
	var px := Mock.SIZE_ITEM - 4
	continue_button = _world_item(list, "Продолжить", px)
	continue_button.pressed.connect(_continue)
	load_button = _world_item(list, "Загрузить", px)
	load_button.tooltip_text = "Продолжить сохранённый мир"
	load_button.pressed.connect(show_page.bind("load"))
	settings_button = _world_item(list, "Настройки", px)
	settings_button.tooltip_text = "Звук, экран, графика, клавиши, отчёт об ошибке"
	settings_button.pressed.connect(show_page.bind("settings"))
	quit_button = _world_item(list, "Выход", px)
	quit_button.pressed.connect(func() -> void: quit_requested.emit())
	return list


func _world_item(parent: Control, text: String, px: int) -> Style.TextItem:
	var item := Style.TextItem.new(text, Style.text_font(), px, true, false)
	item.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	parent.add_child(item)
	_wire_item(item)
	return item


## Подпись места справа внизу (как на листе атласа) и версия игры слева внизу.
func _build_place() -> void:
	_place_box = VBoxContainer.new()
	_place_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_box.add_theme_constant_override("separation", 2)
	_place_title = Style.world_label("", Style.font(Mock.FONT_ITALIC, 450), Mock.SIZE_BODY + 3, Mock.INK)
	_place_sub = Style.world_label("", Style.caps_font(2), Mock.SIZE_SMALL, Mock.INK_SMALL)
	_place_event = Style.world_label("", Style.italic_font(), Mock.SIZE_BODY - 2, Mock.INK_DIM)
	for l in [_place_title, _place_sub, _place_event]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(PLACE_WIDTH, 0)  # ширина известна заранее: высота строк считается верно
		_place_box.add_child(l)
	_place_event.add_theme_constant_override("line_spacing", -2)
	add_child(_place_box)
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	_version = Style.world_label(("версия " + v) if v != "" else "", Style.caps_font(2), Mock.SIZE_SMALL, Mock.INK_OFF)
	add_child(_version)


## Новый кадр фильма на фоне: место, народ, seed и годы истории, событие — мелким курсивом.
func show_shot(shot: Dictionary) -> void:
	_shot = shot
	_place_title.text = String(shot.get("title", ""))
	_place_event.text = String(shot.get("event", ""))
	_shown_years = -1
	_update_place_sub()
	if is_inside_tree():
		_layout()
		_fade_in(_place_box, FADE_CAPTION)


func _update_place_sub() -> void:
	if film == null or film.world == null:
		_place_sub.text = ""
		return
	var years: int = film.years()
	if years == _shown_years:
		return
	_shown_years = years
	var parts: PackedStringArray = []
	if String(_shot.get("sub", "")) != "":
		parts.append(String(_shot["sub"]).to_lower())
	parts.append("seed %d" % film.seed_value)
	parts.append(years_text(years) + " истории")
	_place_sub.text = " · ".join(parts)


## «1 год», «3 года», «200 лет».
static func years_text(n: int) -> String:
	return InfoTexts.plural(n, "год", "года", "лет")


# ---------------------------------------------------------------- лист «Новый мир»


func _sheet() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.theme = _paper
	panel.visible = false
	return panel


func _build_new_page() -> Control:
	var panel := _sheet()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(Mock.GRID * 1.5))
	panel.add_child(box)
	box.add_child(Style.paper_label("Новый мир", Style.font(Mock.FONT_TITLE, 500, 1), Mock.SIZE_HEADING))
	var hint := Style.paper_label(
		"Один и тот же seed — один и тот же мир. Число или слово.",
		Style.italic_font(),
		Mock.SIZE_BODY - 2,
		Mock.PAPER_INK_DIM
	)
	box.add_child(hint)
	# превью карты — тонкая рамка-«обрез» листа атласа, без скруглений
	preview_rect = TextureRect.new()
	preview_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_rect.custom_minimum_size = Vector2(0, 220)
	box.add_child(preview_rect)
	var neat := ReferenceRect.new()
	neat.border_color = Color(Mock.PAPER_INK, 0.55)
	neat.border_width = 1.0
	neat.editor_only = false
	neat.set_anchors_preset(Control.PRESET_FULL_RECT)
	neat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_rect.add_child(neat)
	preview_rect.resized.connect(_fit_neat.bind(neat))

	seed_edit = LineEdit.new()
	seed_edit.placeholder_text = "число или слово"
	seed_edit.add_theme_font_override("font", Style.font(Mock.FONT_TEXT, 450))
	seed_edit.add_theme_font_size_override("font_size", Mock.SIZE_BODY + 3)
	seed_edit.tooltip_text = "Вставьте сюда строку «поделиться» от друга — подставятся и материки, и размер"
	seed_edit.text_submitted.connect(func(_t: String) -> void: _create())
	seed_edit.text_changed.connect(_on_seed_changed)
	var other := _paper_item("другой", Mock.SIZE_BODY - 1)
	other.tooltip_text = "Новый случайный seed"
	other.pressed.connect(_randomize_seed)
	box.add_child(_field_row("seed", seed_edit, other))

	var conts: Array = []
	var ids: Array = []
	for n in range(Setup.CONTINENTS_MIN, Setup.CONTINENTS_MAX + 1):
		conts.append(str(n))
		ids.append(n)
	continents_toggles = Toggles.new(self, conts, ids, ids.find(Setup.DEFAULT_CONTINENTS), 22)
	continents_toggles.tooltip_text = "Один большой материк с островами или несколько материков"
	continents_toggles.changed.connect(func() -> void: _schedule_preview(PREVIEW_DELAY))
	box.add_child(_field_row("материки", continents_toggles, null))
	var sizes: Array = []
	var size_ids: Array = []
	for i in Setup.SIZES.size():
		sizes.append(Setup.size_word(i))
		size_ids.append(i)
	size_toggles = Toggles.new(self, sizes, size_ids, Setup.DEFAULT_SIZE, Mock.SIZE_BODY)
	size_toggles.tooltip_text = "Большой мир живёт медленнее: в нём больше зверей, людей и государств"
	box.add_child(_field_row("размер", size_toggles, null))

	status_label = Style.paper_label("", Style.italic_font(), Mock.SIZE_BODY - 3, Mock.PAPER_INK_DIM)
	# одна строка: перенос по словам без известной ширины раздувает высоту листа
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.clip_text = true
	box.add_child(status_label)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var rule := ColorRect.new()
	rule.color = Mock.PAPER_RULE
	rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(rule)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", int(Mock.GRID * 3))
	box.add_child(actions)
	var back := _paper_item("Назад", Mock.SIZE_BODY + 2)
	back.pressed.connect(show_page.bind("main"))
	actions.add_child(back)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(fill)
	var share := Style.TextItem.new("поделиться seed", Style.caps_font(1), Mock.SIZE_CAPS, false, true)
	share.tooltip_text = "Скопировать строку с seed, материками и размером, чтобы поделиться миром"
	share.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	share.pressed.connect(_copy_seed)
	_wire_item(share)
	actions.add_child(share)
	create_button = _paper_item("Создать мир", Mock.SIZE_ITEM - 2)
	create_button.pressed.connect(_create)
	actions.add_child(create_button)
	return panel


func _paper_item(text: String, px: int) -> Style.TextItem:
	var item := Style.TextItem.new(text, Style.text_font(), px, false, true)
	_wire_item(item)
	return item


func _field_row(key: String, value: Control, action: Control) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(Mock.GRID * 2))
	var k := Style.paper_label(key, Style.caps_font(Mock.TRACK_CAPS - 1), Mock.SIZE_CAPS, Mock.PAPER_INK_DIM)
	k.custom_minimum_size = Vector2(Mock.GRID * 13, 0)
	k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(k)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	if action != null:
		row.add_child(action)
	return row


## Рамка-обрез — по самой карте, а не по всему месту под неё (карта вписана с сохранением пропорций).
func _fit_neat(neat: ReferenceRect) -> void:
	var tex := preview_rect.texture
	if tex == null:
		neat.position = Vector2.ZERO
		neat.size = preview_rect.size
		return
	var k := minf(preview_rect.size.x / tex.get_width(), preview_rect.size.y / tex.get_height())
	var sz := Vector2(tex.get_width(), tex.get_height()) * k
	neat.position = (preview_rect.size - sz) * 0.5
	neat.size = sz


# ---------------------------------------------------------------- превью карты по seed


## Построить превью через delay секунд (после последней правки), в потоке — меню не замирает.
func _schedule_preview(delay: float) -> void:
	_preview_wait = delay


func _preview_key_now() -> String:
	var s := Setup.parse_seed(seed_edit.text)
	return "%d|%d" % [s, continents_toggles.value()] if s >= 0 else ""


## Для кадра CI и тестов: превью сразу, без потока.
func render_preview_now() -> void:
	var key := _preview_key_now()
	if key == "":
		return
	_set_preview(Mock.preview_image(int(key.get_slice("|", 0)), int(key.get_slice("|", 1))), key)


func _set_preview(img: Image, key: String) -> void:
	preview_key = key
	preview_rect.texture = ImageTexture.create_from_image(img)
	preview_rect.resized.emit()
	if is_inside_tree():
		_fade_in(preview_rect, FADE_PAGE)


func _process(delta: float) -> void:
	_update_place_sub()
	if _preview_task >= 0 and WorkerThreadPool.is_task_completed(_preview_task):
		WorkerThreadPool.wait_for_task_completion(_preview_task)
		_preview_task = -1
		if _preview_result != null and _preview_result_key == _preview_key_now():
			_set_preview(_preview_result, _preview_result_key)
		_preview_result = null
	if _preview_wait >= 0.0 and page == "new":
		_preview_wait -= delta
		if _preview_wait < 0.0 and _preview_task < 0:
			var key := _preview_key_now()
			if key != "" and key != preview_key:
				_preview_result_key = key
				_preview_task = WorkerThreadPool.add_task(_build_preview.bind(key))
			elif key == "":
				_preview_wait = -1.0


func _build_preview(key: String) -> void:
	_preview_result = Mock.preview_image(int(key.get_slice("|", 0)), int(key.get_slice("|", 1)))


func _exit_tree() -> void:
	if _preview_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_preview_task)
		_preview_task = -1


# ---------------------------------------------------------------- листы: сохранения, настройки, клавиши


func _build_load_page() -> Control:
	save_list = SaveList.new()
	save_list.theme = _paper
	save_list.visible = false
	save_list.closed.connect(show_page.bind("main"))
	save_list.load_requested.connect(func(path: String) -> void: load_world.emit(path))
	return save_list


## Мир из сохранения не загрузился: показать причину в списке.
func show_load_error(text: String) -> void:
	show_page("load")
	save_list.show_status(text)


func _build_settings_page() -> Control:
	settings_panel = SettingsPanel.new(Settings.current())
	settings_panel.theme = _paper
	settings_panel.visible = false
	settings_panel.closed.connect(show_page.bind("main"))
	settings_panel.keys_requested.connect(show_page.bind("keys"))
	settings_panel.perf_test_requested.connect(_on_perf_test)
	return settings_panel


func _build_keys_page() -> Control:
	var keys := KeysWindow.new()
	keys.theme = _paper
	keys.visible = false
	keys.closed.connect(show_page.bind("settings"))
	return keys


# ---------------------------------------------------------------- звук и фокус


## Пункт: тихий звук наведения (мышь или клавиатура) и нажатия.
func _wire_item(b: BaseButton) -> void:
	if b.has_meta("menu_sound"):
		return
	b.set_meta("menu_sound", true)
	b.mouse_entered.connect(_hover_sound.bind(b))
	b.focus_entered.connect(_hover_sound.bind(b))
	b.pressed.connect(func() -> void: sounds.play("click"))


func _hover_sound(b: BaseButton) -> void:
	if not _quiet and not b.disabled:
		sounds.play("hover")


## Кнопки окон (сохранения, настройки, клавиши) — те же звуки; кнопки списка сохранений появляются позже.
func _wire_sounds(node: Node) -> void:
	if node is BaseButton:
		_wire_item(node)
	for c in node.get_children():
		_wire_sounds(c)
	if not node.child_entered_tree.is_connected(_on_child_added):
		node.child_entered_tree.connect(_on_child_added)


func _on_child_added(node: Node) -> void:
	_wire_sounds(node)


## Плавное появление (растворение) за t секунд; в кадре CI — сразу.
func _fade_in(node: CanvasItem, t: float) -> void:
	if instant or not is_inside_tree():
		node.modulate.a = 1.0
		return
	node.modulate.a = 0.0
	create_tween().tween_property(node, "modulate:a", 1.0, t)


func _focus(c: Control) -> void:
	if c == null or not is_inside_tree() or not c.is_visible_in_tree():
		return
	_quiet = true
	c.grab_focus()
	_quiet = false


# ---------------------------------------------------------------- действия


func _randomize_seed() -> void:
	seed_edit.text = str(Setup.random_seed(rng))
	status_label.text = ""
	_schedule_preview(0.0)


## В поле вставили строку «поделиться» — разложить её по полям.
func _on_seed_changed(text: String) -> void:
	_schedule_preview(PREVIEW_DELAY)
	var shared := Setup.parse_share(text)
	if shared.is_empty():
		return
	seed_edit.text = str(shared["seed"])
	seed_edit.caret_column = seed_edit.text.length()
	if shared.has("continents"):
		continents_toggles.select_value(shared["continents"])
	if shared.has("size"):
		size_toggles.selected = shared["size"]
	status_label.text = "Подставлены seed, материки и размер из строки"


func _copy_seed() -> void:
	var text := Setup.share_text(current_params())
	DisplayServer.clipboard_set(text)
	status_label.text = COPIED_TEXT % text


func _continue() -> void:
	if continue_path != "":
		load_world.emit(continue_path)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and page != "main":
		show_page("settings" if page == "keys" else "main")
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


## Переключатель текстом на бумаге (материки, размер): выбранное — тёмные чернила и линия под словом.
## Стрелки влево-вправо переходят между вариантами, Enter или пробел — выбрать.
class Toggles:
	extends HBoxContainer

	signal changed

	var items: Array = []
	var ids: Array = []
	var selected := 0:
		set(v):
			selected = clampi(v, 0, items.size() - 1)
			for i in items.size():
				items[i].selected = i == selected

	func _init(menu, labels: Array, p_ids: Array, p_selected: int, px: int) -> void:
		ids = p_ids
		add_theme_constant_override("separation", int(Mock.GRID * 2.5))
		for i in labels.size():
			var item := Style.TextItem.new(labels[i], Style.text_font(), px, false, true)
			item.pressed.connect(_pick.bind(i))
			menu._wire_item(item)
			add_child(item)
			items.append(item)
		selected = p_selected

	func _pick(i: int) -> void:
		var was := selected
		selected = i
		if was != selected:
			changed.emit()

	## Значение выбранного варианта (число материков, номер размера).
	func value() -> int:
		return int(ids[selected])

	func select_value(v: int) -> void:
		var i := ids.find(v)
		if i >= 0:
			_pick(i)

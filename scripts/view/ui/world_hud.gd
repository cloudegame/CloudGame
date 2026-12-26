extends Control
## Интерфейс карты мира в стиле наблюдателя (задача #62, стиль — #33, docs/art-style.md «Интерфейс»):
## деревянная панель времени по центру сверху (дата, пауза, 1×/2×/5×), переключатель «Природа / Политика»
## справа сверху, подсказка по управлению на пергаменте слева снизу, над ней — сведения о мире и клетке
## под мышью (растут вверх, не заходят на верхние панели). Только отображение: читает мир, управляет только TimeControl.

## Нажата кнопка «Природа» (false) или «Политика» (true).
signal map_mode_changed(political: bool)
## Кнопки игры (#188): «Сохранить» (новое сохранение), «Загрузить» (список сохранений), «В меню»;
## «Настройки» (#189) — settings_button, её подключает карта.
signal save_pressed
signal load_pressed
signal menu_pressed
## Кнопка «Перемотать до…» (#191) в панели времени.
signal fast_forward_pressed

const THEME := preload("res://assets/ui/observer_theme.tres")
const MapLegend = preload("res://scripts/view/ui/map_legend.gd")
const EventFeedPanel = preload("res://scripts/view/ui/event_feed_panel.gd")
const ICON_DIR := "res://assets/ui/icons/control/%s.svg"

const MARGIN := 12.0  # отступ панелей от края экрана
const BUTTON_PX := 40.0  # сторона кнопки
const CONTROL_ICON := 24  # иконка на кнопке, пикселей
const DATE_MIN_WIDTH := 190.0  # ширина под дату, чтобы панель не прыгала при смене месяца
const INFO_WIDTH := 470.0  # ширина текста сведений (длинные строки переносятся)
const PANEL_GAP := 6.0  # зазор между пергаментами слева снизу
## Кнопки времени: [иконка, надпись, подсказка]; первая — пауза, дальше скорости TimeControl.SPEEDS.
const TIME_BUTTONS := [
	["pause", "", "Пауза (Пробел)"],
	["speed1", "1×", "1 день в секунду (1)"],
	["speed2", "2×", "2 дня в секунду (2)"],
	["speed5", "5×", "5 дней в секунду (3)"],
]
const SPEED_TEXT := ["1 день в секунду", "2 дня в секунду", "5 дней в секунду"]
const PAUSE_TEXT := "пауза"
const POLITICS_TIP := "Политическая карта: государства, границы, столицы (M)"
const NATURE_TIP := "Природная карта (M)"
const LEGEND_TIP := "Легенда карты: что значат цвета и значки (L)"
const SAVE_TIP := "Новое сохранение (F5 — быстрое сохранение)"
const LOAD_TIP := "Список сохранений (F9 — загрузить быстрое)"
const MENU_TIP := "Выйти в главное меню"
const FAST_FORWARD_TIP := "Перемотать до эпохи или первого государства, затем — сводка (F)"
const NOTICE_SECONDS := 3.0  # сколько секунд видно сообщение («Сохранено…»), потом гаснет
const NOTICE_FADE := 0.6  # секунд на угасание сообщения
const CONTROLS_TIME := (
	"Пробел — пауза, 1/2/3 — скорость, F — перемотка, M — природа/политика, " + "L — легенда, E — события, O — списки."
)
const CONTROLS_TEXT := (
	CONTROLS_TIME + "  Колесо — масштаб, правая кнопка или стрелки — двигать.  F5 — сохранить, F9 — загрузить"
)
## 3D-карта (#217): свои клавиши камеры (поворот, V — назад к 2D); стрелки и F5/F9 — как в 2D, в строку не влезают
const CONTROLS_TEXT_3D := (
	CONTROLS_TIME + "  Колесо — масштаб (у поселения — вблизи), правая кнопка — двигать, Q/R — поворот, V — 2D"
)
## Поселение вблизи (#219): колесо от себя на самом дальнем виде или Esc — обратно к карте.
const CONTROLS_TEXT_CLOSE := (
	CONTROLS_TIME + "  Колесо — ближе/дальше, Esc — к карте, правая кнопка — двигать, средняя или Q/R — поворот"
)

var time  # TimeControl
var date_label: Label
var speed_label: Label
var time_buttons: Array[Button] = []
var fast_forward_panel: PanelContainer  # «Перемотать до…» (#191) — доска под панелью времени
var fast_forward_button: Button
var settings_button: Button  # «Настройки» (#189): карта подключает её сама (world_view.gd)
var charts_button: Button  # «Графики истории» (#192): карта подключает её сама (world_view.gd)
var nature_button: Button
var politics_button: Button
var info_label: Label
var time_panel: PanelContainer
var mode_panel: PanelContainer
var info_panel: PanelContainer
var controls_panel: PanelContainer
var controls_label: Label  # подсказка клавиш внизу (своя для 3D-карты)
var legend_button: Button
var game_panel: PanelContainer  # кнопки игры слева сверху (#188)
## Под кнопками игры — кнопка «Графики» (#192): в верхнем ряду при ширине 1280 места нет.
var tools_panel: PanelContainer
var save_button: Button
var load_button: Button
var menu_button: Button
var notice: PanelContainer  # сообщение под панелью времени: «Сохранено», «Загружено», ошибки
var notice_label: Label
var legend: MapLegend  # легенда карты справа под переключателем (I1), скрыта по умолчанию
var feed: EventFeedPanel  # лента важных событий справа (#190): под переключателем или под легендой
## Сдвиг панелей слева снизу вправо (пикселей): открыта карточка общины — сведения и подсказка встают
## правее неё, а не прячутся под ней краешком.
var left_inset := 0.0
var _notice_tween: Tween


func _init(p_time = null) -> void:
	time = p_time
	theme = THEME
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_time_panel()
	_build_mode_panel()
	_build_info_panel()
	_build_controls_panel()
	_build_game_panel()
	_build_notice()
	legend = MapLegend.new()
	legend.visible = false
	add_child(legend)
	feed = EventFeedPanel.new()
	add_child(feed)
	refresh_time()


func _ready() -> void:
	get_viewport().size_changed.connect(layout)
	layout()


## Расставить панели по краям экрана (после смены размера окна или текста).
func layout() -> void:
	var screen := get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)
	time_panel.reset_size()
	mode_panel.reset_size()
	info_panel.reset_size()
	controls_panel.reset_size()
	legend.reset_size()
	game_panel.reset_size()
	notice.reset_size()
	fast_forward_panel.reset_size()
	game_panel.position = Vector2(MARGIN, MARGIN)
	tools_panel.reset_size()
	tools_panel.position = Vector2(MARGIN, game_panel.position.y + game_panel.size.y + PANEL_GAP)
	time_panel.position = Vector2(roundf((screen.x - time_panel.size.x) * 0.5), MARGIN)
	mode_panel.position = Vector2(screen.x - mode_panel.size.x - MARGIN, MARGIN)
	fast_forward_panel.position = Vector2(
		roundf((screen.x - fast_forward_panel.size.x) * 0.5), time_panel.position.y + time_panel.size.y + PANEL_GAP
	)
	notice.position = Vector2(
		roundf((screen.x - notice.size.x) * 0.5), fast_forward_panel.position.y + fast_forward_panel.size.y + PANEL_GAP
	)
	legend.position = Vector2(screen.x - legend.size.x - MARGIN, mode_panel.position.y + mode_panel.size.y + PANEL_GAP)
	var left := MARGIN + left_inset
	controls_panel.position = Vector2(left, screen.y - controls_panel.size.y - MARGIN)
	info_panel.position = Vector2(left, controls_panel.position.y - info_panel.size.y - PANEL_GAP)
	# Лента — под легендой (если открыта) или под переключателем; ужимается до подсказки клавиш внизу.
	var above: Control = legend if legend.visible else mode_panel
	var feed_top := above.position.y + above.size.y + PANEL_GAP
	feed.set_max_height(controls_panel.position.y - PANEL_GAP - feed_top)
	feed.reset_size()
	feed.position = Vector2(screen.x - feed.size.x - MARGIN, feed_top)


## Дата мира в панели времени.
func set_date(text: String) -> void:
	date_label.text = text


## Сведения о мире и клетке (строки) на пергаменте слева снизу.
func set_info(lines: PackedStringArray) -> void:
	var text := "\n".join(lines)
	if info_label.text == text:
		return
	info_label.text = text
	info_panel.reset_size()


## Кнопки показывают текущее состояние времени (его могли поменять клавиши).
func refresh_time() -> void:
	if time == null:
		return
	var active: int = 0 if time.paused else time.speed_index + 1
	for i in time_buttons.size():
		time_buttons[i].set_pressed_no_signal(i == active)
	speed_label.text = PAUSE_TEXT if time.paused else SPEED_TEXT[time.speed_index]


## Нажата кнопка времени: 0 — пауза, 1…3 — скорость.
func press_time_button(i: int) -> void:
	if time == null:
		return
	if i == 0:
		time.paused = true
	else:
		time.paused = false
		time.set_speed_index(i - 1)
	refresh_time()


## Прямоугольники панелей на экране: подписи карты их обходят.
func reserved_rects() -> Array:
	var out: Array = []
	for p in [
		time_panel,
		mode_panel,
		info_panel,
		controls_panel,
		legend,
		game_panel,
		tools_panel,
		notice,
		feed,
		fast_forward_panel
	]:
		if p.visible:
			out.append(Rect2(p.position, p.size))
	return out


func _build_time_panel() -> void:
	time_panel = PanelContainer.new()
	time_panel.theme_type_variation = "WoodPanel"
	time_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	time_panel.add_child(row)
	var date_box := VBoxContainer.new()
	date_box.add_theme_constant_override("separation", -4)
	date_box.custom_minimum_size.x = DATE_MIN_WIDTH
	date_label = _label("", "DateLabel")
	speed_label = _label("", "WoodLabel")
	date_box.add_child(date_label)
	date_box.add_child(speed_label)
	row.add_child(date_box)
	var group := ButtonGroup.new()
	for i in TIME_BUTTONS.size():
		var b := _icon_button(TIME_BUTTONS[i][0], TIME_BUTTONS[i][1], TIME_BUTTONS[i][2])
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(press_time_button.bind(i))
		row.add_child(b)
		time_buttons.append(b)
	add_child(time_panel)
	# Перемотка — своей доской под панелью времени: в верхнем ряду на 1280 px места нет.
	fast_forward_panel = PanelContainer.new()
	fast_forward_panel.theme_type_variation = "WoodPanel"
	fast_forward_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	fast_forward_button = _icon_button("fast_forward", "Перемотать до…", FAST_FORWARD_TIP)
	fast_forward_button.pressed.connect(func(): fast_forward_pressed.emit())
	fast_forward_panel.add_child(fast_forward_button)
	add_child(fast_forward_panel)


func _build_mode_panel() -> void:
	mode_panel = PanelContainer.new()
	mode_panel.theme_type_variation = "WoodPanel"
	mode_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	mode_panel.add_child(row)
	var group := ButtonGroup.new()
	nature_button = _icon_button("map_nature", "Природа", NATURE_TIP)
	politics_button = _icon_button("map_politics", "Политика", POLITICS_TIP)
	for b in [nature_button, politics_button]:
		b.toggle_mode = true
		b.button_group = group
		row.add_child(b)
	nature_button.button_pressed = true
	nature_button.pressed.connect(func(): map_mode_changed.emit(false))
	politics_button.pressed.connect(func(): map_mode_changed.emit(true))
	legend_button = _icon_button("", "Легенда", LEGEND_TIP)
	legend_button.toggle_mode = true
	legend_button.toggled.connect(show_legend)
	row.add_child(legend_button)
	add_child(mode_panel)


## Показать или скрыть легенду карты (кнопка «Легенда», клавиша L).
func show_legend(v: bool) -> void:
	legend.visible = v
	legend_button.set_pressed_no_signal(v)
	layout()


## Кнопки режима показывают текущий режим карты (его могла поменять клавиша M).
func set_political(v: bool) -> void:
	politics_button.set_pressed_no_signal(v)
	nature_button.set_pressed_no_signal(not v)
	legend.set_political(v)
	layout()


func _build_game_panel() -> void:
	game_panel = PanelContainer.new()
	game_panel.theme_type_variation = "WoodPanel"
	game_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	game_panel.add_child(row)
	save_button = _icon_button("", "Сохранить", SAVE_TIP)
	save_button.pressed.connect(func(): save_pressed.emit())
	load_button = _icon_button("", "Загрузить", LOAD_TIP)
	load_button.pressed.connect(func(): load_pressed.emit())
	menu_button = _icon_button("", "В меню", MENU_TIP)
	menu_button.pressed.connect(func(): menu_pressed.emit())
	# Значок без надписи: четыре кнопки с надписями налезли бы на панель времени.
	settings_button = _icon_button(
		"settings", "", "Настройки: звук, экран, клавиши, отчёт об ошибке (F10; F1 — все клавиши)"
	)
	for b in [save_button, load_button, settings_button, menu_button]:
		row.add_child(b)
	add_child(game_panel)
	tools_panel = PanelContainer.new()
	tools_panel.theme_type_variation = "WoodPanel"
	tools_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	charts_button = _icon_button("charts", "Графики", "Графики истории: население, государства, голод, эпохи (G)")
	tools_panel.add_child(charts_button)
	add_child(tools_panel)


func _build_notice() -> void:
	notice = PanelContainer.new()
	notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notice_label = _label("", "Caption")
	notice.add_child(notice_label)
	notice.visible = false
	add_child(notice)


## Показать сообщение под панелью времени на несколько секунд («Сохранено: …», ошибки).
func show_notice(text: String) -> void:
	notice_label.text = text
	notice.visible = true
	notice.modulate.a = 1.0
	layout()
	if _notice_tween != null:
		_notice_tween.kill()
	if not is_inside_tree():
		return
	_notice_tween = create_tween()
	_notice_tween.tween_interval(NOTICE_SECONDS)
	_notice_tween.tween_property(notice, "modulate:a", 0.0, NOTICE_FADE)
	_notice_tween.tween_callback(func(): notice.visible = false)


func _build_info_panel() -> void:
	info_panel = PanelContainer.new()
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_label = _label("", "Caption")
	info_label.custom_minimum_size.x = INFO_WIDTH
	info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_panel.add_child(info_label)
	add_child(info_panel)


func _build_controls_panel() -> void:
	controls_panel = PanelContainer.new()
	controls_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	controls_label = _label(CONTROLS_TEXT, "Caption")
	controls_panel.add_child(controls_label)
	add_child(controls_panel)


## Подсказка клавиш для 2D- или 3D-карты (#217).
func set_view_3d(on: bool, close := false) -> void:
	var text := CONTROLS_TEXT_CLOSE if close else (CONTROLS_TEXT_3D if on else CONTROLS_TEXT)
	if controls_label.text != text:
		controls_label.text = text
		layout()


func _icon_button(icon_name: String, text: String, tip: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Button" if text != "" else "IconButton"
	if icon_name != "":
		b.icon = load(ICON_DIR % icon_name)
	b.text = text
	b.tooltip_text = tip
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", CONTROL_ICON)
	b.custom_minimum_size = Vector2(BUTTON_PX, BUTTON_PX)
	b.focus_mode = Control.FOCUS_NONE
	return b


static func _label(text: String, variation: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

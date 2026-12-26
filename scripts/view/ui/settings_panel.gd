extends PanelContainer
## Настройки (#189): громкость четырёх шин, размер окна, полный экран, качество графики (#216), 3D-карта (#217),
## окно клавиш, отчёт об ошибке и проверка производительности (#233).
## В главном меню — страница «Настройки», на карте — кнопка «Настройки» и F10. Изменения применяются и
## сохраняются сразу (scripts/view/settings.gd); отчёт пишет scripts/view/error_report.gd.

## Нажата «Назад» / «Закрыть».
signal closed
## Нажата «Клавиши»: показать окно клавиш.
signal keys_requested
## Переключатель «3D-карта» (#217): on — 3D-карта мира вместо 2D.
signal view3d_toggled(on: bool)
## Выбрано другое качество графики (3D-карта пересобирается с новой дальностью).
signal quality_changed
## Нажата «Проверить производительность» (#233): пролёт по 3D-миру, его запускает карта мира или меню.
signal perf_test_requested

const THEME := preload("res://assets/ui/observer_theme.tres")
const Settings = preload("res://scripts/view/settings.gd")
const ErrorReport = preload("res://scripts/view/error_report.gd")

const WIDTH := 500.0
const SLIDER_WIDTH := 220.0
const QUALITY_HINT := (
	"Тени, дальность прорисовки, сглаживание и масштаб рендера. " + "Если игра тормозит — выберите «Низкое»."
)
const QUALITY_AUTO_HINT := "\nВыбрано автоматически: %s."
const PERF_HINT := "60 секунд пролёта по 3D-миру; итог (средний и худший FPS, память) сохраняется в файл"
const VIEW3D_HINT := "Объёмная карта мира: рельеф, леса, реки; вдали — бумажная карта. Клавиша V."
const REPORT_HINT := "Если игра повела себя странно или упала, нажмите «Сохранить отчёт» и пришлите папку отчёта."
const REPORT_DONE := "Отчёт сохранён: %s"
const REPORT_FAILED := "Не удалось сохранить отчёт"

var settings  # Settings: что показывают и меняют ползунки
var settings_path := Settings.PATH  # куда сохранять (тесты подменяют)
## Строки о мире для отчёта (seed, дата) — функция без аргументов, возвращает PackedStringArray; может быть пустой.
var report_lines := Callable()
var sliders := {}  # шина → HSlider
var value_labels := {}  # шина → Label с процентами
var resolution_option: OptionButton
var fullscreen_check: CheckButton
var quality_option: OptionButton
var view3d_check: CheckButton
var keys_button: Button
var perf_button: Button
var report_button: Button
var open_button: Button
var report_status: Label
var close_button: Button


func _init(p_settings = null, close_text := "Назад") -> void:
	theme = THEME  # поверх карты окно не внутри HUD — тема своя
	settings = p_settings if p_settings != null else Settings.new()
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(_text("Настройки", "CardTitle"))
	box.add_child(HSeparator.new())

	box.add_child(_text("Звук", "FactKey"))
	var sound := GridContainer.new()
	sound.columns = 3
	sound.add_theme_constant_override("h_separation", 12)
	box.add_child(sound)
	for v in Settings.VOLUMES:
		var bus: String = v[0]
		sound.add_child(_text(v[1], "Caption", false))
		var slider := HSlider.new()
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 1
		slider.custom_minimum_size = Vector2(SLIDER_WIDTH, 0)
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.value = roundf(float(settings.volumes[bus]) * 100.0)
		slider.value_changed.connect(_on_volume.bind(bus))
		sound.add_child(slider)
		sliders[bus] = slider
		var value := _text("", "Caption", false)
		value.custom_minimum_size = Vector2(44, 0)
		sound.add_child(value)
		value_labels[bus] = value
		_show_volume(bus)

	box.add_child(HSeparator.new())
	box.add_child(_text("Экран", "FactKey"))
	# Две пары «подпись — выбор» в строке: окно настроек должно помещаться в 720 px по высоте.
	var screen := GridContainer.new()
	screen.columns = 4
	screen.add_theme_constant_override("h_separation", 12)
	screen.add_theme_constant_override("v_separation", 8)
	box.add_child(screen)
	screen.add_child(_text("Размер окна", "Caption", false))
	resolution_option = OptionButton.new()
	for r in Settings.RESOLUTIONS:
		resolution_option.add_item(Settings.resolution_text(r))
	resolution_option.selected = settings.resolution
	resolution_option.item_selected.connect(_on_resolution)
	screen.add_child(resolution_option)
	screen.add_child(_text("Полный экран", "Caption", false))
	fullscreen_check = CheckButton.new()
	fullscreen_check.button_pressed = settings.fullscreen
	fullscreen_check.toggled.connect(_on_fullscreen)
	screen.add_child(fullscreen_check)
	screen.add_child(_text("Графика", "Caption", false))
	quality_option = OptionButton.new()
	for q in Settings.QUALITY:
		quality_option.add_item(q["name"])
	quality_option.selected = settings.quality
	quality_option.tooltip_text = _quality_hint()
	quality_option.item_selected.connect(_on_quality)
	screen.add_child(quality_option)
	screen.add_child(_text("3D-карта", "Caption", false))
	view3d_check = CheckButton.new()
	view3d_check.button_pressed = settings.view_3d
	view3d_check.tooltip_text = VIEW3D_HINT
	view3d_check.toggled.connect(_on_view3d)
	screen.add_child(view3d_check)
	keys_button = Button.new()
	keys_button.text = "Клавиши"
	keys_button.tooltip_text = "Все клавиши игры (F1)"
	keys_button.pressed.connect(func() -> void: keys_requested.emit())

	box.add_child(HSeparator.new())
	box.add_child(_text("Отчёт об ошибке", "FactKey"))
	box.add_child(_text(REPORT_HINT, "Caption"))
	var path := _text("Папка: " + ErrorReport.reports_dir_abs(), "Caption")
	path.modulate = Color(1, 1, 1, 0.8)
	path.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY  # путь без пробелов — переносить где угодно
	box.add_child(path)
	var report_row := HBoxContainer.new()
	report_row.add_theme_constant_override("separation", 8)
	box.add_child(report_row)
	report_button = Button.new()
	report_button.text = "Сохранить отчёт"
	report_button.tooltip_text = "Лог игры, лог прошлого запуска и кадр экрана — в новую папку отчёта"
	report_button.pressed.connect(save_report)
	report_row.add_child(report_button)
	open_button = Button.new()
	open_button.text = "Открыть папку"
	open_button.pressed.connect(open_reports_dir)
	report_row.add_child(open_button)
	report_status = _text("", "Caption")
	report_status.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	box.add_child(report_status)

	var actions := HBoxContainer.new()
	box.add_child(actions)
	actions.add_child(keys_button)
	perf_button = Button.new()
	perf_button.text = "Проверить производительность"
	perf_button.tooltip_text = PERF_HINT
	perf_button.pressed.connect(func() -> void: perf_test_requested.emit())
	actions.add_child(perf_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(gap)
	close_button = Button.new()
	close_button.text = close_text
	close_button.pressed.connect(func() -> void: closed.emit())
	actions.add_child(close_button)


## Отчёт об ошибке: панель на кадр прячется, чтобы в отчёт попал экран игры, а не настройки.
func save_report() -> void:
	report_status.text = ""
	var frame: Image = null
	if is_inside_tree() and DisplayServer.get_name() != "headless":
		visible = false
		await RenderingServer.frame_post_draw
		frame = get_viewport().get_texture().get_image()
		visible = true
	var extra := PackedStringArray()
	if report_lines.is_valid():
		extra = report_lines.call()
	var dir := ErrorReport.write(frame, extra)
	report_status.text = REPORT_DONE % dir if dir != "" else REPORT_FAILED


func open_reports_dir() -> void:
	DirAccess.make_dir_recursive_absolute(ErrorReport.REPORTS_DIR)
	OS.shell_open(ErrorReport.reports_dir_abs())


func _on_volume(value: float, bus: String) -> void:
	settings.volumes[bus] = value / 100.0
	settings.apply_audio()
	_show_volume(bus)
	settings.save_to(settings_path)


func _show_volume(bus: String) -> void:
	value_labels[bus].text = "%d%%" % roundi(float(settings.volumes[bus]) * 100.0)


func _on_resolution(index: int) -> void:
	settings.resolution = index
	_apply_display()


func _on_fullscreen(on: bool) -> void:
	settings.fullscreen = on
	_apply_display()


func _on_quality(index: int) -> void:
	settings.quality = index
	settings.quality_unset = false  # выбрал игрок: автовыбор больше не трогает
	settings.quality_auto = ""
	quality_option.tooltip_text = _quality_hint()
	if is_inside_tree():
		settings.apply_graphics(get_viewport())
	settings.save_to(settings_path)
	quality_changed.emit()


func _quality_hint() -> String:
	return QUALITY_HINT + (QUALITY_AUTO_HINT % settings.quality_auto if settings.quality_auto != "" else "")


## Переключатель 3D-карты: запомнить; карту переключает тот, кто слушает view3d_toggled (world_view.gd).
func _on_view3d(on: bool) -> void:
	settings.view_3d = on
	settings.save_to(settings_path)
	view3d_toggled.emit(on)


func _apply_display() -> void:
	if is_inside_tree():
		settings.apply_display(get_window())
	settings.save_to(settings_path)


## wrap — переносить длинный текст по ширине окна (подписи в сетке не переносятся: им не хватит места).
static func _text(text: String, variation: String, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

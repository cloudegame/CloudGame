extends PanelContainer
## Окно итога проверки производительности (#233): средний и худший FPS, по участкам пролёта, память, видеокарта,
## где лежит отчёт. «Скопировать» — весь отчёт в буфер обмена (вставить в сообщение директору).

signal closed

const THEME := preload("res://assets/ui/observer_theme.tres")
const WIDTH := 560.0
const PerfTest = preload("res://scripts/view/perf_test.gd")
const COLOR_OK := Color(0.62, 0.86, 0.55)
const COLOR_BAD := Color(0.95, 0.62, 0.45)
const COPIED := "Отчёт скопирован — вставьте его в сообщение"

var report := ""  # полный текст отчёта
var report_path := ""  # user://perf/…
var verdict: Label
var grid: GridContainer
var info_label: Label
var path_label: Label
var status: Label
var copy_button: Button
var open_button: Button
var close_button: Button


func _init() -> void:
	theme = THEME  # поверх карты окно не внутри HUD — тема своя
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	box.add_child(_text("Проверка производительности", "CardTitle"))
	box.add_child(HSeparator.new())
	verdict = _text("", "FactKey")
	box.add_child(verdict)
	grid = GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	info_label = _text("", "Caption")
	box.add_child(info_label)
	path_label = _text("", "Caption")
	path_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY  # путь без пробелов — переносить где угодно
	path_label.modulate = Color(1, 1, 1, 0.8)
	box.add_child(path_label)
	status = _text("", "Caption")
	box.add_child(status)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	copy_button = Button.new()
	copy_button.text = "Скопировать отчёт"
	copy_button.pressed.connect(copy_report)
	actions.add_child(copy_button)
	open_button = Button.new()
	open_button.text = "Открыть папку"
	open_button.pressed.connect(
		func() -> void: OS.shell_open(ProjectSettings.globalize_path(report_path.get_base_dir()))
	)
	actions.add_child(open_button)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(gap)
	close_button = Button.new()
	close_button.text = "Закрыть"
	close_button.pressed.connect(func() -> void: closed.emit())
	actions.add_child(close_button)


## Показать итог: res — PerfTest.result(), info — строки [ключ, значение] о машине, text — отчёт, path — файл.
func show_result(res: Dictionary, info: Array, text: String, path: String) -> void:
	report = text
	report_path = path
	status.text = ""
	var all: Dictionary = res["all"]
	verdict.text = (
		"Средний %s · худший %s · 1 %% худших %s — %s"
		% [
			PerfTest.fps_text(all["avg_fps"]),
			PerfTest.fps_text(all["worst_fps"]),
			PerfTest.fps_text(all["low_fps"]),
			"цель 30 к/с есть" if res["ok"] else "ниже цели 30 к/с",
		]
	)
	verdict.modulate = COLOR_OK if res["ok"] else COLOR_BAD
	for c in grid.get_children():
		grid.remove_child(c)
		c.queue_free()
	for h in ["Участок", "Средний", "Худший", "1 % худших"]:
		grid.add_child(_text(h, "FactKey", false))
	for s in res["segments"]:
		grid.add_child(_text(s["name"], "Caption", false))
		for k in ["avg_fps", "worst_fps", "low_fps"]:
			grid.add_child(_text(PerfTest.fps_text(s[k]), "Caption", false))
	var lines := PackedStringArray()
	for pair in info:
		lines.append("%s: %s" % [pair[0], pair[1]])
	lines.append("Память %.0f МБ, видеопамять %.0f МБ" % [res["mem_mb"], res["vmem_mb"]])
	info_label.text = "\n".join(lines)
	path_label.text = ("Отчёт: " + ProjectSettings.globalize_path(path) if path != "" else "Отчёт сохранить не удалось")
	open_button.disabled = path == ""


func copy_report() -> void:
	DisplayServer.clipboard_set(report)
	status.text = COPIED


static func _text(text: String, variation: String, wrap := true) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

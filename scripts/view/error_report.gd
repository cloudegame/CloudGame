extends RefCounted
## Отчёт об ошибке (#189): лог игры, лог прошлого запуска (если игра упала — ошибка там), кадр экрана
## и сведения о машине — в отдельную папку отчёта внутри REPORTS_DIR. Путь показан в настройках,
## кнопка «Открыть папку» открывает её; владельцу присылают папку отчёта целиком.
## Лог пишет сам Godot (project.godot: debug/file_logging) в user://logs: godot.log — этот запуск,
## godot<дата>.log — прошлые.

const REPORTS_DIR := "user://reports"
const LOGS_DIR := "user://logs"
const CURRENT_LOG := "godot.log"
const LOG_FILE := "log.txt"
const PREVIOUS_LOG_FILE := "previous_log.txt"
const FRAME_FILE := "frame.png"
const INFO_FILE := "info.txt"


## Папка отчётов на диске (для надписи в настройках и кнопки «Открыть папку»).
static func reports_dir_abs() -> String:
	return ProjectSettings.globalize_path(REPORTS_DIR)


## Записать отчёт: frame — кадр экрана (или null), extra — строки сведений (мир, seed…).
## Возвращает путь к папке отчёта на диске или "" при ошибке.
static func write(
	frame: Image, extra: PackedStringArray = [], logs_dir := LOGS_DIR, reports_dir := REPORTS_DIR
) -> String:
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var dir := reports_dir.path_join("report_" + stamp)
	if DirAccess.make_dir_recursive_absolute(dir) != OK:
		return ""
	var current := logs_dir.path_join(CURRENT_LOG)
	if FileAccess.file_exists(current):
		DirAccess.copy_absolute(current, dir.path_join(LOG_FILE))
	var previous := previous_log(logs_dir)
	if previous != "":
		DirAccess.copy_absolute(previous, dir.path_join(PREVIOUS_LOG_FILE))
	if frame != null and not frame.is_empty():
		frame.save_png(dir.path_join(FRAME_FILE))
	var f := FileAccess.open(dir.path_join(INFO_FILE), FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(info_lines() + extra) + "\n")
		f.close()
	return ProjectSettings.globalize_path(dir)


## Последний лог прошлых запусков (godot<дата>.log с самой поздней датой в имени) или "".
static func previous_log(logs_dir := LOGS_DIR) -> String:
	if not DirAccess.dir_exists_absolute(logs_dir):
		return ""
	var best := ""
	for file in DirAccess.get_files_at(logs_dir):
		if file == CURRENT_LOG or file.get_extension() != "log":
			continue
		if best == "" or file > best:  # дата в имени — по порядку букв это и порядок времени
			best = file
	return logs_dir.path_join(best) if best != "" else ""


## Сведения о машине и игре для отчёта.
static func info_lines() -> PackedStringArray:
	var v := Engine.get_version_info()
	return PackedStringArray(
		[
			"Отчёт об ошибке Observer Game",
			"Время: %s" % Time.get_datetime_string_from_system(false, true),
			"Версия игры: %s" % str(ProjectSettings.get_setting("application/config/version", "—")),
			"Godot: %s" % v.get("string", ""),
			"Система: %s %s" % [OS.get_name(), OS.get_version()],
			"Видеокарта: %s" % RenderingServer.get_video_adapter_name(),
			"Экран: %s, окно: %s" % [str(DisplayServer.screen_get_size()), str(DisplayServer.window_get_size())],
		]
	)

extends RefCounted
## Тесты настроек и отчёта об ошибке (#189): файл настроек, громкость шин, окно настроек и клавиш,
## папка отчёта (лог, лог прошлого запуска, кадр, сведения). Подключены в run_tests.gd (test_settings).

const Settings = preload("res://scripts/view/settings.gd")
const ErrorReport = preload("res://scripts/view/error_report.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const KeysWindow = preload("res://scripts/view/ui/keys_window.gd")
const MainMenu = preload("res://scripts/view/ui/main_menu.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const UserDirMigration = preload("res://scripts/view/user_dir_migration.gd")

const TEST_CFG := "user://test_settings.cfg"
const TEST_LOGS := "user://test_logs"
const TEST_REPORTS := "user://test_reports"
const TEST_MIGRATION := "user://test_migration"

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_settings_file()
	test_apply_audio()
	test_graphics_quality()
	test_settings_panel()
	test_keys_window()
	test_error_report()
	test_menu_pages()
	test_user_dir_migration()
	test_game_title()
	_cleanup()


## Переименование игры (#232): сохранения и настройки из старой папки ObserverGame копируются в новую
## один раз; свои данные новой папки не затираются; старая папка остаётся.
func test_user_dir_migration() -> void:
	var root := ProjectSettings.globalize_path(TEST_MIGRATION)
	_remove_tree(root)
	var old := root.path_join(UserDirMigration.OLD_DIR_NAME)
	var new := root.path_join("ThousandAges")
	DirAccess.make_dir_recursive_absolute(old.path_join("saves"))
	DirAccess.make_dir_recursive_absolute(new.path_join("logs"))  # логи новая игра пишет сразу при запуске
	_write(old.path_join("settings.cfg"), "[display]\nquality=0\n")
	_write(old.path_join("saves/quick.save"), "мир")
	_write(old.path_join("saves/auto_1.save"), "мир 2")
	_write(old.path_join("logs/godot.log"), "старый лог")
	runner._check(UserDirMigration.migrate(old, new) == 3, "скопированы настройки и два сохранения")
	runner._check(
		FileAccess.get_file_as_string(new.path_join("saves/quick.save")) == "мир", "сохранение на новом месте"
	)
	runner._check(FileAccess.file_exists(new.path_join("settings.cfg")), "настройки на новом месте")
	runner._check(not FileAccess.file_exists(new.path_join("logs/godot.log")), "старые логи не переносятся")
	runner._check(FileAccess.file_exists(old.path_join("saves/quick.save")), "старая папка не тронута")
	var s := Settings.new()
	s.load_from(new.path_join("settings.cfg"))
	runner._check(s.quality == 0, "перенесённые настройки читаются")
	_write(new.path_join("saves/quick.save"), "новый мир")
	runner._check(UserDirMigration.migrate(old, new) == 0, "второй раз не переносится")
	runner._check(FileAccess.get_file_as_string(new.path_join("saves/quick.save")) == "новый мир", "новое не затёрто")
	var fresh := root.path_join("Fresh")
	DirAccess.make_dir_recursive_absolute(fresh.path_join("saves"))
	runner._check(UserDirMigration.migrate(old, fresh) == 0, "у новой папки свои сохранения — не переносим")
	runner._check(UserDirMigration.migrate(root.path_join("нет"), root.path_join("Empty")) == 0, "старой папки нет")
	runner._check(UserDirMigration.migrate(new, new) == 0, "та же папка — ничего")
	runner._check(
		ProjectSettings.get_setting("application/config/custom_user_dir_name") == "ThousandAges", "папка игры"
	)
	_remove_tree(root)


## Название игры (#232): Thousand Ages в окне, в меню и в тексте «поделиться seed».
func test_game_title() -> void:
	runner._check(ProjectSettings.get_setting("application/config/name") == "Thousand Ages", "название окна")
	runner._check(MainMenu.GAME_TITLE == "THOUSAND AGES", "название в меню")
	runner._check(ErrorReport.info_lines()[0].contains("Thousand Ages"), "название в отчёте об ошибке")


## Настройки сохраняются и читаются; плохие значения из файла приводятся в пределы.
func test_settings_file() -> void:
	var s := Settings.new()
	runner._check(s.volumes.size() == Settings.VOLUMES.size(), "громкость для каждой шины")
	runner._check(s.resolution == Settings.DEFAULT_RESOLUTION and not s.fullscreen, "по умолчанию — окно 1280×720")
	s.volumes[AudioBuses.NATURE] = 0.25
	s.resolution = 2
	s.fullscreen = true
	runner._check(s.save_to(TEST_CFG) == OK, "настройки записаны")
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(is_equal_approx(t.volumes[AudioBuses.NATURE], 0.25), "громкость природы прочитана")
	runner._check(t.resolution == 2 and t.fullscreen, "размер окна и полный экран прочитаны")
	var cfg := ConfigFile.new()
	cfg.set_value(Settings.SECTION_AUDIO, Settings.MASTER, 7.0)
	cfg.set_value(Settings.SECTION_DISPLAY, "resolution", 99)
	cfg.save(TEST_CFG)
	var u := Settings.new()
	u.load_from(TEST_CFG)
	runner._check(u.volumes[Settings.MASTER] == 1.0, "громкость больше 100% — до 100%")
	runner._check(u.resolution == Settings.RESOLUTIONS.size() - 1, "несуществующий размер окна — в пределы")
	var none := Settings.new()
	none.load_from("user://нет_такого_файла.cfg")
	runner._check(none.volumes[Settings.MASTER] == Settings.DEFAULT_VOLUME, "нет файла — по умолчанию")


## Качество графики (#216): по умолчанию «Среднее», сохраняется, плохое значение — в пределы, применяется к окну.
func test_graphics_quality() -> void:
	var s := Settings.new()
	runner._check(s.quality == Settings.DEFAULT_QUALITY, "качество графики по умолчанию")
	runner._check(Settings.QUALITY.size() == 3, "три уровня качества")
	runner._check(is_equal_approx(s.view_distance(), 1.0), "обычная дальность при среднем качестве")
	for key in ["name", "shadow", "shadow_filter", "distance", "lod", "msaa", "fxaa"]:
		for q in Settings.QUALITY:
			runner._check(q.has(key), "у уровня %s есть %s" % [q.get("name", "?"), key])
	var low: Dictionary = Settings.QUALITY[0]
	runner._check(low["msaa"] == Viewport.MSAA_DISABLED and not low["fxaa"], "низкое — без сглаживания")
	runner._check(int(low["shadow"]) <= 1024, "низкое — маленькая карта теней")
	s.quality = 2
	s.save_to(TEST_CFG)
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(t.quality == 2, "качество графики прочитано")
	var cfg := ConfigFile.new()
	cfg.set_value(Settings.SECTION_DISPLAY, "quality", -5)
	cfg.save(TEST_CFG)
	t.load_from(TEST_CFG)
	runner._check(t.quality == 0, "несуществующее качество — в пределы")
	var vp := SubViewport.new()
	s.apply_graphics(vp)
	runner._check(vp.msaa_3d == Viewport.MSAA_2X, "высокое — сглаживание MSAA")
	runner._check(vp.positional_shadow_atlas_size == 4096, "высокое — большая карта теней")
	s.quality = 1
	s.apply_graphics(vp)
	runner._check(vp.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, "среднее — сглаживание FXAA")
	runner._check(vp.msaa_3d == Viewport.MSAA_DISABLED, "среднее — без MSAA")
	vp.free()
	var panel := SettingsPanel.new(s)
	panel.settings_path = TEST_CFG
	runner._check(panel.quality_option.item_count == Settings.QUALITY.size(), "все уровни качества в окне настроек")
	runner._check(panel.quality_option.selected == 1, "в окне выбрано текущее качество")
	panel.quality_option.item_selected.emit(0)
	runner._check(s.quality == 0, "выбор в окне меняет качество")
	var u := Settings.new()
	u.load_from(TEST_CFG)
	runner._check(u.quality == 0, "качество сохранено в файл сразу")
	panel.free()


## Громкость попадает в шины звука; 0 — тишина.
func test_apply_audio() -> void:
	var s := Settings.new()
	s.volumes[AudioBuses.UI] = 0.5
	s.volumes[AudioBuses.SETTLEMENTS] = 0.0
	s.apply_audio()
	runner._check(absf(AudioBuses.get_volume(AudioBuses.UI) - 0.5) < 0.01, "громкость интерфейса 50%")
	runner._check(AudioBuses.get_volume(AudioBuses.SETTLEMENTS) == 0.0, "поселения выключены")
	Settings.new().apply_audio()  # вернуть громкость по умолчанию для других тестов
	runner._check(absf(AudioBuses.get_volume(AudioBuses.UI) - 1.0) < 0.01, "громкость вернулась")


## Окно настроек: ползунок меняет громкость и сохраняет файл, кнопка «Клавиши» посылает сигнал.
func test_settings_panel() -> void:
	var s := Settings.new()
	var panel := SettingsPanel.new(s)
	panel.settings_path = TEST_CFG
	runner._check(panel.sliders.size() == Settings.VOLUMES.size(), "ползунок на каждую шину")
	runner._check(panel.resolution_option.item_count == Settings.RESOLUTIONS.size(), "все размеры окна в списке")
	panel.sliders[AudioBuses.NATURE].value = 40
	panel.sliders[AudioBuses.NATURE].value_changed.emit(40.0)  # вне дерева сцены Range сигнал не шлёт
	runner._check(is_equal_approx(s.volumes[AudioBuses.NATURE], 0.4), "ползунок меняет громкость")
	runner._check(panel.value_labels[AudioBuses.NATURE].text == "40%", "проценты у ползунка")
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(is_equal_approx(t.volumes[AudioBuses.NATURE], 0.4), "громкость сохранена в файл сразу")
	var got := [0]
	panel.keys_requested.connect(func(): got[0] += 1)
	panel.keys_button.pressed.emit()
	runner._check(got[0] == 1, "«Клавиши» открывает окно клавиш")
	runner._check(ErrorReport.reports_dir_abs() != "", "путь к папке отчётов показан")
	panel.free()
	Settings.new().apply_audio()


## В окне клавиш — все клавиши карты.
func test_keys_window() -> void:
	var w := KeysWindow.new()
	var keys: Array = []
	for k in KeysWindow.KEYS:
		keys.append(k[0])
	for key in ["Пробел", "M", "L", "N", "F1", "F10", "Esc"]:
		runner._check(key in keys, "в окне клавиш есть %s" % key)
	w.free()


## Отчёт: лог этого запуска, последний лог прошлых запусков, кадр и сведения — в новую папку.
func test_error_report() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_LOGS)
	_write(TEST_LOGS.path_join("godot.log"), "этот запуск")
	_write(TEST_LOGS.path_join("godot2026-12-01T10.00.00.log"), "старый")
	_write(TEST_LOGS.path_join("godot2026-12-20T09.00.00.log"), "прошлый запуск")
	runner._check(
		ErrorReport.previous_log(TEST_LOGS).ends_with("godot2026-12-20T09.00.00.log"),
		"лог прошлого запуска — самый свежий"
	)
	var img := Image.create(8, 8, false, Image.FORMAT_RGB8)
	var dir := ErrorReport.write(img, PackedStringArray(["Мир: seed 5"]), TEST_LOGS, TEST_REPORTS)
	runner._check(dir != "" and DirAccess.dir_exists_absolute(dir), "папка отчёта создана")
	runner._check(FileAccess.get_file_as_string(dir.path_join(ErrorReport.LOG_FILE)) == "этот запуск", "лог в отчёте")
	runner._check(
		FileAccess.get_file_as_string(dir.path_join(ErrorReport.PREVIOUS_LOG_FILE)) == "прошлый запуск",
		"лог прошлого запуска в отчёте"
	)
	runner._check(FileAccess.file_exists(dir.path_join(ErrorReport.FRAME_FILE)), "кадр в отчёте")
	var info := FileAccess.get_file_as_string(dir.path_join(ErrorReport.INFO_FILE))
	runner._check("Мир: seed 5" in info and "Godot" in info, "сведения о мире и машине в отчёте")
	runner._check(ErrorReport.previous_log("user://нет_такой_папки") == "", "нет логов — нет и прошлого")


## Главное меню: «Настройки» включена и открывает настройки, оттуда — клавиши, «Назад» возвращает.
func test_menu_pages() -> void:
	var menu := MainMenu.new()
	runner._check(not menu.settings_button.disabled, "«Настройки» включена (#189)")
	menu.settings_button.pressed.emit()
	runner._check(menu.settings_page.visible and menu.page == "settings", "открыты настройки")
	menu.settings_panel.keys_button.pressed.emit()
	runner._check(menu.keys_page.visible and not menu.settings_page.visible, "открыто окно клавиш")
	menu.show_page("settings")
	menu.settings_panel.close_button.pressed.emit()
	runner._check(menu.page == "main" and not menu.settings_page.visible, "«Назад» — в главное меню")
	menu.free()


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _cleanup() -> void:
	DirAccess.remove_absolute(TEST_CFG)
	for d in [TEST_LOGS, TEST_REPORTS]:
		_remove_tree(d)


func _remove_tree(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove_tree(dir.path_join(sub))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

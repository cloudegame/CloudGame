extends SceneTree
## Тесты лаунчера без окна и сети (#194): выбор релиза по каналу, сравнение версий, нужно ли обновление,
## замена файла игры, настройки. Запуск из корня репозитория:
##   godot --headless --path launcher -s res://tests/run_tests.gd
## Код выхода 0 — всё прошло. Каждый тест в конце вызывает _done() (как в тестах игры).

const RL = preload("res://scripts/release_logic.gd")
const Store = preload("res://scripts/install_store.gd")
const FIXTURE := "res://tests/releases.json"  # ответ GitHub API (v0.1, nightly) + старый, черновик, предрелиз v*

var releases: Array = []
var _checks := 0
var _failures := 0
var _current := ""
var _test_done := false


func _initialize() -> void:
	releases = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var tests := [
		"test_versions",
		"test_pick_stable",
		"test_pick_test",
		"test_assets_and_ids",
		"test_needs_update",
		"test_notes",
		"test_launcher_version",
		"test_install_replaces_game",
		"test_install_failure_keeps_old",
		"test_config_round_trip",
		"test_new_and_old_names",
		"test_old_game_file_migrates",
		"test_move_dir",
	]
	for t in tests:
		_current = t
		_test_done = false
		call(t)
		if not _test_done:
			_fail("тест не дошёл до конца: ошибка выполнения (см. SCRIPT ERROR выше) или нет вызова _done()")
	print("Тестов: %d, проверок: %d, провалов: %d" % [tests.size(), _checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	_checks += 1
	if not condition:
		_fail(text)


func _fail(text: String) -> void:
	_failures += 1
	printerr("ПРОВАЛ [%s]: %s" % [_current, text])


func _done() -> void:
	_test_done = true


func _temp_dir(name: String) -> String:
	var d := ProjectSettings.globalize_path("user://test_%s" % name)
	if DirAccess.dir_exists_absolute(d):
		for f in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
	DirAccess.make_dir_recursive_absolute(d)
	return d


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func test_versions() -> void:
	_check(RL.parse_version("v0.1.2") == [0, 1, 2], "v0.1.2 → [0, 1, 2]")
	_check(RL.parse_version("nightly").is_empty(), "nightly — не версия")
	_check(RL.parse_version("v0.x").is_empty(), "v0.x — не версия")
	_check(RL.compare_versions([0, 1], [0, 1, 0]) == 0, "v0.1 = v0.1.0")
	_check(RL.compare_versions([0, 1, 1], [0, 1]) == 1, "v0.1.1 новее v0.1")
	_check(RL.compare_versions([0, 2], [0, 10]) == -1, "v0.2 старше v0.10 (числа, а не буквы)")
	_check(RL.compare_versions([1], [0, 9, 9]) == 1, "v1 новее v0.9.9")
	_done()


## Стабильная — самая новая v* с файлом игры; черновик и предрелиз v* не берутся.
func test_pick_stable() -> void:
	var r := RL.pick_release(releases, RL.CHANNEL_STABLE)
	_check(r.get("tag_name") == "v0.1", "стабильная — v0.1 (не черновик v0.9, не предрелиз v0.5, не старая v0.0.9)")
	var more := releases.duplicate(true)
	var newer: Dictionary = more[0].duplicate(true)
	newer["tag_name"] = "v0.1.1"
	more.append(newer)
	_check(RL.pick_release(more, RL.CHANNEL_STABLE).get("tag_name") == "v0.1.1", "вышла v0.1.1 — берётся она")
	var no_exe: Dictionary = newer.duplicate(true)
	no_exe["tag_name"] = "v0.2"
	no_exe["assets"] = []
	more.append(no_exe)
	_check(RL.pick_release(more, RL.CHANNEL_STABLE).get("tag_name") == "v0.1.1", "релиз без файла игры пропускается")
	_check(RL.pick_release([], RL.CHANNEL_STABLE).is_empty(), "релизов нет — пусто")
	_done()


func test_pick_test() -> void:
	var r := RL.pick_release(releases, RL.CHANNEL_TEST)
	_check(r.get("tag_name") == "nightly", "тестовая — nightly")
	var only_stable := releases.filter(func(x): return x["tag_name"] != "nightly")
	_check(RL.pick_release(only_stable, RL.CHANNEL_TEST).is_empty(), "без nightly тестовой нет")
	_done()


func test_assets_and_ids() -> void:
	var stable := RL.pick_release(releases, RL.CHANNEL_STABLE)
	var nightly := RL.pick_release(releases, RL.CHANNEL_TEST)
	var a := RL.game_asset(stable)
	_check(String(a.get("url", "")).ends_with("/v0.1/ObserverGame.exe"), "файл игры стабильной: %s" % a.get("url"))
	_check(int(a.get("size", 0)) > 0, "у файла игры есть размер")
	_check(RL.asset(stable, "нет.exe").is_empty(), "нет такого файла — пусто")
	_check(RL.version_id(stable) == "v0.1", "версия стабильной — тег")
	var nid := RL.version_id(nightly)
	_check(nid.begins_with("nightly@") and nid.contains(RL.short_sha(nightly)), "версия nightly — тег и коммит: " + nid)
	_check(RL.short_sha(nightly).length() == RL.SHORT_SHA, "короткий коммит nightly")
	_check(RL.short_sha(stable).is_empty(), "у релиза с веткой main коммита нет")
	var changed: Dictionary = nightly.duplicate(true)
	changed["target_commitish"] = "0123456789abcdef0123456789abcdef01234567"
	_check(RL.version_id(changed) != nid, "новый коммит nightly — новая версия")
	_check(RL.version_title(nightly).begins_with("nightly · "), "название nightly: " + RL.version_title(nightly))
	_check(RL.short_date("2026-12-24T15:55:28Z") == "24.12.2026", "дата 24.12.2026")
	_done()


func test_needs_update() -> void:
	var stable := RL.pick_release(releases, RL.CHANNEL_STABLE)
	_check(RL.needs_update(stable, "", false), "игры нет — скачать")
	_check(RL.needs_update(stable, "v0.0.9", true), "установлена старая — скачать")
	_check(not RL.needs_update(stable, "v0.1", true), "установлена эта же — не качать")
	_check(RL.needs_update(stable, "v0.1", false), "версия записана, а файла нет — скачать")
	_check(not RL.needs_update({}, "", false), "релиза нет — качать нечего")
	var nightly := RL.pick_release(releases, RL.CHANNEL_TEST)
	_check(RL.needs_update(nightly, "v0.1", true), "переключились на тестовую — скачать nightly")
	_check(RL.download_complete(100, 100), "скачано всё")
	_check(not RL.download_complete(99, 100), "обрыв — файл короче")
	_check(not RL.download_complete(0, 0), "неизвестный размер — не считать целым")
	_done()


func test_notes() -> void:
	var stable := RL.pick_release(releases, RL.CHANNEL_STABLE)
	var notes := RL.release_notes(stable)
	_check(notes.begins_with("Первая версия") and not notes.contains("\r"), "что нового — описание релиза без \\r")
	_check(RL.release_notes({}) == "Описания нет.", "пустое описание")
	var commits := [
		{"commit": {"message": "Главное меню (#187)\n\nподробности"}},
		{"commit": {"message": "Журнал artist: 24.12 19:33"}},
		{"commit": {"message": "Лаунчер (#194)"}},
	]
	_check(RL.commits_notes(commits) == "• Главное меню (#187)\n• Лаунчер (#194)", "коммиты — заголовки без журналов")
	var many := []
	for i in 20:
		many.append({"commit": {"message": "Правка %d" % i}})
	_check(RL.commits_notes(many).split("\n").size() == RL.COMMITS_SHOWN, "коммитов не больше COMMITS_SHOWN")
	var nightly := RL.pick_release(releases, RL.CHANNEL_TEST)
	_check(RL.commits_url(nightly).contains("sha=" + String(nightly["target_commitish"])), "адрес коммитов nightly")
	_done()


func test_launcher_version() -> void:
	_check(RL.parse_launcher_version(" 3\n") == 3, "версия лаунчера из файла")
	_check(RL.parse_launcher_version("abc") == 0, "не число — 0")
	_check(not RL.launcher_outdated(RL.LAUNCHER_VERSION), "та же версия — не предлагать")
	_check(RL.launcher_outdated(RL.LAUNCHER_VERSION + 1), "новее — «Есть новый лаунчер»")
	var stable := RL.pick_release(releases, RL.CHANNEL_STABLE)
	_check(not RL.launcher_asset(stable).is_empty(), "лаунчер лежит в релизе рядом с игрой (старое имя)")
	_done()


## Скачанный .part встаёт на место игры, старая удаляется, версия запоминается.
func test_install_replaces_game() -> void:
	var dir := _temp_dir("install")
	var store := Store.new(dir)
	var stable := RL.pick_release(releases, RL.CHANNEL_STABLE)
	_check(store.install_downloaded(stable) == ERR_FILE_NOT_FOUND, "нечего ставить — ошибка, а не падение")
	_write(store.game_path(), "old")
	_write(store.part_path(), "new")
	_check(store.install_downloaded(stable) == OK, "замена прошла")
	_check(FileAccess.get_file_as_string(store.game_path()) == "new", "на месте игры — новый файл")
	_check(not FileAccess.file_exists(store.part_path()), ".part убран")
	_check(not FileAccess.file_exists(store.game_path() + Store.OLD_SUFFIX), ".old убран")
	_check(store.installed_id == "v0.1", "запомнена версия")
	var again := Store.new(dir)
	_check(again.installed_id == "v0.1" and again.installed_title == "v0.1", "версия сохраняется между запусками")
	_check(not RL.needs_update(stable, again.installed_id, again.game_exists()), "после установки качать не нужно")
	_done()


## Обрыв: .part убирается, старая игра и записанная версия на месте.
func test_install_failure_keeps_old() -> void:
	var dir := _temp_dir("broken")
	var store := Store.new(dir)
	_write(store.game_path(), "old")
	store.installed_id = "v0.0.9"
	store.save_config()
	_write(store.part_path(), "обрыв")
	store.discard_part()
	_check(not FileAccess.file_exists(store.part_path()), "недокачанный файл удалён")
	_check(FileAccess.get_file_as_string(store.game_path()) == "old", "старая игра на месте")
	_check(Store.new(dir).installed_id == "v0.0.9", "версия старой игры не изменилась")
	_done()


func test_config_round_trip() -> void:
	var dir := _temp_dir("config")
	var store := Store.new(dir)
	_check(store.channel == RL.CHANNEL_STABLE, "по умолчанию — стабильная")
	store.channel = RL.CHANNEL_TEST
	store.save_config()
	_check(Store.new(dir).channel == RL.CHANNEL_TEST, "выбор канала запоминается")
	_write(dir.path_join(Store.CONFIG_NAME), '[launcher]\nchannel="странный"\n')
	_check(Store.new(dir).channel == RL.CHANNEL_STABLE, "неизвестный канал — стабильная")
	_check(Store.choose_dir(dir) == dir, "в папку лаунчера можно писать — игра там")
	_check(Store.choose_dir("").ends_with("game"), "папки нет — игра в папке пользователя")
	_done()


## Переименование (#232): новые релизы — ThousandAges.exe, старые — ObserverGame.exe; лаунчер берёт оба,
## новое имя — первым.
func test_new_and_old_names() -> void:
	var file := func(n: String) -> Dictionary:
		return {"name": n, "browser_download_url": "https://x/" + n, "size": 10, "updated_at": "2026-12-25T10:00:00Z"}
	var new_rel := {"tag_name": "v0.2", "assets": [file.call(RL.GAME_ASSET), file.call(RL.LAUNCHER_ASSET)]}
	var old_rel := {"tag_name": "v0.1.1", "assets": [file.call("ObserverGame.exe"), file.call("ObserverLauncher.exe")]}
	var both := {"tag_name": "nightly", "assets": [file.call("ObserverGame.exe"), file.call(RL.GAME_ASSET)]}
	_check(RL.game_asset(new_rel)["name"] == "ThousandAges.exe", "новый релиз — ThousandAges.exe")
	_check(RL.game_asset(old_rel)["name"] == "ObserverGame.exe", "старый релиз — ObserverGame.exe")
	_check(RL.game_asset(both)["name"] == "ThousandAges.exe", "есть оба — новое имя первым")
	_check(RL.launcher_asset(new_rel)["name"] == "ThousandAgesLauncher.exe", "новый лаунчер по новому имени")
	_check(RL.launcher_asset(old_rel)["name"] == "ObserverLauncher.exe", "лаунчер старого релиза по старому имени")
	_check(RL.game_asset({"assets": [file.call("другое.exe")]}).is_empty(), "без файла игры — пусто")
	var picked := RL.pick_release([old_rel, new_rel], RL.CHANNEL_STABLE)
	_check(picked.get("tag_name") == "v0.2", "стабильная — новый релиз с новым именем")
	_check(RL.pick_release([both], RL.CHANNEL_TEST).get("tag_name") == "nightly", "nightly с новым именем")
	_check(RL.needs_update(new_rel, "v0.1.1", true), "новый релиз — скачать")
	_check(RL.LAUNCHER_VERSION >= 2, "версия лаунчера увеличена после переименования")
	_done()


## Игра, скачанная старым лаунчером (ObserverGame.exe), получает новое имя без повторной загрузки.
func test_old_game_file_migrates() -> void:
	var dir := _temp_dir("rename")
	_write(dir.path_join(Store.OLD_GAME_FILE), "old-name")
	_write(dir.path_join(Store.CONFIG_NAME), '[launcher]\ninstalled_id="v0.1.1"\n')
	var store := Store.new(dir)
	_check(store.game_path().ends_with(RL.GAME_ASSET), "игра лежит под новым именем")
	_check(store.game_exists() and FileAccess.get_file_as_string(store.game_path()) == "old-name", "файл переименован")
	_check(not FileAccess.file_exists(dir.path_join(Store.OLD_GAME_FILE)), "старого имени больше нет")
	_check(store.installed_id == "v0.1.1", "версия установленной игры сохранилась")
	_write(dir.path_join(Store.OLD_GAME_FILE), "stale")
	Store.new(dir)
	_check(FileAccess.get_file_as_string(store.game_path()) == "old-name", "есть новый файл — его не трогаем")
	_check(not FileAccess.file_exists(dir.path_join(Store.OLD_GAME_FILE)), "лишний старый файл убран")
	_done()


## Запасная папка игры старого лаунчера переносится на новое место, существующую не затирает.
func test_move_dir() -> void:
	var root := _temp_dir("move")
	_rm_tree(root)
	DirAccess.make_dir_recursive_absolute(root)
	var old := root.path_join("Observer Launcher/game")
	var new := root.path_join("Thousand Ages Launcher/game")
	DirAccess.make_dir_recursive_absolute(old)
	_write(old.path_join("ThousandAges.exe"), "g")
	_check(Store.move_dir(old, new), "папка перенесена")
	_check(FileAccess.file_exists(new.path_join("ThousandAges.exe")), "игра на новом месте")
	_check(not Store.move_dir(old, new), "старой папки нет — ничего")
	DirAccess.make_dir_recursive_absolute(old)
	_check(not Store.move_dir(old, new), "новая уже есть — не трогаем")
	_done()


func _rm_tree(path: String) -> void:
	for sub in DirAccess.get_directories_at(path):
		_rm_tree(path.path_join(sub))
	for f in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(f))
	DirAccess.remove_absolute(path)

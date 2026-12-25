extends RefCounted
## Перенос данных игрока после переименования игры (#232): «Observer Game» → «Thousand Ages».
## Папка пользователя (user://) зависит от config/custom_user_dir_name: была %APPDATA%\ObserverGame,
## стала %APPDATA%\ThousandAges. При первом запуске новой версии сохранения и настройки копируются
## из старой папки. Старая папка не удаляется: если что-то пойдёт не так, данные останутся на месте.

const OLD_DIR_NAME := "ObserverGame"  # прежнее config/custom_user_dir_name
## Что переносить: папки и файлы в корне user:// (логи и отчёты об ошибке остаются в старой папке).
const ITEMS := ["saves", "settings.cfg"]
## Метка в новой папке: перенос уже был (или переносить было нечего) — больше не проверять.
const MARKER := "migrated_from_observer_game.txt"


## Перенести данные игрока из старой папки в текущую user://. Возвращает число скопированных файлов.
static func run() -> int:
	var new_dir := OS.get_user_data_dir()
	return migrate(new_dir.get_base_dir().path_join(OLD_DIR_NAME), new_dir)


## Скопировать ITEMS из old_dir в new_dir, если перенос ещё не делался и в новой папке нет своих
## сохранений и настроек (их не затираем). Возвращает число скопированных файлов.
static func migrate(old_dir: String, new_dir: String) -> int:
	if old_dir.simplify_path() == new_dir.simplify_path():
		return 0
	if FileAccess.file_exists(new_dir.path_join(MARKER)) or not DirAccess.dir_exists_absolute(old_dir):
		return 0
	for item in ITEMS:
		var p := new_dir.path_join(item)
		if FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p):
			return 0
	DirAccess.make_dir_recursive_absolute(new_dir)
	var copied := 0
	for item in ITEMS:
		copied += _copy(old_dir.path_join(item), new_dir.path_join(item))
	var f := FileAccess.open(new_dir.path_join(MARKER), FileAccess.WRITE)
	if f != null:
		f.store_line("Скопировано файлов из %s: %d" % [old_dir, copied])
		f.close()
	if copied > 0:
		print("Перенесены данные игрока из %s: файлов %d" % [old_dir, copied])
	return copied


## Скопировать файл или папку целиком (с вложенными папками). Возвращает число файлов.
static func _copy(from: String, to: String) -> int:
	if FileAccess.file_exists(from):
		return 1 if DirAccess.copy_absolute(from, to) == OK else 0
	if not DirAccess.dir_exists_absolute(from):
		return 0
	DirAccess.make_dir_recursive_absolute(to)
	var n := 0
	for file in DirAccess.get_files_at(from):
		n += _copy(from.path_join(file), to.path_join(file))
	for sub in DirAccess.get_directories_at(from):
		n += _copy(from.path_join(sub), to.path_join(sub))
	return n

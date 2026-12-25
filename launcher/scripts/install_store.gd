extends RefCounted
## Где лежит игра и что установлено (#194): папка игры, файл настроек лаунчера, замена файла игры.
## Только файлы, без окна и сети. Проверяется тестами launcher/tests/run_tests.gd.

const RL = preload("res://scripts/release_logic.gd")

const CONFIG_NAME := "launcher.cfg"  # в папке игры: канал и установленная версия
const PART_SUFFIX := ".part"  # игра скачивается сначала сюда, потом заменяет старую
const OLD_SUFFIX := ".old"  # старая игра на время замены (если замена не удалась — возвращается)
const USER_GAME_DIR := "user://game"  # запасная папка игры, если рядом с лаунчером писать нельзя
const SECTION := "launcher"
## Игра переименована (#232): до лаунчера 2 игра лежала под старым именем, а запасная папка — в папке
## пользователя старого лаунчера («Observer Launcher»). При запуске это переносится на новые места.
const OLD_GAME_FILE := "ObserverGame.exe"
const OLD_LAUNCHER_USER_DIR := "Observer Launcher"

var dir := ""  # папка игры (абсолютный путь)
var channel := RL.CHANNEL_STABLE
var installed_id := ""  # RL.version_id установленной игры
var installed_title := ""  # RL.version_title установленной игры


## Папка игры: рядом с лаунчером, если туда можно писать (иначе — в папке пользователя).
## base — папка, где лежит лаунчер (в тестах — временная).
static func choose_dir(base: String) -> String:
	if not base.is_empty() and _writable(base):
		return base
	var user := ProjectSettings.globalize_path(USER_GAME_DIR)
	var root := ProjectSettings.globalize_path("user://").trim_suffix("/")
	move_dir(root.get_base_dir().path_join(OLD_LAUNCHER_USER_DIR).path_join(USER_GAME_DIR.get_file()), user)
	DirAccess.make_dir_recursive_absolute(user)
	return user


## Перенести папку old на место new, если new ещё нет (иначе ничего не трогать). true — перенесли.
static func move_dir(old: String, new: String) -> bool:
	if not DirAccess.dir_exists_absolute(old) or DirAccess.dir_exists_absolute(new):
		return false
	DirAccess.make_dir_recursive_absolute(new.get_base_dir())
	return DirAccess.rename_absolute(old, new) == OK


static func _writable(path: String) -> bool:
	var probe := path.path_join(".observer_write_test")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	DirAccess.remove_absolute(probe)
	return true


func _init(p_dir: String) -> void:
	dir = p_dir
	migrate_old_game()
	load_config()


## Игра под старым именем (ObserverGame.exe) получает новое: версия в launcher.cfg остаётся той же,
## поэтому заново скачивать не нужно. Если новый файл уже есть, старый просто убирается.
func migrate_old_game() -> void:
	var old := dir.path_join(OLD_GAME_FILE)
	if dir.is_empty() or not FileAccess.file_exists(old):
		return
	if FileAccess.file_exists(game_path()):
		DirAccess.remove_absolute(old)
	else:
		DirAccess.rename_absolute(old, game_path())


func game_path() -> String:
	return dir.path_join(RL.GAME_ASSET)


func part_path() -> String:
	return game_path() + PART_SUFFIX


func game_exists() -> bool:
	return FileAccess.file_exists(game_path())


func load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(dir.path_join(CONFIG_NAME)) != OK:
		return
	var ch := String(cfg.get_value(SECTION, "channel", RL.CHANNEL_STABLE))
	channel = ch if ch in RL.CHANNELS else RL.CHANNEL_STABLE
	installed_id = String(cfg.get_value(SECTION, "installed_id", ""))
	installed_title = String(cfg.get_value(SECTION, "installed_title", ""))


func save_config() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value(SECTION, "channel", channel)
	cfg.set_value(SECTION, "installed_id", installed_id)
	cfg.set_value(SECTION, "installed_title", installed_title)
	return cfg.save(dir.path_join(CONFIG_NAME))


## Скачанный файл (part_path) встаёт на место игры. Старая игра сначала отодвигается в .old и удаляется
## только после удачной замены; не вышло — старая возвращается. Обрыв связи до этого шага игру не трогает.
## Версия запоминается только после удачной замены.
func install_downloaded(release: Dictionary) -> Error:
	var part := part_path()
	var game := game_path()
	var old := game + OLD_SUFFIX
	if not FileAccess.file_exists(part):
		return ERR_FILE_NOT_FOUND
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	var had_game := FileAccess.file_exists(game)
	if had_game:
		var err := DirAccess.rename_absolute(game, old)
		if err != OK:
			return err  # игра занята (запущена?) — оставляем как есть
	var moved := DirAccess.rename_absolute(part, game)
	if moved != OK:
		if had_game:
			DirAccess.rename_absolute(old, game)
		return moved
	if had_game:
		DirAccess.remove_absolute(old)
	installed_id = RL.version_id(release)
	installed_title = RL.version_title(release)
	return save_config()


## Убрать недокачанный файл (обрыв, ошибка).
func discard_part() -> void:
	if FileAccess.file_exists(part_path()):
		DirAccess.remove_absolute(part_path())

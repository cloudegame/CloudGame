extends RefCounted
## Слоты сохранений (#188): файлы в папке пользователя (user://saves), заголовок с версией формата,
## список сохранений для меню, автосохранение. Сам мир ↔ данные — scripts/sim/save_codec.gd.
##
## Файл (сжат zstd): метка MAGIC, версия формата (SaveCodec.FORMAT_VERSION), сведения для списка
## (seed, размер, дата мира, когда сохранено) и данные мира. Сохранение другой версии формата не грузится —
## вместо падения понятное сообщение. Пишется сначала во временный файл, потом подменяет старый:
## если игра упадёт во время записи, прежнее сохранение цело.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")

const DIR := "user://saves"
const EXT := ".save"
const MAGIC := "OBSERVER-SAVE"
const AUTO := "auto"  # слот автосохранения
const QUICK := "quick"  # слот быстрого сохранения (F5 / F9)
const MANUAL_PREFIX := "save_"  # ручные сохранения: save_1, save_2, …
const AUTOSAVE_YEARS := 10  # автосохранение раз во столько игровых лет
const SLOT_TITLES := {AUTO: "Автосохранение", QUICK: "Быстрое сохранение"}
const OLD_FORMAT_TEXT := "Сохранение сделано другой версией игры (формат %s), эта версия читает формат %d"
const NOT_SAVE_TEXT := "Файл не похож на сохранение игры"
const BROKEN_TEXT := "Сохранение повреждено: %s"


## Сохранить мир в слот. Возвращает "" или текст ошибки.
static func save(world, slot: String, dir := DIR) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var data := SaveCodec.encode(world)
	var errors: PackedStringArray = data["errors"]
	if not errors.is_empty():
		return "не удалось сохранить: " + ", ".join(errors)
	data.erase("errors")
	var path := slot_path(slot, dir)
	var tmp := path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return "не удалось записать файл: %s" % error_string(FileAccess.get_open_error())
	f.store_pascal_string(MAGIC)
	f.store_32(SaveCodec.FORMAT_VERSION)
	f.store_var(meta_of(world, slot))
	f.store_var(data)
	f.close()
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		return "не удалось записать файл: %s" % error_string(err)
	return ""


## Сведения о сохранении для списка (без самого мира).
static func meta_of(world, slot: String) -> Dictionary:
	return {
		"slot": slot,
		"seed": world.params.seed_value,
		"continents": world.params.continents,
		"width": world.map.width,
		"height": world.map.height,
		"year": world.calendar.year(),
		"date": world.calendar.date_string(),
		"saved_unix": int(Time.get_unix_time_from_system()),
		"game_version": str(ProjectSettings.get_setting("application/config/version", "")),
	}


static func slot_path(slot: String, dir := DIR) -> String:
	return dir.path_join(slot + EXT)


## Прочитать только сведения о сохранении: {path, slot, …} или {path, slot, error}.
static func read_meta(path: String) -> Dictionary:
	var out := {"path": path, "slot": path.get_file().get_basename()}
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		out["error"] = NOT_SAVE_TEXT
		return out
	var head := _read_head(f)
	if head.has("error"):
		out["error"] = head["error"]
		return out
	var meta = f.get_var()
	if not (meta is Dictionary):
		out["error"] = BROKEN_TEXT % "нет сведений"
		return out
	meta.merge(out, true)
	return meta


## Загрузить мир из файла: {world, meta} или {error}. Мир сразу готов идти дальше (подписки восстановлены).
static func load_world(path: String) -> Dictionary:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {"error": NOT_SAVE_TEXT}
	var head := _read_head(f)
	if head.has("error"):
		return head
	var meta = f.get_var()
	var data = f.get_var()
	if not (meta is Dictionary) or not (data is Dictionary):
		return {"error": BROKEN_TEXT % "нет данных мира"}
	var res := SaveCodec.decode(data, GameWorld.new(null, false))
	var world = res["world"]
	if world == null:
		return {"error": BROKEN_TEXT % ", ".join(res["errors"])}
	world.rewire()
	return {"world": world, "meta": meta}


## Метка и версия формата в начале файла: {} — всё в порядке, иначе {error}.
static func _read_head(f: FileAccess) -> Dictionary:
	if f.get_length() < MAGIC.length() or f.get_pascal_string() != MAGIC:
		return {"error": NOT_SAVE_TEXT}
	var version := f.get_32()
	if version != SaveCodec.FORMAT_VERSION:
		return {"error": OLD_FORMAT_TEXT % [version, SaveCodec.FORMAT_VERSION]}
	return {}


## Все сохранения папки, свежие сверху: [{path, slot, seed, year, date, saved_unix, …} или {path, slot, error}].
static func list(dir := DIR) -> Array:
	var out: Array = []
	for file in files(dir):
		if file.get_extension() == EXT.trim_prefix("."):
			out.append(read_meta(dir.path_join(file)))
	out.sort_custom(func(a, b): return int(a.get("saved_unix", 0)) > int(b.get("saved_unix", 0)))
	return out


## Файлы папки сохранений; папки ещё нет (ни одного сохранения) — пусто, без ошибки в логе.
static func files(dir := DIR) -> PackedStringArray:
	if not DirAccess.dir_exists_absolute(dir):
		return PackedStringArray()
	return DirAccess.get_files_at(dir)


static func delete(path: String) -> void:
	DirAccess.remove_absolute(path)


## Имя нового ручного слота: save_N, N — на 1 больше самого большого.
static func new_manual_slot(dir := DIR) -> String:
	var top := 0
	for file in files(dir):
		var base := file.get_basename()
		if file.get_extension() == EXT.trim_prefix(".") and base.begins_with(MANUAL_PREFIX):
			top = maxi(top, base.trim_prefix(MANUAL_PREFIX).to_int())
	return MANUAL_PREFIX + str(top + 1)


## Название слота для людей: «Автосохранение», «Быстрое сохранение», «Сохранение 3».
static func slot_title(slot: String) -> String:
	if SLOT_TITLES.has(slot):
		return SLOT_TITLES[slot]
	if slot.begins_with(MANUAL_PREFIX):
		return "Сохранение " + slot.trim_prefix(MANUAL_PREFIX)
	return slot


## Пора ли автосохранению: мир перешёл в новый год, кратный AUTOSAVE_YEARS (год 1 — начало мира, не в счёт).
static func autosave_due(year_before: int, year_now: int) -> bool:
	if year_now <= year_before:
		return false
	for y in range(year_before + 1, year_now + 1):
		if y > 1 and (y - 1) % AUTOSAVE_YEARS == 0:
			return true
	return false


## Строка сведений для списка: «1 марта 154 г. · seed 4 · 512×256 · сохранено 24.12 21:40».
static func describe(meta: Dictionary) -> String:
	if meta.has("error"):
		return meta["error"]
	var parts: PackedStringArray = [
		str(meta.get("date", "")),
		"seed %s" % str(meta.get("seed", "?")),
		"%s×%s" % [str(meta.get("width", "?")), str(meta.get("height", "?"))],
	]
	var unix := int(meta.get("saved_unix", 0))
	if unix > 0:
		var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var t := Time.get_datetime_dict_from_unix_time(unix + bias)
		parts.append("сохранено %02d.%02d.%d %02d:%02d" % [t["day"], t["month"], t["year"], t["hour"], t["minute"]])
	return " · ".join(parts)

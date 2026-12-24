extends RefCounted
## Тесты сохранения и загрузки мира (#188): точное восстановление (мир после загрузки живёт так же, как без
## сохранения), файлы и слоты, старый формат — понятное сообщение, автосохранение, список сохранений.
## Подключены в run_tests.gd (test_save).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")
const SaveSlots = preload("res://scripts/view/save_slots.gd")
const SaveList = preload("res://scripts/view/ui/save_list.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")

const WORLD := {"seed": 11, "width": 128, "height": 64, "chunk_size": 32}
const YEARS_BEFORE := 30  # сколько лет мир живёт до сохранения (успевают появиться поселения)
const YEARS_AFTER := 4  # сколько лет оба мира живут после загрузки
const ODD_DAYS := 47  # сохранение посреди месяца, а не в первый день
const TEST_DIR := "user://test_saves"

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	_clear_dir()
	test_codec_exact_restore()
	test_file_round_trip()
	test_old_format_message()
	test_slots_and_autosave()
	test_save_list()
	_clear_dir()


## Сохранить → загрузить → прожить N лет: мир совпадает с миром, который жил без сохранения.
## Сравниваются все данные мира целиком (их запись в байтах).
func test_codec_exact_restore() -> void:
	var a = GameWorld.new(WORLD)
	a.step_days(YEARS_BEFORE * Calendar.DAYS_PER_YEAR + ODD_DAYS)
	var data := SaveCodec.encode(a)
	runner._check(data["errors"].is_empty(), "мир сохраняется без ошибок: %s" % str(data["errors"]))
	var saved := var_to_bytes(data)
	var res := SaveCodec.decode(bytes_to_var(saved), GameWorld.new(null, false))
	var b = res["world"]
	runner._check(b != null and res["errors"].is_empty(), "мир загружается без ошибок: %s" % str(res["errors"]))
	if b == null:
		return
	b.rewire()
	runner._check(var_to_bytes(SaveCodec.encode(b)) == saved, "сразу после загрузки мир тот же")
	runner._check(b.rng != null and b.rng == b.people.rng and b.rng == b.animals.rng, "один rng на все системы")
	runner._check(b.map == b.people.map and b.map == b.states.map, "одна карта на все системы")
	runner._check(b.chronicle == b.people.chronicle, "летопись мира — та же, что у людей")
	runner._check(b.people.communities.size() > 0, "в мире есть общины")
	a.step_days(YEARS_AFTER * Calendar.DAYS_PER_YEAR)
	b.step_days(YEARS_AFTER * Calendar.DAYS_PER_YEAR)
	runner._check(a.calendar.date_string() == b.calendar.date_string(), "даты совпадают")
	runner._check(
		var_to_bytes(SaveCodec.encode(a)) == var_to_bytes(SaveCodec.encode(b)),
		"через %d лет мир после загрузки совпадает с миром без сохранения" % YEARS_AFTER
	)


## Через файл: сохранить в слот, прочитать сведения, загрузить и прожить год — то же, что без сохранения.
func test_file_round_trip() -> void:
	var a = GameWorld.new(WORLD)
	a.step_days(3 * Calendar.DAYS_PER_YEAR + ODD_DAYS)
	runner._check(SaveSlots.save(a, SaveSlots.QUICK, TEST_DIR) == "", "сохранение в файл")
	var path := SaveSlots.slot_path(SaveSlots.QUICK, TEST_DIR)
	runner._check(FileAccess.file_exists(path), "файл сохранения есть")
	runner._check(not FileAccess.file_exists(path + ".tmp"), "временный файл убран")
	var meta := SaveSlots.read_meta(path)
	runner._check(not meta.has("error"), "сведения читаются: %s" % str(meta.get("error", "")))
	runner._check(int(meta.get("seed", -1)) == 11 and int(meta.get("year", 0)) == 4, "в сведениях seed и год")
	runner._check(meta.get("slot", "") == SaveSlots.QUICK, "в сведениях слот")
	var res := SaveSlots.load_world(path)
	runner._check(res.has("world"), "мир загружается из файла: %s" % str(res.get("error", "")))
	if not res.has("world"):
		return
	var b = res["world"]
	a.step_days(Calendar.DAYS_PER_YEAR)
	b.step_days(Calendar.DAYS_PER_YEAR)
	runner._check(
		var_to_bytes(SaveCodec.encode(a)) == var_to_bytes(SaveCodec.encode(b)),
		"мир из файла через год совпадает с миром без сохранения"
	)


## Сохранение другой версии формата и чужой файл — понятное сообщение, а не падение.
func test_old_format_message() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	var old_path := TEST_DIR.path_join("old" + SaveSlots.EXT)
	var f := FileAccess.open_compressed(old_path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_pascal_string(SaveSlots.MAGIC)
	f.store_32(SaveCodec.FORMAT_VERSION + 100)
	f.store_var({"seed": 1})
	f.close()
	var res := SaveSlots.load_world(old_path)
	runner._check(res.has("error") and "формат" in str(res["error"]), "старый формат: %s" % str(res.get("error")))
	runner._check(SaveSlots.read_meta(old_path).has("error"), "в списке у старого формата — пояснение")
	var junk_path := TEST_DIR.path_join("junk" + SaveSlots.EXT)
	var j := FileAccess.open(junk_path, FileAccess.WRITE)
	j.store_string("это не сохранение")
	j.close()
	res = SaveSlots.load_world(junk_path)
	runner._check(res.get("error", "") == SaveSlots.NOT_SAVE_TEXT, "чужой файл — «не похож на сохранение»")
	runner._check(SaveSlots.read_meta(junk_path).has("error"), "чужой файл в списке — с пояснением")
	var bad := SaveCodec.decode({"version": SaveCodec.FORMAT_VERSION + 1}, GameWorld.new(null, false))
	runner._check(bad["world"] == null and not bad["errors"].is_empty(), "кодек не читает чужую версию")
	SaveSlots.delete(old_path)
	SaveSlots.delete(junk_path)


## Слоты: новые ручные по номерам, названия; автосохранение раз в AUTOSAVE_YEARS лет.
func test_slots_and_autosave() -> void:
	DirAccess.make_dir_recursive_absolute(TEST_DIR)
	runner._check(SaveSlots.new_manual_slot(TEST_DIR) == "save_1", "первое ручное сохранение — save_1")
	var w = GameWorld.new(WORLD)
	SaveSlots.save(w, "save_1", TEST_DIR)
	SaveSlots.save(w, "save_7", TEST_DIR)
	runner._check(SaveSlots.new_manual_slot(TEST_DIR) == "save_8", "следующее — за самым большим номером")
	runner._check(SaveSlots.slot_title("save_7") == "Сохранение 7", "название ручного слота")
	runner._check(SaveSlots.slot_title(SaveSlots.AUTO) == "Автосохранение", "название автосохранения")
	var n := SaveSlots.AUTOSAVE_YEARS
	runner._check(not SaveSlots.autosave_due(1, 1), "без смены года автосохранения нет")
	runner._check(not SaveSlots.autosave_due(1, 2), "второй год — рано")
	runner._check(SaveSlots.autosave_due(n, n + 1), "год %d — автосохранение" % (n + 1))
	runner._check(not SaveSlots.autosave_due(n + 1, n + 2), "год %d — нет" % (n + 2))
	runner._check(SaveSlots.autosave_due(n - 1, n + 3), "перескочили через нужный год — тоже сохраняем")
	for slot in ["save_1", "save_7"]:
		SaveSlots.delete(SaveSlots.slot_path(slot, TEST_DIR))


## Список сохранений: строка на сохранение, «Загрузить» посылает путь, старый формат загрузить нельзя,
## удаление — со второго нажатия.
func test_save_list() -> void:
	_clear_dir()
	var list := SaveList.new()
	list.dir = TEST_DIR
	list.refresh()
	runner._check(list.load_buttons.is_empty(), "пустая папка — нет строк")
	var w = GameWorld.new(WORLD)
	SaveSlots.save(w, SaveSlots.AUTO, TEST_DIR)
	var f := FileAccess.open_compressed(
		TEST_DIR.path_join("old" + SaveSlots.EXT), FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD
	)
	f.store_pascal_string(SaveSlots.MAGIC)
	f.store_32(0)
	f.close()
	list.refresh()
	runner._check(list.load_buttons.size() == 2, "две строки: %d" % list.load_buttons.size())
	var got: Array = []
	list.load_requested.connect(func(path: String): got.append(path))
	var enabled := 0
	for b in list.load_buttons:
		if not b.disabled:
			enabled += 1
			b.pressed.emit()
	runner._check(enabled == 1, "старый формат загрузить нельзя")
	runner._check(
		got.size() == 1 and got[0] == SaveSlots.slot_path(SaveSlots.AUTO, TEST_DIR), "«Загрузить» посылает путь"
	)
	var row: Control = list.load_buttons[0].get_parent()
	var del: Button = row.get_child(row.get_child_count() - 1)
	del.pressed.emit()
	runner._check(SaveSlots.list(TEST_DIR).size() == 2, "первое нажатие «Удалить» только спрашивает")
	del.pressed.emit()
	runner._check(SaveSlots.list(TEST_DIR).size() == 1, "второе нажатие удаляет")
	list.free()


func _clear_dir() -> void:
	for f in DirAccess.get_files_at(TEST_DIR):
		DirAccess.remove_absolute(TEST_DIR.path_join(f))

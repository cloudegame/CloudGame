extends RefCounted
## Живые записи вместо синтетики (#231): какие звуки заменены записями CC0 с freesound.org.
## Игра берёт звуки по прежним путям (assets/audio/...), так что подключать ничего не нужно:
## файлы просто стали живыми. Прежняя синтетика лежит в assets/audio/synth/<тот же путь> —
## для витрины «было/стало» в звуковой лаборатории (страница «Живые записи»).
## Сборка и обработка записей — tools/audio/gen_live.py, авторы — assets/CREDITS.md.

const AUDIO_DIR := "res://assets/audio/"
const SYNTH_DIR := "res://assets/audio/synth/"
const EVENTS_PREFIX := "events/"

## Заменённые звуки: путь внутри assets/audio (набор событий — папка events/<набор>, фон — файл без .ogg),
## подпись в лаборатории и откуда запись (номера записей на freesound.org).
const REPLACED := [
	{"path": "events/wolf", "name": "Волк: вой одиночки и стаи", "source": "#500646 betchkal, #651193 Borgory"},
	{"path": "events/gull", "name": "Чайки", "source": "#507380, #377107, #510917"},
	{"path": "events/raven", "name": "Ворон", "source": "#519591, #864903, #835857, #476693"},
	{"path": "events/bird_tropic", "name": "Тропические птицы", "source": "#653741, #426274, #737513, #408651"},
	{"path": "events/herd", "name": "Скот: коровы, овцы, козы", "source": "#181955, #117795, #383144, #623795"},
	{"path": "events/axe", "name": "Топор по дереву", "source": "#753925, #655325, #706978"},
	{"path": "events/fire_pop", "name": "Треск костра", "source": "#588401, #729395"},
	{"path": "settlements/fire", "name": "Костёр (слой поселения)", "source": "#729395 HECKFRICKER"},
	{"path": "settlements/livestock", "name": "Скот у поселения", "source": "наборы «Скот»"},
	{"path": "settlements/chopping", "name": "Рубка дров", "source": "набор «Топор»"},
	{"path": "settlements/dogs", "name": "Лай собак вдали", "source": "#724918, #662879, #160366"},
	{"path": "settlements/children", "name": "Дети в деревне", "source": "#674658 felix.blume"},
	{"path": "settlements/voices_crowd", "name": "Гул многих голосов", "source": "#640254 gecop"},
	{"path": "nature/coast", "name": "Прибой", "source": "#623052 goochiano"},
	{"path": "nature/river", "name": "Река", "source": "#840470 JW_Audio"},
	{"path": "nature/rain", "name": "Дождь", "source": "#79272 ra_gun"},
	{"path": "nature/wind_strong", "name": "Сильный ветер", "source": "#454373 kyles"},
	{"path": "spatial/fire", "name": "Костёр (3D-источник)", "source": "#729395 HECKFRICKER"},
	{"path": "spatial/river", "name": "Река (3D-источник)", "source": "#840470 JW_Audio"},
]


static func is_set(entry: Dictionary) -> bool:
	return String(entry["path"]).begins_with(EVENTS_PREFIX)


## Имя набора событий («wolf») или пустая строка у фона.
static func set_name_of(entry: Dictionary) -> String:
	return String(entry["path"]).trim_prefix(EVENTS_PREFIX) if is_set(entry) else ""


## Путь к файлу: живая запись (live = true) или прежняя синтетика; у набора — вариант index (с нуля).
static func file_of(entry: Dictionary, live: bool, index := 0) -> String:
	var root := AUDIO_DIR if live else SYNTH_DIR
	var path := String(entry["path"])
	if is_set(entry):
		return root + "%s/%s_%d.ogg" % [path, set_name_of(entry), index + 1]
	return root + path + ".ogg"


## Все файлы одной стороны «было/стало» (у набора — все варианты, что есть на диске).
static func files_of(entry: Dictionary, live: bool, max_variants := 8) -> Array:
	if not is_set(entry):
		return [file_of(entry, live)]
	var out: Array = []
	for i in max_variants:
		var path := file_of(entry, live, i)
		if not ResourceLoader.exists(path):
			break
		out.append(path)
	return out


## Шина, на которой звук звучит в игре: поселения — Settlements, остальное — Nature.
static func bus_of(entry: Dictionary) -> String:
	var path := String(entry["path"])
	if path.begins_with("settlements/") or path in ["events/axe", "events/fire_pop", "events/herd"]:
		return "Settlements"
	return "Nature"

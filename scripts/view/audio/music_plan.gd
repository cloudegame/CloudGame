extends RefCounted
## План музыки (#234): что играть и как громко — без узлов и звука, чтобы проверять тестами.
## Узел, который по этому плану играет звук, — music_director.gd.
##
## Фон: спокойные треки эпохи по очереди (без повтора подряд), между треками — пауза тишины
## (GAP_MIN–GAP_MAX с), чтобы слышна была природа. Смена эпохи — плавный переход (CROSSFADE_SEC) в трек
## новой эпохи. Ночью музыка тише (NIGHT_DB). Акцент события (начало войны, основание государства, смерть
## правителя, смена эпохи, катастрофа) звучит поверх: фон на это время приглушается (ACCENT_DUCK_DB).
## Только отображение: случайность — свой RandomNumberGenerator, не world.rng.

const MUSIC_DIR := "res://assets/audio/music/"
const ACCENTS_DIR := "res://assets/audio/music/accents/"

## Эпоха игры (id из data/tech/techs.json) → папка треков. Новые эпохи — новые папки (antiquity, …):
## пока папки нет, звучит музыка ближайшей прежней эпохи.
const ERA_FOLDER := {"clan": "primitive", "tribe": "primitive", "farmers": "farmers", "copper": "farmers"}
const DEFAULT_FOLDER := "primitive"
## Треки папок (файлы <папка>/<трек>.ogg, генератор — tools/audio/gen_music.py).
const TRACKS := {
	"primitive": ["tribal", "tribal_hangout", "camp_ditty"],
	"farmers": ["meadow_harp", "flora", "temple"],
}
## Акценты событий: файл accents/<имя>.ogg.
const ACCENTS := ["war", "state_founded", "ruler_death", "era_change", "disaster"]
## Событие летописи (scripts/sim/chronicle.gd) → акцент. Война появится в 0.2.5 — акцент «war» уже готов.
const CHRONICLE_ACCENT := {
	"state_founded": "state_founded",
	"state_rise": "state_founded",
	"ruler_changed": "ruler_death",
	"era_first": "era_change",
	"drought": "disaster",
	"cold_winter": "disaster",
	"famine": "disaster",
	"war": "war",
}

const CROSSFADE_SEC := 8.0  # смена эпохи: старый трек затихает, новый вступает за столько секунд
const FADE_IN_SEC := 6.0  # новый трек после паузы вступает плавно
const GAP_MIN := 45.0  # тишина между треками, с: природа должна быть слышна
const GAP_MAX := 120.0
const FIRST_GAP := 20.0  # после запуска музыка вступает не сразу
const NIGHT_DB := -5.0  # ночью тише
const NIGHT_FROM := 21.0  # час, с которого ночь (плавно за час)
const NIGHT_TO := 5.0
const ACCENT_DUCK_DB := -12.0  # фон под акцентом
const DUCK_SEC := 1.5  # фон приглушается и возвращается за столько секунд
const ACCENT_COOLDOWN := 30.0  # два акцента подряд не чаще, с (лишние пропускаются)
const ACCENT_NIGHT_DB := -4.0  # акцент ночью тише
const SILENT := 0.001

var folder := DEFAULT_FOLDER  # папка текущей эпохи
var track := ""  # путь трека, который звучит (пусто — тишина)
var track_left := 0.0  # сколько секунд трека осталось
var gap_left := FIRST_GAP  # сколько секунд тишины осталось до следующего трека
var level := 0.0  # громкость текущего трека 0..1 (вступление и переход)
var old_track := ""  # трек прежней эпохи, который затихает (кроссфейд)
var old_level := 0.0
var duck := 1.0  # приглушение фона акцентом 0..1 (1 — без приглушения)
var accent_left := 0.0  # сколько секунд звучит акцент
var accent_cooldown := 0.0
var hour := 12.0
var _pending := ""  # трек, который пора запустить (отдаёт step)
var _last := {}  # папка -> последний сыгранный трек
var _lengths := {}  # путь -> длина, с (задаёт директор по загруженному звуку)
var _rng := RandomNumberGenerator.new()


func _init(seed_value := 234) -> void:
	_rng.seed = seed_value


static func folder_of(era: String) -> String:
	return ERA_FOLDER.get(era, DEFAULT_FOLDER)


static func track_path(folder_name: String, track_name: String) -> String:
	return MUSIC_DIR + "%s/%s.ogg" % [folder_name, track_name]


static func accent_path(accent: String) -> String:
	return ACCENTS_DIR + accent + ".ogg"


## Акцент для записи летописи; пустая строка — событие без музыки.
static func accent_for(kind: String) -> String:
	return CHRONICLE_ACCENT.get(kind, "")


## Ночной множитель громкости (амплитуда): 1 днём, NIGHT_DB ночью, переход — за час.
static func night_gain(h: float) -> float:
	var t := 0.0
	if h >= NIGHT_FROM or h < NIGHT_TO:
		t = 1.0
	elif h >= NIGHT_FROM - 1.0:
		t = h - (NIGHT_FROM - 1.0)
	elif h < NIGHT_TO + 1.0:
		t = 1.0 - (h - NIGHT_TO)
	return db_to_linear(NIGHT_DB * t)


func set_length(path: String, seconds: float) -> void:
	_lengths[path] = seconds


## Эпоха сменилась: если у неё другая папка — кроссфейд за CROSSFADE_SEC: прежний трек затихает,
## трек новой эпохи вступает. В паузе тишины новая музыка просто вступит в свой срок.
func set_era(era: String) -> void:
	var f := folder_of(era)
	if f == folder:
		return
	folder = f
	if track != "":
		old_track = track
		old_level = level
		_start(pick_track())


func set_hour(h: float) -> void:
	hour = h


## Следующий трек папки: случайный, не тот, что звучал в ней прошлым.
func pick_track() -> String:
	var names: Array = TRACKS.get(folder, TRACKS[DEFAULT_FOLDER])
	var last: String = _last.get(folder, "")
	var choice: String = names[_rng.randi_range(0, names.size() - 1)]
	if names.size() > 1 and choice == last:
		choice = names[(names.find(last) + _rng.randi_range(1, names.size() - 1)) % names.size()]
	_last[folder] = choice
	return track_path(folder, choice)


## Акцент события: путь или пусто (если только что звучал другой). Фон приглушается на его время.
func accent(accent_name: String, length: float) -> String:
	if not accent_name in ACCENTS or accent_cooldown > 0.0:
		return ""
	accent_left = length
	accent_cooldown = ACCENT_COOLDOWN
	return accent_path(accent_name)


## Шаг плана на delta секунд. Возвращает путь трека, который пора запустить (пусто — ничего нового).
func step(delta: float) -> String:
	accent_cooldown = maxf(0.0, accent_cooldown - delta)
	accent_left = maxf(0.0, accent_left - delta)
	var duck_target := db_to_linear(ACCENT_DUCK_DB) if accent_left > 0.0 else 1.0
	duck = move_toward(duck, duck_target, delta / DUCK_SEC)
	if old_track != "":
		old_level = move_toward(old_level, 0.0, delta / CROSSFADE_SEC)
		if old_level <= SILENT:
			old_track = ""
			old_level = 0.0
	if track == "":
		gap_left -= delta
		if gap_left <= 0.0:
			_start(pick_track())
	else:
		track_left -= delta
		var fade_sec := CROSSFADE_SEC if old_track != "" else FADE_IN_SEC
		level = move_toward(level, 1.0, delta / fade_sec)
		if track_left <= 0.0:
			# Трек доигран (конец у файлов плавный): пауза тишины, чтобы слышна была природа.
			track = ""
			level = 0.0
			gap_left = _rng.randf_range(GAP_MIN, GAP_MAX)
	var started := _pending
	_pending = ""
	return started


func _start(path: String) -> void:
	track = path
	track_left = _lengths.get(path, 0.0)
	level = 0.0
	_pending = path


## Громкость фона сейчас (амплитуда 0..1): трек × приглушение акцентом × ночь.
func music_gain() -> float:
	return level * duck * night_gain(hour)


## Громкость затихающего трека прежней эпохи.
func old_gain() -> float:
	return old_level * duck * night_gain(hour)


func accent_gain() -> float:
	return db_to_linear(ACCENT_NIGHT_DB) if night_gain(hour) < 0.999 else 1.0

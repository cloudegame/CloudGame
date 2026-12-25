extends Node
## Фон природы: три слоя поверх друг друга — биом, время суток, погода.
## Смена биома, времени суток или погоды — плавный переход (равномощное затухание/нарастание),
## без щелчков (#200): смена биома — за FADE_SECONDS, погоды — за WEATHER_FADE_SECONDS, слой времени суток
## (птицы, сверчки) нарастает и затихает медленно, вместе со светом — за PHASE_FADE_SECONDS.
## Общая громкость (масштаб камеры, пауза) тоже меняется плавно: set_gain задаёт цель, слышимая громкость
## gain_now идёт к ней за GAIN_SECONDS. В начале игры gain_now = 0: природа проявляется, а не включается.
## Расчёт громкостей — без узлов и звука (mix_step), его проверяют тесты.
## Только отображение: читает состояние, которое ему передают (set_biome, set_hour, set_weather).
## Поверх фонов — случайные события биома (#222): крик птицы, треск ветки, плеск рыбы (NatureEvents, дочерний
## узел events); их громкость — общая громкость × детали (set_detail: вблизи 1, издалека 0).
## Ветер высоты (#222, 3D): set_air поднимает слой сильного ветра, когда камера высоко (HeightMix).
##
## Использование:
##   var amb := NatureAmbience.new()
##   add_child(amb)
##   amb.set_biome("forest"); amb.set_hour(6.5); amb.set_weather("rain")

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const NatureEvents = preload("res://scripts/view/audio/nature_events.gd")

const NATURE_DIR := "res://assets/audio/nature/"
const BIOMES := [
	"forest",
	"taiga",
	"steppe",
	"tundra",
	"swamp",
	"coast",
	"river",
	"lake",
	"ocean",
	"jungle",
	"savanna",
	"desert",
	"mountain",
]
const PHASES := ["morning", "day", "evening", "night"]
## «clear» — ясно, без звука погоды.
const WEATHERS := ["clear", "rain", "wind_strong"]

const FADE_SECONDS := 4.0  # длительность перехода между фонами биомов (перекрёстный, 3–5 с)
const PHASE_FADE_SECONDS := 30.0  # слой времени суток нарастает и затихает за столько секунд (вместе со светом)
const WEATHER_FADE_SECONDS := 6.0  # дождь и ветер приходят и уходят за столько секунд
const GAIN_SECONDS := 1.5  # общая громкость проходит путь 0→1 за столько секунд (масштаб, пауза, запуск)
const SILENT_LEVEL := 0.001  # уровень, ниже которого звук останавливается

## Звуки без своего файла: играют файл другого звука с другой высотой (pitch_scale).
## Открытое море (#105) — прибой coast.ogg, замедленный и пониженный: вместо наката и шипения пены
## у берега — глухие длинные волны. Своей записи открытого моря пока нет.
const SOURCES := {"ocean": {"file": "coast", "pitch": 0.62}}
## Над открытым морем всегда дует ветер: уровень слоя сильного ветра (0..1).
const OCEAN_WIND := 0.55

## Часы начала времени суток (игровые часы 0..24).
const MORNING_HOUR := 5.0
const DAY_HOUR := 9.0
const EVENING_HOUR := 18.0
const NIGHT_HOUR := 22.0

## Громкость каждого звука при полном уровне, дБ (баланс сведения).
const SOUND_DB := {
	"forest": -2.0,
	"taiga": -3.0,
	"steppe": -3.0,
	"tundra": -4.0,
	"swamp": -2.0,
	"coast": -2.0,
	"river": -3.0,
	"lake": -3.0,
	"ocean": -5.0,
	"jungle": -3.0,
	"savanna": -3.0,
	"desert": -4.0,
	"mountain": -3.0,
	"morning": -2.0,
	"day": -4.0,
	"evening": -3.0,
	"night": -3.0,
	"rain": -1.0,
	"wind_strong": -2.0,
}

## Насколько слышна живность времени суток в каждом биоме (в тундре птиц почти нет,
## у моря их заглушает прибой). 1 — полностью.
const PHASE_GAIN_BY_BIOME := {
	"forest": 1.0,
	"taiga": 0.75,
	"steppe": 0.8,
	"tundra": 0.25,
	"swamp": 0.85,
	"coast": 0.5,
	"river": 0.85,
	"lake": 0.9,
	"ocean": 0.0,  # вдали от берега ни птиц, ни сверчков
	# Новые биомы (#222): своя живность звучит событиями, общий слой птиц умеренной полосы — тише.
	"jungle": 0.5,
	"savanna": 0.5,
	"desert": 0.15,
	"mountain": 0.3,
}
## Ночью сверчков не слышно в холоде: отдельный множитель ночного слоя.
const NIGHT_GAIN_BY_BIOME := {"tundra": 0.1, "taiga": 0.5, "desert": 0.4, "mountain": 0.3}
## Под дождём и сильным ветром живность притихает.
const WEATHER_PHASE_GAIN := {"clear": 1.0, "rain": 0.4, "wind_strong": 0.5}

var biome := "forest"
var phase := "day"
var weather := "clear"
## Общая громкость микшера 0..1, к которой идёт звук (на карте мира — по масштабу камеры).
var gain := 1.0
## Слышимая общая громкость: плавно идёт к gain. 0 — все звуки остановлены.
var gain_now := 0.0
## Ветер высоты 0..1 (3D: камера высоко над землёй) — нижняя граница слоя сильного ветра.
var air := 0.0
## События биома поверх фона (создаются в _ready).
var events: NatureEvents

var _players := {}  # имя звука -> AudioStreamPlayer
var _levels := {}  # имя звука -> текущий уровень 0..1
var _targets := {}  # имя звука -> целевой уровень 0..1
var _applied := {}  # имя звука -> уровень, уже выставленный плееру


func _ready() -> void:
	AudioBuses.ensure()
	_retarget()
	events = NatureEvents.new()
	events.name = "Events"
	add_child(events)
	events.set_place(biome, phase, weather)


func _process(delta: float) -> void:
	for sound in mix_step(delta):
		_apply(sound, _levels[sound])
	if events != null:
		events.gain = gain_now


## Шаг микшера на delta секунд без звука: уровни идут к целям, общая громкость — к gain.
## Возвращает звуки, чью громкость нужно перевыставить.
func mix_step(delta: float) -> Array:
	var new_gain := move_toward(gain_now, gain, delta / GAIN_SECONDS)
	if new_gain != gain_now:
		gain_now = new_gain
		_applied.clear()
	var changed: Array = []
	for sound in _all_sounds():
		var old_level: float = _levels.get(sound, 0.0)
		var level := step_level(old_level, _targets.get(sound, 0.0), delta, fade_seconds(sound))
		if level == old_level and _applied.get(sound, -1.0) == level:
			continue
		_levels[sound] = level
		_applied[sound] = level
		changed.append(sound)
	return changed


## Громкость звука сейчас, дБ (-80 — тишина): уровень и слышимая общая громкость.
func db_of(sound: String) -> float:
	return player_db(sound, _levels.get(sound, 0.0), gain_now)


func set_biome(value: String) -> void:
	if value in BIOMES:
		biome = value
		_retarget()


func set_phase(value: String) -> void:
	if value in PHASES:
		phase = value
		_retarget()


## Время суток по игровому часу (0..24).
func set_hour(hour: float) -> void:
	set_phase(phase_for_hour(hour))


## Общая громкость 0..1: слышимая громкость плавно идёт к ней за GAIN_SECONDS.
func set_gain(value: float) -> void:
	gain = clampf(value, 0.0, 1.0)


func set_weather(value: String) -> void:
	if value in WEATHERS:
		weather = value
		_retarget()


## Ветер высоты 0..1 (HeightMix.mix(...).air): слой сильного ветра звучит не тише этого.
func set_air(value: float) -> void:
	air = clampf(value, 0.0, 1.0)
	_retarget()


## Громкость событий биома 0..1 (детали: вблизи 1, издалека 0).
func set_detail(value: float) -> void:
	if events != null:
		events.detail = clampf(value, 0.0, 1.0)


## Цели уровней по биому, времени суток, погоде и ветру высоты; события биома — туда же.
func _retarget() -> void:
	_targets = targets_for(biome, phase, weather)
	_targets["wind_strong"] = maxf(_targets["wind_strong"], air)
	if events != null:
		events.set_place(biome, phase, weather)


## Текущий уровень звука 0..1 (для отладочного вывода в лаборатории).
func level_of(sound: String) -> float:
	return _levels.get(sound, 0.0)


## Файл, который играет звук (у звуков из SOURCES — чужой файл).
static func file_of(sound: String) -> String:
	var src: Dictionary = SOURCES.get(sound, {})
	return NATURE_DIR + str(src.get("file", sound)) + ".ogg"


## Время суток для игрового часа.
static func phase_for_hour(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h >= NIGHT_HOUR or h < MORNING_HOUR:
		return "night"
	if h < DAY_HOUR:
		return "morning"
	if h < EVENING_HOUR:
		return "day"
	return "evening"


## Целевые уровни всех звуков (0..1) для сочетания биом + время суток + погода.
static func targets_for(p_biome: String, p_phase: String, p_weather: String) -> Dictionary:
	var result := {}
	for sound in _all_sounds():
		result[sound] = 0.0
	result[p_biome] = 1.0
	var gain: float = PHASE_GAIN_BY_BIOME.get(p_biome, 1.0) * WEATHER_PHASE_GAIN.get(p_weather, 1.0)
	if p_phase == "night":
		gain *= NIGHT_GAIN_BY_BIOME.get(p_biome, 1.0)
	result[p_phase] = gain
	if p_weather != "clear":
		result[p_weather] = 1.0
	if p_biome == "ocean":
		result["wind_strong"] = maxf(result["wind_strong"], OCEAN_WIND)
	return result


## Длительность перехода звука: фон биома, слой времени суток или погода.
static func fade_seconds(sound: String) -> float:
	if sound in PHASES:
		return PHASE_FADE_SECONDS
	if sound in WEATHERS:
		return WEATHER_FADE_SECONDS
	return FADE_SECONDS


## Один шаг перехода: уровень идёт к цели с постоянной скоростью (весь путь 0→1 за seconds).
static func step_level(level: float, target: float, delta: float, seconds := FADE_SECONDS) -> float:
	return move_toward(level, target, delta / seconds)


## Громкость (дБ) звука на уровне level: равномощная кривая, чтобы при перекрёстном
## переходе двух фонов общая громкость не проседала посередине.
static func volume_db_for(sound: String, level: float) -> float:
	if level <= SILENT_LEVEL:
		return -80.0
	return SOUND_DB.get(sound, 0.0) + linear_to_db(sin(level * PI * 0.5))


## Громкость (дБ) звука на уровне level при общей громкости g; -80 — звук не нужен (остановить).
static func player_db(sound: String, level: float, g: float) -> float:
	if level <= SILENT_LEVEL or g <= SILENT_LEVEL:
		return -80.0
	return volume_db_for(sound, level) + linear_to_db(g)


static func _all_sounds() -> Array:
	return BIOMES + PHASES + WEATHERS.slice(1)


func _apply(sound: String, level: float) -> void:
	var db := player_db(sound, level, gain_now)
	if db <= -80.0:
		var silent: AudioStreamPlayer = _players.get(sound)
		if silent != null and silent.playing:
			silent.stop()
		return
	var player := _player(sound)
	if player == null:
		return
	player.volume_db = db
	if not player.playing:
		# Начинаем с случайного места цикла, чтобы повторные включения не звучали одинаково.
		player.play(randf() * player.stream.get_length())


func _player(sound: String) -> AudioStreamPlayer:
	if _players.has(sound):
		return _players[sound]
	var stream = load(file_of(sound))
	if stream == null:
		push_warning("Нет звука природы: " + sound)
		_players[sound] = null
		return null
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AudioBuses.NATURE
	player.volume_db = -80.0
	player.pitch_scale = float(SOURCES.get(sound, {}).get("pitch", 1.0))
	add_child(player)
	_players[sound] = player
	return player

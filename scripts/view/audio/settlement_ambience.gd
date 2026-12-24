extends Node
## Звуки поселения или стоянки вблизи (этап K2, #159): слои жизни людей поверх фона природы.
## Только отображение: состояние поселения ему передают (set_place, set_hour, set_gain), мир он не читает.
##
## Слои (assets/audio/settlements/, бесшовные циклы 30 с): костёр, голоса (мало людей / толпа), дети,
## собаки, обработка камня, рубка дерева, гончары, зернотёрка, скот, медники.
## 1. Эпоха общины (Community.era: clan, tribe, farmers, copper) задаёт, какие слои звучат (ERA_LAYERS).
## 2. Занятия общины (Community.professions), если известны, задают громкость слоёв работы (PROFESSION_LAYERS).
## 3. Час суток: ночью работа стихает, дети спят, у костра тихий разговор (PHASE_GAIN).
## 4. Размер: в большом поселении гул толпы вместо разговора у костра и всё громче (size_gain, crowd_share).
## 5. Масштаб камеры и расстояние от центра экрана до поселения — общая громкость (audible_gain).
## Смена поселения, эпохи или размера — плавный переход за FADE_SECONDS, смена часа суток — медленнее,
## за PHASE_FADE_SECONDS (работа стихает к вечеру постепенно). Общая громкость (масштаб, расстояние, пауза)
## меняется плавно (#200): set_gain задаёт цель, слышимая громкость gain_now идёт к ней за GAIN_SECONDS —
## при приближении поселение проявляется, а не включается. Расчёт — без узлов и звука (mix_step).
##
## Использование:
##   var s := SettlementAmbience.new()
##   add_child(s)
##   s.set_place("farmers", 120, community.professions)
##   s.set_hour(hour)
##   s.set_gain(SettlementAmbience.audible_gain(zoom, dist_frac, 120))
##   nature.set_gain(nature_gain * SettlementAmbience.nature_duck(s.gain))

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")

const SETTLEMENT_DIR := "res://assets/audio/settlements/"
const LAYERS := [
	"fire",
	"voices_few",
	"voices_crowd",
	"children",
	"dogs",
	"flint",
	"chopping",
	"pottery",
	"quern",
	"livestock",
	"copper",
]
const ERAS := ["clan", "tribe", "farmers", "copper"]  # id эпох из data/tech/techs.json

const FADE_SECONDS := 3.0  # длительность перехода между состояниями (другое поселение, эпоха, размер)
const PHASE_FADE_SECONDS := 20.0  # переход от дня к вечеру и ночи — за столько секунд
const GAIN_SECONDS := 2.0  # общая громкость проходит путь 0→1 за столько секунд
const SILENT_LEVEL := 0.001  # уровень, ниже которого звук останавливается

## Громкость каждого слоя при полном уровне, дБ (сведение с фоном природы: природа ~ -2…-3 дБ).
## Сплошные слои (костёр, голоса) — чуть тише природы, удары и голоса животных — ещё тише:
## всё вместе в большом поселении не громче фона природы больше чем на 3 дБ (tools/audio/mix_check.py).
const SOUND_DB := {
	"fire": -5.0,
	"voices_few": -5.0,
	"voices_crowd": -6.0,
	"children": -8.0,
	"dogs": -10.0,
	"flint": -8.0,
	"chopping": -8.0,
	"pottery": -9.0,
	"quern": -10.0,
	"livestock": -8.0,
	"copper": -10.0,
}

## Слои эпохи (0..1). Голоса здесь не указаны: они звучат всегда (смесь по размеру — crowd_share).
## Если занятия общины известны, слои из PROFESSION_LAYERS считаются по занятиям, а не отсюда.
## Медники и рубка дерева — всегда по эпохе (своего занятия у них в 0.1 нет).
const ERA_LAYERS := {
	"clan": {"fire": 1.0, "children": 0.7, "dogs": 0.5, "flint": 0.9, "chopping": 0.35},
	"tribe": {"fire": 1.0, "children": 0.8, "dogs": 0.6, "flint": 0.75, "chopping": 0.55, "pottery": 0.35},
	"farmers":
	{
		"fire": 0.7,
		"children": 0.9,
		"dogs": 0.5,
		"flint": 0.3,
		"chopping": 0.8,
		"pottery": 0.5,
		"quern": 0.8,
		"livestock": 0.6,
	},
	"copper":
	{
		"fire": 0.7,
		"children": 0.9,
		"dogs": 0.55,
		"flint": 0.1,
		"chopping": 0.8,
		"pottery": 0.6,
		"quern": 0.8,
		"livestock": 0.7,
		"copper": 0.85,
	},
}
const DEFAULT_ERA := "clan"  # неизвестная эпоха (новые эпохи, пока для них не подобран звук)

## Занятие (id из data/people/society.json) → [слой, доля взрослых, при которой слой звучит в полную силу].
## Собиратели работают вдали от стоянки — своего слоя у них нет.
const PROFESSION_LAYERS := {
	"hunter": ["flint", 0.35],  # охотники сами делают наконечники и скребки
	"farmer": ["quern", 0.4],
	"herder": ["livestock", 0.25],
	"potter": ["pottery", 0.06],
}
const PROFESSION_MAX := 0.9  # потолок слоя работы по занятиям
## Камень уступает металлу: множитель слоя обработки камня по эпохе (при известных занятиях).
const FLINT_BY_ERA := {"clan": 1.0, "tribe": 0.85, "farmers": 0.4, "copper": 0.15}

## Группа слоя — для множителей времени суток.
const LAYER_GROUP := {
	"fire": "fire",
	"voices_few": "voices",
	"voices_crowd": "voices",
	"children": "children",
	"dogs": "dogs",
	"flint": "work",
	"chopping": "work",
	"pottery": "work",
	"quern": "work",
	"copper": "work",
	"livestock": "livestock",
}
## Время суток → множитель группы: ночью работа стоит, дети спят, у костра говорят вполголоса.
const PHASE_GAIN := {
	"morning": {"fire": 0.8, "voices": 0.75, "children": 0.6, "dogs": 1.0, "work": 0.7, "livestock": 1.0},
	"day": {"fire": 0.7, "voices": 1.0, "children": 1.0, "dogs": 0.8, "work": 1.0, "livestock": 1.0},
	"evening": {"fire": 1.0, "voices": 1.0, "children": 0.5, "dogs": 1.0, "work": 0.25, "livestock": 0.6},
	"night": {"fire": 1.0, "voices": 0.35, "children": 0.0, "dogs": 0.8, "work": 0.0, "livestock": 0.25},
}

## Размер: с CROWD_FROM человек в разговор у костра вплетается гул толпы, к CROWD_FULL — только толпа.
const CROWD_FROM := 40.0
const CROWD_FULL := 200.0
## Общая громкость по размеру: стоянка в SIZE_SMALL человек — SIZE_GAIN_MIN, поселение в SIZE_BIG — полная.
const SIZE_SMALL := 10.0
const SIZE_BIG := 300.0
const SIZE_GAIN_MIN := 0.5

## Масштаб камеры: ниже ZOOM_SILENT поселения не слышно, к ZOOM_FULL — полная громкость.
## Природа слышна с 0,9 (world_ambience.gd), поселение — ближе: местность с жилищами проступает с 2
## (world_view TERRAIN_FROM), к 3 карта скрыта, к 4 стоянка крупно — звук в полную силу (#175).
const ZOOM_SILENT := 2.0
const ZOOM_FULL := 4.0
## Расстояние от центра экрана до поселения в долях половины меньшей стороны экрана:
## до DIST_FULL — полная громкость, к DIST_SILENT — тишина.
const DIST_FULL := 0.25
const DIST_SILENT := 1.0

## Природа под поселением притихает (дБ при полной громкости поселения): ничего не перекрикивает.
const NATURE_DUCK_DB := -4.0

var era := DEFAULT_ERA
var population := 20.0
var professions := {}
var phase := "day"
## Общая громкость 0..1, к которой идёт звук (масштаб камеры, расстояние, размер — audible_gain).
var gain := 1.0
## Слышимая общая громкость: плавно идёт к gain. 0 — все звуки остановлены.
var gain_now := 0.0

var _players := {}  # слой -> AudioStreamPlayer
var _levels := {}  # слой -> текущий уровень 0..1
var _targets := {}  # слой -> целевой уровень 0..1
var _applied := {}  # слой -> уровень, уже выставленный плееру
var _fade := FADE_SECONDS  # длительность текущего перехода уровней


func _ready() -> void:
	AudioBuses.ensure()
	_retarget()


func _process(delta: float) -> void:
	for layer in mix_step(delta):
		_apply(layer, _levels[layer])


## Шаг микшера на delta секунд без звука: уровни идут к целям, общая громкость — к gain.
## Возвращает слои, чью громкость нужно перевыставить.
func mix_step(delta: float) -> Array:
	var new_gain := move_toward(gain_now, gain, delta / GAIN_SECONDS)
	if new_gain != gain_now:
		gain_now = new_gain
		_applied.clear()
	var changed: Array = []
	for layer in LAYERS:
		var old_level: float = _levels.get(layer, 0.0)
		var level := step_level(old_level, _targets.get(layer, 0.0), delta, _fade)
		if level == old_level and _applied.get(layer, -1.0) == level:
			continue
		_levels[layer] = level
		_applied[layer] = level
		changed.append(layer)
	return changed


## Громкость слоя сейчас, дБ (-80 — тишина).
func db_of(layer: String) -> float:
	return player_db(layer, _levels.get(layer, 0.0), gain_now)


## Поселение под камерой: эпоха общины, сколько в нём людей, занятия (id → доля взрослых; {} — по эпохе).
func set_place(p_era: String, p_population: float, p_professions: Dictionary = {}) -> void:
	era = p_era if ERA_LAYERS.has(p_era) else DEFAULT_ERA
	population = maxf(p_population, 0.0)
	professions = p_professions.duplicate()
	_fade = FADE_SECONDS
	_retarget()


func set_phase(value: String) -> void:
	if PHASE_GAIN.has(value) and value != phase:
		phase = value
		_fade = PHASE_FADE_SECONDS
		_retarget()


## Время суток по игровому часу (0..24) — те же границы, что у природы.
func set_hour(hour: float) -> void:
	set_phase(NatureAmbience.phase_for_hour(hour))


## Общая громкость 0..1: слышимая громкость плавно идёт к ней за GAIN_SECONDS.
func set_gain(value: float) -> void:
	gain = clampf(value, 0.0, 1.0)


## Текущий уровень слоя 0..1 (для лаборатории).
func level_of(layer: String) -> float:
	return _levels.get(layer, 0.0)


static func file_of(layer: String) -> String:
	return SETTLEMENT_DIR + layer + ".ogg"


## Целевые уровни всех слоёв (0..1) для эпохи, размера, занятий и времени суток.
static func targets_for(p_era: String, p_population: float, p_professions: Dictionary, p_phase: String) -> Dictionary:
	var era_layers: Dictionary = ERA_LAYERS.get(p_era, ERA_LAYERS[DEFAULT_ERA])
	var result := {}
	for layer in LAYERS:
		result[layer] = float(era_layers.get(layer, 0.0))
	var crowd := crowd_share(p_population)
	result["voices_few"] = 1.0 - crowd
	result["voices_crowd"] = crowd
	if not p_professions.is_empty():
		for job in PROFESSION_LAYERS:
			var layer: String = PROFESSION_LAYERS[job][0]
			var full: float = PROFESSION_LAYERS[job][1]
			result[layer] = clampf(float(p_professions.get(job, 0.0)) / full, 0.0, 1.0) * PROFESSION_MAX
		result["flint"] *= float(FLINT_BY_ERA.get(p_era, 1.0))
	var phase_gain: Dictionary = PHASE_GAIN.get(p_phase, PHASE_GAIN["day"])
	for layer in LAYERS:
		result[layer] *= float(phase_gain.get(LAYER_GROUP[layer], 1.0))
	return result


## Доля гула толпы в голосах (0 — разговор у костра, 1 — только толпа) по числу людей.
static func crowd_share(p_population: float) -> float:
	return smoothstep(CROWD_FROM, CROWD_FULL, p_population)


## Громкость по размеру поселения: от SIZE_GAIN_MIN у маленькой стоянки до 1 у большого поселения.
static func size_gain(p_population: float) -> float:
	var t := inverse_lerp(log(SIZE_SMALL), log(SIZE_BIG), log(maxf(p_population, 1.0)))
	return lerpf(SIZE_GAIN_MIN, 1.0, clampf(t, 0.0, 1.0))


## Громкость по масштабу камеры z: 0 — не слышно, 1 — полная.
static func zoom_gain(z: float) -> float:
	return smoothstep(ZOOM_SILENT, ZOOM_FULL, z)


## Громкость по расстоянию от центра экрана (в долях половины меньшей стороны экрана).
static func distance_gain(dist_frac: float) -> float:
	return 1.0 - smoothstep(DIST_FULL, DIST_SILENT, dist_frac)


## Общая громкость поселения: масштаб × расстояние × размер.
static func audible_gain(z: float, dist_frac: float, p_population: float) -> float:
	return zoom_gain(z) * distance_gain(dist_frac) * size_gain(p_population)


## Множитель громкости природы, пока слышно поселение с громкостью g (1 — природа как есть).
static func nature_duck(g: float) -> float:
	return db_to_linear(NATURE_DUCK_DB * clampf(g, 0.0, 1.0))


## Один шаг перехода: уровень идёт к цели с постоянной скоростью (весь путь 0→1 за seconds).
static func step_level(level: float, target: float, delta: float, seconds := FADE_SECONDS) -> float:
	return move_toward(level, target, delta / seconds)


## Громкость (дБ) слоя на уровне level при общей громкости g (равномощная кривая, как у природы);
## -80 — звук не нужен (остановить).
static func player_db(layer: String, level: float, g: float) -> float:
	if level <= SILENT_LEVEL or g <= SILENT_LEVEL:
		return -80.0
	return SOUND_DB.get(layer, 0.0) + linear_to_db(sin(level * PI * 0.5)) + linear_to_db(g)


func _retarget() -> void:
	_targets = targets_for(era, population, professions, phase)


func _apply(layer: String, level: float) -> void:
	var db := player_db(layer, level, gain_now)
	if db <= -80.0:
		var silent: AudioStreamPlayer = _players.get(layer)
		if silent != null and silent.playing:
			silent.stop()
		return
	var player := _player(layer)
	if player == null:
		return
	player.volume_db = db
	if not player.playing:
		# Начинаем с случайного места цикла, чтобы соседние поселения не звучали одинаково.
		player.play(randf() * player.stream.get_length())


func _player(layer: String) -> AudioStreamPlayer:
	if _players.has(layer):
		return _players[layer]
	var stream = load(file_of(layer))
	if stream == null:
		push_warning("Нет звука поселения: " + layer)
		_players[layer] = null
		return null
	if stream is AudioStreamOggVorbis:
		stream.loop = true
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AudioBuses.SETTLEMENTS
	player.volume_db = -80.0
	add_child(player)
	_players[layer] = player
	return player

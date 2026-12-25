extends Node
## Случайные события поверх фона природы (#222): крик птицы, треск ветки, плеск рыбы, вой волка.
## Какие и как часто — BiomeSoundscape (biome_soundscape.gd), какой вариант и с каким разбросом — SoundBank.
## Каждое событие звучит со своей стороны: плеер AudioStreamPlayer2D ставится левее или правее центра экрана
## (стерео-позиция по камере), даль — тише. Затухание по расстоянию движка выключено (attenuation = 0):
## громкость задаём сами. События лесов, болот и джунглей идут на шину с лесным эхом, гор и тундры — с горным
## (AudioBuses.ECHO_FOREST / ECHO_MOUNTAIN), остальные — на шину природы.
## Громкость: gain (общая громкость природы, как у NatureAmbience) × detail (детали: вблизи 1, издалека 0).
## Для 3D-сцены события ставятся источниками в пространстве — spatial_sound.gd (play_event_3d).

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const SoundBank = preload("res://scripts/view/audio/sound_bank.gd")
const BiomeSoundscape = preload("res://scripts/view/audio/biome_soundscape.gd")

const MAX_VOICES := 6  # одновременно звучащих событий не больше (лишние пропускаются)
const SILENT_GAIN := 0.02  # тише этого события не запускаются вовсе
const PAN_SPREAD := 0.8  # доля полуширины экрана, на которую событие уходит влево или вправо

var soundscape := BiomeSoundscape.new()
var bank := SoundBank.new()
var rng := RandomNumberGenerator.new()
## Общая громкость природы 0..1 (масштаб камеры, пауза) и громкость деталей 0..1 (высота камеры).
var gain := 1.0
var detail := 1.0
var played := 0  # сколько событий прозвучало (для витрины)
var last_events: Array = []  # последние события (для витрины): «набор №вариант»

var _players: Array = []


func _ready() -> void:
	AudioBuses.ensure()
	rng.randomize()


func set_place(p_biome: String, p_phase: String, p_weather: String) -> void:
	soundscape.set_place(p_biome, p_phase, p_weather, rng)


## Громкость событий 0..1 сейчас.
func level() -> float:
	return clampf(gain, 0.0, 1.0) * clampf(detail, 0.0, 1.0)


func _process(delta: float) -> void:
	var events := soundscape.tick(delta, rng)
	if level() < SILENT_GAIN:
		return  # время идёт (расписание не копит события), но ничего не звучит
	for e in events:
		play_event(e)


## Сыграть событие {set, pan, distance, volume_db} (из BiomeSoundscape.tick).
func play_event(e: Dictionary) -> void:
	var player := _free_player()
	if player == null:
		return
	var pick := bank.next(e["set"], rng)
	if pick.is_empty():
		return
	var s := bank.stream(pick["path"])
	if s == null:
		return
	player.stream = s
	player.pitch_scale = pick["pitch_scale"]
	player.volume_db = pick["volume_db"] + float(e.get("volume_db", 0.0)) + linear_to_db(level())
	player.bus = bus_for(soundscape.biome)
	player.position = _screen_point(float(e.get("pan", 0.0)))
	player.play()
	played += 1
	last_events.push_front("%s №%d" % [e["set"], pick["index"] + 1])
	last_events.resize(mini(last_events.size(), 6))


## Шина событий биома: с эхом леса, гор или просто природа.
static func bus_for(p_biome: String) -> String:
	match BiomeSoundscape.echo_kind(p_biome):
		"forest":
			return AudioBuses.ECHO_FOREST
		"mountain":
			return AudioBuses.ECHO_MOUNTAIN
	return AudioBuses.NATURE


## Точка на холсте, которая на экране левее (pan < 0) или правее (pan > 0) центра.
func _screen_point(pan: float) -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2.ZERO
	var size := vp.get_visible_rect().size
	var screen := size * 0.5 + Vector2(pan * PAN_SPREAD * size.x * 0.5, 0.0)
	return vp.get_canvas_transform().affine_inverse() * screen


func _free_player() -> AudioStreamPlayer2D:
	for p in _players:
		if not p.playing:
			return p
	if _players.size() >= MAX_VOICES:
		return null
	var player := AudioStreamPlayer2D.new()
	player.attenuation = 0.0  # громкость по дали задаём сами
	player.max_distance = 1.0e7
	player.panning_strength = 1.0
	add_child(player)
	_players.append(player)
	return player

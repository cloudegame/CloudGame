extends RefCounted
## Звук в 3D (#222, к задачам 3D-2…3D-4): источники в пространстве — костёр, река, водопад, стадо, поселение,
## и короткие события (крик птицы, вой) там, где они случились. Движок сам даёт стерео-позицию по камере
## и затухание по расстоянию: на unit_size метрах — полная громкость, дальше тише (обратное расстояние),
## за max_distance — тишина; вдали звук глуше (срез верха attenuation_filter_*).
## Эхо по месту: зона Area3D с шиной реверберации (лес, горы) — make_echo_zone().
## Единица 3D-сцены — 1 метр (WORLD_SCALE — если у карты другой масштаб).
##
## Использование (программист, 3D-сцена):
##   var fire := SpatialSound.make_loop("fire"); fire.position = camp_pos; add_child(fire); fire.play()
##   SpatialSound.play_event_3d(self, bank, "wolf", wolf_pos, rng)
##   add_child(SpatialSound.make_echo_zone("mountain", Vector3(800, 400, 800)))

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const SoundBank = preload("res://scripts/view/audio/sound_bank.gd")
const BiomeSoundscape = preload("res://scripts/view/audio/biome_soundscape.gd")

const SPATIAL_DIR := "res://assets/audio/spatial/"
const WORLD_SCALE := 1.0  # метров в единице 3D-сцены
## Моно-циклы источников (tools/audio/gen_spatial.py).
const LOOPS := ["fire", "river", "waterfall", "herd", "settlement"]
## Пресеты: unit_size, max_distance — метры; db — громкость; cutoff — срез верха вдали, Гц; bus — шина.
const PRESETS := {
	"fire": {"unit_size": 3.0, "max_distance": 60.0, "db": -4.0, "cutoff": 6000.0, "bus": AudioBuses.SETTLEMENTS},
	"river": {"unit_size": 12.0, "max_distance": 220.0, "db": -3.0, "cutoff": 5000.0, "bus": AudioBuses.NATURE},
	"waterfall": {"unit_size": 30.0, "max_distance": 700.0, "db": 0.0, "cutoff": 3500.0, "bus": AudioBuses.NATURE},
	"herd": {"unit_size": 10.0, "max_distance": 180.0, "db": -5.0, "cutoff": 5000.0, "bus": AudioBuses.SETTLEMENTS},
	"settlement":
	{"unit_size": 25.0, "max_distance": 450.0, "db": -3.0, "cutoff": 4500.0, "bus": AudioBuses.SETTLEMENTS},
	# Короткие события природы: крик слышно далеко, но глуше.
	"event": {"unit_size": 15.0, "max_distance": 500.0, "db": 0.0, "cutoff": 4000.0, "bus": AudioBuses.NATURE},
}
const FAR_FILTER_DB := -18.0  # насколько глушится верх на большом расстоянии
## Эхо-зона: сила отправки на шину эха и равномерность (1 — одинаково из любой точки зоны).
const ECHO_AMOUNT := 0.6
const ECHO_UNIFORMITY := 0.5


## Настроить плеер по пресету kind (без потока).
static func configure(player: AudioStreamPlayer3D, kind: String) -> void:
	var p: Dictionary = PRESETS.get(kind, PRESETS["event"])
	player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	player.unit_size = float(p["unit_size"]) / WORLD_SCALE
	player.max_distance = float(p["max_distance"]) / WORLD_SCALE
	player.volume_db = float(p["db"])
	player.attenuation_filter_cutoff_hz = float(p["cutoff"])
	player.attenuation_filter_db = FAR_FILTER_DB
	player.panning_strength = 1.0
	player.bus = p["bus"]


## Источник-цикл (костёр, река, водопад, стадо, поселение): готовый плеер, зацикленный, ещё не играет.
static func make_loop(kind: String) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	configure(player, kind)
	var s = load(SPATIAL_DIR + kind + ".ogg")
	if s is AudioStreamOggVorbis:
		s.loop = true
	player.stream = s
	player.name = "Sound_" + kind
	return player


## Сыграть событие набора set_name в точке at (одноразовый плеер, сам удалится). Возвращает плеер или null.
## Шина — с эхом биома, если он задан (лес, горы), иначе по пресету.
static func play_event_3d(
	parent: Node3D, bank: SoundBank, set_name: String, at: Vector3, rng: RandomNumberGenerator, biome := ""
) -> AudioStreamPlayer3D:
	var pick := bank.next(set_name, rng)
	if pick.is_empty():
		return null
	var s := bank.stream(pick["path"])
	if s == null:
		return null
	var player := AudioStreamPlayer3D.new()
	configure(player, "event")
	player.stream = s
	player.pitch_scale = pick["pitch_scale"]
	player.volume_db += pick["volume_db"]
	var echo := echo_bus(biome)
	if echo != "":
		player.bus = echo
	parent.add_child(player)
	player.global_position = at
	player.finished.connect(player.queue_free)
	player.play()
	return player


## Шина эха для биома ("" — без эха).
static func echo_bus(biome: String) -> String:
	match BiomeSoundscape.echo_kind(biome):
		"forest":
			return AudioBuses.ECHO_FOREST
		"mountain":
			return AudioBuses.ECHO_MOUNTAIN
	return ""


## Зона эха (Area3D) размером size вокруг своего центра: звуки, которые слушатель слышит внутри неё,
## частично уходят на шину эха биома (лес, горы). Для биома без эха — null.
static func make_echo_zone(biome: String, size: Vector3) -> Area3D:
	var bus := echo_bus(biome)
	if bus == "":
		return null
	var area := Area3D.new()
	area.name = "Echo_" + biome
	area.reverb_bus_enabled = true
	area.reverb_bus_name = bus
	area.reverb_bus_amount = ECHO_AMOUNT
	area.reverb_bus_uniformity = ECHO_UNIFORMITY
	area.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	area.add_child(shape)
	return area

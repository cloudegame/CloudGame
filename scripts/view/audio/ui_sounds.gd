extends Node
## Звуки интерфейса (этап K2, #159): короткие тихие звуки на события интерфейса, шина UI.
## Звуки — assets/audio/ui/ (генератор tools/audio/gen_ui.py): дерево, пергамент, деревянные ноты.
##
## Использование (один узел на всю игру):
##   var ui_sounds := UiSounds.new()
##   add_child(ui_sounds)
##   ui_sounds.play("card_open")
## События: click, card_open, card_close, pause, resume, speed_up, speed_down, map_mode, chronicle, hover.
## Частые повторы гасятся: одно событие звучит не чаще, чем раз в gap секунд
## (событие летописи на большой скорости не превращается в перезвон).

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")

const UI_DIR := "res://assets/audio/ui/"
## Событие → громкость (дБ), минимальный промежуток между повторами (с), разброс высоты (доля).
## Файлы нормированы на пик -6 dBFS; итоговый пик -22…-28 dBFS — тише фона природы (его RMS ~ -26 dBFS
## с пиками до -10), слышно, но не резко (#200: на 4 дБ тише прежнего, на шине UI — фильтр высоких частот,
## AudioBuses.UI_LOWPASS_HZ).
const EVENTS := {
	"click": {"db": -16.0, "gap": 0.04, "pitch": 0.04},
	"card_open": {"db": -16.0, "gap": 0.12, "pitch": 0.02},
	"card_close": {"db": -17.0, "gap": 0.12, "pitch": 0.02},
	"pause": {"db": -17.0, "gap": 0.15, "pitch": 0.0},
	"resume": {"db": -17.0, "gap": 0.15, "pitch": 0.0},
	"speed_up": {"db": -18.0, "gap": 0.1, "pitch": 0.0},
	"speed_down": {"db": -18.0, "gap": 0.1, "pitch": 0.0},
	"map_mode": {"db": -16.0, "gap": 0.2, "pitch": 0.03},
	"chronicle": {"db": -22.0, "gap": 4.0, "pitch": 0.0},
	"hover": {"db": -24.0, "gap": 0.05, "pitch": 0.05},  # наведение на пункт меню (#226): еле слышно
}
const POLYPHONY := 3  # сколько копий одного звука могут звучать разом (быстрые клики)

var counts := {}  # событие -> сколько раз прозвучало (для тестов подключения, #175)
var _players := {}  # событие -> AudioStreamPlayer
var _last := {}  # событие -> время последнего звучания (с)


func _ready() -> void:
	AudioBuses.ensure()


## Сыграть звук события. now — текущее время в секундах (по умолчанию — часы движка).
## Возвращает true, если звук пошёл (false — неизвестное событие или повтор раньше gap).
func play(event: String, now: float = -1.0) -> bool:
	if not EVENTS.has(event):
		push_warning("Нет звука интерфейса: " + event)
		return false
	if now < 0.0:
		now = Time.get_ticks_msec() / 1000.0
	var info: Dictionary = EVENTS[event]
	if not can_play(_last.get(event, -1000.0), now, info["gap"]):
		return false
	_last[event] = now
	counts[event] = int(counts.get(event, 0)) + 1
	var player := _player(event)
	if player == null:
		return false
	var jitter: float = info["pitch"]
	player.pitch_scale = 1.0 + randf_range(-jitter, jitter)
	if is_inside_tree():
		player.play()
	return true


## Можно ли снова сыграть событие: с прошлого раза прошло не меньше gap секунд.
static func can_play(last_time: float, now: float, gap: float) -> bool:
	return now - last_time >= gap


static func file_of(event: String) -> String:
	return UI_DIR + event + ".ogg"


func _player(event: String) -> AudioStreamPlayer:
	if _players.has(event):
		return _players[event]
	var stream = load(file_of(event))
	if stream == null:
		push_warning("Нет файла звука интерфейса: " + event)
		_players[event] = null
		return null
	if stream is AudioStreamOggVorbis:
		stream.loop = false
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.bus = AudioBuses.UI
	player.volume_db = EVENTS[event]["db"]
	player.max_polyphony = POLYPHONY
	add_child(player)
	_players[event] = player
	return player

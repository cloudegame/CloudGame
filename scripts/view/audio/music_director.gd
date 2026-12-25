extends Node
## Музыкальный директор (#234): тихий фон по эпохам и акценты событий на шине Music.
## Что и когда играть, решает music_plan.gd (его проверяют тесты); здесь — только плееры.
##
## Подключение (программист): узел в сцене карты мира;
##   set_era(id эпохи)            — эпоха наблюдаемого мира/государства (clan, tribe, farmers, copper…);
##   set_hour(час)                — время суток (ночью тише);
##   on_chronicle(kind)           — запись летописи: важные события дают акцент (MusicPlan.CHRONICLE_ACCENT);
##   play_accent(имя)             — акцент напрямую: war, state_founded, ruler_death, era_change, disaster.
## Громкость — шина Music (ползунок «Музыка» в настройках, по умолчанию негромко).

const MusicPlan = preload("res://scripts/view/audio/music_plan.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")

const BASE_DB := -6.0  # трек при полной громкости плана (шина Music опускает ещё)
const ACCENT_DB := -4.0

var plan := MusicPlan.new()
var active := true  # выключен — музыка молчит и план стоит (лаборатория: только на своей странице)
var _players: Array = []  # два плеера фона: текущий и затихающий (кроссфейд)
var _current := 0  # номер плеера текущего трека
var _accent: AudioStreamPlayer
var _streams := {}  # путь -> AudioStream


func _ready() -> void:
	AudioBuses.ensure()
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = AudioBuses.MUSIC
		add_child(p)
		_players.append(p)
	_accent = AudioStreamPlayer.new()
	_accent.bus = AudioBuses.MUSIC
	add_child(_accent)
	# Длины треков — плану (когда кончится трек и начнётся пауза).
	for folder in MusicPlan.TRACKS:
		for track_name in MusicPlan.TRACKS[folder]:
			var path := MusicPlan.track_path(folder, track_name)
			var s := _stream(path)
			if s != null:
				plan.set_length(path, s.get_length())


func set_era(era: String) -> void:
	var before := plan.track
	plan.set_era(era)
	if plan.track != before and plan.old_track != "":
		_current = 1 - _current  # прежний трек доигрывает на другом плеере, затихая


func set_hour(hour: float) -> void:
	plan.set_hour(hour)


func on_chronicle(kind: String) -> void:
	var accent_name := MusicPlan.accent_for(kind)
	if accent_name != "":
		play_accent(accent_name)


func play_accent(accent_name: String) -> void:
	var s := _stream(MusicPlan.accent_path(accent_name))
	if s == null:
		return
	if plan.accent(accent_name, s.get_length()) == "":
		return
	_accent.stream = s
	_accent.volume_db = ACCENT_DB + linear_to_db(plan.accent_gain())
	_accent.play()


func set_active(value: bool) -> void:
	active = value
	if not active:
		for p in _players:
			p.stop()
		_accent.stop()
		plan.track = ""
		plan.old_track = ""
		plan.level = 0.0


## Сразу следующий трек (лаборатория): пауза тишины обрывается.
func skip_gap() -> void:
	if plan.track == "":
		plan.gap_left = 0.0


func _process(delta: float) -> void:
	if not active:
		return
	var started := plan.step(delta)
	var cur: AudioStreamPlayer = _players[_current]
	var old: AudioStreamPlayer = _players[1 - _current]
	if started != "":
		var s := _stream(started)
		if s != null:
			cur.stream = s
			cur.play()
	_apply(cur, plan.music_gain() if plan.track != "" else 0.0)
	_apply(old, plan.old_gain() if plan.old_track != "" else 0.0)


func _apply(p: AudioStreamPlayer, gain: float) -> void:
	if gain <= MusicPlan.SILENT:
		if p.playing:
			p.stop()
		return
	p.volume_db = BASE_DB + linear_to_db(gain)


func _stream(path: String) -> AudioStream:
	if not _streams.has(path):
		_streams[path] = load(path) if ResourceLoader.exists(path) else null
	return _streams[path]

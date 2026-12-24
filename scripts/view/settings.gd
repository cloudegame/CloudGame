extends RefCounted
## Настройки игры (#189): громкость (общая, природа, поселения, интерфейс), размер окна, полный экран.
## Хранятся в user://settings.cfg и применяются при запуске (main.gd). Только отображение и звук — мир не трогают.

const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")

const PATH := "user://settings.cfg"
const SECTION_AUDIO := "audio"
const SECTION_DISPLAY := "display"
const SECTION_GAME := "game"
const MASTER := "Master"
## Ползунки громкости: [шина, надпись]. Шины — scripts/view/audio/audio_buses.gd.
const VOLUMES := [
	[MASTER, "Общая"],
	[AudioBuses.NATURE, "Природа"],
	[AudioBuses.SETTLEMENTS, "Поселения"],
	[AudioBuses.UI, "Интерфейс"],
]
const DEFAULT_VOLUME := 1.0
## Размеры окна на выбор (в пикселях). Первый — размер окна игры по умолчанию (project.godot).
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const DEFAULT_RESOLUTION := 0

static var _current = null  # настройки этого запуска (одни на меню и карту)

var volumes := {}  # шина → громкость 0..1
var resolution := DEFAULT_RESOLUTION  # номер в RESOLUTIONS
var fullscreen := false
var pause_on_events := false  # лента событий (#190): пауза на важных событиях


func _init() -> void:
	for v in VOLUMES:
		volumes[v[0]] = DEFAULT_VOLUME


## Настройки этого запуска: при первом вызове читаются из файла.
static func current():
	if _current == null:
		_current = load("res://scripts/view/settings.gd").new()
		_current.load_from()
	return _current


## Прочитать настройки из файла (нет файла — остаются по умолчанию). Значения приводятся в допустимые пределы.
func load_from(path := PATH) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for v in VOLUMES:
		volumes[v[0]] = clampf(float(cfg.get_value(SECTION_AUDIO, v[0], DEFAULT_VOLUME)), 0.0, 1.0)
	resolution = clampi(
		int(cfg.get_value(SECTION_DISPLAY, "resolution", DEFAULT_RESOLUTION)), 0, RESOLUTIONS.size() - 1
	)
	fullscreen = bool(cfg.get_value(SECTION_DISPLAY, "fullscreen", false))
	pause_on_events = bool(cfg.get_value(SECTION_GAME, "pause_on_events", false))


func save_to(path := PATH) -> Error:
	var cfg := ConfigFile.new()
	for bus in volumes:
		cfg.set_value(SECTION_AUDIO, bus, volumes[bus])
	cfg.set_value(SECTION_DISPLAY, "resolution", resolution)
	cfg.set_value(SECTION_DISPLAY, "fullscreen", fullscreen)
	cfg.set_value(SECTION_GAME, "pause_on_events", pause_on_events)
	return cfg.save(path)


## Громкость шин — сразу. Шины, которых нет, досоздаются (AudioBuses.ensure).
func apply_audio() -> void:
	AudioBuses.ensure()
	for bus in volumes:
		AudioBuses.set_volume(bus, volumes[bus])


## Полный экран или окно нужного размера по центру экрана.
func apply_display(window: Window) -> void:
	if window == null:
		return
	if fullscreen:
		window.mode = Window.MODE_FULLSCREEN
		return
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	var size: Vector2i = RESOLUTIONS[resolution]
	var screen := DisplayServer.screen_get_usable_rect(window.current_screen)
	# Окно больше экрана не делаем: берём самый большой размер, который помещается.
	if screen.size.x > 0 and (size.x > screen.size.x or size.y > screen.size.y):
		size = RESOLUTIONS[0]
		for r in RESOLUTIONS:
			if r.x <= screen.size.x and r.y <= screen.size.y:
				size = r
	window.size = size
	if screen.size.x > 0:
		window.position = screen.position + (screen.size - size) / 2


static func resolution_text(r: Vector2i) -> String:
	return "%d×%d" % [r.x, r.y]

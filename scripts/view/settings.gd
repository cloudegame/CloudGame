extends RefCounted
## Настройки игры (#189): громкость (общая, природа, поселения, интерфейс, музыка #234), размер окна, полный экран,
## качество графики (#216: тени, дальность, сглаживание — для 3D на рендерере Forward+), 3D-карта (#217).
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
	[AudioBuses.MUSIC, "Музыка"],
]
const DEFAULT_VOLUME := 1.0
## Своя громкость по умолчанию у некоторых шин: музыка негромкая (#234 — решение владельца).
const DEFAULT_VOLUMES := {AudioBuses.MUSIC: 0.45}
## Размеры окна на выбор (в пикселях). Первый — размер окна игры по умолчанию (project.godot).
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]
const DEFAULT_RESOLUTION := 0
## Качество графики (#216). Значения безопасны для слабых видеокарт: даже «Высокое» — без тяжёлых эффектов.
## shadow — размер карты теней (пиксели), shadow_filter — мягкость краёв теней,
## distance — множитель дальности прорисовки (3D-камера умножает на него свою дальность и дальность деталей),
## lod — порог упрощения далёких моделей (больше — проще и быстрее), msaa и fxaa — сглаживание краёв 3D.
const QUALITY := [
	{
		"name": "Низкое",
		"shadow": 1024,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_HARD,
		"distance": 0.6,
		"lod": 4.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": false,
	},
	{
		"name": "Среднее",
		"shadow": 2048,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"distance": 1.0,
		"lod": 1.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": true,
	},
	{
		"name": "Высокое",
		"shadow": 4096,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"distance": 1.5,
		"lod": 0.5,
		"msaa": Viewport.MSAA_2X,
		"fxaa": false,
	},
]
const DEFAULT_QUALITY := 1  # «Среднее»: тянут и встроенные видеокарты

static var _current = null  # настройки этого запуска (одни на меню и карту)

var volumes := {}  # шина → громкость 0..1
var resolution := DEFAULT_RESOLUTION  # номер в RESOLUTIONS
var fullscreen := false
var quality := DEFAULT_QUALITY  # номер в QUALITY
var pause_on_events := false  # лента событий (#190): пауза на важных событиях
var view_3d := false  # 3D-карта мира (#217) вместо 2D; пока по умолчанию 2D


func _init() -> void:
	for v in VOLUMES:
		volumes[v[0]] = default_volume(v[0])


static func default_volume(bus: String) -> float:
	return DEFAULT_VOLUMES.get(bus, DEFAULT_VOLUME)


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
		volumes[v[0]] = clampf(float(cfg.get_value(SECTION_AUDIO, v[0], default_volume(v[0]))), 0.0, 1.0)
	resolution = clampi(
		int(cfg.get_value(SECTION_DISPLAY, "resolution", DEFAULT_RESOLUTION)), 0, RESOLUTIONS.size() - 1
	)
	fullscreen = bool(cfg.get_value(SECTION_DISPLAY, "fullscreen", false))
	quality = clampi(int(cfg.get_value(SECTION_DISPLAY, "quality", DEFAULT_QUALITY)), 0, QUALITY.size() - 1)
	pause_on_events = bool(cfg.get_value(SECTION_GAME, "pause_on_events", false))
	view_3d = bool(cfg.get_value(SECTION_DISPLAY, "view_3d", false))


func save_to(path := PATH) -> Error:
	var cfg := ConfigFile.new()
	for bus in volumes:
		cfg.set_value(SECTION_AUDIO, bus, volumes[bus])
	cfg.set_value(SECTION_DISPLAY, "resolution", resolution)
	cfg.set_value(SECTION_DISPLAY, "fullscreen", fullscreen)
	cfg.set_value(SECTION_DISPLAY, "quality", quality)
	cfg.set_value(SECTION_GAME, "pause_on_events", pause_on_events)
	cfg.set_value(SECTION_DISPLAY, "view_3d", view_3d)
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


## Значения выбранного качества графики (словарь из QUALITY).
func quality_values() -> Dictionary:
	return QUALITY[quality]


## Множитель дальности прорисовки для 3D-камеры (#217): 1.0 — обычная дальность.
func view_distance() -> float:
	return float(quality_values()["distance"])


## Качество графики: тени — для всей игры, сглаживание и упрощение далёких моделей — для окна viewport.
## На 2D-карту не влияет (сглаживание и тени Forward+ — только для 3D).
func apply_graphics(viewport: Viewport) -> void:
	var q := quality_values()
	var shadow := int(q["shadow"])
	RenderingServer.directional_shadow_atlas_set_size(shadow, true)
	RenderingServer.directional_soft_shadow_filter_set_quality(q["shadow_filter"])
	RenderingServer.positional_soft_shadow_filter_set_quality(q["shadow_filter"])
	if viewport == null:
		return
	viewport.positional_shadow_atlas_size = shadow
	viewport.msaa_3d = q["msaa"]
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if q["fxaa"] else Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.mesh_lod_threshold = float(q["lod"])


static func resolution_text(r: Vector2i) -> String:
	return "%d×%d" % [r.x, r.y]

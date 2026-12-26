extends RefCounted
## Настройки игры (#189): громкость (общая, природа, поселения, интерфейс, музыка #234), размер окна, полный экран,
## качество графики (#216: тени, дальность, сглаживание — для 3D на рендерере Forward+), 3D-карта (#217).
## Минимальная цель — ноутбук со встроенной графикой Intel Iris Xe (#233): пресет «Низкое» (масштаб рендера с FSR,
## без SSAO и свечения, 2 каскада теней) и автовыбор качества по видеокарте при первом запуске.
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
## shadow_splits — каскадов теней солнца (2 или 4: меньше — дешевле, тени вдали грубее),
## distance — множитель дальности прорисовки (3D-камера умножает на него свою дальность и дальность деталей),
## lod — порог упрощения далёких моделей (больше — проще и быстрее), msaa и fxaa — сглаживание краёв 3D,
## render_scale — доля разрешения окна, в которой рисуется 3D (меньше 1 — растягивается FSR 1.0 с резкостью),
## ssao и glow — затенение в щелях и свечение ярких мест, figures — наибольшее число анимированных фигур людей и
## зверей вблизи (для анимаций #242), grass — густота травы вблизи (доля).
const QUALITY := [
	{
		"name": "Низкое",
		"shadow": 1024,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_HARD,
		"shadow_splits": 2,
		"distance": 0.6,
		"lod": 4.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": false,
		"render_scale": 0.75,
		"ssao": false,
		"glow": false,
		"figures": 60,
		"grass": 0.35,
	},
	{
		"name": "Среднее",
		"shadow": 2048,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		"shadow_splits": 4,
		"distance": 1.0,
		"lod": 1.0,
		"msaa": Viewport.MSAA_DISABLED,
		"fxaa": true,
		"render_scale": 1.0,
		"ssao": true,
		"glow": true,
		"figures": 200,
		"grass": 0.7,
	},
	{
		"name": "Высокое",
		"shadow": 4096,
		"shadow_filter": RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		"shadow_splits": 4,
		"distance": 1.5,
		"lod": 0.5,
		"msaa": Viewport.MSAA_2X,
		"fxaa": false,
		"render_scale": 1.0,
		"ssao": true,
		"glow": true,
		"figures": 500,
		"grass": 1.0,
	},
]
const LOW := 0
const DEFAULT_QUALITY := 1  # «Среднее» — для отдельной видеокарты; встроенной автовыбор ставит «Низкое»
const FSR_SHARPNESS := 0.3  # резкость FSR при масштабе рендера меньше 1 (0 — самая резкая, 2 — мягкая)
## Аргументы --quality= для кадров (настройки игрока не меняют).
const QUALITY_ARGS := {"low": 0, "medium": 1, "high": 2}

static var _current = null  # настройки этого запуска (одни на меню и карту)

var volumes := {}  # шина → громкость 0..1
var resolution := DEFAULT_RESOLUTION  # номер в RESOLUTIONS
var fullscreen := false
var quality := DEFAULT_QUALITY  # номер в QUALITY
var pause_on_events := false  # лента событий (#190): пауза на важных событиях
var view_3d := false  # 3D-карта мира (#217) вместо 2D; пока по умолчанию 2D
## Качество ещё не проверено по видеокарте: его выбирает auto_quality() (#233) — при первом запуске, а у тех, кто
## играл до #233 и не менял «Среднее» по умолчанию, — один раз (выбор «Низкое» или «Высокое» вручную не трогаем).
var quality_unset := true
var quality_auto := ""  # почему качество выбрано автоматически (подсказка в настройках); "" — выбрал игрок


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
	var checked := bool(cfg.get_value(SECTION_DISPLAY, "quality_checked", false))
	quality_unset = not checked and quality == DEFAULT_QUALITY
	quality_auto = str(cfg.get_value(SECTION_DISPLAY, "quality_auto", ""))
	pause_on_events = bool(cfg.get_value(SECTION_GAME, "pause_on_events", false))
	view_3d = bool(cfg.get_value(SECTION_DISPLAY, "view_3d", false))


func save_to(path := PATH) -> Error:
	var cfg := ConfigFile.new()
	for bus in volumes:
		cfg.set_value(SECTION_AUDIO, bus, volumes[bus])
	cfg.set_value(SECTION_DISPLAY, "resolution", resolution)
	cfg.set_value(SECTION_DISPLAY, "fullscreen", fullscreen)
	cfg.set_value(SECTION_DISPLAY, "quality", quality)
	cfg.set_value(SECTION_DISPLAY, "quality_checked", not quality_unset)
	if quality_auto != "":
		cfg.set_value(SECTION_DISPLAY, "quality_auto", quality_auto)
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


## Первый запуск (#233): качество по видеокарте этой машины. Возвращает true, если выбрано сейчас (надо сохранить).
func auto_quality() -> bool:
	if not quality_unset:
		return false
	var pick := detect_quality(
		RenderingServer.get_video_adapter_type(),
		RenderingServer.get_video_adapter_name(),
		RenderingServer.get_current_rendering_method()
	)
	quality = pick[0]
	quality_auto = pick[1]
	quality_unset = false
	return true


## Какое качество подходит видеокарте: [номер в QUALITY, причина словами].
## Встроенная графика (Intel Iris Xe, UHD, Radeon в процессоре), программная отрисовка и запасной OpenGL —
## «Низкое»; отдельная видеокарта — «Среднее». adapter_type — RenderingDevice.DeviceType.
static func detect_quality(adapter_type: int, adapter_name: String, method: String) -> Array:
	var name := adapter_name.to_lower()
	if method == "gl_compatibility":
		return [LOW, "без Vulkan (OpenGL)"]
	match adapter_type:
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU:
			return [LOW, "встроенная графика"]
		RenderingDevice.DEVICE_TYPE_CPU:
			return [LOW, "программная отрисовка"]
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU:
			return [DEFAULT_QUALITY, "отдельная видеокарта"]
	# Тип не известен (виртуальная машина, драйвер не сказал): Intel без Arc — почти всегда встроенная.
	if name.contains("intel") and not name.contains("arc"):
		return [LOW, "встроенная графика"]
	return [DEFAULT_QUALITY, ""]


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
	# Масштаб рендера 3D (#233): FSR 1.0 есть только на Forward+ и Mobile, на запасном OpenGL — простое растяжение.
	var scale := float(q["render_scale"])
	var fsr := RenderingServer.get_current_rendering_method() != "gl_compatibility"
	viewport.scaling_3d_mode = (
		Viewport.SCALING_3D_MODE_FSR if fsr and scale < 1.0 else Viewport.SCALING_3D_MODE_BILINEAR
	)
	viewport.scaling_3d_scale = scale
	viewport.fsr_sharpness = FSR_SHARPNESS


## Качество для 3D-карты (#233): каскады теней солнца, SSAO и свечение. lighting — Lighting3D (sun, env).
func apply_3d(lighting) -> void:
	if lighting == null or lighting.sun == null or lighting.env == null:
		return
	var q := quality_values()
	lighting.sun.directional_shadow_mode = (
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		if int(q["shadow_splits"]) <= 2
		else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	)
	lighting.env.ssao_enabled = bool(q["ssao"])
	lighting.env.glow_enabled = bool(q["glow"])


## Наибольшее число анимированных фигур вблизи и густота травы (для анимаций #242).
func max_figures() -> int:
	return int(quality_values()["figures"])


func grass_density() -> float:
	return float(quality_values()["grass"])


static func resolution_text(r: Vector2i) -> String:
	return "%d×%d" % [r.x, r.y]

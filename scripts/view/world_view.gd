extends Node2D
## Карта мира версии 0.1: гладкая природная карта художника (world_map.gdshader) по настоящим данным мира —
## рельеф, биомы, реки и озёра без клеток и «лесенки» на любом масштабе; подписи без наложений;
## сетка участков, дата и скорость времени. При сильном приближении карта растворяется в детальной
## местности (terrain_chunks.gd): земля, вода, деревья и трава строятся только для участков в кадре.
## Только отображение и ввод: мир живёт в scripts/sim (GameWorld), здесь он только читается.
## Сохранения (#188): F5 — быстрое сохранение, F9 — загрузить быстрое, кнопки «Сохранить», «Загрузить», «В меню»,
## автосохранение раз в SaveSlots.AUTOSAVE_YEARS лет. Загрузку и выход в меню делает main.gd по сигналам.

## Загрузить сохранение (файл path): main.gd заменит эту карту картой загруженного мира.
signal load_requested(path: String)
## Выйти в главное меню.
signal menu_requested
## Проверка производительности (#233) закончилась (или прервана).
signal perf_finished

const State = preload("res://scripts/sim/people/state.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const TimeControl = preload("res://scripts/sim/time_control.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const LabelLayout = preload("res://scripts/view/label_layout.gd")
const RegionCenter = preload("res://scripts/sim/region_center.gd")
const WorldHud = preload("res://scripts/view/ui/world_hud.gd")
const TerrainChunks = preload("res://scripts/view/terrain_chunks.gd")
const AnimalLayer = preload("res://scripts/view/animal_layer.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const CampLayer = preload("res://scripts/view/camp_layer.gd")
const DisasterLayer = preload("res://scripts/view/disaster_layer.gd")
const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const WorldAmbience = preload("res://scripts/view/audio/world_ambience.gd")
const SettlementAmbience = preload("res://scripts/view/audio/settlement_ambience.gd")
const HeightMix = preload("res://scripts/view/audio/height_mix.gd")
const SettlementPick = preload("res://scripts/view/audio/settlement_pick.gd")
const MusicDirector = preload("res://scripts/view/audio/music_director.gd")
const MusicHook = preload("res://scripts/view/audio/music_hook.gd")
const UiSounds = preload("res://scripts/view/audio/ui_sounds.gd")
const UiEvents = preload("res://scripts/view/audio/ui_events.gd")
const DayCycle = preload("res://scripts/view/day_cycle.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const Settings = preload("res://scripts/view/settings.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const KeysWindow = preload("res://scripts/view/ui/keys_window.gd")
const HistoryCharts = preload("res://scripts/view/ui/history_charts.gd")
const SaveSlots = preload("res://scripts/view/save_slots.gd")
const SaveList = preload("res://scripts/view/ui/save_list.gd")
const FastForward = preload("res://scripts/sim/fast_forward.gd")
const FastForwardPanel = preload("res://scripts/view/ui/fast_forward_panel.gd")
const EventFeed = preload("res://scripts/view/event_feed.gd")
const WorldLists = preload("res://scripts/view/world_lists.gd")
const WorldListsWindow = preload("res://scripts/view/ui/world_lists_window.gd")
const World3DView = preload("res://scripts/view/world3d/world3d_view.gd")
const PerfTest = preload("res://scripts/view/perf_test.gd")
const PerfResultWindow = preload("res://scripts/view/ui/perf_result_window.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const SHADER_MAP := preload("res://assets/shaders/world_map.gdshader")

const CELL_PX := 8.0  # размер клетки карты в пикселях мира
const FOCUS_BIOME_MAX_R := 7  # --focus=jungle|savanna|hot_desert: ищем квадрат суши биома до 15×15 клеток
const FIT_MARGIN := 0.96  # карта целиком занимает 96% экрана
const ZOOM_OUT_LIMIT := 0.8  # насколько можно отдалиться сильнее, чем «карта целиком»
const ZOOM_IN_MAX := 8.0  # максимальное приближение (клетка = 64 пикселя экрана, местность вдвое крупнее лаборатории)
# Переход карта → местность растворением (масштаб камеры): с TERRAIN_FROM местность строится и проступает
# поверх карты, к TERRAIN_TO карта скрыта полностью. Клетка на экране: 16 → 24 пикселя.
const TERRAIN_FROM := 2.0
const TERRAIN_TO := 3.0
# Вблизи (#139): открытая карточка общины закрывает левую часть экрана. С этой доли местности
# выбранная община при выборе переносится в середину свободной части экрана, сведения о мире сворачиваются.
const CARD_CLOSE_BLEND := 0.5
const TERRAIN_BUDGET_MS := 6.0  # сколько миллисекунд кадра можно тратить на построение участков местности
const MEASURE_FRAMES := 30  # кадров для замера скорости (--measure)
const DISASTER_SEARCH_YEARS := 30  # --focus=disaster: в год без катаклизма листаем годы вперёд, не дальше
const STATES_EVENT_MAX := 96  # строка «последнее событие государств» не длиннее стольких букв (иначе «…»)
const STATES_LINE_TOP := 3  # в строке «Государства» — столько самых больших по людям, остальные — «и ещё N»
const CHUNK_GRID_ZOOM := 0.9  # с этого приближения видна сетка участков
const COLOR_CHUNK_GRID := Color(1, 1, 1, 0.18)
const COLOR_BACKGROUND := Color("0b1d33")
## Перемотка (#191): столько миллисекунд кадра мир считается без отрисовки (окно отвечает ~20 раз в секунду),
## дни — порциями по FAST_FORWARD_CHUNK (между порциями проверяется время).
const FAST_FORWARD_BUDGET_MS := 45
const FAST_FORWARD_CHUNK := 10
const FAST_FORWARD_ZOOM := 2.5  # «Показать на карте»: приблизить хотя бы до этого масштаба
const SHOT_SAVES_DIR := "user://shot_saves"  # --saves: сохранения кадра отдельно от сохранений игрока
const RIVER_SEED_SALT := 7919  # генератор сдвига точек рек: seed мира × это (рисунок рек не меняется)
## 3D-карта (#217): масштабы кадра --view3d --scale=… — расстояние камеры до земли в единицах рельефа
## (клетка = 8 единиц); map — вся карта (бумага), far — рельеф издалека, region — регион под углом, как в пробе 3D,
## close — поселение вблизи (домики-макеты, #218).
const SHOT_3D_DISTANCE := {"far": 1000.0, "region": 190.0, "close": 60.0, "inside": 60.0}
const SHOT_3D_WARMUP_FRAMES := 3  # кадров до снимка 3D: тени и SSAO успевают обновиться
const MEASURE_FRAMES_3D := 5  # кадров замера 3D (программная отрисовка в CI — секунды на кадр)
const PERF_SHOT_FRAMES := 2  # --perf-test: кадров на участок пролёта в кадре CI (программная отрисовка медленная)

# Подписи географических объектов: размер шрифта на экране и цвет.
# Какие подписи видны на масштабе и как они не пересекаются — label_layout.gd.
const LABEL_STYLES := {
	"continent": [22, Color("fff4d6")],
	"ocean": [20, Color("cfe6ff")],
	"sea": [15, Color("cfe6ff")],
	"bay": [12, Color("cfe6ff")],
	"island": [12, Color("fff4d6")],
	"range": [13, Color("f0dcc0")],
	"peak": [11, Color("f0dcc0")],
	"river": [11, Color("d6ecff")],
	"lake": [11, Color("d6ecff")],
	"forest": [12, Color("dff0c8")],
	"desert": [12, Color("fff0c0")],
}
const LABEL_OUTLINE := 4
const COLOR_LABEL_OUTLINE := Color(0, 0, 0, 0.75)
const LABEL_GAP_PX := 8.0  # наименьший зазор между подписями на экране
const LABEL_SCREEN_MARGIN := 4.0  # подпись не ближе стольких пикселей к краю экрана
## Подпись моря не ложится на сушу (#71): под буквами (средняя часть строки по высоте) суши не больше этой доли.
const SEA_LABEL_LAND_MAX := 0.02
const SEA_LABEL_CORE := 0.6  # какая часть высоты строки — сами буквы (выше и ниже — пустое место строки)
const SEA_LABEL_SAMPLE_PX := 4.0  # шаг проверки суши под подписью, пиксели экрана
const PEAK_MARK_PX := 3.0  # значок вершины на экране
## Ночь на карте мира: затемнение, как в витрине первых эпох; костры стоянок светятся.
## День и ночь сменяются сами по декоративному циклу (#105, scripts/view/day_cycle.gd): --night и --hour=Ч
## ставят час для кадра, клавиша N — перейти к ночи или к дню.
const COLOR_NIGHT := Color(0.3, 0.34, 0.56)
## Издалека (карта без местности) ночью карта темнеет слегка — на такую долю ночного затемнения;
## вблизи, на местности со стоянками, — полностью.
const MAP_NIGHT_STRENGTH := 0.45
## Звук на паузе (#200): мир притихает на столько дБ (плавно), а не обрывается.
const PAUSE_DUCK_DB := -6.0
## Лента событий и списки (#190): камера летит к месту и приближает хотя бы до такого масштаба.
const FLY_ZOOM := 1.5

var world
var time := TimeControl.new()
var camera: CameraController
var map_rect: ColorRect
var grid_layer: Node2D  # сетка участков (в координатах мира, поверх карты)
var terrain: TerrainChunks  # детальная местность вблизи
var animal_layer: AnimalLayer  # животные: значки на карте, звери вблизи
var people_layer: PeopleLayer  # люди: значки родовых общин и карточка общины
var state_layer: StateLayer  # политическая карта: государства, границы, столицы, названия (H1)
var camp_layer: CampLayer  # стоянки общин вблизи (#116)
var night_modulate: CanvasModulate  # ночное затемнение по циклу дня и ночи
var day_cycle := DayCycle.new()  # декоративный цикл дня и ночи карты (#105)
var disaster_layer: DisasterLayer  # засуха и холодная зима этого года: круги с подписью
var map_fade_rect: ColorRect  # карта поверх местности, растворяется при приближении (параметр fade шейдера)
var label_layer: Node2D  # подписи (в координатах экрана)
var hud: WorldHud  # панель времени, режим карты, сведения о клетке (стиль наблюдателя, #62)
var ambience: NatureAmbience  # фон природы (#65): звук биома под камерой, громкость по масштабу
var ambience_pick := WorldAmbience.new()  # какой звук биома играть (без «дребезга» на границах биомов)
var settlement_sound: SettlementAmbience  # звуки поселения у центра экрана (K2, #175)
var place_heard = null  # чьё поселение слышно (Community) или null
var ui_sounds: UiSounds  # звуки интерфейса (K2, #175)
var music: MusicDirector  # музыка (#249): фон по эпохе мира и акценты событий летописи; в кадре — нет
var music_hook := MusicHook.new()  # эпоха мира и акцент по новым событиям летописи
var ui_events := UiEvents.new()  # какие звуки интерфейса играть: изменения состояния интерфейса за кадр
var labels: Array = []  # {text, pos (пиксели мира), angle, font, color, kind, extent (клетки), size (экран)}
var fit_zoom := 1.0
## Параметры мира из главного меню (#187): seed, continents, width, height. Пусто — из командной строки.
var start_params := {}
var perf_on_start := false  # из меню (#233): прожить PerfTest.WORLD_DAYS и сразу проверить производительность
var perf: PerfTest  # идёт проверка производительности (#233), иначе null
var perf_window: PerfResultWindow
var overlay_layer: CanvasLayer  # окна поверх карты: настройки, клавиши (#189)
var overlay_center: CenterContainer  # держит окна посередине экрана (и после смены размера окна)
var settings_panel: SettingsPanel  # создаются при первом открытии
var keys_window: KeysWindow
var charts_window: HistoryCharts  # графики истории (#192), создаётся при первом открытии
## Готовый мир из сохранения (#188): карта открывается на нём, без генерации, время на паузе.
var start_world = null
var hud_layer: CanvasLayer
var save_list: SaveList  # список сохранений поверх карты (кнопка «Загрузить»), создаётся при первом открытии
var saves_dir := SaveSlots.DIR  # папка сохранений (тесты подменяют)
var fast_forward: FastForward  # идущая или законченная перемотка до эпохи (#191), null — не было
var fast_forward_panel: FastForwardPanel  # окно перемотки: выбор цели, ход, сводка; создаётся при первом открытии
var feed := EventFeed.new()  # лента важных событий (#190): что показано на панели hud.feed
var lists_window: WorldListsWindow  # окно «Списки» (#190), создаётся при первом открытии
var pause_on_events := false  # «Пауза на событиях» (#190): время встаёт на важном событии
var map_data: MapData  # данные гладкой карты (реки, озёра, высоты): общие для 2D и 3D
var labels_canvas: CanvasLayer  # подписи карты и катаклизмов (в 3D скрыты)
var view3d: World3DView  # 3D-карта (#217): null — показана 2D-карта
var shot_scale_3d := ""  # --scale=map|far|region для кадра 3D-карты
var shot_distance_3d := 0.0  # --distance=Е: расстояние камеры кадра 3D (единицы; 0 — по --scale)
var shot_pitch_3d := 0.0  # --pitch=Г: наклон камеры кадра 3D (градусы от горизонта; 0 — по расстоянию)
var shot_yaw_3d := 0.0  # --yaw=Г: поворот камеры кадра 3D (градусы)
var _perf_banner: PanelContainer
var _perf_label: Label
var _perf_restore := {}  # что вернуть после проверки: 3D, камера, время
var _perf_last_us := 0
var _place_month := -1  # месяц мира, когда звук поселения последний раз перенастроен
var _ui_clicked := false  # в этом кадре нажата кнопка панели или карточки
var _shown: Array = []  # показанные подписи: [номер в labels, середина на экране]
var _label_view := Transform2D()  # преобразование камеры, для которого посчитаны _shown
var _label_screen := Vector2.ZERO
var _label_hud: Array = []  # места панелей интерфейса и значков, для которых посчитаны _shown
var _framed_selection = null  # община, для которой камера уже перенесена правее карточки (#139)
var _shot_mode := false  # снимаем кадр: подсказка не зависит от мыши, местность строится целиком без бюджета кадра


func _ready() -> void:
	var seed_value := -1
	var shot_path := ""
	var shot_days := 0
	var shot_zoom := 0.0
	var shot_center := Vector2i(-1, -1)
	var continents := 1
	var focus := ""
	var measure := false
	var political := false
	var card := ""  # --card=state: открыть карточку государства (самого населённого или в --focus=state)
	var legend := false  # --legend: показать легенду карты
	var overlay := ""  # --overlay=settings|keys|lists|charts[_states|_famine|_eras]: окно поверх карты (#189, #190, #192)
	var lists_tab := WorldLists.STATES  # --lists=states|settlements|peoples: вкладка окна списков (#190)
	var saves_shot := false  # --saves: сохранить мир (быстрое и новое) и открыть список сохранений (#188)
	var ff_target := ""  # --fast-forward=<цель>: перемотать до цели и открыть сводку (#191)
	var ff_tab := ""  # --tab=<вкладка сводки>
	var want_3d: bool = Settings.current().view_3d  # 3D-карта (#217): из настроек, в кадре — только с --view3d
	var world_w := 0  # --width=, --height= — размер мира (замер 3D на малом мире)
	var world_h := 0
	## --perf-test[=кадров на участок]: с --screenshot — кадр окна итога проверки производительности (#233),
	## без него — настоящая проверка (60 с) в открытом окне после --days дней.
	var perf_frames := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--continents="):
			continents = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--days="):
			shot_days = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--focus="):
			focus = arg.get_slice("=", 1)
		elif arg == "--measure":
			measure = true
		elif arg == "--political":
			political = true
		elif arg.begins_with("--card="):
			card = arg.get_slice("=", 1)
		elif arg == "--legend":
			legend = true
		elif arg.begins_with("--overlay="):
			overlay = arg.get_slice("=", 1)
		elif arg.begins_with("--lists="):
			lists_tab = maxi(0, ["states", "settlements", "peoples"].find(arg.get_slice("=", 1)))
		elif arg == "--saves":
			saves_shot = true
		elif arg.begins_with("--fast-forward="):
			ff_target = arg.get_slice("=", 1)
		elif arg.begins_with("--tab="):
			ff_tab = arg.get_slice("=", 1)
		elif arg == "--view3d":
			want_3d = true
		elif arg.begins_with("--scale="):
			shot_scale_3d = arg.get_slice("=", 1)
		elif arg.begins_with("--distance="):
			shot_distance_3d = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--pitch="):
			shot_pitch_3d = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--yaw="):
			shot_yaw_3d = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--width="):
			world_w = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--height="):
			world_h = arg.get_slice("=", 1).to_int()
		elif arg == "--perf-test":
			perf_frames = PERF_SHOT_FRAMES
		elif arg.begins_with("--perf-test="):
			perf_frames = maxi(1, arg.get_slice("=", 1).to_int())
		elif arg == "--night":
			day_cycle.hour = DayCycle.MIDNIGHT
		elif arg.begins_with("--hour="):
			day_cycle.hour = fposmod(arg.get_slice("=", 1).to_float(), 24.0)
		elif arg.begins_with("--zoom="):
			shot_zoom = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var parts := arg.get_slice("=", 1).split(",")
			if parts.size() == 2:
				shot_center = Vector2i(parts[0].to_int(), parts[1].to_int())

	var world_params := {"seed": seed_value, "continents": continents}
	if world_w > 0 and world_h > 0:
		world_params["width"] = world_w
		world_params["height"] = world_h
	if shot_path != "" and not "--view3d" in OS.get_cmdline_user_args():
		want_3d = false  # кадры 2D не зависят от настроек игрока
	if not start_params.is_empty():
		world_params = start_params.duplicate()
	if int(world_params.get("seed", -1)) < 0:
		randomize()
		world_params["seed"] = randi() % 1000000
	seed_value = int(world_params["seed"])
	var started := Time.get_ticks_msec()
	if start_world != null:
		world = start_world
		time.paused = true  # загруженный мир ждёт наблюдателя
	else:
		world = GameWorld.new(world_params)
	print(
		(
			"Мир seed=%d (%dx%d) %s за %d мс"
			% [
				world.params.seed_value,
				world.map.width,
				world.map.height,
				"загружен" if start_world != null else "создан",
				Time.get_ticks_msec() - started,
			]
		)
	)
	_build_map()
	labels = _build_labels()
	night_modulate = CanvasModulate.new()
	add_child(night_modulate)

	var map_size := _map_size_px()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, map_size)
	add_child(camera)
	camera.make_current()
	var view := get_viewport_rect().size
	var fit := minf(view.x / map_size.x, view.y / map_size.y) * FIT_MARGIN
	fit_zoom = fit
	camera.zoom_min = fit * ZOOM_OUT_LIMIT
	camera.zoom_max = ZOOM_IN_MAX
	camera.zoom = Vector2(fit, fit)
	_apply_daylight(terrain_blend(camera.zoom.x))

	# Подписи — в координатах экрана (постоянный размер), под строкой подсказки.
	labels_canvas = CanvasLayer.new()
	add_child(labels_canvas)
	# Подписи катаклизмов — тоже на слое экрана, под подписями карты: ночное затемнение их не гасит (#164).
	var disaster_labels := Node2D.new()
	labels_canvas.add_child(disaster_labels)
	disaster_layer.set_label_node(disaster_labels)
	label_layer = Node2D.new()
	labels_canvas.add_child(label_layer)
	label_layer.draw.connect(_draw_labels)

	hud_layer = CanvasLayer.new()
	add_child(hud_layer)
	hud = WorldHud.new(time)
	hud_layer.add_child(hud)
	hud.map_mode_changed.connect(set_political)
	hud.save_pressed.connect(func(): save_to(SaveSlots.new_manual_slot(saves_dir)))
	hud.load_pressed.connect(open_save_list)
	hud.menu_pressed.connect(func(): menu_requested.emit())
	hud.settings_button.pressed.connect(toggle_settings)
	hud.fast_forward_pressed.connect(open_fast_forward)
	feed.reset(world)
	music_hook.skip(world)  # акценты — только за новые события, не за историю сохранения
	hud.feed.set_events(feed.items)
	hud.feed.event_pressed.connect(show_event)
	hud.feed.lists_pressed.connect(toggle_lists)
	pause_on_events = Settings.current().pause_on_events and shot_path == ""
	hud.feed.pause_check.set_pressed_no_signal(pause_on_events)
	hud.feed.pause_toggled.connect(set_pause_on_events)
	hud.charts_button.pressed.connect(toggle_charts)
	overlay_layer = CanvasLayer.new()
	overlay_layer.layer = 2  # над панелями и карточками
	add_child(overlay_layer)
	overlay_center = CenterContainer.new()
	overlay_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay_center.mouse_filter = Control.MOUSE_FILTER_IGNORE  # мимо окон мышь достаёт до карты
	overlay_layer.add_child(overlay_center)
	set_political(political)
	hud.show_legend(legend)
	if want_3d:
		set_view_3d(true, false)

	if shot_path != "":
		if (
			focus
			in [
				"people",
				"nomads",
				"disaster",
				"settlement",
				"settlement_other",
				"settlement_oldest",
				"state",
				"capital",
				"chiefdom",
				"border"
			]
		):
			# Люди кочуют, катаклизмы бросаются по годам: место для кадра — после прокрутки дней.
			world.step_days(shot_days)
			shot_days = 0
			if focus == "disaster":
				_step_to_disaster_year()
		if shot_center.x < 0 and focus != "":
			shot_center = _shot_focus(focus)
		if card == "state":
			people_layer.select_state(_most_populous_state())
		if saves_shot:
			_prepare_saves_shot(shot_days)
			shot_days = 0
		elif overlay == "settings":
			toggle_settings()
		elif overlay == "keys":
			toggle_keys()
		elif overlay == "lists":
			toggle_lists()
			lists_window.set_tab(lists_tab)
		elif overlay.begins_with("charts"):
			# Мир для графиков прожит выше (--days) — шаг кадра не нужен, иначе окно поймает лишний год.
			world.step_days(shot_days)
			shot_days = 0
			_open_charts_shot(overlay.trim_prefix("charts").trim_prefix("_"))
		elif overlay == "fast_forward":
			open_fast_forward()
		if ff_target != "":
			_prepare_fast_forward_shot(ff_target, shot_days, ff_tab)
			shot_days = 0
		if perf_frames > 0:
			world.step_days(shot_days)
			shot_days = 0
			_shot_mode = true
			time.paused = true
			start_perf_test(perf_frames)
			await perf_finished
		_take_screenshot(shot_path, shot_days, shot_zoom, shot_center, measure)
	elif perf_on_start or perf_frames > 0:
		# Из меню — мир для теста проживает историю; --perf-test без кадра — пролёт по --days (замер вручную).
		world.step_days(PerfTest.WORLD_DAYS if perf_on_start else shot_days)
		_refresh_feed()
		start_perf_test()


## Кадр списка сохранений: прожить дни, сохранить в отдельную папку кадра (быстрое и новое) и открыть список.
func _prepare_saves_shot(days: int) -> void:
	world.step_days(days)
	saves_dir = SHOT_SAVES_DIR
	for f in SaveSlots.files(saves_dir):
		DirAccess.remove_absolute(saves_dir.path_join(f))
	save_to(SaveSlots.QUICK)
	world.step_days(Calendar.DAYS_PER_YEAR)
	save_to(SaveSlots.new_manual_slot(saves_dir))
	open_save_list()


## Кадр катаклизма: если в этом году ни засухи, ни холодной зимы — листаем по году (тот же день года),
## пока событие не случится (не дальше DISASTER_SEARCH_YEARS). Кадр не зависит от сдвигов rng в истории.
func _step_to_disaster_year() -> void:
	var years := 0
	while world.disasters.current().is_empty() and years < DISASTER_SEARCH_YEARS:
		world.step_days(Calendar.DAYS_PER_YEAR)
		years += 1


## Прокрутить дни, поставить камеру, сохранить кадр в PNG и выйти.
## measure — ещё и замерить кадры в секунду, память и время построения местности (печать в лог).
func _take_screenshot(path: String, days: int, zoom_value: float, center: Vector2i, measure := false) -> void:
	time.paused = true
	_shot_mode = true
	animal_layer.animate = false  # звери в кадре не двигаются: кадр не зависит от скорости машины
	camp_layer.animate = false  # и люди у стоянок стоят, огонь не мерцает
	world.step_days(days)
	_refresh_feed()  # лента — по прожитым для кадра дням
	if lists_window != null and lists_window.visible:
		lists_window.refresh()  # списки — тоже
	if zoom_value > 0.0:
		var z := clampf(zoom_value, camera.zoom_min, camera.zoom_max)
		camera.zoom = Vector2(z, z)
		if center.x < 0:
			center = _coast_near_center()
		camera.position = (Vector2(center) + Vector2(0.5, 0.5)) * CELL_PX
		camera.call("_clamp_position")
	_update_hud(Vector2i(-1, -1))
	# Для кадра местность в кадре строится целиком сразу.
	var mem_before := OS.get_static_memory_usage()
	var t0 := Time.get_ticks_msec()
	var build_ms := 0
	if view3d != null:
		build_ms = _prepare_3d_shot(zoom_value, center)
		for i in SHOT_3D_WARMUP_FRAMES:
			await get_tree().process_frame
	else:
		_update_terrain(INF)
		build_ms = Time.get_ticks_msec() - t0
	if view3d == null:
		_redraw()
		await get_tree().process_frame
		_update_states_view()  # названия государств — по уже применённому положению камеры (места значков на экране)
		_redraw()  # подписи раскладываются по уже применённому положению камеры
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s, %s)" % [abs_path, world.calendar.date_string(), error_string(err)])
	var frame_text := ""
	if measure:
		var frames_t0 := Time.get_ticks_usec()
		var frames := MEASURE_FRAMES if view3d == null else MEASURE_FRAMES_3D
		for f in frames:
			await get_tree().process_frame
		var frame_ms := (Time.get_ticks_usec() - frames_t0) / 1000.0 / frames
		frame_text = ", кадр %.1f мс (%.0f к/с)" % [frame_ms, 1000.0 / maxf(frame_ms, 0.001)]
		if view3d != null:
			_print_3d_measure(frame_ms, build_ms, mem_before)
			get_tree().quit()
			return
	print(
		(
			"Замер: масштаб %.2f, участков местности %d, растений %d, построение %d мс%s, память +%.1f МБ (всего %.1f МБ)"
			% [
				camera.zoom.x,
				terrain.loaded.size(),
				terrain.sprite_count,
				build_ms,
				frame_text,
				(OS.get_static_memory_usage() - mem_before) / 1048576.0,
				OS.get_static_memory_usage() / 1048576.0,
			]
		)
	)
	get_tree().quit()


## Кадр 3D-карты (#217): масштаб по --scale (или --zoom), место — --center, --focus или берег у середины карты;
## куски кадра строятся сразу. Возвращает время постройки, мс.
func _prepare_3d_shot(zoom_value: float, center: Vector2i) -> int:
	if zoom_value <= 0.0:
		if SHOT_3D_DISTANCE.has(shot_scale_3d):
			var dist: float = shot_distance_3d if shot_distance_3d > 0.0 else SHOT_3D_DISTANCE[shot_scale_3d]
			var z := view3d.zoom_for_distance(dist)
			camera.zoom = Vector2(z, z)
			if center.x < 0:
				center = _coast_near_center() if shot_scale_3d == "region" else Vector2i(-1, -1)
		else:
			camera.zoom = Vector2(fit_zoom, fit_zoom)  # map — вся карта
		if center.x >= 0:
			camera.position = (Vector2(center) + Vector2(0.5, 0.5)) * CELL_PX
		else:
			camera.position = _map_size_px() * 0.5
		camera.call("_clamp_position")
	view3d.pitch_override = shot_pitch_3d
	view3d.yaw = deg_to_rad(shot_yaw_3d)
	var t0 := Time.get_ticks_msec()
	_sync_3d()
	view3d.darkness = day_cycle.darkness()
	view3d.update(0.0)
	view3d.build_now()
	if shot_scale_3d == "inside":
		# поселение вблизи (#219): община у клетки кадра (--focus), без облаков; люди и звери стоят
		var c = people_layer.selected
		if c == null:
			c = _community_near(Vector2i((camera.position / CELL_PX).floor()))
		people_layer.select(null)  # карточка закрыла бы поселение
		if c != null:
			view3d.enter_now(c)
			view3d.close.animate = false
			hud.set_view_3d(true, true)
			print("Поселение вблизи: %s" % view3d.close_summary())
	print("3D-карта: %s" % view3d.summary())
	return Time.get_ticks_msec() - t0


## Живая община ближе всех к клетке cell или null.
func _community_near(cell: Vector2i):
	var best = null
	var best_d := INF
	for c in world.people.alive_communities():
		var d := Vector2(c.cell).distance_to(Vector2(cell))
		if d < best_d:
			best_d = d
			best = c
	return best


## Замер 3D-карты (--measure): кадр, треугольники, вызовы отрисовки, видеопамять, память, построение.
func _print_3d_measure(frame_ms: float, build_ms: int, mem_before: int) -> void:
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var vmem := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	print(
		(
			(
				"Замер 3D: мир %d×%d, расстояние %.0f, кадр %.1f мс (%s), треугольников %d, вызовов отрисовки %d, "
				+ "видеопамять %.0f МБ, память +%.1f МБ (всего %.1f МБ), построение кусков кадра %d мс; %s"
			)
			% [
				world.map.width,
				world.map.height,
				view3d.distance,
				frame_ms,
				RenderingServer.get_video_adapter_name(),
				prims,
				draws,
				vmem,
				(OS.get_static_memory_usage() - mem_before) / 1048576.0,
				OS.get_static_memory_usage() / 1048576.0,
				build_ms,
				view3d.summary(),
			]
		)
	)


## Кадр сводки перемотки: прожить дни, перемотать до цели целиком и открыть вкладку tab.
func _prepare_fast_forward_shot(target: String, days: int, tab: String) -> void:
	world.step_days(days)
	open_fast_forward()
	start_fast_forward(target)
	while not fast_forward.run(Calendar.DAYS_PER_YEAR):
		pass
	_finish_fast_forward()
	if tab != "":
		fast_forward_panel.select_tab(tab)
		fast_forward_panel.reset_size()


func _process(delta: float) -> void:
	if fast_forward != null and fast_forward.running():
		_step_fast_forward()
		return
	if perf != null:
		_step_perf()
	var year_before: int = world.calendar.year()
	world.step_days(time.advance(delta))
	_refresh_feed()
	if not _shot_mode and SaveSlots.autosave_due(year_before, world.calendar.year()):
		save_to(SaveSlots.AUTO)
	var mouse := get_viewport().get_mouse_position()
	var mouse_cell := _cell_at(camera.screen_to_world(mouse)) if view3d == null else view3d.cell_at_screen(mouse)
	if _shot_mode:
		mouse_cell = Vector2i(-1, -1)  # в кадре нет строки про клетку под мышью: кадр не зависит от мыши (#26)
		if perf != null and view3d != null:
			_sync_3d()
			view3d.update(delta)  # пролёт в кадре CI (#233)
	else:
		day_cycle.advance(delta)
		if view3d == null:
			_update_terrain(TERRAIN_BUDGET_MS)
		else:
			_sync_3d()
			view3d.darkness = day_cycle.darkness()
			view3d.update(delta)
			hud.set_view_3d(true, view3d.close != null)
			people_layer.refresh_card()
		_update_ambience(delta)
		_update_music()
		_update_ui_sounds()
	_update_hud(mouse_cell)
	if view3d == null:
		_redraw()


## Фон природы: звук места в центре экрана, громкость по масштабу, слой времени суток.
## В кадре скриншота звука нет (кадр снимается без него).
func _update_ambience(delta: float) -> void:
	if ambience == null:
		ambience = NatureAmbience.new()
		add_child(ambience)
	var c := camera.position / CELL_PX
	ambience.set_biome(ambience_pick.update(WorldAmbience.sound_at(world.map, Vector2i(c.floor())), delta))
	var heard := _update_settlement_sound()
	var duck := SettlementAmbience.nature_duck(heard) * pause_gain(time.paused)
	if view3d != null:
		# 3D (#219, #222): слои по высоте камеры над землёй — над картой ветер высоты, у земли — детали;
		# у поселения вблизи костёр и поселение звучат из своих точек (settlement_close.gd)
		var mix := HeightMix.mix(view3d.audio_height_m())
		ambience.set_gain(mix.bed * duck)
		ambience.set_air(mix.air)
		ambience.set_detail(mix.details)
	else:
		ambience.set_gain(WorldAmbience.zoom_gain(camera.zoom.x) * duck)
		ambience.set_air(0.0)
		ambience.set_detail(WorldAmbience.detail_gain(camera.zoom.x))  # события природы — только вблизи (#222)
	ambience.set_hour(day_cycle.hour)


## Музыка (#249): эпоха мира (смена — плавный переход), час суток (ночью тише), акцент на новое важное
## событие летописи (не больше одного за кадр; частые акценты план пропускает). В кадре скриншота — нет.
func _update_music() -> void:
	if music == null:
		music = MusicDirector.new()
		add_child(music)
		music.set_era(music_hook.era)
	var accent := music_hook.poll(world)
	music.set_era(music_hook.era)
	music.set_hour(day_cycle.hour)
	if accent != "":
		music.play_accent(accent)


## Множитель громкости мира на паузе (#200): мир притихает, а не обрывается; громкость меняется плавно
## (за GAIN_SECONDS микшеров природы и поселения).
static func pause_gain(paused: bool) -> float:
	return db_to_linear(PAUSE_DUCK_DB) if paused else 1.0


## Звуки поселения или стоянки, ближайшей к центру экрана (K2, #175): эпоха, размер, занятия, час.
## Перенастраиваются при смене поселения и раз в месяц мира, громкость — каждый кадр. Возвращает громкость 0…1.
func _update_settlement_sound() -> float:
	if settlement_sound == null:
		settlement_sound = SettlementAmbience.new()
		add_child(settlement_sound)
	var z := camera.zoom.x
	var picked: Array = [null, INF]
	if view3d != null and view3d.close != null:
		settlement_sound.set_gain(0.0)  # вблизи поселение звучит в пространстве (#219)
		return 0.0
	if SettlementAmbience.zoom_gain(z) > 0.0:
		picked = nearest_community(
			world.people.alive_communities(),
			get_viewport().get_canvas_transform(),
			get_viewport_rect().size,
			SettlementAmbience.DIST_SILENT
		)
	var c = picked[0]
	if c == null:
		place_heard = null
		settlement_sound.set_gain(0.0)
		return settlement_sound.gain_now  # затихает плавно — и природа поднимается плавно
	if c != place_heard or world.people.months != _place_month:
		place_heard = c
		_place_month = world.people.months
		settlement_sound.set_place(c.era, c.headcount(), c.professions)
	settlement_sound.set_hour(day_cycle.hour)
	var g := SettlementAmbience.audible_gain(z, picked[1], c.headcount()) * pause_gain(time.paused)
	settlement_sound.set_gain(g)
	return settlement_sound.gain_now


## Община, чья стоянка ближе всего к центру экрана, и расстояние до неё (доли половины меньшей стороны экрана):
## [Community, dist_frac] или [null, INF], если ни одной не ближе max_frac. view — преобразование мира в экран.
static func nearest_community(communities: Array, view: Transform2D, screen: Vector2, max_frac := INF) -> Array:
	var points: Array = []
	for c in communities:
		points.append(view * ((Vector2(c.cell) + Vector2(0.5, 0.5)) * CELL_PX))
	var best: Array = SettlementPick.nearest(points, screen, max_frac)
	return [communities[best[0]] if best[0] >= 0 else null, best[1]]


## Звуки интерфейса (K2, #175): что изменилось за кадр (пауза, скорость, режим карты, карточка, летопись),
## а если ничего — щелчок нажатой кнопки.
func _update_ui_sounds() -> void:
	if ui_sounds == null:
		ui_sounds = UiSounds.new()
		add_child(ui_sounds)
	for e in ui_events.events(ui_state(), _ui_clicked):
		ui_sounds.play(e)
	_ui_clicked = false


## Состояние интерфейса для звуков (UiEvents): время, режим карты, легенда, открытая карточка и её летопись.
func ui_state() -> Dictionary:
	var card = people_layer.card
	var key := ""
	var chronicle := 0
	if card != null and card.visible:
		if card.state != null:
			key = "s%d" % card.state.id
			chronicle = world.chronicle.state_count(card.state.id)
		elif card.community != null:
			key = "c%d" % card.community.id
			chronicle = world.chronicle.community_count(card.community.id)
	return {
		"paused": time.paused,
		"speed": time.speed_index,
		"political": state_layer.political,
		"legend": hud.legend.visible,
		"card": key,
		"chronicle": chronicle,
	}


## Нажатие кнопки панели или карточки (не клик по карте): для щелчка click.
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_ui_clicked = _ui_clicked or get_viewport().gui_get_hovered_control() is BaseButton


## Сколько местности видно на этом масштабе: 0 — только карта, 1 — только местность.
static func terrain_blend(z: float) -> float:
	return smoothstep(TERRAIN_FROM, TERRAIN_TO, z)


## Подгрузить и выгрузить участки местности по кадру камеры, растворить карту (верхняя карта с fade).
func _update_terrain(budget_ms: float) -> void:
	var t := terrain_blend(camera.zoom.x)
	terrain.update_view(camera.visible_world_rect(), camera.zoom.x, t > 0.0)
	terrain.visible = t > 0.0
	if t > 0.0:
		terrain.process_jobs(budget_ms)
	map_fade_rect.visible = t > 0.0 and t < 1.0
	if map_fade_rect.visible:
		(map_fade_rect.material as ShaderMaterial).set_shader_parameter("fade", 1.0 - t)
	# Местность закрыла кадр целиком — дорогую карту под ней не рисуем.
	map_rect.visible = not (t > 0.0 and terrain.ground_ready())
	_apply_daylight(t)
	disaster_layer.update_view(camera.visible_world_rect(), camera.zoom.x, t)
	animal_layer.update_view(camera.visible_world_rect(), camera.zoom.x, t)
	camp_layer.selected = people_layer.selected
	camp_layer.update_view(camera.visible_world_rect(), camera.zoom.x, t)
	people_layer.update_view(camera.visible_world_rect(), camera.zoom.x, t)
	_update_states_view()


## Значки общин, подписи катаклизмов, названия государств и подписи поселений не налезают друг на друга (#172).
## По порядку важности: значки и подписи столиц (people_layer.layout_marks) → подписи катаклизмов их обходят →
## названия государств обходят и то и другое, значки стад и панели интерфейса → остальные подписи поселений
## обходят всё это. Значки стад, на которые название всё же легло, скрыты (#178).
func _update_states_view() -> void:
	var view := get_viewport().get_canvas_transform()
	var screen := Rect2(Vector2.ZERO, get_viewport_rect().size)
	var taken: Array = people_layer.mark_rects(view, screen)
	disaster_layer.set_avoid(taken.duplicate(), hud.reserved_rects() if hud != null else [])
	var avoid: Array = disaster_layer.label_rects(view)
	if hud != null:
		avoid.append_array(hud.reserved_rects())  # и панели интерфейса: под ними не видно
	taken.append_array(avoid)
	if state_layer.political:
		# Значки стад с числами названия тоже обходят (#178); не вышло — значки под названием скрыты.
		taken.append_array(animal_layer.icon_rects(view, screen))
		state_layer.update_view(camera.zoom.x, terrain_blend(camera.zoom.x), taken)
		avoid.append_array(state_layer.name_rects())  # места названий с прошлого кадра: от подписей не зависят
	animal_layer.set_hide_under(state_layer.name_rects())  # вне политического режима — пусто
	people_layer.layout_labels(avoid)


## Природная или политическая карта (кнопки «Природа / Политика», клавиша M, --political).
func set_political(v: bool) -> void:
	state_layer.set_political(v)
	if view3d != null:
		view3d.set_political(v)
	if people_layer != null:
		people_layer.political = v
		people_layer.queue_redraw()
	if hud != null:
		hud.set_political(v)
	_label_hud = []  # подписи карты разложить заново: названия государств заняли место


func _redraw() -> void:
	queue_redraw()
	grid_layer.queue_redraw()
	label_layer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if perf != null:
		# Во время проверки камерой управляет пролёт; Esc — прервать.
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_finish_perf(true)
		get_viewport().set_input_as_handled()
		return
	if view3d != null and view3d.handle_input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:
				set_view_3d(view3d == null)
			KEY_F1:
				toggle_keys()
			KEY_F10:
				toggle_settings()
			KEY_G:
				toggle_charts()
			KEY_ESCAPE:
				close_overlays()
			KEY_SPACE:
				time.toggle_pause()
			KEY_1:
				time.set_speed_index(0)
			KEY_2:
				time.set_speed_index(1)
			KEY_3:
				time.set_speed_index(2)
			KEY_F:
				open_fast_forward()
			KEY_N:
				day_cycle.toggle()
			KEY_M:
				set_political(not state_layer.political)
			KEY_L:
				hud.show_legend(not hud.legend.visible)
			KEY_E:
				hud.feed.set_collapsed(not hud.feed.is_folded())
				hud.layout()
			KEY_O:
				toggle_lists()
			KEY_F5:
				save_to(SaveSlots.QUICK)
			KEY_F9:
				quick_load()


## 3D-карта (#217, клавиша V, пункт «3D-карта» в настройках): включить или выключить.
## 3D — слой отображения: время, панели, лента событий и сохранения остаются этими же; 2D-карта и её слои
## (подписи, значки, местность) на это время скрыты, а 2D-камера хранит место и масштаб для обеих карт.
## remember — запомнить выбор в настройках (кадры скриншотов не запоминают).
func set_view_3d(on: bool, remember := true) -> void:
	if remember:
		var s = Settings.current()
		s.view_3d = on
		s.save_to()
	if settings_panel != null:
		settings_panel.view3d_check.set_pressed_no_signal(on)
	if on == (view3d != null):
		return
	if on:
		view3d = World3DView.new()
		view3d.setup(world, map_data, state_layer, camera, CELL_PX, Settings.current().view_distance())
		view3d.set_fit(_map_size_px(), FIT_MARGIN)
		view3d.set_political(state_layer.political)
		view3d.picked.connect(_on_pick_3d)
		Settings.current().apply_3d(view3d.lighting)  # каскады теней, SSAO, свечение по качеству (#233)
		add_child(view3d)
		_sync_3d()
		camp_layer.update_view(Rect2(), camera.zoom.x, 0.0)  # стоянки вблизи и свет костров — убрать
		view3d.update(0.0)
	else:
		view3d.queue_free()
		view3d = null
		camera.make_current()
	visible = not on  # 2D-карта и её слои; панели — на своих CanvasLayer, остаются
	if hud != null:
		hud.set_view_3d(on)
	labels_canvas.visible = not on
	camera.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	people_layer.set_process_unhandled_input(not on)  # клик по значкам общин — только на 2D-карте
	_label_hud = []
	if not on:
		_redraw()


## 3D-карте — что занято на экране (панели, карточка: плашки поселений их обходят) и выбранная община.
func _sync_3d() -> void:
	var avoid: Array = hud.reserved_rects() if hud != null else []
	var card := people_layer.card_rect()
	if card.has_area():
		avoid.append(card)
	view3d.avoid_rects = avoid
	view3d.selected = people_layer.selected
	view3d.set_hour(day_cycle.hour)  # смена суток в 3D (#230): тот же цикл, что у 2D-карты (--night, --hour=Ч, N)


## Клик по 3D-карте (луч от камеры): община — её карточка, иначе государство (политический режим), иначе закрыть.
func _on_pick_3d(c, s) -> void:
	if c != null:
		people_layer.select(c)
	elif s != null:
		people_layer.select_state(s)
	else:
		people_layer.select(null)


## Сохранить мир в слот и показать сообщение. Возвращает "" или текст ошибки.
func save_to(slot: String) -> String:
	var err := SaveSlots.save(world, slot, saves_dir)
	if err == "":
		hud.show_notice("Сохранено: %s (%s)" % [SaveSlots.slot_title(slot), world.calendar.date_string()])
	else:
		hud.show_notice("Не сохранено: " + err)
		push_warning("Сохранение %s: %s" % [slot, err])
	if save_list != null and save_list.visible:
		save_list.refresh()
	return err


## F9: загрузить быстрое сохранение, если оно есть.
func quick_load() -> void:
	var path := SaveSlots.slot_path(SaveSlots.QUICK, saves_dir)
	if not FileAccess.file_exists(path):
		hud.show_notice("Быстрого сохранения нет — сначала F5")
		return
	hud.show_notice("Загружаем мир…")
	load_requested.emit(path)


## Список сохранений поверх карты (кнопка «Загрузить»). Время встаёт на паузу.
func open_save_list() -> void:
	if save_list == null:
		save_list = SaveList.new("Закрыть")
		save_list.dir = saves_dir
		save_list.closed.connect(func(): save_list.visible = false)
		save_list.load_requested.connect(func(path: String): load_requested.emit(path))
		hud_layer.add_child(save_list)
	time.paused = true
	hud.refresh_time()
	save_list.refresh()
	save_list.visible = true
	save_list.reset_size()
	save_list.position = ((get_viewport_rect().size - save_list.size) * 0.5).round()


## Загрузка не удалась: причина — в списке (если открыт) и сообщением.
func show_load_error(text: String) -> void:
	hud.show_notice("Не загружено: " + text)
	if save_list != null and save_list.visible:
		save_list.show_status(text)


## Окно настроек поверх карты (кнопка «Настройки», F10): открыть или закрыть.
func toggle_settings() -> void:
	if settings_panel == null:
		settings_panel = SettingsPanel.new(Settings.current(), "Закрыть")
		settings_panel.closed.connect(func(): settings_panel.visible = false)
		settings_panel.keys_requested.connect(toggle_keys)
		settings_panel.view3d_toggled.connect(func(on: bool): set_view_3d(on))
		settings_panel.quality_changed.connect(_on_quality_changed)
		settings_panel.perf_test_requested.connect(start_perf_test)
		settings_panel.view3d_check.set_pressed_no_signal(view3d != null)
		settings_panel.report_lines = report_lines
		settings_panel.visible = false
		overlay_center.add_child(settings_panel)
	settings_panel.visible = not settings_panel.visible


## Окно со всеми клавишами (F1, кнопка «Клавиши» в настройках): открыть или закрыть.
func toggle_keys() -> void:
	if keys_window == null:
		keys_window = KeysWindow.new()
		keys_window.closed.connect(func(): keys_window.visible = false)
		keys_window.visible = false
		overlay_center.add_child(keys_window)
	keys_window.visible = not keys_window.visible


## Окно графиков истории (G, кнопка-значок на панели игры): открыть или закрыть.
func toggle_charts() -> void:
	if charts_window == null:
		charts_window = HistoryCharts.new(world.history)
		charts_window.closed.connect(func(): charts_window.visible = false)
		charts_window.visible = false
		overlay_center.add_child(charts_window)
	charts_window.visible = not charts_window.visible
	if charts_window.visible:
		charts_window.refresh()


## Кадр окна графиков: вкладка по имени (population, states, famine, eras; пусто — первая), мышь — на
## трёх четвертях графика (видна подсказка года).
func _open_charts_shot(tab_name: String) -> void:
	toggle_charts()
	charts_window.select_tab(HistoryCharts.TAB_NAMES.get(tab_name, HistoryCharts.Tab.POPULATION))
	charts_window.hover_fraction(0.75)


## Esc: закрыть окна поверх карты (идущую перемотку — остановить).
func close_overlays() -> void:
	if fast_forward != null and fast_forward.running():
		cancel_fast_forward()
		return
	for w in [settings_panel, keys_window, save_list, charts_window, lists_window, fast_forward_panel, perf_window]:
		if w != null:
			w.visible = false


## Окно «Перемотать до…» (кнопка в панели времени, клавиша F): выбор цели. Время встаёт на паузу.
func open_fast_forward() -> void:
	if fast_forward != null and fast_forward.running():
		return
	if fast_forward_panel == null:
		fast_forward_panel = FastForwardPanel.new()
		fast_forward_panel.target_chosen.connect(start_fast_forward)
		fast_forward_panel.cancel_pressed.connect(cancel_fast_forward)
		fast_forward_panel.closed.connect(func(): fast_forward_panel.visible = false)
		fast_forward_panel.show_on_map.connect(show_cell)
		hud_layer.add_child(fast_forward_panel)
	time.paused = true
	hud.refresh_time()
	fast_forward_panel.show_targets(world)
	fast_forward_panel.visible = true
	_center_panel(fast_forward_panel)


## Начать перемотку до цели target: мир считается в _process порциями без отрисовки.
func start_fast_forward(target: String) -> void:
	time.paused = true
	hud.refresh_time()
	fast_forward = FastForward.new()
	fast_forward.start(world, target)
	if not fast_forward.running():
		_finish_fast_forward()
		return
	fast_forward_panel.show_progress(fast_forward)
	_center_panel(fast_forward_panel)


## Кнопка «Отмена» (или Esc) во время перемотки: мир остаётся, где был, — сводка за прожитое.
func cancel_fast_forward() -> void:
	if fast_forward == null or not fast_forward.running():
		return
	fast_forward.cancel()
	_finish_fast_forward()


## Кадр во время перемотки: только счёт мира (FAST_FORWARD_BUDGET_MS), дата и ход перемотки — без карты,
## звука и подписей.
func _step_fast_forward() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < FAST_FORWARD_BUDGET_MS:
		if fast_forward.run(FAST_FORWARD_CHUNK):
			break
	hud.set_date(world.calendar.date_string())
	if fast_forward.running():
		fast_forward_panel.show_progress(fast_forward)
	else:
		_finish_fast_forward()


## Перемотка закончилась (цель, отмена, предел лет): пауза, сводка у левого края — карта видна справа.
func _finish_fast_forward() -> void:
	time.paused = true
	hud.refresh_time()
	hud.set_date(world.calendar.date_string())
	_refresh_feed()  # события перемотки — в ленту справа
	music_hook.skip(world)  # акценты перемотки не копятся: только эпоха (фон сменится плавно)
	if music != null:
		music.set_era(music_hook.era)
	fast_forward_panel.show_summary(fast_forward)
	fast_forward_panel.visible = true
	fast_forward_panel.reset_size()
	var screen := get_viewport_rect().size
	var y := hud.tools_panel.position.y + hud.tools_panel.size.y + WorldHud.PANEL_GAP  # под кнопкой «Графики»
	fast_forward_panel.position = Vector2(
		WorldHud.MARGIN, roundf(maxf(0.0, minf(y, screen.y - fast_forward_panel.size.y)))
	)
	print("Перемотка: %s; %s" % [fast_forward.result_text(), fast_forward.period_text()])


## «Показать на карте»: приблизить камеру к клетке cell так, чтобы она была правее окна сводки.
func show_cell(cell: Vector2i) -> void:
	var z := maxf(camera.zoom.x, FAST_FORWARD_ZOOM)
	camera.zoom = Vector2(z, z)
	var target := (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_PX
	var card := Rect2()
	if fast_forward_panel != null and fast_forward_panel.visible:
		card = Rect2(fast_forward_panel.position, fast_forward_panel.size)
	camera.position = framed_camera_pos(target, card, get_viewport_rect().size, z)
	camera.call("_clamp_position")


func _center_panel(p: Control) -> void:
	p.reset_size()
	p.position = ((get_viewport_rect().size - p.size) * 0.5).round()


## Лента событий (#190): новые важные события летописи — на панель; при «паузе на событиях» время встаёт
## на первом таком событии, а под панелью времени — что случилось.
func _refresh_feed() -> void:
	var fresh := feed.poll(world)
	if fresh.is_empty():
		return
	hud.feed.set_events(feed.items)
	hud.layout()
	if not pause_on_events or time.paused:
		return
	var e := EventFeed.pause_event(fresh)
	if not e.is_empty():
		time.paused = true
		hud.refresh_time()
		hud.show_notice("Пауза: " + Chronicle.text(e))


## Флажок «Пауза на событиях» (#190): запомнить в настройках.
func set_pause_on_events(on: bool) -> void:
	pause_on_events = on
	var s = Settings.current()
	s.pause_on_events = on
	s.save_to()


## Событие ленты нажато (#190): камера летит к месту, открывается карточка — государства (событие о государстве,
## если оно живо) или рода (если жив; у засухи и холодной зимы — только место).
func show_event(e: Dictionary) -> void:
	fly_to_cell(EventFeed.cell_of(e))
	var st = world.states.state_by_id(int(e.get("state", 0))) if e.has("state") else null
	if st != null and st.alive:
		people_layer.select_state(st)
		return
	if e.get("kind", "") in [Chronicle.DROUGHT, Chronicle.COLD_WINTER]:
		return
	var c = world.people.community_by_id(int(e.get("community", 0)))
	if c != null and c.alive:
		people_layer.select(c)


## Камера летит к клетке мира и приближает до FLY_ZOOM (если сейчас дальше).
func fly_to_cell(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	camera.fly_to((Vector2(cell) + Vector2(0.5, 0.5)) * CELL_PX, maxf(camera.zoom.x, FLY_ZOOM))


## Окно «Списки» (#190, кнопка в ленте, клавиша O): открыть (с новыми данными мира) или закрыть.
func toggle_lists() -> void:
	if lists_window == null:
		lists_window = WorldListsWindow.new()
		lists_window.closed.connect(func(): lists_window.visible = false)
		lists_window.row_pressed.connect(show_list_row)
		lists_window.visible = false
		overlay_center.add_child(lists_window)
	lists_window.visible = not lists_window.visible
	if lists_window.visible:
		lists_window.show_world(world)


## Строка списка нажата (#190): окно закрывается, камера летит к месту, открывается карточка.
func show_list_row(r: Dictionary) -> void:
	lists_window.visible = false
	fly_to_cell(r["cell"])
	match lists_window.tab:
		WorldLists.STATES:
			people_layer.select_state(r["ref"])
		WorldLists.SETTLEMENTS:
			people_layer.select(r["ref"])
		_:
			people_layer.select(world.people.community_by_id(_people_biggest(int(r["ref"]))))


## Самый большой живой род народа id (его id; 0 — нет).
func _people_biggest(id: int) -> int:
	var best = null
	for c in world.people.alive_communities():
		if c.people_id == id and (best == null or c.size() > best.size()):
			best = c
	return best.id if best != null else 0


## Сведения о мире для отчёта об ошибке.
func report_lines() -> PackedStringArray:
	return PackedStringArray(
		[
			(
				"Мир: seed %d, %d×%d, %d континентов"
				% [world.params.seed_value, world.map.width, world.map.height, world.params.continents]
			),
			"Дата мира: %s" % world.calendar.date_string(),
		]
	)


## Свет по циклу дня и ночи: затемнение карты (издалека слабее, вблизи полностью — по blend местности),
## ночь на стоянках и сила света костров (разгорается, пока темнеет после NIGHT_AT).
func _apply_daylight(blend: float) -> void:
	var d := day_cycle.darkness()
	night_modulate.color = Color.WHITE.lerp(COLOR_NIGHT, d * lerpf(MAP_NIGHT_STRENGTH, 1.0, blend))
	if day_cycle.is_night() != camp_layer.night:
		camp_layer.set_night(day_cycle.is_night())
	camp_layer.set_glow(night_glow(d))


## Сила света костров при темноте d: 0 до наступления ночи, 1 — глубокой ночью.
static func night_glow(d: float) -> float:
	return clampf((d - DayCycle.NIGHT_AT) / (1.0 - DayCycle.NIGHT_AT), 0.0, 1.0)


func _map_size_px() -> Vector2:
	return Vector2(world.map.width, world.map.height) * CELL_PX


## Государство, чьи земли под точкой мира (пиксели), — только на политической карте; иначе null.
func state_under(world_pos: Vector2):
	if not state_layer.political:
		return null
	var c := _cell_at(world_pos)
	return world.states.state_at(c.x, c.y) if c.x >= 0 else null


func _cell_at(world_pos: Vector2) -> Vector2i:
	var c := Vector2i(floori(world_pos.x / CELL_PX), floori(world_pos.y / CELL_PX))
	return c if world.map.in_bounds(c.x, c.y) else Vector2i(-1, -1)


func _update_hud(cell: Vector2i) -> void:
	hud.set_date(world.calendar.date_string())
	hud.refresh_time()
	var lines: PackedStringArray = []
	var m = world.map
	lines.append(
		(
			"Мир: seed %d, %d×%d клеток, участков %d×%d"
			% [world.params.seed_value, m.width, m.height, m.chunks_x, m.chunks_y]
		)
	)
	if cell.x >= 0:
		var ch: Vector2i = m.chunk_of(cell.x, cell.y)
		var i: int = m.index(cell.x, cell.y)
		var kind: String = (
			"море" if m.is_sea(cell.x, cell.y) else ("озеро" if m.is_lake(cell.x, cell.y) else m.biome_name(i))
		)
		if m.is_river(cell.x, cell.y):
			kind += ", река"
		lines.append(
			(
				"Клетка %d,%d (участок %d,%d): %s, высота %.2f, %.0f °C, влажность %.2f"
				% [cell.x, cell.y, ch.x, ch.y, kind, m.heights[i], m.temperature[i], m.moisture[i]]
			)
		)
		var sea: Dictionary = m.sea_at(cell.x, cell.y)
		if not sea.is_empty():
			lines.append(sea["title"])
		if not m.is_water(cell.x, cell.y) or m.is_river(cell.x, cell.y):
			lines.append("Лесистость %.2f, плодородие %.2f" % [m.forest[i], m.fertility[i]])
			var chunk: int = world.animals.chunk_index(ch.x, ch.y)
			lines.append("Звери участка: " + _animals_text(func(s): return world.animals.count(s, ch.x, ch.y), chunk))
	lines.append("Звери мира: " + _animals_text(func(s): return int(world.animals.total(s))))
	(
		lines
		. append(
			(
				"Люди: общин %d, поселений %d, человек %d, сытость %d%%"
				% [
					world.people.alive_communities().size(),
					world.people.alive_settlements().size(),
					int(round(world.people.total())),
					int(round(world.people.mean_satiety() * 100.0)),
				]
			)
		)
	)
	var states_line := states_text(world)
	if states_line != "":
		lines.append(states_line)
	var states_event := states_event_text(world)
	if states_event != "":
		lines.append(states_event)
	var disaster_line := DisasterLayer.hud_text(world.disasters.current())
	if disaster_line != "":
		lines.append(disaster_line)
	if terrain != null and terrain.visible:
		lines.append(
			(
				"Местность: участков %d, растений %d, построение %.0f мс"
				% [terrain.loaded.size(), terrain.sprite_count, terrain.build_ms_total]
			)
		)
	hud.set_info(lines)
	# Карточка общины слева: панели сведений и подсказки — правее неё.
	var card: Rect2 = people_layer.card_rect() if people_layer != null else Rect2()
	hud.left_inset = card.end.x if card.has_area() else 0.0
	# Вблизи с открытой карточкой сведения о мире свёрнуты: всё про общину — в карточке,
	# а пергамент сведений закрывал бы поселение (#139). Подсказка клавиш — одна строка внизу.
	var close := terrain_blend(camera.zoom.x) >= CARD_CLOSE_BLEND
	hud.info_panel.visible = not (card.has_area() and close)
	hud.feed.set_auto_collapsed(card.has_area() and close)  # и лента событий — до шапки (#190)
	hud.layout()
	_frame_selection(card, close)


## «Государства: 2 — Мока (раннее государство, 477 чел.), Дава (союз племён, 146 чел.)»: самые большие по людям,
## не больше STATES_LINE_TOP, остальные — «и ещё N» (строка не растёт с числом государств). Нет — пустая строка.
static func states_text(w) -> String:
	var list: Array = []  # [людей, государство]
	for s in w.states.alive_states():
		list.append([w.states.population(s), s])
	if list.is_empty():
		return ""
	list.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1].id < b[1].id))
	var parts: PackedStringArray = []
	for k in mini(list.size(), STATES_LINE_TOP):
		var s = list[k][1]
		parts.append("%s (%s, %d чел.)" % [s.name, s.kind_title(), int(round(list[k][0]))])
	var text := "Государства: %d — %s" % [list.size(), ", ".join(parts)]
	if list.size() > STATES_LINE_TOP:
		text += " и ещё %d" % (list.size() - STATES_LINE_TOP)
	return text


## Последнее событие государств (основание, слияние, распад, выход рода, смена правителя…) — по летописи (H2):
## «Последнее: Год 366: род Ципатль вышел из государства Мока…». Не было — пустая строка.
static func states_event_text(w) -> String:
	var e: Dictionary = w.states.last_event
	if e.is_empty():
		return ""
	var t := "Последнее: " + Chronicle.text(e)
	if t.length() > STATES_EVENT_MAX:
		t = t.substr(0, STATES_EVENT_MAX - 1).strip_edges() + "…"
	return t


## Выбрали общину вблизи — камера один раз переносит её в середину свободной части экрана
## (правее карточки), чтобы карточка не закрывала стоянку (#139). Дальше камера свободна.
func _frame_selection(card: Rect2, close: bool) -> void:
	var c = people_layer.selected if people_layer != null else null
	if c == _framed_selection:
		return
	_framed_selection = c
	if c == null or not card.has_area() or not close:
		return
	# Поселение вблизи шире стоянки: в середину свободной части — его постройки целиком (делянки, загон).
	var target := people_layer.icon_center(c)
	var spread: Rect2 = camp_layer.layout_bounds(c) if camp_layer != null else Rect2()
	if spread.has_area():
		target = spread.get_center()
	camera.position = framed_camera_pos(target, card, get_viewport_rect().size, camera.zoom.x)
	camera.call("_clamp_position")


## Где поставить камеру (масштаб z, экран screen), чтобы точка мира target оказалась в середине
## свободной части экрана правее карточки card (по высоте — посередине).
static func framed_camera_pos(target: Vector2, card: Rect2, screen: Vector2, z: float) -> Vector2:
	var free_center := card.end.x + (screen.x - card.end.x) * 0.5
	return target - Vector2(free_center - screen.x * 0.5, 0.0) / z


## «олени 120, зайцы 900, волки 6, медведи 2»: число каждого вида от функции count_of(вид).
## chunk — участок, для которого подписать «медведи спят» (−1 — весь мир, без подписи: зима по полушариям).
func _animals_text(count_of: Callable, chunk := -1) -> String:
	var a = world.animals
	var parts: PackedStringArray = []
	for s in a.species_count():
		parts.append("%s %d" % [a.species_name(s), count_of.call(s)])
	var text := ", ".join(parts)
	if chunk >= 0 and a.is_sleeping(a.BEAR, chunk):
		text += " (медведи спят)"
	return text


func _draw() -> void:
	# Фон вокруг карты; сама карта — прямоугольник с шейдером (map_rect), сетка и подписи — поверх.
	draw_rect(camera.visible_world_rect().grow(CELL_PX), COLOR_BACKGROUND)


## Гладкая природная карта художника (world_map.gdshader) по данным мира.
func _build_map() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = world.params.seed_value * RIVER_SEED_SALT + 13
	var data := MapData.new()
	data.build(world, rng)
	map_data = data
	map_rect = ColorRect.new()
	map_rect.size = _map_size_px()
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_MAP
	var params := data.map_shader_params()
	for key in params:
		mat.set_shader_parameter(key, params[key])
	map_rect.material = mat
	add_child(map_rect)
	terrain = TerrainChunks.new()
	terrain.setup(world, data, CELL_PX)
	terrain.visible = false
	add_child(terrain)
	# Растворение: поверх местности та же карта, её непрозрачность падает с приближением.
	# Нижняя карта остаётся под местностью, пока участки в кадре не построены (никаких тёмных дыр).
	map_fade_rect = ColorRect.new()
	map_fade_rect.size = map_rect.size
	map_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_fade_rect.material = mat.duplicate()
	map_fade_rect.visible = false
	add_child(map_fade_rect)
	# Политическая карта — поверх карты и местности, под сеткой и значками (заливка, границы).
	state_layer = StateLayer.new()
	state_layer.setup(world, CELL_PX, data.height_texture())
	add_child(state_layer)
	grid_layer = Node2D.new()
	add_child(grid_layer)
	grid_layer.draw.connect(_draw_chunk_grid)
	# Засуха и холодная зима — над картой и местностью, под значками.
	disaster_layer = DisasterLayer.new()
	disaster_layer.setup(world, CELL_PX)
	add_child(disaster_layer)
	# Значки стад и стай — поверх карты и сетки; звери вблизи живут в слое растений местности.
	animal_layer = AnimalLayer.new()
	animal_layer.setup(world, terrain, CELL_PX, TerrainChunks.LAB_CELL_PX)
	add_child(animal_layer)
	# Стоянки общин вблизи — тоже в слое растений местности, их площадки — в слое следов на земле.
	camp_layer = CampLayer.new()
	camp_layer.setup(world, terrain, CELL_PX, TerrainChunks.LAB_CELL_PX)
	add_child(camp_layer)
	people_layer = PeopleLayer.new()
	people_layer.setup(world, CELL_PX)
	people_layer.ring_below = func(c) -> bool: return camp_layer != null and camp_layer.ring_drawn(c)
	people_layer.state_at = state_under  # клик по землям государства на политической карте — его карточка (I1)
	add_child(people_layer)
	add_child(state_layer.overlay)  # значки столиц и названия государств — поверх значков общин


## Подписи объектов: постоянного размера на экране; какие видны — решает LabelLayout
## (размер объекта на экране, важность, наложения, край экрана).
func _draw_labels() -> void:
	var font := ThemeDB.fallback_font
	var view := get_viewport().get_canvas_transform()
	var screen := get_viewport_rect().size
	var hud_rect: Array = hud.reserved_rects() if hud != null else []
	# Значки общин и стад тоже занимают место (#119): подписи их обходят, а не ложатся под них.
	var screen_rect := Rect2(Vector2.ZERO, screen)
	hud_rect.append_array(people_layer.icon_rects(view, screen_rect))
	hud_rect.append_array(animal_layer.icon_rects(view, screen_rect))
	hud_rect.append_array(state_layer.name_rects())
	if view != _label_view or screen != _label_screen or hud_rect != _label_hud:
		_label_view = view
		_label_screen = screen
		_label_hud = hud_rect
		_shown = _layout_labels(view, screen)
	for item in _shown:
		var l: Dictionary = labels[item[0]]
		var p: Vector2 = view * l["pos"]
		if l["kind"] == "peak":
			var r := PEAK_MARK_PX
			label_layer.draw_colored_polygon(
				PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, r * 0.8), p + Vector2(-r, r * 0.8)]), l["color"]
			)
		var c: Vector2 = item[1]
		var size: Vector2 = l["size"]
		label_layer.draw_set_transform(c, l["angle"], Vector2.ONE)
		var base := Vector2(-size.x * 0.5, -size.y * 0.5 + font.get_ascent(l["font"]))
		label_layer.draw_string_outline(
			font, base, l["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, l["font"], LABEL_OUTLINE, COLOR_LABEL_OUTLINE
		)
		label_layer.draw_string(font, base, l["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, l["font"], l["color"])
	label_layer.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Какие подписи показать при этом положении камеры: [номер в labels, середина на экране].
func _layout_labels(view: Transform2D, screen: Vector2) -> Array:
	var cell_px: float = CELL_PX * view.get_scale().x
	var screen_rect := Rect2(Vector2.ZERO, screen).grow(-LABEL_SCREEN_MARGIN)
	var cand: Array = []
	var index: Array = []
	for k in labels.size():
		var l: Dictionary = labels[k]
		var size: Vector2 = l["size"]
		if not LabelLayout.wanted(l["kind"], l["extent"], cell_px, size.x):
			continue
		var p: Vector2 = view * l["pos"]
		if not screen_rect.grow(size.x).has_point(p):
			continue  # далеко за краем экрана
		index.append(k)
		cand.append(
			{"center": _label_center(l, p), "angle": l["angle"], "size": size, "kind": l["kind"], "weight": l["extent"]}
		)
	var reserved: Array = _label_hud.duplicate()
	var out: Array = []
	var on_land := func(l: Dictionary, c: Vector2) -> bool: return _label_on_land(view, l, c)
	for i in LabelLayout.place(cand, screen_rect, reserved, LABEL_GAP_PX, on_land):
		out.append([index[i], cand[i]["placed"]])
	return out


## Подпись моря с серединой c (экран) легла бы на сушу: острова, берег. Другим подписям — всегда false.
func _label_on_land(view: Transform2D, l: Dictionary, c: Vector2) -> bool:
	if l["kind"] != "sea":
		return false
	var m = world.map
	var inv := view.affine_inverse()
	var size: Vector2 = l["size"] * Vector2(1.0, SEA_LABEL_CORE)
	var nx := maxi(2, int(ceilf(size.x / SEA_LABEL_SAMPLE_PX)) + 1)
	var ny := maxi(2, int(ceilf(size.y / SEA_LABEL_SAMPLE_PX)) + 1)
	var land := 0
	for j in ny:
		for i in nx:
			var p := c - size * 0.5 + size * Vector2(float(i) / (nx - 1), float(j) / (ny - 1))
			var cell := Vector2i((inv * p / CELL_PX).floor())
			if m.in_bounds(cell.x, cell.y) and (m.water[m.index(cell.x, cell.y)] & m.WATER_SEA) == 0:
				land += 1
	return land > SEA_LABEL_LAND_MAX * nx * ny


## Середина подписи на экране: у вершины — над значком.
func _label_center(l: Dictionary, p: Vector2) -> Vector2:
	if l["kind"] == "peak":
		return p - Vector2(0, PEAK_MARK_PX * 2.0 + l["size"].y * 0.5)
	return p


## Подписи из списка географических объектов мира (названия даёт генератор мира).
func _build_labels() -> Array:
	var font := ThemeDB.fallback_font
	var out := []
	for f in world.map.features:
		var style: Array = LABEL_STYLES.get(f["kind"], [])
		if style.is_empty() or f.get("title", "") == "":
			continue
		var text: String = f["title"]
		var fsize: int = style[0]
		(
			out
			. append(
				{
					"text": text,
					"pos": f["label"] * CELL_PX,
					"angle": f["label_angle"],
					"font": fsize,
					"color": style[1],
					"kind": f["kind"],
					"extent": _feature_extent(f),
					"size": font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize),
				}
			)
		)
	return out


## Размер объекта в клетках: длина у рек и хребтов, поперечник (корень из площади) у остальных.
static func _feature_extent(f: Dictionary) -> float:
	match f["kind"]:
		"river":
			return float(f.get("length", 0))
		"range":
			var pts: PackedVector2Array = f["points"]
			var length := 0.0
			for i in range(1, pts.size()):
				length += pts[i - 1].distance_to(pts[i])
			return length
	return sqrt(float(f.get("cells", 0)))


## Границы участков — только те, что попадают в кадр.
func _draw_chunk_grid() -> void:
	if camera.zoom.x < CHUNK_GRID_ZOOM:
		return
	# Вблизи сетка гаснет вместе с картой: на местности она не нужна.
	var grid_color := COLOR_CHUNK_GRID
	grid_color.a *= 1.0 - terrain_blend(camera.zoom.x)
	if grid_color.a <= 0.0:
		return
	var view_rect := camera.visible_world_rect()
	var m = world.map
	var step: float = m.chunk_size * CELL_PX
	var size := _map_size_px()
	var line_w := 1.0 / camera.zoom.x  # одна линия в пиксель экрана при любом масштабе
	var x0 := maxi(1, int(ceil(view_rect.position.x / step)))
	var x1 := mini(m.chunks_x - 1, int(floor(view_rect.end.x / step)))
	for cx in range(x0, x1 + 1):
		grid_layer.draw_line(Vector2(cx * step, 0), Vector2(cx * step, size.y), grid_color, line_w)
	var y0 := maxi(1, int(ceil(view_rect.position.y / step)))
	var y1 := mini(m.chunks_y - 1, int(floor(view_rect.end.y / step)))
	for cy in range(y0, y1 + 1):
		grid_layer.draw_line(Vector2(0, cy * step), Vector2(size.x, cy * step), grid_color, line_w)


## Клетка берега (суша рядом с морем), ближайшая к центру карты — для приближенного кадра.
func _coast_near_center() -> Vector2i:
	var m = world.map
	var mid := Vector2i(m.width / 2, m.height / 2)
	var best := mid
	var best_d := INF
	for y in range(1, m.height - 1):
		for x in range(1, m.width - 1):
			if m.is_sea(x, y):
				continue
			if not (m.is_sea(x + 1, y) or m.is_sea(x - 1, y) or m.is_sea(x, y + 1) or m.is_sea(x, y - 1)):
				continue
			var d := Vector2(x - mid.x, y - mid.y).length_squared()
			if d < best_d:
				best_d = d
				best = Vector2i(x, y)
	return best


## Община самого большого поселения (G3) или null.
## Самое старое живое поселение (раньше всех основано; для кадров роста поселения, #237).
func _oldest_settled():
	var best = null
	for s in world.people.alive_settlements():
		if (
			best == null
			or s.founded_year < best.founded_year
			or (s.founded_year == best.founded_year and s.id < best.id)
		):
			best = s
	return null if best == null else world.people.community_by_id(best.community_id)


func _largest_settled():
	var best = null
	for s in world.people.alive_settlements():
		var c = world.people.community_by_id(s.community_id)
		if best == null or c.size() > best.size():
			best = c
	return best


## Клетка для кадра --focus: river — середина самой длинной реки, mountain — самая высокая вершина,
## animals — стая волков в участке, где больше всего хищников (звери вблизи);
## people — самая большая родовая община, её карточка открыта;
## settlement — самое большое поселение (осевшая община, G3), карточка его общины открыта;
## settlement_other — самое большое поселение другой природы и культуры (модульные дома, #246);
## settlement_oldest — самое старое поселение (рост поселения районами, #237);
## nomads — община, перекочевавшая последней (пунктир кочевья), её карточка открыта;
## disaster — самый большой катаклизм этого года (засуха или холодная зима);
## jungle, savanna, hot_desert — глубина самого большого массива этого биома (тропики вблизи, #77);
## salt_lake — самое большое солёное озеро (#55).
## (state — середина земель самого населённого государства, _state_focus_cell, H1, вместе с --political.)
## capital — столица самого населённого раннего государства (если их нет — любого), chiefdom — союза племён
## (#154: столица вблизи — частокол, дом правителя, капище, знамя; шатёр вождя, тотем).
func _focus_cell(kind: String) -> Vector2i:
	var m = world.map
	match kind:
		"nomads":
			var last = null
			for c in world.people.alive_communities():
				if c.moves > 0 and (last == null or c.moved_month > last.moved_month):
					last = c
			if last != null:
				people_layer.select(last)
				return (last.cell + last.prev_cell) / 2
		"disaster":
			var best: Dictionary = {}
			for e in world.disasters.current():
				if best.is_empty() or e["radius"] > best["radius"]:
					best = e
			if not best.is_empty():
				return Vector2i(best["x"], best["y"])
		"people", "settlement", "settlement_other", "settlement_oldest":
			var c = people_layer.largest() if kind == "people" else _largest_settled()
			if kind == "settlement_oldest":
				c = _oldest_settled()
			if kind == "settlement_other":
				c = Settlements3D.other_settled(world, c)
			if c != null:
				people_layer.select(c)
				return c.cell
		"animals":
			# Участок, где больше всего хищников (там же и их добыча): его середина.
			var a = world.animals
			var best := -1
			for c in a.chunk_count:
				var n: float = a.population(a.WOLF, c) + a.population(a.BEAR, c)
				if best < 0 or n > a.population(a.WOLF, best) + a.population(a.BEAR, best):
					best = c
			if best >= 0:
				# Стая волков этого участка (если её нет — середина участка).
				var key := Vector2i(best % m.chunks_x, best / m.chunks_x)
				var cell := animal_layer.first_group_cell(key, a.WOLF)
				if cell.x >= 0:
					return cell
				var cs: int = m.chunk_size
				return Vector2i(key.x * cs + cs / 2, key.y * cs + cs / 2)
		"river":
			var best: Dictionary = {}
			for f in m.features_of("river"):
				if best.is_empty() or int(f.get("length", 0)) > int(best.get("length", 0)):
					best = f
			if not best.is_empty():
				return Vector2i(best["label"])
		"mountain":
			var top := -INF
			var cell := Vector2i(-1, -1)
			for f in m.features_of("peak"):
				var c := Vector2i(f["label"])
				if m.in_bounds(c.x, c.y) and m.heights[m.index(c.x, c.y)] > top:
					top = m.heights[m.index(c.x, c.y)]
					cell = c
			if cell.x >= 0:
				return cell
		"jungle", "savanna", "hot_desert":
			# Тропики вблизи (#77): середина самого большого квадрата суши одного биома.
			var b: int = {"jungle": m.BIOME_JUNGLE, "savanna": m.BIOME_SAVANNA, "hot_desert": m.BIOME_HOT_DESERT}[kind]
			return biome_heart(m, b)
		"salt_lake":
			return _salt_lake_cell(m)
	return Vector2i(-1, -1)


## Клетка для кадра --focus: государства (state, capital, chiefdom) или _focus_cell.
func _shot_focus(kind: String) -> Vector2i:
	if kind == "state":
		return _state_focus_cell()
	if kind == "border":
		return _state_border_cell()
	if kind == "capital" or kind == "chiefdom":
		var cap = _focus_capital(kind == "capital")
		if cap != null:
			people_layer.select(cap)
			return cap.cell
		return Vector2i(-1, -1)
	return _focus_cell(kind)


## Род столицы самого населённого государства нужного вида: early — раннего государства (нет таких —
## любого), иначе — союза племён (нет — любого). Нет государств — null.
func _focus_capital(early: bool):
	var best = null
	var best_any = null
	var st = world.states
	for s in st.alive_states():
		if best_any == null or st.population(s) > st.population(best_any):
			best_any = s
		if (s.kind == State.KIND_EARLY) == early and (best == null or st.population(s) > st.population(best)):
			best = s
	var s = best if best != null else best_any
	return world.people.community_by_id(s.capital_id) if s != null else null


## Самое населённое живое государство или null.
func _most_populous_state():
	var best = null
	for s in world.states.alive_states():
		if best == null or world.states.population(s) > world.states.population(best):
			best = s
	return best


## Середина земель самого населённого государства (столица — если земель ещё нет); нет государств — (-1, -1).
func _state_focus_cell() -> Vector2i:
	var best = _most_populous_state()
	if best == null:
		return Vector2i(-1, -1)
	state_layer.refresh()
	for l in state_layer.labels:
		if l["state"] == best:
			return Vector2i(l["cell"])
	return world.people.community_by_id(best.capital_id).cell


## Клетка на границе двух государств (--focus=border, кадр world3d_political): из пар соседних государств —
## с наибольшим населением вместе, середина их общей границы. Нет соседей — середина самого населённого.
func _state_border_cell() -> Vector2i:
	var m = world.map
	var st = world.states
	var pairs := {}  # Vector2i(id меньше, id больше) → [сумма x, сумма y, клеток]
	for y in range(m.height - 1):
		for x in range(m.width - 1):
			var a: int = st.regions[y * m.width + x]
			if a < 0:
				continue
			for b in [st.regions[y * m.width + x + 1], st.regions[(y + 1) * m.width + x]]:
				if b < 0 or b == a:
					continue
				var key := Vector2i(mini(a, b), maxi(a, b))
				var acc: Array = pairs.get(key, [0.0, 0.0, 0])
				pairs[key] = [acc[0] + x, acc[1] + y, acc[2] + 1]
	var best := Vector2i(-1, -1)
	var best_n := -1.0
	for key in pairs:
		var sa = st.state_by_id(key.x)
		var sb = st.state_by_id(key.y)
		if sa == null or sb == null or not sa.alive or not sb.alive:
			continue
		var n: float = st.population(sa) + st.population(sb)
		if n > best_n:
			best_n = n
			var acc: Array = pairs[key]
			best = Vector2i(roundi(acc[0] / acc[2]), roundi(acc[1] / acc[2]))
	return best if best.x >= 0 else _state_focus_cell()


## Самое большое солёное озеро (#55); если их нет — первая клетка солончака; нет и его — (-1, -1).
static func _salt_lake_cell(m) -> Vector2i:
	var best := -1
	for id in m.lakes.size():
		var lake: Dictionary = m.lakes[id]
		if lake["salt"] and (best < 0 or lake["cells"].size() > m.lakes[best]["cells"].size()):
			best = id
	if best >= 0:
		return Vector2i(RegionCenter.deepest_cell(m.lakes[best]["cells"], m.width))
	for i in m.cell_count():
		if m.salt_flat[i] == 1:
			return Vector2i(i % m.width, i / m.width)
	return Vector2i(-1, -1)


## Клетка в глубине массива биома b: центр самого большого квадрата (до 15×15), где весь квадрат — суша
## этого биома. Нет такой клетки — (-1, -1).
static func biome_heart(m, b: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_r := -1
	for y in m.height:
		for x in m.width:
			# Квадрат побольше найденного: если он весь из биома, меньшие — тоже.
			while best_r < FOCUS_BIOME_MAX_R and _square_is(m, b, x, y, best_r + 1):
				best_r += 1
				best = Vector2i(x, y)
	return best


## Весь квадрат радиуса r вокруг (x, y) — суша биома b.
static func _square_is(m, b: int, x: int, y: int, r: int) -> bool:
	if x - r < 0 or y - r < 0 or x + r >= m.width or y + r >= m.height:
		return false
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var j: int = m.index(x + dx, y + dy)
			if m.biome[j] != b or m.water[j] != m.WATER_NONE:
				return false
	return true


## Качество графики сменилось в настройках: 3D-карта пересобирается с новой дальностью и эффектами.
func _on_quality_changed() -> void:
	if view3d != null and perf == null:
		set_view_3d(false, false)
		set_view_3d(true, false)


## Проверка производительности (#233): пролёт по 3D-карте (дальний, средний, ближний масштаб, поселение),
## потом окно итога и отчёт в файл. frame_limit > 0 — участок длится столько кадров (кадр CI), иначе — секунды.
## Время идёт со скоростью 1 (как в обычной игре); после проверки камера, вид и время — как были.
func start_perf_test(frame_limit := 0) -> void:
	if perf != null:
		return
	if fast_forward != null and fast_forward.running():
		cancel_fast_forward()
	close_overlays()
	_perf_restore = {
		"view3d": view3d != null,
		"yaw": view3d.yaw if view3d != null else 0.0,
		"position": camera.position,
		"zoom": camera.zoom,
		"paused": time.paused,
		"speed": time.speed_index,
	}
	set_view_3d(true, false)
	perf = PerfTest.new()
	perf.frame_limit = frame_limit
	perf.setup(_perf_points())
	if not _shot_mode:
		time.paused = false
		time.set_speed_index(0)
	_perf_last_us = 0
	_show_perf_banner()
	_apply_perf_pose()


## Маршрут: вся суша у середины карты издалека, берег под углом, берег вблизи, облёт самого большого поселения.
func _perf_points() -> Dictionary:
	var size := Vector2(world.map.width, world.map.height)
	var coast := Vector2(_coast_near_center())
	var river := Vector2(_focus_cell("river"))
	if river.x < 0:
		river = coast
	var c = _largest_settled()
	if c == null:
		c = people_layer.largest()
	var home: Vector2 = Vector2(c.cell) if c != null else coast
	return {
		"far": [size * Vector2(0.35, 0.5), size * Vector2(0.65, 0.45)],
		"region": [river - Vector2(14, 4), river + Vector2(14, 4)],
		"close": [coast - Vector2(5, 0), coast + Vector2(5, 2)],
		"settlement": [home, home],
	}


## Кадр проверки: записать прошлый кадр, поставить камеру по маршруту; маршрут кончился — итог.
func _step_perf() -> void:
	var now := Time.get_ticks_usec()
	if _perf_last_us > 0:
		perf.record(
			(now - _perf_last_us) / 1000.0,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			OS.get_static_memory_usage(),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)
		)
	_perf_last_us = now
	if not perf.running():
		_finish_perf()
		return
	_apply_perf_pose()


func _apply_perf_pose() -> void:
	var p := perf.pose()
	var z := view3d.zoom_for_distance(p["distance"])
	camera.zoom = Vector2(z, z)
	camera.position = ((p["cell"] as Vector2) + Vector2(0.5, 0.5)) * CELL_PX
	view3d.yaw = p["yaw"]
	_perf_label.text = (
		"Проверка производительности · %s · %d с из %d · Esc — прервать"
		% [p["name"], int(perf.elapsed()), roundi(perf.total_seconds())]
	)


func _show_perf_banner() -> void:
	if _perf_banner == null:
		_perf_banner = PanelContainer.new()
		_perf_banner.theme = PerfResultWindow.THEME
		_perf_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 12)
		_perf_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_perf_label = Label.new()
		_perf_label.theme_type_variation = "FactKey"
		_perf_banner.add_child(_perf_label)
		overlay_layer.add_child(_perf_banner)
	_perf_banner.visible = true


## Конец проверки: вернуть вид, камеру и время; не прервана — отчёт в файл и окно итога.
func _finish_perf(cancelled := false) -> void:
	var p := perf
	perf = null
	_perf_banner.visible = false
	if not _perf_restore["view3d"]:
		set_view_3d(false, false)
	elif view3d != null:
		view3d.yaw = _perf_restore["yaw"]
	camera.position = _perf_restore["position"]
	camera.zoom = _perf_restore["zoom"]
	if not _shot_mode:
		time.paused = _perf_restore["paused"]
		time.set_speed_index(_perf_restore["speed"])
	if cancelled:
		hud.show_notice("Проверка производительности прервана")
		perf_finished.emit()
		return
	var res := p.result()
	var info := _perf_info()
	var text := p.report_text(res, info)
	var path := p.save(text)
	print(text)
	if perf_window == null:
		perf_window = PerfResultWindow.new()
		perf_window.closed.connect(func(): perf_window.visible = false)
		overlay_center.add_child(perf_window)
	perf_window.show_result(res, info, text, path)
	perf_window.visible = true
	perf_finished.emit()


## Сведения о машине и мире для отчёта: [ключ, значение].
func _perf_info() -> Array:
	var s = Settings.current()
	var q: Dictionary = s.quality_values()
	var types := {
		RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: "встроенная",
		RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: "отдельная",
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU: "виртуальная",
		RenderingDevice.DEVICE_TYPE_CPU: "программная",
	}
	var win := get_window().size
	return [
		[
			"Видеокарта",
			(
				"%s (%s, %s)"
				% [
					RenderingServer.get_video_adapter_name(),
					RenderingServer.get_video_adapter_vendor(),
					types.get(RenderingServer.get_video_adapter_type(), "тип не известен"),
				]
			)
		],
		[
			"Отрисовка",
			(
				"%s, API %s"
				% [RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_api_version()]
			)
		],
		[
			"Графика",
			(
				"«%s», масштаб рендера %d %%%s"
				% [
					q["name"],
					roundi(float(q["render_scale"]) * 100.0),
					" (FSR)" if float(q["render_scale"]) < 1.0 else ""
				]
			)
		],
		["Окно", "%d×%d%s" % [win.x, win.y, ", полный экран" if s.fullscreen else ""]],
		["Процессор", "%s, потоков %d" % [OS.get_processor_name(), OS.get_processor_count()]],
		["Система", "%s %s" % [OS.get_name(), OS.get_version()]],
		["Версия игры", _game_version()],
		["Godot", str(Engine.get_version_info().get("string", ""))],
		[
			"Мир",
			(
				"seed %d, %d×%d, %s"
				% [world.params.seed_value, world.map.width, world.map.height, world.calendar.date_string()]
			)
		],
	]


static func _game_version() -> String:
	var v := str(ProjectSettings.get_setting("application/config/version", ""))
	return v if v != "" else "—"

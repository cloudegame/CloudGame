extends Node
## Точка входа игры. Без аргументов открывается главное меню (#187): «Новый мир» → карта мира с выбранными
## seed, числом континентов и размером. С любыми аргументами мира (--seed, --screenshot, …) карта мира
## открывается сразу, как раньше. Меню в режиме скриншотов:
##   godot --path . -- --menu --screenshot=res://shots/menu.png [--view=new|load|settings|keys]
## Прототип деревни (рынок, сон, вселение) скрыт и запускается только аргументом --prototype:
##   godot --path . -- --prototype
## Лаборатория природы художника (scenes/art_lab.tscn):
##   godot --path . -- --art-lab
## Звуковая лаборатория (scenes/sound_lab.tscn): фоны природы, время суток, погода, шины;
## вторая страница (Tab) — звуки поселений по эпохе и размеру, звуки интерфейса:
##   godot --path . -- --sound-lab [--view=settlements]
## Витрина деталей поселения (scenes/settlement_showcase.tscn):
##   godot --path . -- --showcase
## Витрина графики первых эпох (scenes/early_showcase.tscn): стоянки племени, люди в шкурах, первые земледельцы:
##   godot --path . -- --early [--view=overview|forest|river|steppe|farmers|people|details|fire] [--night]
## Витрина государства вблизи (scenes/state_showcase.tscn): столица за частоколом, дом правителя, капище, знамя, тотем:
##   godot --path . -- --state-showcase [--view=overview|capital|chiefdom|close|shrine|catalog] [--night]
## Лаборатория карты мира художника (scenes/map_lab.tscn): природная и политическая карта, переход к местности:
##   godot --path . -- --map-lab
## Лаборатория интерфейса художника (scenes/ui_lab.tscn): карточки, панели, иконки, гербы на фиктивных данных:
##   godot --path . -- --ui-lab [--view=overview|state|settlement|nature|icons|arms]
##
## Режим скриншотов (см. CLAUDE.md), аргументы после «--»:
##   карта мира:  --screenshot=res://shots/world.png --seed=1 [--continents=4] [--days=40] [--zoom=4] [--center=X,Y]
##                (--center — клетка карты; без него при --zoom камера встаёт на берег возле центра)
##   3D-карта:    --screenshot=res://shots/w3d.png --seed=1 --view3d --scale=map|far|region [--focus=river] [--measure]
##   прототип:    --prototype --screenshot=res://shots/day.png --ticks=60 --seed=1 [--possess]
##   лаборатория: --art-lab --screenshot=res://shots/art_lab.png [--view=water] [--zoom=3] [--center=X,Y]
##   карта (лаб.): --map-lab --screenshot=res://shots/map_world.png [--seed=1] [--zoom=0.2] [--center=X,Y]
##                 [--view=world|mid|political|political_mid|transition|close]
##   звук:        --sound-lab --screenshot=res://shots/sound_lab.png [--biome=swamp] [--hour=22] [--weather=rain]
##                [--view=settlements] [--era=clan|tribe|farmers|copper] [--pop=150] [--zoom=6] [--jobs=herders]
##   первые эпохи: --early --screenshot=res://shots/early.png [--view=forest] [--night] [--zoom=3] [--center=X,Y]
##   государство: --state-showcase --screenshot=res://shots/state.png [--view=capital] [--night] [--zoom=3]
##   витрина:     --showcase --screenshot=res://shots/showcase.png [--view=yard] [--night] [--zoom=3] [--center=X,Y]

const WorldView = preload("res://scripts/view/world_view.gd")
const MainMenu = preload("res://scripts/view/ui/main_menu.gd")
const Settings = preload("res://scripts/view/settings.gd")
const PerfTest = preload("res://scripts/view/perf_test.gd")
const SaveSlots = preload("res://scripts/view/save_slots.gd")
const UserDirMigration = preload("res://scripts/view/user_dir_migration.gd")
const PROTOTYPE_SCENE := "res://scenes/prototype.tscn"
const ART_LAB_SCENE := "res://scenes/art_lab.tscn"
const SHOWCASE_SCENE := "res://scenes/settlement_showcase.tscn"
const EARLY_SCENE := "res://scenes/early_showcase.tscn"
const STATE_SCENE := "res://scenes/state_showcase.tscn"
const MAP_LAB_SCENE := "res://scenes/map_lab.tscn"
const UI_LAB_SCENE := "res://scenes/ui_lab.tscn"
const SOUND_LAB_SCENE := "res://scenes/sound_lab.tscn"
const MenuFilm = preload("res://scripts/view/menu_film.gd")
const MENU_SHOT_SEED := "123456"  # seed в поле на кадре меню: кадр не зависит от случайности
## Фон меню на кадре CI (#226): мир фильма с этим seed, проживший столько дней (есть поселения и государство).
const MENU_SHOT_FILM_SEED := 4
const MENU_SHOT_FILM_DAYS := 360 * 200
const MENU_SHOT_SETTLE_FRAMES := 8  # кадров до снимка меню и после него (до выхода)

var menu_layer: CanvasLayer
var menu: MainMenu
var film: MenuFilm  # живой фон меню (#226): фильм о развитии мира из симуляции
var view: WorldView  # открытая карта мира (из меню или загрузки)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	_apply_settings(args)
	# Лаборатория природы художника: отдельная сцена, переходим в неё целиком.
	if "--art-lab" in args:
		get_tree().change_scene_to_file.call_deferred(ART_LAB_SCENE)
		return
	# Витрина деталей поселения художника: тоже отдельная сцена.
	if "--showcase" in args:
		get_tree().change_scene_to_file.call_deferred(SHOWCASE_SCENE)
		return
	# Витрина первых эпох художника.
	if "--early" in args:
		get_tree().change_scene_to_file.call_deferred(EARLY_SCENE)
		return
	# Витрина государства вблизи (этап H).
	if "--state-showcase" in args:
		get_tree().change_scene_to_file.call_deferred(STATE_SCENE)
		return
	# Лаборатория карты мира художника.
	if "--map-lab" in args:
		get_tree().change_scene_to_file.call_deferred(MAP_LAB_SCENE)
		return
	# Лаборатория интерфейса художника.
	if "--ui-lab" in args:
		get_tree().change_scene_to_file.call_deferred(UI_LAB_SCENE)
		return
	# Звуковая лаборатория звукорежиссёра: отдельная сцена.
	if "--sound-lab" in args:
		get_tree().change_scene_to_file.call_deferred(SOUND_LAB_SCENE)
		return
	if "--prototype" in args:
		add_child(load(PROTOTYPE_SCENE).instantiate())
	elif args.is_empty() or "--menu" in args:
		_show_menu(args)
	else:
		_open_view(WorldView.new())


## Настройки игрока (#189): громкость и качество графики (#216) — всегда, размер окна и полный экран — кроме
## кадров (их размер постоянный).
func _apply_settings(args: PackedStringArray) -> void:
	# Игра переименована (#232): сохранения и настройки — из старой папки, до первого чтения настроек.
	UserDirMigration.run()
	var s = Settings.current()
	var shot := false
	for arg in args:
		if arg.begins_with("--screenshot="):
			shot = true
		elif arg.begins_with("--quality="):
			# Качество для кадра (#233): в файл настроек не пишется.
			s.quality = int(Settings.QUALITY_ARGS.get(arg.get_slice("=", 1), s.quality))
			s.quality_unset = false
	# Первый запуск (#233): качество по видеокарте (встроенная — «Низкое»). Кадры от машины не зависят.
	if not shot and s.auto_quality():
		print("Качество графики выбрано автоматически: %s (%s)" % [s.quality_values()["name"], s.quality_auto])
		s.save_to()
	s.apply_audio()
	s.apply_graphics(get_viewport())
	if not shot:
		s.apply_display(get_window())


## Главное меню на своём слое экрана. В режиме скриншота (--screenshot=) снимает кадр и закрывает игру.
func _show_menu(args: PackedStringArray) -> void:
	var shot_mode := false
	for arg in args:
		shot_mode = shot_mode or arg.begins_with("--screenshot=")
	film = MenuFilm.new(MENU_SHOT_FILM_SEED if shot_mode else -1)
	film.autostart = not shot_mode
	add_child(film)
	if shot_mode:
		film.prepare_now(MENU_SHOT_FILM_DAYS)
	menu_layer = CanvasLayer.new()
	add_child(menu_layer)
	menu = MainMenu.new()
	menu.instant = shot_mode  # кадр: без растворений
	menu.film = film
	film.shot_changed.connect(menu.show_shot)
	menu_layer.add_child(menu)
	if shot_mode:
		menu.show_shot(film.shot)
	menu.new_world.connect(_start_world)
	menu.quit_requested.connect(get_tree().quit)
	menu.load_world.connect(_load_world)
	menu.perf_test_requested.connect(_start_world.bind({"seed": PerfTest.SEED}, true))
	var shot_path := ""
	var view := "main"
	for arg in args:
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
	if shot_path != "":
		menu.seed_edit.text = MENU_SHOT_SEED
		menu.show_page(view)
		menu.render_preview_now()
		_menu_screenshot(shot_path)


## Кадр меню для CI. Перед снимком и после него — несколько кадров: Forward+ досоздаёт конвейеры шейдеров
## 3D-фона в фоновых потоках, и выход посреди этой работы может подвесить игру.
func _menu_screenshot(path: String) -> void:
	for i in MENU_SHOT_SETTLE_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот меню: %s (%s)" % [abs_path, error_string(err)])
	_close_menu()
	for i in MENU_SHOT_SETTLE_FRAMES:
		await get_tree().process_frame
	get_tree().quit()


## «Создать мир»: дать меню дорисовать «Создаём мир…», затем убрать его и открыть карту нового мира.
## perf — сразу проверка производительности (#233): мир проживает PerfTest.WORLD_DAYS дней и пролёт начинается.
func _start_world(params: Dictionary, perf := false) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	_close_menu()
	var v := WorldView.new()
	v.start_params = params
	v.perf_on_start = perf
	_open_view(v)


## Загрузить сохранение (из меню, из списка в игре или F9) и открыть карту загруженного мира.
## Не вышло — причина в меню или сообщением на карте, текущий мир остаётся.
func _load_world(path: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw  # дорисовать «Загружаем мир…»
	var res := SaveSlots.load_world(path)
	if res.has("error"):
		if menu != null:
			menu.show_load_error(res["error"])
		elif view != null:
			view.show_load_error(res["error"])
		return
	_close_menu()
	if view != null:
		view.queue_free()
		view = null
	var v := WorldView.new()
	v.start_world = res["world"]
	_open_view(v)


## «В меню»: закрыть карту мира и показать главное меню.
func _back_to_menu() -> void:
	if view != null:
		view.queue_free()
		view = null
	_show_menu(PackedStringArray())


func _open_view(v: WorldView) -> void:
	view = v
	v.load_requested.connect(_load_world)
	v.menu_requested.connect(_back_to_menu)
	add_child(v)


func _close_menu() -> void:
	if menu_layer != null:
		menu_layer.queue_free()
	menu_layer = null
	menu = null
	if film != null:
		film.queue_free()
	film = null

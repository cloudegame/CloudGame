extends Node3D
## Точка входа лаборатории 3D-стиля. Аргументы (после «--»):
##   --view=region|region_far|settlement|settlement_low   что показать (по умолчанию region)
##   --seed=N                                             seed рельефа
##   --screenshot=путь.png                                снять кадр и выйти
##   --measure                                            замер кадров и памяти в лог
##   --light=day|morning|evening|night                    время суток (#220; по умолчанию: регион — день, поселение — вечер)
##   --cam=x,y,z --look=x,y,z                             своя камера
##   --view=life|life_fire|life_meadow|life_crowd [--crowd=N]  жизнь у поселения (#223): люди, звери, птицы
## Кусок настоящего мира в трёх масштабах с переходами (#181):
##   --3d-probe [--world=res://data/region_seed5.json] [--scale=map|zoom|region|dive|settlement | --t=0…2]
##   без --screenshot — свободный просмотр: колёсико мыши (или 1, 2, 3) — масштаб.
## Живой фон главного меню (#225): --menu-flight [--flight=секунды] [--light=evening|day]
## Модульные постройки (#236): --view=kit | kit_1…kit_6 | kit_natures | kit_wealth | kit_ages | kit_cultures | kit_trades | kit_shrines

const Region := preload("res://scripts/region.gd")
const Settlement := preload("res://scripts/settlement.gd")
const Lighting := preload("res://scripts/lighting.gd")
const ProbeWorld := preload("res://scripts/probe_world.gd")
const MenuFlight := preload("res://scripts/menu_flight.gd")
const Life := preload("res://scripts/life.gd")
const KitShowcase := preload("res://scripts/kit_showcase.gd")
const PROBE_WORLD := "res://data/region_seed5.json"
## Масштабы --3d-probe → значение t (см. probe_world.gd).
const PROBE_SCALES := {"map": 0.0, "zoom": 0.5, "region": 1.0, "dive": 1.66, "settlement": 2.0}

const WARMUP_FRAMES := 4  # кадры до снимка: тени и SSAO успевают обновиться (текстуры готовы сразу)
const MEASURE_FRAMES := 5

## Камеры: позиция, точка взгляда, угол обзора.
const CAMERAS := {
	"region": [Vector3(128, 128, 292), Vector3(128, 4, 150), 42.0],
	"region_far": [Vector3(128, 250, 300), Vector3(128, 0, 118), 45.0],
	"region_top": [Vector3(128, 400, 128.1), Vector3(128, 0, 128), 40.0],
	"settlement": [Vector3(-21, 15, 25), Vector3(1, 0, -2), 50.0],
	"settlement_low": [Vector3(-14, 5.0, 16), Vector3(2, 2.0, -2), 55.0],
	# жизнь вокруг поселения (#223): поляна с оленями, люди у костра, лес со стаями птиц
	"life": [Vector3(-40, 7.5, 34), Vector3(-6, 2.0, 0), 50.0],
	"life_fire": [Vector3(-7.5, 3.2, 5.0), Vector3(0.0, 0.6, -0.5), 46.0],
	"life_meadow": [Vector3(-42, 5.0, 33), Vector3(-29, 0.5, 20), 46.0],
	"life_crowd": [Vector3(-30, 18, 30), Vector3(0, 0, -2), 55.0],
}

var args := {}
var scene_root: Node3D
var camera: Camera3D


func _ready() -> void:
	args = _parse_args()
	var view: String = args.get("view", "region")
	var seed_value := int(args.get("seed", "1"))
	var t0 := Time.get_ticks_msec()
	if view.begins_with("kit"):
		_start_kit(view, seed_value)
		return
	if args.has("3d-probe"):
		_start_probe(seed_value)
		return
	if args.has("menu-flight"):
		_start_menu_flight()
		return
	if view.begins_with("settlement") or view.begins_with("life"):
		scene_root = Settlement.new()
		var light := Lighting.preset(args.get("light", ""), Lighting.EVENING)
		scene_root.night = light == Lighting.NIGHT
		scene_root.placeholder_people = not view.begins_with("life")
		add_child(scene_root)
		scene_root.build(seed_value)
		Lighting.setup(self, light, 90.0, 0.4, 1.0)
		if view.begins_with("life"):
			var life := Life.new()
			life.fixed_step = args.has("screenshot")
			add_child(life)
			life.setup(scene_root, seed_value, int(args.get("crowd", "0")))
			scene_root.stats.merge(life.stats)
	else:
		scene_root = Region.new()
		add_child(scene_root)
		scene_root.build(seed_value, args.get("world", ""))
		Lighting.setup(self, Lighting.preset(args.get("light", ""), Lighting.DAY), 420.0, 1.0, 4.0)
	print("probe3d: view=%s seed=%d build=%d ms %s" % [view, seed_value, Time.get_ticks_msec() - t0, str(scene_root.stats)])
	camera = Camera3D.new()
	var cam: Array = CAMERAS.get(view, CAMERAS["region"])
	camera.fov = cam[2]
	camera.near = 0.2 if view.begins_with("settlement") or view.begins_with("life") else 1.0
	camera.far = 3000.0
	add_child(camera)
	camera.position = _vec_arg("cam", cam[0])
	camera.look_at(_vec_arg("look", cam[1]), Vector3.UP)
	camera.make_current()
	if args.has("screenshot"):
		_shoot.call_deferred(args["screenshot"])


func _start_probe(seed_value: int) -> void:
	var probe := ProbeWorld.new()
	scene_root = probe
	add_child(probe)
	var t := float(args.get("t", PROBE_SCALES.get(args.get("scale", "region"), 1.0)))
	var shooting := args.has("screenshot")
	probe.interactive = not shooting
	probe.build(seed_value, args.get("world", PROBE_WORLD), t, not shooting)
	camera = probe.camera
	print("probe3d: 3d-probe t=%.2f %s" % [t, str(probe.stats)])
	if shooting:
		_shoot.call_deferred(args["screenshot"])


func _start_kit(view: String, seed_value: int) -> void:
	var show := KitShowcase.new()
	scene_root = show
	var light := Lighting.preset(args.get("light", ""), Lighting.EVENING if view.substr(4).is_valid_int() else Lighting.DAY)
	show.night = light == Lighting.NIGHT
	add_child(show)
	show.build(view, seed_value)
	Lighting.setup(self, light, 260.0 if view == "kit" else 120.0, 0.4, 1.0)
	print("probe3d: view=%s %s" % [view, str(show.stats)])
	camera = Camera3D.new()
	var cam: Array = show.cameras.get(view, show.cameras.values()[0])
	camera.fov = cam[2]
	camera.near = 0.3
	camera.far = 3000.0
	add_child(camera)
	camera.position = _vec_arg("cam", cam[0])
	camera.look_at(_vec_arg("look", cam[1]), Vector3.UP)
	camera.make_current()
	if args.has("screenshot"):
		_shoot.call_deferred(args["screenshot"])


func _start_menu_flight() -> void:
	var flight := MenuFlight.new()
	scene_root = flight
	add_child(flight)
	var shooting := args.has("screenshot")
	flight.build(
		args.get("world", PROBE_WORLD), args.get("light", "evening"), float(args.get("flight", "0")), not shooting
	)
	camera = flight.camera
	if shooting:
		_shoot.call_deferred(args["screenshot"])


func _shoot(path: String) -> void:
	for i in WARMUP_FRAMES:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_path := (
		ProjectSettings.globalize_path(path) if path.begins_with("res://") or path.begins_with("user://") else path
	)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := img.save_png(abs_path)
	print("probe3d: кадр %s (%s)" % [abs_path, error_string(err)])
	if args.has("measure"):
		await _measure()
	get_tree().quit()


func _measure() -> void:
	var t0 := Time.get_ticks_usec()
	for i in MEASURE_FRAMES:
		await RenderingServer.frame_post_draw
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / MEASURE_FRAMES
	var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var draws := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var vmem := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	var mem := OS.get_static_memory_usage() / 1048576.0
	print(
		(
			"probe3d: замер: кадр %.1f мс (%s), треугольников %d, вызовов отрисовки %d, видеопамять %.0f МБ, память %.0f МБ"
			% [ms, RenderingServer.get_video_adapter_name(), prims, draws, vmem, mem]
		)
	)


## --cam=x,y,z / --look=x,y,z — своя точка съёмки (для проверки деталей).
func _vec_arg(key: String, fallback: Vector3) -> Vector3:
	if not args.has(key):
		return fallback
	var p: PackedStringArray = str(args[key]).split(",")
	return Vector3(float(p[0]), float(p[1]), float(p[2])) if p.size() == 3 else fallback


func _parse_args() -> Dictionary:
	var out := {}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1] if kv.size() > 1 else "true"
	return out

extends Node3D
## Живой фон главного меню (#225): медленный облёт куска мира на вечернем свете — без подписей и рамок.
## Камера идёт по большому кругу над морем и сушей и смотрит чуть вперёд по ходу, на сушу;
## один круг — FLIGHT_PERIOD секунд, так что движение едва заметно (как дыхание, а не «полёт»).
## Запуск: godot --path probe3d -- --menu-flight [--flight=секунды] [--light=evening|day] [--screenshot=…]

const Region := preload("res://scripts/region.gd")
const Lighting := preload("res://scripts/lighting.gd")

const FLIGHT_PERIOD := 720.0  # секунд на полный круг (12 минут)
const ORBIT_CENTER := Vector3(128.0, 0.0, 128.0)
const ORBIT_RADIUS := 150.0  # круг над прибрежным морем: суша всегда впереди
const ORBIT_HEIGHT := 46.0  # высота над морем
const HEIGHT_SWING := 9.0  # камера плавно поднимается и опускается
const LOOK_AHEAD := 0.55  # радиан вперёд по кругу — туда смотрит камера (не в центр, чтобы был горизонт)
const LOOK_RADIUS := 70.0  # точка взгляда ближе к центру суши
const LOOK_HEIGHT := 18.0
const START_ANGLE := 2.1  # с какого места круга начинается полёт (подобрано по кадру: горы и залив)
const FOV := 48.0
## Вечерняя дымка гуще, чем в пробе: даль растворяется, текст меню читается на небе.
const FOG_DENSITY_EVENING := 0.0026
const FOG_DENSITY_DAY := 0.0017

var region: Region
var camera: Camera3D
var flight_time := 0.0
var animate := true


func build(world_path: String, light: String, start_time: float, animated: bool) -> void:
	region = Region.new()
	add_child(region)
	region.build(1, world_path)
	for n in region.label_nodes:
		n.visible = false  # фон меню — без плашек и подписей
	var evening := light != "day"
	var sun_preset: Dictionary = Lighting.EVENING if evening else Lighting.DAY
	Lighting.setup(self, sun_preset, 420.0, 1.0, 4.0)
	for child in get_children():
		if child is WorldEnvironment:
			child.environment.fog_density = FOG_DENSITY_EVENING if evening else FOG_DENSITY_DAY
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 1.0
	camera.far = 3000.0
	add_child(camera)
	camera.make_current()
	flight_time = start_time
	animate = animated
	_place_camera()


func _process(delta: float) -> void:
	if not animate:
		return
	flight_time += delta
	_place_camera()


## Камера в момент flight_time: позиция на круге и точка взгляда впереди по ходу.
func _place_camera() -> void:
	var a := START_ANGLE + flight_time / FLIGHT_PERIOD * TAU
	var h := ORBIT_HEIGHT + sin(a * 2.0) * HEIGHT_SWING
	var pos := ORBIT_CENTER + Vector3(cos(a), 0.0, sin(a)) * ORBIT_RADIUS + Vector3(0.0, h, 0.0)
	var la := a + LOOK_AHEAD
	var look := ORBIT_CENTER + Vector3(cos(la), 0.0, sin(la)) * LOOK_RADIUS + Vector3(0.0, LOOK_HEIGHT, 0.0)
	camera.position = pos
	camera.look_at(look, Vector3.UP)

extends Node
## Живой фон главного меню (#226, решение владельца 25.12): «фильм» о развитии мира из нашей симуляции.
## При открытии меню в потоке создаётся малый мир (seed из списка красивых), он живёт на высокой скорости,
## а камера 3D-карты (World3DView) сама выбирает, что показать (menu_film_director.gd): основание поселения,
## первое государство, новую эпоху; если нового нет — самое большое поселение, столицу, стоянку, природу.
## Между местами — затемнение (как склейка в кино), в кадре — медленный облёт и наезд. Подпись места и события
## отдаёт сигналом shot_changed — её рисует меню.
## Затемнение мира под текстом меню, виньетка и приглушённый цвет — menu_film.gdshader поверх 3D.
## Только отображение: мир меню живёт сам и после меню выбрасывается.

## Новый кадр на экране: shot — {title, sub, event, kind, cell}, world — мир фильма (год, seed).
signal shot_changed(shot: Dictionary)

enum Phase { LOADING, FADE_OUT, WAIT, FADE_IN, SHOW }

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const World3DView = preload("res://scripts/view/world3d/world3d_view.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const Director = preload("res://scripts/view/menu_film_director.gd")
const Settings = preload("res://scripts/view/settings.gd")
const Setup = preload("res://scripts/view/ui/new_world_setup.gd")
const SHADER := preload("res://assets/shaders/menu_film.gdshader")

## Миры, в которых рано появляются поселения и государства (малый мир 256×128): фильм не скучает.
const SEEDS := [4, 7, 9, 10, 14, 15]
const SIZE_INDEX := 0  # малый мир: создаётся за секунду, живёт быстро
const CELL_PX := 8.0  # как у карты мира (world_view.gd)
const RIVER_SEED_SALT := 7919  # как у карты мира: тот же рисунок рек
const PRELUDE_DAYS := 360 * 60  # сколько дней мир проживает в потоке до первого кадра
## Скорость истории (дней за секунду): пока людей нет в поселениях — быстрее, потом — медленнее, чтобы
## видеть рост. На слабой машине история идёт медленнее: на шаги мира — не больше SIM_BUDGET_MS кадра.
const PACE_CAMPS := 1800.0
const PACE_SETTLED := 900.0
const SIM_BUDGET_MS := 5.0
## Кадр: длительность, наименьшая длительность (свежее событие прерывает кадр не раньше), облёт, наезд.
const SHOT_SECONDS := 14.0
const MIN_SHOT_SECONDS := 6.0
const ORBIT_SPEED := 0.035  # радиан в секунду
const DOLLY_FROM := 1.18  # расстояние в начале кадра — доля расстояния кадра
const DOLLY_TO := 0.92
const START_YAW := 0.6
const SUBJECT_SHIFT := 0.3  # место кадра правее середины экрана (слева — текст меню): доля расстояния камеры
const PITCH := 30.0  # наклон камеры (градусы от горизонта): ниже, чем у карты, — видно даль, как в кино
## Склейка: затемнение, ожидание кусков рельефа (не дольше WAIT_MAX), проявление.
const FADE_OUT := 0.9
const FADE_IN := 1.4
const WAIT_MAX := 2.5
## Свет: тёплый вечер (час цикла дня 3D-карты), медленно качается между HOUR_FROM и HOUR_TO.
const HOUR_FROM := 17.2
const HOUR_TO := 18.6
const HOUR_PERIOD := 240.0
## Затемнение под текстом меню (docs/ui-style.md): сторона, сила, ширина.
const SHADE_SIDE := Vector2(1.0, 0.0)
const SHADE_STRENGTH := 0.7
const SHADE_WIDTH := 0.66

var seed_value := 0
var world  # GameWorld фильма
var view: World3DView
var director := Director.new()
var shot := {}
var phase := Phase.LOADING
var curtain := 1.0  # 1 — экран тёмный (склейка), 0 — мир виден
var shot_time := 0.0
var time := 0.0
var animate := true  # false — кадр меню для CI: мир не идёт, камера не движется
var autostart := true  # false — мир создаст prepare_now (кадр CI), а не поток при входе в дерево
var _task := -1
var _gen: Dictionary = {}  # результат потока: {world}
var _carry := 0.0
var _phase_time := 0.0
var _cam := FilmCamera.new()
var _overlay: ColorRect
var _overlay_mat: ShaderMaterial
var _layer: CanvasLayer
var _state_layer: StateLayer


## Камера фильма вместо CameraController карты: World3DView берёт у неё точку взгляда и масштаб.
class FilmCamera:
	extends RefCounted
	var position := Vector2.ZERO
	var zoom := Vector2.ONE
	var fly_target = null

	func fly_step(_delta: float) -> bool:
		return true

	func _clamp_position() -> void:
		pass


func _init(p_seed := -1) -> void:
	seed_value = p_seed


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 0  # под меню (слой 1)
	add_child(_layer)
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_mat = ShaderMaterial.new()
	_overlay_mat.shader = SHADER
	_overlay_mat.set_shader_parameter("shade_side", SHADE_SIDE)
	_overlay_mat.set_shader_parameter("shade_strength", SHADE_STRENGTH)
	_overlay_mat.set_shader_parameter("shade_width", SHADE_WIDTH)
	_overlay.material = _overlay_mat
	_layer.add_child(_overlay)
	_apply_curtain()
	if autostart and world == null and _task < 0:
		start()


## Начать: мир создаётся в потоке (меню тем временем уже на экране, на тёмном фоне).
func start() -> void:
	if seed_value < 0:
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		seed_value = SEEDS[rng.randi() % SEEDS.size()]
	_task = WorkerThreadPool.add_task(_generate.bind(seed_value, PRELUDE_DAYS))


## Для кадра CI: мир создаётся сразу и проживает days дней, кадр готов без склеек и движения.
func prepare_now(days: int) -> void:
	animate = false
	_gen = _make_world(seed_value if seed_value >= 0 else SEEDS[0], days)
	_open_view()
	director.scan(world)
	_begin_shot(director.next_shot(world))
	view.build_now()
	curtain = 0.0
	phase = Phase.SHOW
	_apply_curtain()
	shot_changed.emit(shot)


## Мир по seed: малый, проживший days дней. Поток не трогает ничего, кроме своего мира.
static func _make_world(p_seed: int, days: int) -> Dictionary:
	var params := Setup.params(p_seed, Setup.DEFAULT_CONTINENTS, SIZE_INDEX)
	var w = GameWorld.new(params)
	w.step_days(days)
	return {"world": w}


func _generate(p_seed: int, days: int) -> void:
	_gen = _make_world(p_seed, days)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Мир готов: данные карты, слой государств (для бумажной карты), 3D-карта.
func _open_view() -> void:
	world = _gen["world"]
	var rng := RandomNumberGenerator.new()
	rng.seed = world.params.seed_value * RIVER_SEED_SALT + 13
	var data := MapData.new()
	data.build(world, rng)
	_state_layer = StateLayer.new()
	_state_layer.setup(world, CELL_PX, data.height_texture())
	_state_layer.visible = false
	add_child(_state_layer)
	view = World3DView.new()
	view.controls = false  # стрелки в меню — выбор пунктов, а не камера
	view.pitch_override = PITCH
	view.setup(world, data, _state_layer, _cam, CELL_PX, Settings.current().view_distance())
	Settings.current().apply_3d(view.lighting)
	view.plates_layer.visible = false  # подписи — у меню, плашки поселений не нужны
	add_child(view)
	view.set_hour(HOUR_FROM)


func _process(delta: float) -> void:
	if phase == Phase.LOADING:
		if _task < 0 or not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_open_view()
		director.scan(world)
		_begin_shot(director.next_shot(world))
		phase = Phase.WAIT
		_phase_time = 0.0
	if view == null:
		return
	if not animate:
		return  # кадр CI уже построен (prepare_now)
	time += delta
	_step_world(delta)
	_direct(delta)
	view.set_hour(lerpf(HOUR_FROM, HOUR_TO, 0.5 - 0.5 * cos(time / HOUR_PERIOD * TAU)))
	view.update(delta)
	_apply_curtain()


## Мир идёт сам: pace дней за секунду, но не дольше SIM_BUDGET_MS за кадр (недоделанное не копится).
func _step_world(delta: float) -> void:
	var pace := PACE_SETTLED if not world.people.alive_settlements().is_empty() else PACE_CAMPS
	var want := pace * delta + _carry
	var days := int(want)
	_carry = minf(want - days, 1.0)
	var t0 := Time.get_ticks_usec()
	for i in days:
		world.step_day()
		if Time.get_ticks_usec() - t0 > SIM_BUDGET_MS * 1000.0:
			break


## Режиссура: кадр идёт SHOT_SECONDS (свежее важное событие прерывает его раньше), затем склейка к новому.
func _direct(delta: float) -> void:
	_phase_time += delta
	var fresh := director.scan(world)
	match phase:
		Phase.SHOW:
			shot_time += delta
			_move_camera(delta)
			if shot_time > SHOT_SECONDS or (fresh and shot_time > MIN_SHOT_SECONDS):
				phase = Phase.FADE_OUT
				_phase_time = 0.0
		Phase.FADE_OUT:
			shot_time += delta
			_move_camera(delta)
			curtain = clampf(_phase_time / FADE_OUT, 0.0, 1.0)
			if _phase_time >= FADE_OUT:
				var next := director.next_shot(world)
				if not next.is_empty():
					_begin_shot(next)
				phase = Phase.WAIT
				_phase_time = 0.0
		Phase.WAIT:
			curtain = 1.0
			if not view.pending() or _phase_time > WAIT_MAX:
				phase = Phase.FADE_IN
				_phase_time = 0.0
				shot_changed.emit(shot)
		Phase.FADE_IN:
			shot_time += delta
			_move_camera(delta)
			curtain = 1.0 - clampf(_phase_time / FADE_IN, 0.0, 1.0)
			if _phase_time >= FADE_IN:
				phase = Phase.SHOW
				_phase_time = 0.0


## Поставить камеру на новое место (за тёмным экраном).
func _begin_shot(s: Dictionary) -> void:
	if s.is_empty():
		var mid := Vector2i(world.map.width / 2, world.map.height / 2)
		s = {"key": "", "kind": "nature", "cell": mid, "title": "", "sub": "", "event": "", "distance": 300.0}
	shot = s
	shot_time = 0.0
	view.yaw = START_YAW + float(hash(s.get("key", ""))) / 2147483647.0 * PI
	_move_camera(0.0)
	view.update(0.0)


## Облёт и наезд: камера медленно поворачивается вокруг места и приближается к нему.
func _move_camera(delta: float) -> void:
	var cell: Vector2i = shot.get("cell", Vector2i.ZERO)
	var k := smoothstep(0.0, SHOT_SECONDS + FADE_OUT, shot_time)
	var d: float = float(shot.get("distance", 200.0)) * lerpf(DOLLY_FROM, DOLLY_TO, k)
	# точка взгляда — левее места на экране, чтобы место стояло справа от текста
	var right := Vector2(1, 0).rotated(-view.yaw)
	var shift_px := d * SUBJECT_SHIFT / Relief.CELL * CELL_PX
	_cam.position = (Vector2(cell) + Vector2(0.5, 0.5)) * CELL_PX - right * shift_px
	var z := view.zoom_for_distance(d)
	_cam.zoom = Vector2(z, z)
	view.yaw += ORBIT_SPEED * delta


func _apply_curtain() -> void:
	if _overlay_mat != null:
		_overlay_mat.set_shader_parameter("curtain", curtain)


## Год истории мира фильма (для подписи «200 лет истории»).
func years() -> int:
	return world.calendar.year() if world != null else 0

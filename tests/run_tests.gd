extends SceneTree
## Тесты симуляции без окна.
## Запуск: godot --headless -s res://tests/run_tests.gd
## Код выхода 0 — все тесты прошли, 1 — есть провалы.

const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const SimClock = preload("res://scripts/sim/sim_clock.gd")
const Market = preload("res://scripts/sim/market.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

var _checks := 0
var _failures := 0
var _current := ""


func _initialize() -> void:
	var tests := [
		"test_clock_day_length",
		"test_villagers_sleep_at_night",
		"test_possess_only_sleeping",
		"test_possessed_villager_not_moved_by_ai",
		"test_release_returns_control_to_ai",
		"test_determinism",
		"test_village_survives_30_days",
		"test_camera_screen_to_world",
		"test_camera_zoom_keeps_point_under_cursor",
	]
	for t in tests:
		_current = t
		call(t)
	print("Проверок: %d, провалов: %d" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("ПРОВАЛ [%s]: %s" % [_current, text])


func _run_until(world, day: int, hour: int) -> void:
	var guard := 0
	while not (world.clock.day() == day and world.clock.hour() == hour) and guard < 100000:
		world.tick()
		guard += 1


func test_clock_day_length() -> void:
	var world = World.new(1, 0)
	var start_day: int = world.clock.day()
	var start_hour: int = world.clock.hour()
	for i in SimClock.TICKS_PER_DAY:
		world.tick()
	_check(world.clock.day() == start_day + 1, "за TICKS_PER_DAY тиков должен пройти ровно один день")
	_check(world.clock.hour() == start_hour, "час после суток должен совпасть со стартовым")


func test_villagers_sleep_at_night() -> void:
	var world = World.new(42, 24)
	_run_until(world, 2, 2)
	var sleeping := 0
	for v in world.villagers:
		if v.state == Villager.State.SLEEPING:
			sleeping += 1
	_check(sleeping >= int(world.villagers.size() * 0.9), "в 2 часа ночи спят хотя бы 90%% жителей, спят: %d" % sleeping)


func test_possess_only_sleeping() -> void:
	var world = World.new(7, 24)
	_run_until(world, 2, 12)
	var awake = null
	for v in world.villagers:
		if v.state != Villager.State.SLEEPING:
			awake = v
			break
	_check(awake != null, "днём должен найтись неспящий житель")
	if awake != null:
		_check(not world.possess(awake.id), "в неспящего вселиться нельзя")
		_check(world.possessed_id == -1, "после неудачной попытки никто не захвачен")

	_run_until(world, 3, 2)
	var sleeper = _find_sleeper(world)
	_check(sleeper != null, "ночью должен найтись спящий житель")
	if sleeper != null:
		_check(world.possess(sleeper.id), "в спящего вселиться можно")
		_check(world.possessed_id == sleeper.id, "possessed_id указывает на захваченного")
		_check(sleeper.possessed, "у жителя стоит флаг possessed")


func test_possessed_villager_not_moved_by_ai() -> void:
	var world = World.new(3, 24)
	_run_until(world, 2, 3)
	var v = _find_sleeper(world)
	_check(v != null and world.possess(v.id), "вселение в спящего")
	if v == null:
		return
	var pos: Vector2 = v.position
	_run_until(world, 2, 12)  # наступил день, ИИ повёл бы его на работу
	_check(v.position == pos, "ИИ не должен двигать тело, которым управляет игрок")


func test_release_returns_control_to_ai() -> void:
	var world = World.new(5, 24)
	_run_until(world, 2, 3)
	var v = _find_sleeper(world)
	if v == null:
		_check(false, "не нашёлся спящий")
		return
	world.possess(v.id)
	_run_until(world, 2, 9)
	world.release()
	_check(not v.possessed and world.possessed_id == -1, "после release тело свободно")
	var pos: Vector2 = v.position
	for i in 12:
		world.tick()
	_check(v.position != pos, "после выхода игрока ИИ снова ведёт жителя (на работу)")


func test_determinism() -> void:
	var a = World.new(123, 24)
	var b = World.new(123, 24)
	for i in 600:
		a.tick()
		b.tick()
	_check(a.snapshot() == b.snapshot(), "одинаковый seed должен давать одинаковый мир")


func test_village_survives_30_days() -> void:
	var world = World.new(2026, 24)
	for i in SimClock.TICKS_PER_DAY * 30:
		world.tick()
	var starving := 0
	for v in world.villagers:
		if v.hunger >= 100.0:
			starving += 1
		_check(v.money >= 0.0, "деньги %s не уходят в минус" % v.name)
		_check(v.food >= 0 and v.wood >= 0, "запасы %s не отрицательные" % v.name)
	_check(starving <= int(world.villagers.size() * 0.2), "через 30 дней голодают не больше 20%% жителей, голодают: %d" % starving)
	for good in Market.GOODS:
		var p: float = world.market.prices[good]
		_check(p >= Market.MIN_PRICE and p <= Market.MAX_PRICE,"цена %s в допустимых пределах: %.2f" % [good, p])
		_check(world.market.stock[good] >= 0, "запас рынка %s не отрицательный" % good)
	_check(world.count_by_profession(Villager.Profession.FARMER) > 0, "в деревне остались фермеры")
	_check(world.count_by_profession(Villager.Profession.WOODCUTTER) > 0, "в деревне остались лесорубы")


func _find_sleeper(world) -> Variant:
	for v in world.villagers:
		if v.state == Villager.State.SLEEPING:
			return v
	return null


func test_camera_screen_to_world() -> void:
	var view := Vector2(1280, 720)
	var cam := Vector2(640, 360)
	_check(CameraController.screen_to_world_at(view * 0.5, cam, 1.0, view).is_equal_approx(cam), "центр экрана = позиция камеры")
	_check(CameraController.screen_to_world_at(Vector2.ZERO, cam, 1.0, view).is_equal_approx(Vector2.ZERO), "при масштабе 1 угол экрана = угол мира")
	_check(CameraController.screen_to_world_at(Vector2.ZERO, cam, 2.0, view).is_equal_approx(Vector2(320, 180)), "при масштабе 2 видна половина мира")
	_check(CameraController.screen_to_world_at(Vector2.ZERO, Vector2(100, 50), 0.5, view).is_equal_approx(Vector2(-1180, -670)), "сдвиг и отдаление учитываются")


func test_camera_zoom_keeps_point_under_cursor() -> void:
	var view := Vector2(1280, 720)
	var cursor := Vector2(200, 600)
	var cam := Vector2(500, 300)
	var before := CameraController.screen_to_world_at(cursor, cam, 1.0, view)
	for z in [0.5, 1.7, 3.0]:
		var new_cam := CameraController.zoom_about(cursor, cam, 1.0, z, view)
		var after := CameraController.screen_to_world_at(cursor, new_cam, z, view)
		_check(after.is_equal_approx(before), "точка под курсором остаётся на месте при масштабе %.1f" % z)

extends SceneTree
## Тесты симуляции без окна.
## Запуск: godot --headless -s res://tests/run_tests.gd
## Код выхода 0 — все тесты прошли, 1 — есть провалы.
##
## Каждый тест обязан в конце (и перед каждым ранним return) вызвать _done().
## Ошибка выполнения (вызов у null, неверный индекс) прерывает только функцию теста,
## и Godot не меняет код выхода. Поэтому тест, который не дошёл до _done(), считается проваленным.

const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const SimClock = preload("res://scripts/sim/sim_clock.gd")
const Market = preload("res://scripts/sim/market.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const Showcase = preload("res://scripts/view/settlement_showcase.gd")
const GameWorld = preload("res://scripts/sim/game_world.gd")
const WorldParams = preload("res://scripts/sim/world_params.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")
const TimeControl = preload("res://scripts/sim/time_control.gd")
const NamesTests = preload("res://tests/test_names.gd")

# Небольшой мир для быстрых тестов модели (стандартный размер проверяется отдельно).
const SMALL_WORLD := {"seed": 77, "width": 128, "height": 64, "chunk_size": 32}

var _checks := 0
var _failures := 0
var _current := ""
var _test_done := false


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
		"test_world_params_roundtrip",
		"test_world_map_chunks",
		"test_world_map_deterministic",
		"test_world_map_seed_changes_map",
		"test_world_map_has_land_and_sea",
		"test_calendar_month_and_year",
		"test_scheduler_periods",
		"test_scheduler_one_year",
		"test_scheduler_unsubscribe_during_call",
		"test_world_params_clamped",
		"test_time_control_speeds",
		"test_game_world_steps_days",
		"test_settlement_sprites_and_anchors",
		"test_names",
	]
	for t in tests:
		_current = t
		_test_done = false
		if not has_method(t):
			_fail("нет такой функции теста")
			continue
		call(t)
		if not _test_done:
			_fail("тест не дошёл до конца: ошибка выполнения (см. SCRIPT ERROR выше) или нет вызова _done()")
	print("Тестов: %d, проверок: %d, провалов: %d" % [tests.size(), _checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, text: String) -> void:
	_checks += 1
	if not condition:
		_fail(text)


func _fail(text: String) -> void:
	_failures += 1
	printerr("ПРОВАЛ [%s]: %s" % [_current, text])


## Тест дошёл до конца без ошибок выполнения.
func _done() -> void:
	_test_done = true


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
	_done()


func test_villagers_sleep_at_night() -> void:
	var world = World.new(42, 24)
	_run_until(world, 2, 2)
	var sleeping := 0
	for v in world.villagers:
		if v.state == Villager.State.SLEEPING:
			sleeping += 1
	_check(sleeping >= int(world.villagers.size() * 0.9), "в 2 часа ночи спят хотя бы 90%% жителей, спят: %d" % sleeping)
	_done()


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
	_done()


func test_possessed_villager_not_moved_by_ai() -> void:
	var world = World.new(3, 24)
	_run_until(world, 2, 3)
	var v = _find_sleeper(world)
	_check(v != null and world.possess(v.id), "вселение в спящего")
	if v == null:
		_done()
		return
	var pos: Vector2 = v.position
	_run_until(world, 2, 12)  # наступил день, ИИ повёл бы его на работу
	_check(v.position == pos, "ИИ не должен двигать тело, которым управляет игрок")
	_done()


func test_release_returns_control_to_ai() -> void:
	var world = World.new(5, 24)
	_run_until(world, 2, 3)
	var v = _find_sleeper(world)
	if v == null:
		_check(false, "не нашёлся спящий")
		_done()
		return
	world.possess(v.id)
	_run_until(world, 2, 9)
	world.release()
	_check(not v.possessed and world.possessed_id == -1, "после release тело свободно")
	var pos: Vector2 = v.position
	for i in 12:
		world.tick()
	_check(v.position != pos, "после выхода игрока ИИ снова ведёт жителя (на работу)")
	_done()


func test_determinism() -> void:
	var a = World.new(123, 24)
	var b = World.new(123, 24)
	for i in 600:
		a.tick()
		b.tick()
	_check(a.snapshot() == b.snapshot(), "одинаковый seed должен давать одинаковый мир")
	_done()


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
	_done()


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
	_done()


func test_camera_zoom_keeps_point_under_cursor() -> void:
	var view := Vector2(1280, 720)
	var cursor := Vector2(200, 600)
	var cam := Vector2(500, 300)
	var before := CameraController.screen_to_world_at(cursor, cam, 1.0, view)
	for z in [0.5, 1.7, 3.0]:
		var new_cam := CameraController.zoom_about(cursor, cam, 1.0, z, view)
		var after := CameraController.screen_to_world_at(cursor, new_cam, z, view)
		_check(after.is_equal_approx(before), "точка под курсором остаётся на месте при масштабе %.1f" % z)


# ---------- Мир версии 0.1: карта, календарь, планировщик, скорости ----------
	_done()

func test_world_params_roundtrip() -> void:
	var p = WorldParams.from_dict({"seed": 9, "width": 100, "continents": 3})
	_check(p.seed_value == 9 and p.width == 100 and p.continents == 3, "параметры берутся из словаря")
	_check(p.height == WorldParams.DEFAULT_HEIGHT, "отсутствующий параметр берётся по умолчанию")
	var q = WorldParams.from_dict(p.to_dict())
	_check(q.to_dict() == p.to_dict(), "параметры → словарь → параметры без потерь")
	_done()


func test_world_map_chunks() -> void:
	var m = WorldMap.new(100, 70, 32)
	_check(m.chunks_x == 4 and m.chunks_y == 3, "неполные участки у края тоже считаются: %dx%d" % [m.chunks_x, m.chunks_y])
	_check(m.heights.size() == 7000 and m.water.size() == 7000 and m.biome.size() == 7000, "плоские массивы на все клетки")
	_check(m.chunk_of(0, 0) == Vector2i(0, 0) and m.chunk_of(99, 69) == Vector2i(3, 2), "клетка → участок")
	_check(m.chunk_rect(3, 2) == Rect2i(96, 64, 4, 6), "последний участок обрезан по краю мира")
	var total := 0
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			total += m.chunk_rect(cx, cy).get_area()
	_check(total == m.cell_count(), "участки покрывают все клетки без пропусков и наложений")
	m.set_height(5, 7, 0.5)
	_check(is_equal_approx(m.get_height(5, 7), 0.5) and is_equal_approx(m.heights[m.index(5, 7)], 0.5), "запись и чтение высоты клетки")
	_done()


func test_world_map_deterministic() -> void:
	var a = GameWorld.new(SMALL_WORLD)
	var b = GameWorld.new(SMALL_WORLD)
	_check(a.map.heights == b.map.heights, "одинаковый seed → одинаковые высоты")
	_check(a.map.temperature == b.map.temperature and a.map.moisture == b.map.moisture, "одинаковый seed → одинаковый климат")
	_check(a.map.water == b.map.water and a.map.biome == b.map.biome, "одинаковый seed → одинаковая вода и биомы")
	_check(a.rng.state == b.rng.state, "одинаковый seed → одинаковое состояние rng после генерации")
	_done()


func test_world_map_seed_changes_map() -> void:
	var d := SMALL_WORLD.duplicate()
	d["seed"] = 78
	var a = GameWorld.new(SMALL_WORLD)
	var b = GameWorld.new(d)
	_check(a.map.heights != b.map.heights, "разный seed → разные карты")
	_done()


func test_world_map_has_land_and_sea() -> void:
	var started := Time.get_ticks_msec()
	var w = GameWorld.new({"seed": 1})
	var ms := Time.get_ticks_msec() - started
	print("  мир стандартного размера %dx%d создан за %d мс" % [w.map.width, w.map.height, ms])
	var land: float = w.map.land_fraction()
	_check(land > 0.1 and land < 0.9, "на карте есть и суша, и море: суши %.0f%%" % (land * 100.0))
	_check(w.map.is_sea(0, 0) and w.map.is_sea(w.map.width - 1, w.map.height - 1), "края карты — море")
	_done()


func test_calendar_month_and_year() -> void:
	var c = Calendar.new()
	_check(c.day() == 1 and c.month() == 1 and c.year() == 1, "мир начинается 1 января 1 года")
	for i in Calendar.DAYS_PER_MONTH - 1:
		c.advance_day()
	_check(c.day() == Calendar.DAYS_PER_MONTH and c.month() == 1, "последний день первого месяца")
	c.advance_day()
	_check(c.day() == 1 and c.month() == 2 and c.is_month_start(), "после последнего дня месяца — 1 число следующего")
	c.total_days = Calendar.DAYS_PER_YEAR - 1
	_check(c.month() == 12 and c.day() == Calendar.DAYS_PER_MONTH and c.year() == 1, "последний день года — 30 декабря")
	c.advance_day()
	_check(c.day() == 1 and c.month() == 1 and c.year() == 2 and c.is_year_start(), "после последнего дня года — новый год")
	_check(c.date_string() == "1 января, год 2", "дата строкой: %s" % c.date_string())
	_done()


func test_scheduler_periods() -> void:
	var s = Scheduler.new()
	var calls := []
	s.subscribe(Scheduler.Period.DAILY, func(_cal): calls.append("d"))
	s.subscribe(Scheduler.Period.MONTHLY, func(_cal): calls.append("m"))
	s.subscribe(Scheduler.Period.YEARLY, func(_cal): calls.append("y"))
	s.calendar.total_days = Calendar.DAYS_PER_YEAR - 1
	s.step_day()
	_check(calls == ["d", "m", "y"], "в новый год порядок: ежедневные, ежемесячные, ежегодные: %s" % str(calls))
	var got_calendar := [null]
	s.subscribe(Scheduler.Period.DAILY, func(cal): got_calendar[0] = cal)
	s.step_day()
	_check(got_calendar[0] == s.calendar, "подписчик получает календарь")
	_done()


func test_scheduler_one_year() -> void:
	var s = Scheduler.new()
	var counts := {"d": 0, "m": 0, "y": 0}
	s.subscribe(Scheduler.Period.DAILY, func(_cal): counts["d"] += 1)
	s.subscribe(Scheduler.Period.MONTHLY, func(_cal): counts["m"] += 1)
	s.subscribe(Scheduler.Period.YEARLY, func(_cal): counts["y"] += 1)
	for i in Calendar.DAYS_PER_YEAR:
		s.step_day()
	_check(counts["d"] == Calendar.DAYS_PER_YEAR, "ежедневный шаг %d раз за год, было %d" % [Calendar.DAYS_PER_YEAR, counts["d"]])
	_check(counts["m"] == 12, "ежемесячный шаг 12 раз за год, было %d" % counts["m"])
	_check(counts["y"] == 1, "ежегодный шаг 1 раз за год, было %d" % counts["y"])
	var cb := func(_cal): counts["d"] += 100
	s.subscribe(Scheduler.Period.DAILY, cb)
	s.unsubscribe(Scheduler.Period.DAILY, cb)
	_check(s.subscriber_count(Scheduler.Period.DAILY) == 1, "отписка убирает систему")


# Система отписывается прямо в своём вызове — следующий подписчик всё равно должен сработать.
	_done()
func test_scheduler_unsubscribe_during_call() -> void:
	for period in [Scheduler.Period.DAILY, Scheduler.Period.MONTHLY, Scheduler.Period.YEARLY]:
		var s = Scheduler.new()
		s.calendar.total_days = Calendar.DAYS_PER_YEAR - 1  # следующий день — начало месяца и года
		var calls := []
		var a_ref := [null]
		var a := func(_cal):
			calls.append("a")
			s.unsubscribe(period, a_ref[0])
		a_ref[0] = a
		s.subscribe(period, a)
		s.subscribe(period, func(_cal): calls.append("b"))
		s.step_day()
		_check(calls == ["a", "b"], "период %d: b вызван после отписки a, вызовы: %s" % [period, str(calls)])
		_check(s.subscriber_count(period) == 1, "период %d: a отписался" % period)
	# Подписчик отписывает другого, ещё не вызванного: тот в этом шаге уже не срабатывает.
	var s2 = Scheduler.new()
	var calls2 := []
	var c := func(_cal): calls2.append("c")
	var killer := func(_cal):
		calls2.append("a")
		s2.unsubscribe(Scheduler.Period.DAILY, c)
	s2.subscribe(Scheduler.Period.DAILY, killer)
	s2.subscribe(Scheduler.Period.DAILY, c)
	s2.step_day()
	_check(calls2 == ["a"], "отписанный в том же шаге подписчик не вызывается: %s" % str(calls2))


# Нулевые и отрицательные размеры не должны ломать мир.
	_done()
func test_world_params_clamped() -> void:
	var p = WorldParams.from_dict({"width": 0, "height": -5, "chunk_size": 0, "continents": -1})
	_check(p.width >= WorldParams.MIN_SIZE and p.height >= WorldParams.MIN_SIZE, "размер мира не меньше минимума")
	_check(p.chunk_size >= WorldParams.MIN_CHUNK_SIZE, "участок не меньше минимума")
	_check(p.continents >= WorldParams.MIN_CONTINENTS, "континентов хотя бы один")
	var w = GameWorld.new({"seed": 1, "chunk_size": 0})
	_check(w.params.chunk_size == WorldParams.MIN_CHUNK_SIZE, "chunk_size = 0 поднят до минимума")
	_check(w.map.cell_count() == w.params.width * w.params.height and w.map.heights.size() == w.map.cell_count(), "мир с chunk_size = 0 создан целиком")
	_check(w.map.chunks_x > 0 and w.map.chunks_y > 0, "у мира есть участки")
	var land: float = w.map.land_fraction()
	_check(land > 0.0 and land < 1.0, "в мире с chunk_size = 0 есть суша и море")
	var tiny = GameWorld.new({"seed": 1, "width": 0, "height": -3})
	_check(tiny.map.width == WorldParams.MIN_SIZE and tiny.map.height == WorldParams.MIN_SIZE, "нулевой размер мира поднят до минимума")
	_done()


func test_time_control_speeds() -> void:
	var t = TimeControl.new()
	var days := 0
	for i in 60:  # одна секунда кадрами по 1/60
		days += t.advance(1.0 / 60.0)
	_check(days == 1, "1x: одна секунда = один игровой день, было %d" % days)
	t.set_speed_index(1)
	_check(t.speed() == 2 and t.advance(1.0) == 2, "2x: секунда = 2 дня")
	t.set_speed_index(2)
	_check(t.speed() == 5 and t.advance(1.0) == 5, "5x: секунда = 5 дней")
	t.set_speed_index(0)
	var year := 0
	for i in 360 * 60:  # 6 минут кадрами по 1/60 секунды
		year += t.advance(1.0 / 60.0)
	_check(year == Calendar.DAYS_PER_YEAR, "1x: год за 6 минут, дней %d" % year)
	t.toggle_pause()
	_check(t.advance(10.0) == 0, "на паузе дни не идут")
	t.toggle_pause()
	t.set_speed_index(99)
	_check(t.speed() == 5, "скорость не выходит за пределы списка")
	_check(t.advance(100.0) == TimeControl.MAX_DAYS_PER_CALL, "долгий кадр не вызывает лавину шагов")
	_done()


func test_game_world_steps_days() -> void:
	var w = GameWorld.new(SMALL_WORLD)
	var months := [0]
	w.scheduler.subscribe(Scheduler.Period.MONTHLY, func(_cal): months[0] += 1)
	w.step_days(Calendar.DAYS_PER_YEAR * 2)
	_check(w.calendar.year() == 3 and w.calendar.month() == 1 and w.calendar.day() == 1, "через два года — 1 января 3 года")
	_check(months[0] == 24, "за два года 24 ежемесячных шага, было %d" % months[0])


## Набор деталей поселения: каждый спрайт из списка витрины существует, а его точка привязки
## лежит внутри картинки (по этим числам генератор поселений будет ставить спрайты).
	_done()
func test_settlement_sprites_and_anchors() -> void:
	for kind in Showcase.ANCHORS:
		var paths: Array = []
		if Showcase.OTHER_PATHS.has(kind):
			paths.append(Showcase.OTHER_PATHS[kind])
		elif kind in Showcase.ANIMALS:
			paths.append(Showcase.DIR + kind + "_0.svg")
			paths.append(Showcase.DIR + kind + "_1.svg")
		else:
			paths.append(Showcase.DIR + kind + ".svg")
		for path in paths:
			var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
			_check(tex != null, "спрайт %s загружается" % path)
			if tex == null:
				continue
			var a: Vector2 = Showcase.ANCHORS[kind]
			_check(Rect2(Vector2.ZERO, tex.get_size()).grow(0.5).has_point(a), "точка привязки %s внутри картинки %s" % [a, path])
	_check(ResourceLoader.exists(Showcase.DIR + "windmill_sails.svg"), "есть крылья мельницы")
	for pal in Showcase.BIOME_PALETTES:
		_check(pal.grass.size() >= 2, "у биома %s есть цвета травы" % pal.name)
		for f in pal.flowers:
			_check(Showcase.ANCHORS.has("flowers_" + f), "цветок %s биома %s есть в наборе" % [f, pal.name])
	_done()


## Генератор названий: тесты в tests/test_names.gd.
func test_names() -> void:
	NamesTests.new(self).run_all()
	_done()

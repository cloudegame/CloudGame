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
const AudioTests = preload("res://tests/test_audio.gd")
const MusicTests = preload("res://tests/test_music.gd")
const Biomes = preload("res://scripts/sim/biomes.gd")
const Climate = preload("res://scripts/sim/climate.gd")
const EcotoneTests = preload("res://tests/test_ecotone.gd")
const UiTests = preload("res://tests/test_ui.gd")
const MenuTests = preload("res://tests/test_menu.gd")
const SettingsTests = preload("res://tests/test_settings.gd")
const PerfTests = preload("res://tests/test_perf.gd")
const FeedTests = preload("res://tests/test_feed.gd")
const SaveTests = preload("res://tests/test_save.gd")
const FastForwardTests = preload("res://tests/test_fast_forward.gd")
const EarlyTests = preload("res://tests/test_early.gd")
const ArtLab = preload("res://scripts/view/art_lab.gd")
const WorldMapViewTests = preload("res://tests/test_world_map_view.gd")
const TerrainChunksTests = preload("res://tests/test_terrain_chunks.gd")
const World3DTests = preload("res://tests/test_world3d.gd")
const World3DSettlementsTests = preload("res://tests/test_world3d_settlements.gd")
const DistrictPlanTests = preload("res://tests/test_district_plan.gd")
const World3DCloseTests = preload("res://tests/test_world3d_close.gd")
const World3DMountainsTests = preload("res://tests/test_world3d_mountains.gd")
const GeoNames = preload("res://scripts/sim/geo_names.gd")
const WorldgenChecks = preload("res://tests/worldgen_checks.gd")
const WorldGenerator = preload("res://scripts/sim/world_generator.gd")
# Климат без прямых полос (#197), миры 256×128.
const STRIPE_RUN := 16  # граница биомов по одной строке на столько клеток и больше — «прямая полоса»
const STRIPE_MAX_SHARE := 0.025  # таких границ в среднем по трём мирам меньше этой доли (до #197 — около 0.05)
const STRIPE_MAX_RUN := 30  # и ни одной прямее этого (до #197 — до 33)
const AnimalsTests = preload("res://tests/test_animals.gd")
const HistoryRun = preload("res://tests/history_run.gd")
const PeopleTests = preload("res://tests/test_people.gd")
const LakesTests = preload("res://tests/test_lakes.gd")
const FoodTests = preload("res://tests/test_food.gd")
const HistoryChartsTests = preload("res://tests/test_history_charts.gd")
const TechTests = preload("res://tests/test_tech.gd")
const SocietyTests = preload("res://tests/test_society.gd")
const StatesTests = preload("res://tests/test_states.gd")
const CardsTests = preload("res://tests/test_cards.gd")
const CampsTests = preload("res://tests/test_camps.gd")
const DayCycleTests = preload("res://tests/test_day_cycle.gd")
const SettlementLayoutTests = preload("res://tests/test_settlement_layout.gd")
const Benchmark = preload("res://tests/benchmark.gd")

# Небольшой мир для быстрых тестов модели (стандартный размер проверяется отдельно).
const SMALL_WORLD := {"seed": 77, "width": 128, "height": 64, "chunk_size": 32}
# Миры поменьше стандартного для проверок на многих seed (генерация в 4 раза быстрее).
const GEN_SEEDS := [1, 2, 3, 4, 5, 6]
const GEN_MEDIUM := {"width": 256, "height": 128}
# Форма материков (#56), мир 256×128.
const SHAPE_MAX_SOLIDITY := 0.84  # средняя выпуклость (1.0 — пятно без заливов; до #56 — 0.91)
const SHAPE_MIN_MEAN_COAST := 1.5  # средняя изрезанность берега (1.0 — круг; до #56 — 1.2)
const SHAPE_MIN_COAST := 1.3  # изрезанность каждого континента
const SHAPE_MIN_SIZE_RATIO := 0.08  # меньший континент к большему — не крошка
const SEA_KINDS := ["ocean", "sea", "bay"]  # виды морских областей (#40)
const DIRS8 := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1)
]

var _checks := 0
var _failures := 0
var _current := ""
var _test_done := false
var _gen_cache := {}  # миры для тестов генерации


func _initialize() -> void:
	var tests := [
		"test_scripts_have_uid",
		"test_clock_day_length",
		"test_villagers_sleep_at_night",
		"test_possess_only_sleeping",
		"test_possessed_villager_not_moved_by_ai",
		"test_player_work_takes_time",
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
		"test_world_params_limits_give_land_and_sea",
		"test_time_control_speeds",
		"test_game_world_steps_days",
		"test_settlement_sprites_and_anchors",
		"test_names",
		"test_audio",
		"test_music",
		"test_worldgen_continent_count",
		"test_worldgen_land_fraction",
		"test_worldgen_rivers_flow_down",
		"test_worldgen_lakes_in_lowlands",
		"test_worldgen_all_biomes",
		"test_worldgen_nature_ranges",
		"test_worldgen_climate",
		"test_worldgen_climate_belts",
		"test_worldgen_climate_no_stripes",
		"test_worldgen_climate_coasts_and_interiors",
		"test_climate_rain_shadow",
		"test_climate_subtropical_coasts",
		"test_worldgen_features",
		"test_worldgen_extreme_params",
		"test_ecotone",
		"test_ui",
		"test_menu",
		"test_settings",
		"test_perf",
		"test_feed",
		"test_save",
		"test_fast_forward",
		"test_art_lab_walkers_stay_on_path",
		"test_geo_names_unique",
		"test_geo_names_deterministic",
		"test_ancient_language_by_seed",
		"test_geo_seas_cover_ocean",
		"test_geo_feature_kinds",
		"test_geo_labels_inside",
		"test_worldgen_quality_5_seeds",
		"test_worldgen_continent_shapes",
		"test_world_map_view",
		"test_terrain_chunks",
		"test_world3d",
		"test_world3d_settlements",
		"test_district_plan",
		"test_world3d_close",
		"test_world3d_mountains",
		"test_animals",
		"test_history_alarms",
		"test_people",
		"test_early",
		"test_lakes",
		"test_food",
		"test_history_charts",
		"test_tech",
		"test_society",
		"test_states",
		"test_cards",
		"test_camps",
		"test_day_cycle",
		"test_settlement_layout",
		"test_benchmark",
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


## У каждого скрипта .gd в репозитории лежит .gd.uid (#70): иначе импорт создаёт его со случайным uid
## и рабочая копия после `godot --headless --import` «грязная».
func test_scripts_have_uid() -> void:
	var missing: PackedStringArray = []
	var stack: Array = ["res://scripts", "res://tests"]
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir.path_join(sub))
		var files := DirAccess.get_files_at(dir)
		for f in files:
			if f.ends_with(".gd") and not files.has(f + ".uid"):
				missing.append(dir.path_join(f))
	_check(missing.is_empty(), "у всех скриптов есть .gd.uid, нет у: %s" % ", ".join(missing))
	_done()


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
	_check(
		sleeping >= int(world.villagers.size() * 0.9), "в 2 часа ночи спят хотя бы 90%% жителей, спят: %d" % sleeping
	)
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


# #21: работа игрока (клавиша E) идёт игровое время, как у ИИ, а не даёт товар мгновенно.
func test_player_work_takes_time() -> void:
	var world = World.new(3, 24)
	_run_until(world, 2, 3)
	var v = _find_sleeper(world)
	_check(v != null and world.possess(v.id), "вселение в спящего")
	if v == null:
		_done()
		return
	v.position = v.work
	var product: String = v.product()
	var before: int = v.get(product)
	for i in 50:
		v.player_action(world)
	_check(v.get(product) == before, "нажатия E без хода времени не дают товара")
	_check(v.state == Villager.State.WORKING, "после E у места работы житель работает")
	for i in Villager.TICKS_PER_PRODUCT:
		world.tick()
	_check(v.get(product) == before + 1, "за TICKS_PER_PRODUCT тиков работы — ровно +1 товар")
	v.position = v.work + Vector2(Villager.INTERACT_DIST * 2.0, 0)
	for i in Villager.TICKS_PER_PRODUCT * 2:
		world.tick()
	_check(v.get(product) == before + 1, "вдали от места работы товар не прибавляется")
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
	_check(
		starving <= int(world.villagers.size() * 0.2),
		"через 30 дней голодают не больше 20%% жителей, голодают: %d" % starving
	)
	for good in Market.GOODS:
		var p: float = world.market.prices[good]
		_check(p >= Market.MIN_PRICE and p <= Market.MAX_PRICE, "цена %s в допустимых пределах: %.2f" % [good, p])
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
	_check(
		CameraController.screen_to_world_at(view * 0.5, cam, 1.0, view).is_equal_approx(cam),
		"центр экрана = позиция камеры"
	)
	_check(
		CameraController.screen_to_world_at(Vector2.ZERO, cam, 1.0, view).is_equal_approx(Vector2.ZERO),
		"при масштабе 1 угол экрана = угол мира"
	)
	_check(
		CameraController.screen_to_world_at(Vector2.ZERO, cam, 2.0, view).is_equal_approx(Vector2(320, 180)),
		"при масштабе 2 видна половина мира"
	)
	_check(
		CameraController.screen_to_world_at(Vector2.ZERO, Vector2(100, 50), 0.5, view).is_equal_approx(
			Vector2(-1180, -670)
		),
		"сдвиг и отдаление учитываются"
	)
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
	_check(
		m.chunks_x == 4 and m.chunks_y == 3, "неполные участки у края тоже считаются: %dx%d" % [m.chunks_x, m.chunks_y]
	)
	_check(
		m.heights.size() == 7000 and m.water.size() == 7000 and m.biome.size() == 7000, "плоские массивы на все клетки"
	)
	_check(m.chunk_of(0, 0) == Vector2i(0, 0) and m.chunk_of(99, 69) == Vector2i(3, 2), "клетка → участок")
	_check(m.chunk_rect(3, 2) == Rect2i(96, 64, 4, 6), "последний участок обрезан по краю мира")
	var total := 0
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			total += m.chunk_rect(cx, cy).get_area()
	_check(total == m.cell_count(), "участки покрывают все клетки без пропусков и наложений")
	m.set_height(5, 7, 0.5)
	_check(
		is_equal_approx(m.get_height(5, 7), 0.5) and is_equal_approx(m.heights[m.index(5, 7)], 0.5),
		"запись и чтение высоты клетки"
	)
	_done()


func test_world_map_deterministic() -> void:
	var a = GameWorld.new(SMALL_WORLD)
	var b = GameWorld.new(SMALL_WORLD)
	_check(a.map.heights == b.map.heights, "одинаковый seed → одинаковые высоты")
	_check(
		a.map.temperature == b.map.temperature and a.map.moisture == b.map.moisture,
		"одинаковый seed → одинаковый климат"
	)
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
	_check(
		c.day() == 1 and c.month() == 1 and c.year() == 2 and c.is_year_start(), "после последнего дня года — новый год"
	)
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
	_check(
		counts["d"] == Calendar.DAYS_PER_YEAR,
		"ежедневный шаг %d раз за год, было %d" % [Calendar.DAYS_PER_YEAR, counts["d"]]
	)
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
	_check(
		w.map.cell_count() == w.params.width * w.params.height and w.map.heights.size() == w.map.cell_count(),
		"мир с chunk_size = 0 создан целиком"
	)
	_check(w.map.chunks_x > 0 and w.map.chunks_y > 0, "у мира есть участки")
	var land: float = w.map.land_fraction()
	_check(land > 0.0 and land < 1.0, "в мире с chunk_size = 0 есть суша и море")
	var tiny = GameWorld.new({"seed": 1, "width": 0, "height": -3})
	_check(
		tiny.map.width == WorldParams.MIN_SIZE and tiny.map.height == WorldParams.MIN_SIZE,
		"нулевой размер мира поднят до минимума"
	)
	_done()


# #25: на границах пределов WorldParams мир собирается, в нём есть суша и море,
# а размер не превышает такого, который генерируется за секунды.
func test_world_params_limits_give_land_and_sea() -> void:
	var p = WorldParams.from_dict({"width": 100000, "height": 100000, "sea_level": 5.0})
	_check(p.width <= 2048 and p.height <= 2048, "наибольший размер мира не больше 2048: %d×%d" % [p.width, p.height])
	_check(p.sea_level == WorldParams.MAX_SEA_LEVEL, "уровень моря обрезан до предела")
	for sea in [WorldParams.MIN_SEA_LEVEL, WorldParams.MAX_SEA_LEVEL, -1.0, 1.0]:
		var w = GameWorld.new({"seed": 1, "width": 128, "height": 64, "sea_level": sea})
		var land: float = w.map.land_fraction()
		_check(land > 0.05 and land < 0.8, "уровень моря %.1f: есть суша и море (суши %.2f)" % [sea, land])
		_check(w.map.is_sea(0, 0), "уровень моря %.1f: край карты — море" % sea)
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
	_check(
		w.calendar.year() == 3 and w.calendar.month() == 1 and w.calendar.day() == 1, "через два года — 1 января 3 года"
	)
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
			_check(
				Rect2(Vector2.ZERO, tex.get_size()).grow(0.5).has_point(a),
				"точка привязки %s внутри картинки %s" % [a, path]
			)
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


## Звук (этап K): тесты в tests/test_audio.gd.
func test_audio() -> void:
	AudioTests.new(self).run_all()
	_done()


## Музыка (#234): тесты в tests/test_music.gd.
func test_music() -> void:
	MusicTests.new(self).run_all()
	_done()


# ---------------------------------------------------------------- генерация мира (этап B)


## Мир для тестов генерации (создаётся один раз на набор параметров).
func _gen_world(seed_value: int, continents := 1, medium := true):
	var key := "%d/%d/%s" % [seed_value, continents, medium]
	if not _gen_cache.has(key):
		var d := {"seed": seed_value, "continents": continents}
		if medium:
			d.merge(GEN_MEDIUM)
		_gen_cache[key] = GameWorld.new(d)
	return _gen_cache[key]


## Связные области клеток, для которых pred(i) истинно (по 8 соседям). Возвращает массив массивов индексов.
func _components(m, pred: Callable) -> Array:
	var seen := PackedByteArray()
	seen.resize(m.cell_count())
	var out := []
	for start in m.cell_count():
		if seen[start] == 1 or not pred.call(start):
			continue
		var cells := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < cells.size():
			var c: int = cells[head]
			head += 1
			for d in DIRS8:
				var x: int = c % m.width + d.x
				var y: int = c / m.width + d.y
				if not m.in_bounds(x, y):
					continue
				var ni: int = m.index(x, y)
				if seen[ni] == 0 and pred.call(ni):
					seen[ni] = 1
					cells.append(ni)
		out.append(cells)
	return out


## Число континентов совпадает с параметром: каждый континент — один массив суши,
## континенты не касаются друг друга, острова меньше самого маленького континента.
func test_worldgen_continent_count() -> void:
	for cfg in [[1, 1], [5, 2], [3, 4], [8, 4]]:
		var w = GameWorld.new({"seed": cfg[0], "continents": cfg[1]})
		var m = w.map
		var ids := {}
		var smallest := 1 << 30
		for k in range(1, cfg[1] + 1):
			var comps := _components(m, func(i): return m.continent[i] == k)
			ids[k] = comps.size()
			if comps.size() == 1:
				smallest = mini(smallest, comps[0].size())
		var ok := true
		for k in range(1, cfg[1] + 1):
			ok = ok and ids[k] == 1
		_check(ok, "seed %d, континентов %d: каждый континент — один массив суши %s" % [cfg[0], cfg[1], str(ids)])
		var big_island := 0
		for comp in _components(m, func(i): return m.continent[i] == WorldMap.ISLAND):
			big_island = maxi(big_island, comp.size())
		_check(
			big_island < smallest,
			"острова (до %d клеток) меньше самого маленького континента (%d)" % [big_island, smallest]
		)
		var touching := false
		for i in m.cell_count():
			var c: int = m.continent[i]
			if c == WorldMap.CONTINENT_NONE:
				continue
			for d in DIRS8:
				var x: int = i % m.width + d.x
				var y: int = i / m.width + d.y
				if m.in_bounds(x, y):
					var o: int = m.continent[m.index(x, y)]
					if o != WorldMap.CONTINENT_NONE and o != c:
						touching = true
		_check(not touching, "seed %d: разные массивы суши разделены морем" % cfg[0])
		_check(m.features_of("continent").size() == cfg[1], "в списке объектов %d континентов" % cfg[1])
	_done()


func test_worldgen_land_fraction() -> void:
	for s in GEN_SEEDS:
		var land: float = _gen_world(s).map.land_fraction()
		_check(land > 0.2 and land < 0.45, "seed %d: суши %.0f%% (ожидается 20…45%%)" % [s, land * 100.0])
	var low = GameWorld.new({"seed": 1, "sea_level": 0.3, "width": 256, "height": 128})
	_check(low.map.land_fraction() < _gen_world(1).map.land_fraction(), "уровень моря выше → суши меньше")
	_done()


## Каждая река течёт только вниз и заканчивается в море или озере; вниз по течению река не уже.
func test_worldgen_rivers_flow_down() -> void:
	var total := 0
	for s in [1, 2, 3]:
		var m = _gen_world(s, 1, s != 1).map
		var bad_slope := 0
		var bad_end := 0
		var bad_width := 0
		for i in m.cell_count():
			if (m.water[i] & WorldMap.WATER_RIVER) == 0:
				continue
			total += 1
			var c: int = i
			var steps := 0
			while true:
				var nxt: int = m.flow_to[c]
				if nxt < 0:
					bad_end += 1
					break
				if m.heights[nxt] >= m.heights[c]:
					bad_slope += 1
					break
				if m.river_width(nxt) > 0.0 and m.river_width(nxt) < m.river_width(c):
					bad_width += 1
				if (m.water[nxt] & (WorldMap.WATER_SEA | WorldMap.WATER_LAKE)) != 0 or m.salt_flat[nxt] == 1:
					break  # море, озеро или солончак бессточной котловины (#55)
				if (m.water[nxt] & WorldMap.WATER_RIVER) == 0:
					bad_end += 1  # река «исчезла» на суше
					break
				c = nxt
				steps += 1
				if steps > m.cell_count():
					bad_end += 1
					break
		_check(bad_slope == 0, "seed %d: реки текут только вниз (нарушений %d)" % [s, bad_slope])
		_check(bad_end == 0, "seed %d: реки кончаются в море, озере или солончаке (нарушений %d)" % [s, bad_end])
		_check(bad_width == 0, "seed %d: вниз по течению река не сужается (нарушений %d)" % [s, bad_width])
	_check(total > 0, "реки есть")
	var rivers: Array = _gen_world(1, 1, false).map.features_of("river")
	_check(rivers.size() >= 5, "в стандартном мире хотя бы 5 больших рек, их %d" % rivers.size())
	_done()


## Озёра лежат в низинах: дно озера не выше берега.
func test_worldgen_lakes_in_lowlands() -> void:
	var lakes_total := 0
	for s in GEN_SEEDS:
		var m = _gen_world(s).map
		var lakes := _components(m, func(i): return (m.water[i] & WorldMap.WATER_LAKE) != 0)
		lakes_total += lakes.size()
		var bad := 0
		for lake in lakes:
			var bed := -INF
			var shore := INF
			for c in lake:
				bed = maxf(bed, m.heights[c])
				for d in DIRS8:
					var x: int = c % m.width + d.x
					var y: int = c / m.width + d.y
					if not m.in_bounds(x, y):
						continue
					var ni: int = m.index(x, y)
					if (m.water[ni] & (WorldMap.WATER_LAKE | WorldMap.WATER_SEA)) == 0:
						shore = minf(shore, m.heights[ni])
			if bed > shore:
				bad += 1
		_check(bad == 0, "seed %d: все озёра в низинах (выше берега: %d из %d)" % [s, bad, lakes.size()])
	_check(lakes_total >= GEN_SEEDS.size(), "озёра встречаются: %d на %d мирах" % [lakes_total, GEN_SEEDS.size()])
	_done()


func test_worldgen_all_biomes() -> void:
	var seen := {}
	for s in GEN_SEEDS:
		var m = _gen_world(s).map
		for i in m.cell_count():
			seen[m.biome[i]] = true
	var missing := []
	for b in range(1, WorldMap.BIOME_COUNT):
		if not seen.has(b):
			missing.append(WorldMap.BIOME_NAMES[b])
	_check(missing.is_empty(), "на наборе seed встречаются все биомы, нет: %s" % str(missing))
	# Таблица «температура × влажность»: крайние случаи.
	_check(Biomes.lookup(-20.0, 0.5) == WorldMap.BIOME_TUNDRA, "холодно → тундра")
	_check(Biomes.lookup(25.0, 0.0) == WorldMap.BIOME_HOT_DESERT, "жарко и сухо → жаркая пустыня")
	_check(Biomes.lookup(12.0, 0.05) == WorldMap.BIOME_DESERT, "тепло и сухо → холодная пустыня")
	_check(Biomes.lookup(25.0, 0.6) == WorldMap.BIOME_JUNGLE, "тропики и сыро → джунгли")
	_check(Biomes.lookup(25.0, 0.3) == WorldMap.BIOME_SAVANNA, "тропики и полусухо → саванна")
	_check(Biomes.lookup(0.0, 0.6) == WorldMap.BIOME_TAIGA, "прохладно и влажно → тайга")
	_done()


## Лесистость и плодородие в пределах 0…1, у воды 0; в лесах лесистость выше, чем в степи.
func test_worldgen_nature_ranges() -> void:
	var m = _gen_world(1).map
	var bad := 0
	var forest_sum := {}
	var forest_cnt := {}
	for i in m.cell_count():
		var f: float = m.forest[i]
		var s: float = m.fertility[i]
		if f < 0.0 or f > 1.0 or s < 0.0 or s > 1.0:
			bad += 1
		if (m.water[i] & (WorldMap.WATER_SEA | WorldMap.WATER_LAKE)) != 0 and (f != 0.0 or s != 0.0):
			bad += 1
		var b: int = m.biome[i]
		forest_sum[b] = forest_sum.get(b, 0.0) + f
		forest_cnt[b] = forest_cnt.get(b, 0) + 1
	_check(bad == 0, "лесистость и плодородие в пределах 0…1, у воды 0 (нарушений %d)" % bad)
	var taiga: float = forest_sum.get(WorldMap.BIOME_TAIGA, 0.0) / maxf(1.0, forest_cnt.get(WorldMap.BIOME_TAIGA, 0))
	var steppe: float = forest_sum.get(WorldMap.BIOME_STEPPE, 0.0) / maxf(1.0, forest_cnt.get(WorldMap.BIOME_STEPPE, 0))
	_check(taiga > steppe + 0.3, "в тайге лесистость (%.2f) намного выше, чем в степи (%.2f)" % [taiga, steppe])
	# Свойства изменяемые: их можно менять (вырубка), и это не ломает карту.
	m.forest[m.index(10, 10)] = 0.0
	_check(m.forest[m.index(10, 10)] == 0.0, "лесистость клетки можно изменить")
	_done()


func test_worldgen_climate() -> void:
	var m = _gen_world(2).map
	# Мир от полюса до полюса: у обоих краёв карты холодно, на экваторе (середина) жарко.
	var north := 0.0
	var south := 0.0
	var equator := 0.0
	for x in m.width:
		north += m.temperature[m.index(x, 2)]
		south += m.temperature[m.index(x, m.height - 3)]
		equator += m.temperature[m.index(x, m.height / 2)]
	north /= m.width
	south /= m.width
	equator /= m.width
	_check(north < equator - 25.0, "у северного полюса холоднее, чем на экваторе (%.1f < %.1f)" % [north, equator])
	_check(south < equator - 25.0, "у южного полюса холоднее, чем на экваторе (%.1f < %.1f)" % [south, equator])
	_check(absf(north - south) < 6.0, "полюса похожи по температуре (%.1f и %.1f)" % [north, south])
	# Пояса влажности: экватор влажнее сухих поясов у ±26°, ветер у экватора с востока, в умеренных — с запада.
	_check(Climate.belt_moisture(0.0) > Climate.belt_moisture(26.0) * 2.0, "экватор влажнее сухого пояса")
	_check(Climate.belt_moisture(50.0) > Climate.belt_moisture(-26.0) * 2.0, "умеренные широты влажнее сухого пояса")
	_check(not Climate.westerly(10.0) and Climate.westerly(-45.0) and not Climate.westerly(75.0), "ветры по поясам")
	var hi_t := 0.0
	var hi_n := 0
	var lo_t := 0.0
	var lo_n := 0
	var bad := 0
	for i in m.cell_count():
		if m.moisture[i] < 0.0 or m.moisture[i] > 1.0:
			bad += 1
		if m.biome[i] == WorldMap.BIOME_MOUNTAIN:
			hi_t += m.temperature[i]
			hi_n += 1
		elif m.biome[i] != WorldMap.BIOME_NONE:
			lo_t += m.temperature[i]
			lo_n += 1
	_check(bad == 0, "влажность в пределах 0…1")
	_check(hi_n > 0 and hi_t / hi_n < lo_t / maxi(lo_n, 1), "в горах в среднем холоднее, чем на равнинах")
	_done()


## Мир от полюса до полюса (#54): джунгли у экватора, жаркие пустыни в сухих поясах, тундра у полюсов;
## пустыни — заметная часть суши, но не больше трети. Доля пустынь у отдельного мира зависит от формы
## материков (#56), поэтому «заметная часть» — в среднем по трём мирам, у каждого — хотя бы 5%.
func test_worldgen_climate_belts() -> void:
	var desert_sum := 0.0
	for s in [1, 2, 3]:
		var m = _gen_world(s).map
		var lat_sum := {}
		var cnt := {}
		var land := 0
		for y in m.height:
			var lat := absf(Climate.latitude(y, m.height))
			for x in m.width:
				var b: int = m.biome[m.index(x, y)]
				if b == WorldMap.BIOME_NONE:
					continue
				land += 1
				lat_sum[b] = lat_sum.get(b, 0.0) + lat
				cnt[b] = cnt.get(b, 0) + 1
		var mean := func(b): return lat_sum.get(b, 0.0) / maxf(1.0, cnt.get(b, 0))
		var jungle: float = mean.call(WorldMap.BIOME_JUNGLE)
		var savanna: float = mean.call(WorldMap.BIOME_SAVANNA)
		var hot_desert: float = mean.call(WorldMap.BIOME_HOT_DESERT)
		var taiga: float = mean.call(WorldMap.BIOME_TAIGA)
		_check(
			cnt.get(WorldMap.BIOME_JUNGLE, 0) > 0 and jungle < 20.0, "seed %d: джунгли у экватора (%.0f°)" % [s, jungle]
		)
		_check(
			cnt.get(WorldMap.BIOME_SAVANNA, 0) > 0 and savanna < 30.0,
			"seed %d: саванна в тропиках (%.0f°)" % [s, savanna]
		)
		_check(
			hot_desert > 8.0 and hot_desert < 40.0, "seed %d: жаркие пустыни в сухих поясах (%.0f°)" % [s, hot_desert]
		)
		_check(taiga > 45.0, "seed %d: тайга в высоких широтах (%.0f°)" % [s, taiga])
		var deserts: int = cnt.get(WorldMap.BIOME_DESERT, 0) + cnt.get(WorldMap.BIOME_HOT_DESERT, 0)
		var share := float(deserts) / maxf(1.0, float(land))
		_check(share > 0.05 and share < 0.34, "seed %d: пустыни — %.0f%% суши" % [s, share * 100.0])
		desert_sum += share
	_check(desert_sum / 3.0 > 0.08, "пустыни в среднем — %.0f%% суши" % (desert_sum / 3.0 * 100.0))
	_done()


## Биомы не лежат прямыми широтными полосами (#197): границы биомов рваные и гнутые.
func test_worldgen_climate_no_stripes() -> void:
	var share := 0.0
	for s in [1, 2, 3]:
		var r: Dictionary = WorldgenChecks.straight_biome_borders(_gen_world(s).map, STRIPE_RUN)
		share += r["straight_share"] / 3.0
		_check(
			r["longest_run"] < STRIPE_MAX_RUN,
			"seed %d: самая прямая граница биомов — %d клеток" % [s, r["longest_run"]]
		)
	_check(share < STRIPE_MAX_SHARE, "прямых широтных границ биомов мало (%.3f)" % share)
	_done()


## Влага приходит с моря (#197): берега влажнее глубины материка, пустыни дальше от моря, чем леса.
func test_worldgen_climate_coasts_and_interiors() -> void:
	var forests := [
		WorldMap.BIOME_TAIGA, WorldMap.BIOME_MIXED_FOREST, WorldMap.BIOME_BROADLEAF_FOREST, WorldMap.BIOME_JUNGLE
	]
	for s in [1, 2, 3]:
		var m = _gen_world(s).map
		var dist := _sea_distance(m)
		var coast := Vector2.ZERO  # (сумма влажности, клеток)
		var inland := Vector2.ZERO
		var desert := Vector2.ZERO  # (сумма расстояний до моря, клеток)
		var forest := Vector2.ZERO
		for i in m.cell_count():
			var b: int = m.biome[i]
			if b == WorldMap.BIOME_NONE:
				continue
			if dist[i] <= 3:
				coast += Vector2(m.moisture[i], 1)
			elif dist[i] >= 15:
				inland += Vector2(m.moisture[i], 1)
			if b == WorldMap.BIOME_DESERT or b == WorldMap.BIOME_HOT_DESERT:
				desert += Vector2(dist[i], 1)
			elif b in forests:
				forest += Vector2(dist[i], 1)
		var c := coast.x / maxf(coast.y, 1.0)
		var n := inland.x / maxf(inland.y, 1.0)
		_check(c > n * 1.2, "seed %d: у моря влажнее (%.2f), чем в глубине суши (%.2f)" % [s, c, n])
		var d := desert.x / maxf(desert.y, 1.0)
		var f := forest.x / maxf(forest.y, 1.0)
		_check(d > f, "seed %d: пустыни дальше от моря (%.1f), чем леса (%.1f)" % [s, d, f])
	_done()


## Расстояние от клеток до моря (по 4 соседям), у моря — 0.
func _sea_distance(m) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(m.cell_count())
	dist.fill(-1)
	var queue := PackedInt32Array()
	for i in m.cell_count():
		if (m.water[i] & WorldMap.WATER_SEA) != 0:
			dist[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		var x: int = i % m.width
		var y: int = i / m.width
		for d in DIRS8.slice(0, 4):
			var nx: int = x + d.x
			var ny: int = y + d.y
			if m.in_bounds(nx, ny) and dist[m.index(nx, ny)] < 0:
				dist[m.index(nx, ny)] = dist[i] + 1
				queue.append(m.index(nx, ny))
	return dist


## Климат на придуманной карте w×h: суша там, где land(x, y) > 0 (высота — это значение), остальное море.
## Возвращает карту с температурой и влажностью.
func _synthetic_climate(w: int, h: int, land: Callable):
	var g = WorldGenerator.new()
	g.map = WorldMap.new(w, h, 16)
	g.rng = RandomNumberGenerator.new()
	g.rng.seed = 7
	g.w = w
	g.h = h
	g.n = w * h
	g.elevation.resize(w * h)
	g.ocean.resize(w * h)
	for y in h:
		for x in w:
			var e: float = land.call(x, y)
			g.elevation[y * w + x] = e if e > 0.0 else -0.2
			g.ocean[y * w + x] = 0 if e > 0.0 else 1
	g.dist_to_ocean.resize(w * h)
	for y in h:
		for x in w:
			var d := 0
			while d < 64 and _all_land(g, x, y, d + 1):
				d += 1
			g.dist_to_ocean[y * w + x] = d + 1 if g.ocean[y * w + x] == 0 else 0
	Climate.generate(g)
	return g.map


## Все клетки на расстоянии d (квадрат) — суша.
func _all_land(g, x: int, y: int, d: int) -> bool:
	for k in range(-d, d + 1):
		for p in [Vector2i(x + k, y - d), Vector2i(x + k, y + d), Vector2i(x - d, y + k), Vector2i(x + d, y + k)]:
			if p.x < 0 or p.y < 0 or p.x >= g.w or p.y >= g.h or g.ocean[p.y * g.w + p.x] == 1:
				return false
	return true


## Средняя влажность прямоугольника карты.
func _mean_moisture(m, r: Rect2i) -> float:
	var sum := 0.0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			sum += m.moisture[m.index(x, y)]
	return sum / float(r.get_area())


## Дождевая тень (#197): материк в поясе западных ветров (35–60° с. ш.) с хребтом с севера на юг —
## наветренная сторона (запад) хребта влажнее подветренной (восток).
func test_climate_rain_shadow() -> void:
	var w := 192
	var h := 128
	var y0 := int((-60.0 + 90.0) / 180.0 * h)
	var y1 := int((-35.0 + 90.0) / 180.0 * h)
	var land := func(x: int, y: int) -> float:
		if x < 24 or x >= 168 or y < y0 - 6 or y >= y1 + 6:
			return 0.0
		return 0.8 if absi(x - 80) <= 3 else 0.08
	var m = _synthetic_climate(w, h, land)
	var windward := _mean_moisture(m, Rect2i(62, y0, 12, y1 - y0))
	var lee := _mean_moisture(m, Rect2i(88, y0, 12, y1 - y0))
	_check(Climate.westerly(-45.0), "в умеренных широтах ветер с запада")
	_check(windward > lee * 1.3, "за хребтом сухо: наветренный склон %.2f, подветренный %.2f" % [windward, lee])
	# Тот же мир с теми же числами — тот же климат.
	var m2 = _synthetic_climate(w, h, land)
	_check(m2.moisture == m.moisture and m2.temperature == m.temperature, "климат детерминирован")
	_done()


## Субтропики (#197): материк у 15–35° с. ш. — восточный берег (пассаты с моря, тёплое течение) влажнее
## западного (ветер с суши, холодное течение); у западного берега море холоднее, чем у восточного.
func test_climate_subtropical_coasts() -> void:
	var w := 192
	var h := 128
	var y0 := int((-35.0 + 90.0) / 180.0 * h)
	var y1 := int((-15.0 + 90.0) / 180.0 * h)
	var land := func(x: int, y: int) -> float:
		return 0.08 if x >= 48 and x < 144 and y >= y0 - 4 and y < y1 + 4 else 0.0
	var m = _synthetic_climate(w, h, land)
	var west := _mean_moisture(m, Rect2i(48, y0, 6, y1 - y0))
	var east := _mean_moisture(m, Rect2i(138, y0, 6, y1 - y0))
	_check(east > west * 1.2, "восточный берег влажнее западного (%.2f против %.2f)" % [east, west])
	var sea_w := 0.0
	var sea_e := 0.0
	for y in range(y0, y1):
		sea_w += m.temperature[m.index(44, y)]
		sea_e += m.temperature[m.index(147, y)]
	_check(
		sea_w < sea_e - 2.0 * (y1 - y0),
		"у западного берега холодное течение (%.1f против %.1f °C)" % [sea_w / (y1 - y0), sea_e / (y1 - y0)]
	)
	_done()


func test_worldgen_features() -> void:
	var m = _gen_world(1, 1, false).map
	for kind in ["continent", "range", "river", "lake"]:
		var list: Array = m.features_of(kind)
		_check(not list.is_empty(), "в стандартном мире есть объекты вида %s" % kind)
		for f in list:
			if not f.has("name"):
				_fail("у объекта %s нет поля под название" % kind)
				break
	_done()


## Крайние параметры (крошечный мир, много континентов, крайний уровень моря) не ломают генерацию.
func test_worldgen_extreme_params() -> void:
	for d in [
		{"width": 16, "height": 16, "continents": 16},
		{"width": 16, "height": 16, "sea_level": 1.0},
		{"width": 40, "height": 20, "sea_level": -1.0},
		{"width": 64, "height": 32, "continents": 3}
	]:
		d["seed"] = 3
		var w = GameWorld.new(d)
		var m = w.map
		_check(m.biome.size() == m.cell_count() and m.forest.size() == m.cell_count(), "мир %s создан целиком" % str(d))
		_check(m.is_sea(0, 0), "мир %s: край карты — море" % str(d))
	_done()


## Переходы между биомами (отображение): тесты в tests/test_ecotone.gd.
func test_ecotone() -> void:
	EcotoneTests.new(self).run_all()
	_done()


## Графика первых эпох (отображение): тесты в tests/test_early.gd.
func test_early() -> void:
	EarlyTests.new(self).run_all()
	_done()


## Стиль интерфейса (отображение): тесты в tests/test_ui.gd.
func test_ui() -> void:
	UiTests.new(self).run_all()
	_done()


## Главное меню и создание мира (#187): тесты в tests/test_menu.gd.
func test_menu() -> void:
	MenuTests.new(self).run_all()
	_done()


## Настройки и отчёт об ошибке (#189).
func test_settings() -> void:
	SettingsTests.new(self).run_all()
	_done()


## Минимальная цель Iris Xe (#233): пресет «Низкое», автовыбор, проверка производительности.
func test_perf() -> void:
	PerfTests.new(self).run_all()
	_done()


## Лента событий и списки мира (#190).
func test_feed() -> void:
	FeedTests.new(self).run_all()
	_done()


## Сохранение и загрузка мира (#188): точное восстановление, слоты, старый формат, список.
func test_save() -> void:
	SaveTests.new(self).run_all()
	_done()


## Перемотка до эпохи (#191): остановка в день события, детерминированность, сводка, окно.
func test_fast_forward() -> void:
	FastForwardTests.new(self).run_all()
	_done()


## Звери в лаборатории природы не застревают за краем дорожки после долгого кадра (баг #42).
func test_art_lab_walkers_stay_on_path() -> void:
	# Шаг за край: позиция в пределах, направление — обратно в полосу.
	var st: Vector2 = ArtLab.walk_step(830.0, 1, 18.0, 760.0, 840.0)
	_check(is_equal_approx(st.x, 840.0) and int(st.y) == -1, "за правым краем — на краю и влево")
	st = ArtLab.walk_step(770.0, -1, 100.0, 760.0, 840.0)
	_check(is_equal_approx(st.x, 760.0) and int(st.y) == 1, "за левым краем — на краю и вправо")
	st = ArtLab.walk_step(800.0, 1, 5.0, 760.0, 840.0)
	_check(is_equal_approx(st.x, 805.0) and int(st.y) == 1, "внутри дорожки — идёт дальше")
	# Сценарий из бага: один долгий кадр, потом 10 секунд обычных — звери на своих дорожках и ходят.
	var lab = ArtLab.new()
	var layer := Node2D.new()
	lab.add_child(layer)
	lab.add_walker(layer, "wolf", Vector2(800, 120), 1, 760.0, 840.0)
	lab.add_walker(layer, "deer", Vector2(400, 230), -1, 340.0, 470.0)
	lab.add_walker(layer, "hare", Vector2(540, 250), 1, 470.0, 620.0)
	var start := {}
	lab.step_walkers(4.0)
	for i in 600:
		lab.step_walkers(1.0 / 60.0)
		if i == 299:
			for w in lab.walkers:
				start[w.kind] = w.sprite.position.x
	for w in lab.walkers:
		var x: float = w.sprite.position.x
		_check(x >= w.min_x and x <= w.max_x, "%s на дорожке: x=%.1f [%.1f, %.1f]" % [w.kind, x, w.min_x, w.max_x])
		_check(not is_equal_approx(x, start[w.kind]), "%s не стоит на месте" % w.kind)
	lab.free()
	_done()


## Гладкая карта мира и подписи (#59): tests/test_world_map_view.gd.
func test_world_map_view() -> void:
	WorldMapViewTests.new(self).run_all()
	_done()


## Детальная местность вблизи (#34): tests/test_terrain_chunks.gd.
func test_terrain_chunks() -> void:
	TerrainChunksTests.new(self).run_all()
	_done()


## 3D-карта мира (#217): tests/test_world3d.gd.
func test_world3d() -> void:
	World3DTests.new(self).run_all()
	_done()


## Поселения, государства и подписи на 3D-карте (#218): tests/test_world3d_settlements.gd.
func test_world3d_settlements() -> void:
	World3DSettlementsTests.new(self).run_all()
	_done()


## Планировка поселения по районам (#237): tests/test_district_plan.gd.
func test_district_plan() -> void:
	DistrictPlanTests.new(self).run_all()
	_done()


## Поселение вблизи и переход через облака (#219): tests/test_world3d_close.gd.
func test_world3d_close() -> void:
	World3DCloseTests.new(self).run_all()
	_done()


## Горы с эрозией, реки, смена суток и постройки пробы в 3D-карте (#230): tests/test_world3d_mountains.gd.
func test_world3d_mountains() -> void:
	World3DMountainsTests.new(self).run_all()
	_done()


# ---------------------------------------------------------------- животные (этап F, #35)


func test_animals() -> void:
	AnimalsTests.new(self).run_all()
	_done()


func test_people() -> void:
	PeopleTests.new(self).run_all()
	_done()


## Стоянки общин вблизи (#116): tests/test_camps.gd.
func test_camps() -> void:
	CampsTests.new(self).run_all()
	_done()


## Генератор планировки поселения и жители прототипа на ней (#13): tests/test_settlement_layout.gd.
func test_settlement_layout() -> void:
	SettlementLayoutTests.new(self).run_all()
	_done()


## Цикл дня и ночи на карте мира и звук открытого моря (#105): tests/test_day_cycle.gd.
func test_day_cycle() -> void:
	DayCycleTests.new(self).run_all()
	_done()


## Бессточные солёные озёра и солончаки (#55): tests/test_lakes.gd.
func test_lakes() -> void:
	LakesTests.new(self).run_all()
	_done()


func test_food() -> void:
	FoodTests.new(self).run_all()
	_done()


## Графики истории (#192): tests/test_history_charts.gd.
func test_history_charts() -> void:
	HistoryChartsTests.new(self).run_all()
	_done()


## Технологии, эпохи и оседание (этап G3, #102): tests/test_tech.gd.
func test_tech() -> void:
	TechTests.new(self).run_all()
	_done()


## Рост поселений, обмен, профессии, культура, вера, летопись (этап G4, #103): tests/test_society.gd.
func test_society() -> void:
	SocietyTests.new(self).run_all()
	_done()


## Государства: мирное объединение родов, правители, территория (этап H1, #148): tests/test_states.gd.
func test_states() -> void:
	StatesTests.new(self).run_all()
	_done()


## Карточки государства, поселения и рода, летопись государства, легенда карты (этап I1, #150): tests/test_cards.gd.
func test_cards() -> void:
	CardsTests.new(self).run_all()
	_done()


# ---------------------------------------------------------------- названия и моря (#40)


## Все объекты названы, названия не повторяются, у каждого есть язык, год и место подписи.
func test_geo_names_unique() -> void:
	for cfg in [[1, 1], [3, 4]]:
		var m = _gen_world(cfg[0], cfg[1], false).map
		_check(m.languages.has(WorldMap.LANGUAGE_ANCIENT), "seed %d: у мира есть древний язык" % cfg[0])
		var seen := {}
		var dups := 0
		var bad := 0
		for f in m.features:
			var name: String = f.get("name", "")
			if (
				name == ""
				or f.get("title", "") == ""
				or f.get("language", "") != WorldMap.LANGUAGE_ANCIENT
				or f.get("year", -1) != GeoNames.ANCIENT_YEAR
				or not f.has("label")
				or not f.has("label_angle")
			):
				bad += 1
				continue
			var lp: Vector2 = f["label"]
			if lp.x < 0 or lp.y < 0 or lp.x > m.width or lp.y > m.height:
				bad += 1
			if seen.has(name.to_lower()):
				dups += 1
			seen[name.to_lower()] = true
			if not GeoNames.NAME_KINDS.has(f["kind"]):
				bad += 1
		_check(
			bad == 0,
			(
				"seed %d: у всех %d объектов есть название, язык, год и подпись (без них %d)"
				% [cfg[0], m.features.size(), bad]
			)
		)
		_check(dups == 0, "seed %d: названия не повторяются (повторов %d)" % [cfg[0], dups])
	_done()


## Один seed — одни и те же названия; другой seed — другие.
func test_geo_names_deterministic() -> void:
	var a = GameWorld.new({"seed": 9, "width": 256, "height": 128})
	var b = GameWorld.new({"seed": 9, "width": 256, "height": 128})
	var c = GameWorld.new({"seed": 10, "width": 256, "height": 128})
	var na := []
	var nb := []
	var nc := []
	for f in a.map.features:
		na.append(f["kind"] + ":" + f["name"])
	for f in b.map.features:
		nb.append(f["kind"] + ":" + f["name"])
	for f in c.map.features:
		nc.append(f["kind"] + ":" + f["name"])
	_check(na == nb, "одинаковый seed — одинаковые названия")
	_check(na != nc, "другой seed — другие названия")
	_check(a.map.sea_region == b.map.sea_region, "одинаковый seed — одинаковые моря")
	_done()


## Древний язык мира: семья выбирается по seed (решение владельца 21.12, #73) — разные seed звучат
## по-разному, один seed всегда даёт тот же язык и те же названия.
func test_ancient_language_by_seed() -> void:
	var families := {}
	for s in range(1, 13):
		var m = GameWorld.new({"seed": s, "width": 64, "height": 32}).map
		var lang = m.languages[WorldMap.LANGUAGE_ANCIENT]
		families[lang.family] = true
	_check(families.size() >= 4, "разные seed — разные семьи древнего языка: %s" % str(families.keys()))
	var a = GameWorld.new({"seed": 7, "width": 128, "height": 64}).map
	var b = GameWorld.new({"seed": 7, "width": 128, "height": 64}).map
	var same: bool = a.languages[WorldMap.LANGUAGE_ANCIENT].family == b.languages[WorldMap.LANGUAGE_ANCIENT].family
	same = same and a.features.size() == b.features.size()
	for k in mini(a.features.size(), b.features.size()):
		if a.features[k]["title"] != b.features[k]["title"]:
			same = false
	_check(same, "один seed — та же семья и те же названия")
	var unnamed := 0
	for f in a.features:
		if String(f["name"]).is_empty() or f["language"] != WorldMap.LANGUAGE_ANCIENT:
			unnamed += 1
	_check(unnamed == 0, "все объекты названы на древнем языке (без названия: %d)" % unnamed)
	_done()


## Каждая клетка моря принадлежит ровно одной области (океан, море или залив); число морей разумно.
func test_geo_seas_cover_ocean() -> void:
	for cfg in [[1, 1, 3, 40], [2, 1, 3, 40], [3, 4, 4, 60], [8, 4, 4, 60]]:
		var m = _gen_world(cfg[0], cfg[1], false).map
		var regions := {}
		for f in m.features:
			if SEA_KINDS.has(f["kind"]):
				_check(not regions.has(f["region"]), "seed %d: область %d описана один раз" % [cfg[0], f["region"]])
				regions[f["region"]] = f
		var counted := {}
		var bad := 0
		for i in m.cell_count():
			var r: int = m.sea_region[i]
			var is_sea: bool = (m.water[i] & WorldMap.WATER_SEA) != 0
			if is_sea != (r >= 0) or (is_sea and not regions.has(r)):
				bad += 1
			elif is_sea:
				counted[r] = counted.get(r, 0) + 1
		_check(
			bad == 0,
			"seed %d: каждая клетка моря — ровно в одной области, суша — ни в одной (нарушений %d)" % [cfg[0], bad]
		)
		var sizes_ok := true
		for r in regions:
			sizes_ok = sizes_ok and counted.get(r, 0) == regions[r]["cells"]
		_check(sizes_ok, "seed %d: размер области совпадает с числом её клеток" % cfg[0])
		var seas: int = m.features_of("sea").size() + m.features_of("bay").size()
		_check(
			seas >= cfg[2] and seas <= cfg[3],
			"seed %d, континентов %d: морей и заливов %d (ожидается %d…%d)" % [cfg[0], cfg[1], seas, cfg[2], cfg[3]]
		)
		_check(m.features_of("ocean").size() >= 1, "seed %d: есть хотя бы один океан" % cfg[0])
	_done()


## Есть все виды объектов из задачи; реки — с руслом, горы и реки — с подписью вдоль.
func test_geo_feature_kinds() -> void:
	var kinds := {}
	for s in [1, 2]:
		for f in _gen_world(s, 1, false).map.features:
			kinds[f["kind"]] = true
	for k in GeoNames.NAME_KINDS:
		_check(kinds.has(k), "в мирах seed 1 и 2 есть объекты вида %s" % k)
	var bad_river := 0
	var tributaries := 0  # притоки ищем в мирах seed 1–3: в отдельном мире их может не быть
	for s in [1, 2, 3]:
		for f in _gen_world(s, 1, false).map.features_of("river"):
			if f.has("tributary_of"):
				tributaries += 1
	var m = _gen_world(1, 1, false).map
	for f in m.features_of("river"):
		var pts: PackedVector2Array = f.get("points", PackedVector2Array())
		if pts.size() < 2:
			bad_river += 1
			continue
		var mouth := Vector2(f["mouth"]) + Vector2(0.5, 0.5)
		if pts[0] != mouth:
			bad_river += 1
		for p in pts:
			if not m.is_river(int(p.x), int(p.y)):
				bad_river += 1
				break
	_check(bad_river == 0, "русла рек идут от устья по клеткам реки (нарушений %d)" % bad_river)
	_check(tributaries > 0, "у крупных рек названы притоки (%d)" % tributaries)
	var bad_angle := 0
	for f in m.features:
		if absf(f["label_angle"]) > PI / 2.0 + 0.001:
			bad_angle += 1
	_check(bad_angle == 0, "подписи не перевёрнуты вверх ногами")
	_done()


## Подпись континента лежит на его суше, подпись озера — на озере, даже у изогнутых (#64).
## Seed 5 и 8 (один континент) и seed 3 (четыре) раньше давали подпись континента на озере,
## seed 1, 3, 6, 7 — подпись озера на суше.
func test_geo_labels_inside() -> void:
	var bad_cont := []
	var bad_lake := []
	var conts := 0
	var lakes := 0
	var dry := WorldMap.WATER_LAKE | WorldMap.WATER_SEA  # подпись континента — не на озере и не в море
	for cfg in [[1, 1], [2, 1], [3, 1], [4, 1], [5, 1], [6, 1], [7, 1], [8, 1], [9, 1], [10, 1], [3, 4], [8, 4]]:
		var key := "%d/%d/false" % cfg
		var m = (
			_gen_cache[key].map if _gen_cache.has(key) else GameWorld.new({"seed": cfg[0], "continents": cfg[1]}).map
		)
		for f in m.features:
			if f["kind"] != "continent" and f["kind"] != "lake":
				continue
			var lp: Vector2 = f["label"]
			var x := int(lp.x)
			var y := int(lp.y)
			var inside: bool = x >= 0 and y >= 0 and x < m.width and y < m.height
			if f["kind"] == "continent":
				conts += 1
				if not inside or m.continent[y * m.width + x] != f["id"] or m.water[y * m.width + x] & dry != 0:
					bad_cont.append("seed %d/%d «%s» (%d,%d)" % [cfg[0], cfg[1], f["name"], x, y])
			else:
				lakes += 1
				if not inside or (m.water[y * m.width + x] & WorldMap.WATER_LAKE) == 0:
					bad_lake.append("seed %d/%d «%s» (%d,%d)" % [cfg[0], cfg[1], f["name"], x, y])
	_check(bad_cont.is_empty(), "подпись каждого из %d континентов — на его суше (мимо: %s)" % [conts, bad_cont])
	_check(bad_lake.is_empty(), "подпись каждого из %d озёр — на озере (мимо: %s)" % [lakes, bad_lake])
	# Леса, пустыни, острова (#69): подпись на своём массиве и в его глубине, а не на краю.
	var massifs := 0
	var bad_massif := []
	for cfg in [[1, 1], [2, 1], [3, 1], [7, 1]]:
		var key := "%d/%d/false" % cfg
		var m = (
			_gen_cache[key].map if _gen_cache.has(key) else GameWorld.new({"seed": cfg[0], "continents": cfg[1]}).map
		)
		for f in m.features:
			var pred: Callable
			var dirs8 := false
			match f["kind"]:
				"forest", "desert":
					var b: int = f["biome"]
					pred = func(i): return m.biome[i] == b
				"island":
					pred = func(i): return m.continent[i] == WorldMap.ISLAND
					dirs8 = true
				_:
					continue
			massifs += 1
			var lp: Vector2 = f["label"]
			var d := _label_depth(m, Vector2i(lp), pred, dirs8)
			if d.x < 0 or (d.y >= 3 and d.x * 2 < d.y):
				bad_massif.append(
					"seed %d %s «%s» (%d,%d) глубина %d из %d" % [cfg[0], f["kind"], f["name"], lp.x, lp.y, d.x, d.y]
				)
	_check(
		bad_massif.is_empty(),
		"подпись каждого из %d лесов, пустынь и островов — в глубине массива (на краю: %s)" % [massifs, bad_massif]
	)
	_done()


## Глубина клетки p в её области (связной по pred, 4 или 8 соседей): x — шагов до края у p (-1 — p не в области),
## y — наибольшая глубина в области. Край — клетка, у которой хоть один из 8 соседей не в области.
func _label_depth(m, p: Vector2i, pred: Callable, dirs8: bool) -> Vector2i:
	var w: int = m.width
	var h: int = m.height
	if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h or not pred.call(p.y * w + p.x):
		return Vector2i(-1, 0)
	var dirs: Array = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	var dirs_all: Array = dirs + [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	var inside := {p.y * w + p.x: true}
	var stack: Array = [p.y * w + p.x]
	while not stack.is_empty():
		var c: int = stack.pop_back()
		for d in dirs_all if dirs8 else dirs:
			var nx: int = c % w + d.x
			var ny: int = c / w + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if not inside.has(ni) and pred.call(ni):
				inside[ni] = true
				stack.append(ni)
	var depth := {}
	var queue: Array = []
	for c in inside:
		for d in dirs_all:
			var nx: int = c % w + d.x
			var ny: int = c / w + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h or not inside.has(ny * w + nx):
				depth[c] = 0
				queue.append(c)
				break
	var head := 0
	var deepest := 0
	while head < queue.size():
		var c: int = queue[head]
		head += 1
		for d in dirs_all:
			var ni: int = (c / w + d.y) * w + c % w + d.x
			if inside.has(ni) and not depth.has(ni):
				depth[ni] = depth[c] + 1
				deepest = maxi(deepest, depth[ni])
				queue.append(ni)
	return Vector2i(depth[p.y * w + p.x], deepest)


## Быстрая проверка качества мира на 5 seed (медленный прогон на 50 мирах — tests/worldgen_report.gd):
## доля суши в разумных пределах, вода всюду стекает вниз и доходит до моря, нет озёр на склонах,
## биомы на своих широтах, континентов столько, сколько задано (не слиплись и не пропали).
func test_worldgen_quality_5_seeds() -> void:
	var cfgs := [[11, 1], [12, 2], [13, 4], [14, 1], [15, 2]]
	var polar_land := 0  # суша у полюсов на всех seed: без неё проверка жарких биомов холостая
	var polar_world = null  # мир с сушей у полюсов — для проверки, что правило ловит ошибку
	for cfg in cfgs:
		var m = _gen_world(cfg[0], cfg[1]).map
		var tag := "seed %d, континентов %d" % [cfg[0], cfg[1]]
		var land: float = m.land_fraction()
		var land_ok := land > WorldgenChecks.MIN_LAND and land < WorldgenChecks.MAX_LAND
		_check(land_ok, "%s: суши %.0f%%" % [tag, land * 100.0])
		var dr: Dictionary = WorldgenChecks.check_drainage(m)
		_check(dr["uphill"] == 0, "%s: вода не течёт вверх (нарушений %d)" % [tag, dr["uphill"]])
		var drain_msg := "%s: из каждой клетки суши вода доходит до моря (без стока %d, петель %d)"
		_check(dr["dead_end"] == 0 and dr["loops"] == 0, drain_msg % [tag, dr["dead_end"], dr["loops"]])
		_check(dr["river_dead_end"] == 0, "%s: реки не обрываются на суше (%d)" % [tag, dr["river_dead_end"]])
		var lk: Dictionary = WorldgenChecks.check_lakes(m)
		_check(lk["lakes_on_slope"] == 0, "%s: озёр на склонах нет (%d)" % [tag, lk["lakes_on_slope"]])
		var bz: Dictionary = WorldgenChecks.check_biome_zones(m)
		polar_land += int(bz["polar_land"])
		if polar_world == null and int(bz["polar_land"]) > 0:
			polar_world = m
		var pole_msg := "%s: у полюсов нет жарких биомов (%.1f%%)"
		_check(bz["hot_near_poles"] <= WorldgenChecks.MISPLACED_SHARE, pole_msg % [tag, bz["hot_near_poles"] * 100.0])
		var eq_msg := "%s: у экватора нет тундры и тайги (%.1f%%)"
		_check(
			bz["cold_near_equator"] <= WorldgenChecks.MISPLACED_SHARE, eq_msg % [tag, bz["cold_near_equator"] * 100.0]
		)
		var cs: Dictionary = WorldgenChecks.continent_shapes(m)
		_check(cs["continents_found"] == cfg[1], "%s: найдено континентов %d" % [tag, cs["continents_found"]])
	_check(polar_land > 0, "хотя бы на одном seed есть суша у полюсов (%d клеток)" % polar_land)
	if polar_world != null:
		# Правило «у полюсов нет жарких биомов» срабатывает: превращаем полярную сушу в джунгли.
		var pm = polar_world
		for y in pm.height:
			if absf(Climate.latitude(y, pm.height)) <= WorldgenChecks.POLAR_LAT:
				continue
			for x in pm.width:
				var pi: int = pm.index(x, y)
				if pm.biome[pi] != WorldMap.BIOME_NONE:
					pm.biome[pi] = WorldMap.BIOME_JUNGLE
		var hot: float = WorldgenChecks.check_biome_zones(pm)["hot_near_poles"]
		_check(hot > WorldgenChecks.MISPLACED_SHARE, "проверка замечает джунгли у полюсов (%.0f%%)" % (hot * 100.0))
	# Проверки сами ловят ошибки: испорченная карта даёт нарушения.
	var bad = GameWorld.new({"seed": 11, "width": 64, "height": 32}).map
	var land_cell := -1
	for i in bad.cell_count():
		if bad.water[i] == WorldMap.WATER_NONE and bad.flow_to[i] >= 0:
			land_cell = i
			break
	_check(land_cell >= 0, "в маленьком мире есть суша")
	if land_cell < 0:
		_done()
		return
	bad.heights[bad.flow_to[land_cell]] = bad.heights[land_cell] + 1.0
	_check(WorldgenChecks.check_drainage(bad)["uphill"] > 0, "проверка стока замечает воду, текущую вверх")
	bad.flow_to[land_cell] = WorldMap.NO_CELL
	_check(WorldgenChecks.check_drainage(bad)["dead_end"] > 0, "проверка стока замечает клетку без стока")
	_done()


## Разнообразные материки (#56): заливы и полуострова (берег изрезан, суша не выпуклое пятно),
## континенты разного размера, но без крошечных. До #56 на этих мирах: выпуклость в среднем 0,91,
## изрезанность берега 1,2, у 4 континентов меньший к большему 0,41–0,63.
func test_worldgen_continent_shapes() -> void:
	var solid_sum := 0.0
	var coast_sum := 0.0
	var count := 0
	for cfg in [[12, 2], [13, 4], [15, 2], [16, 4]]:
		var cs: Dictionary = WorldgenChecks.continent_shapes(_gen_world(cfg[0], cfg[1]).map)
		var tag := "seed %d, континентов %d" % [cfg[0], cfg[1]]
		for k in cs["coast_index"].size():
			coast_sum += cs["coast_index"][k]
			solid_sum += cs["solidity"][k]
			count += 1
			_check(cs["coast_index"][k] > SHAPE_MIN_COAST, "%s: берег изрезан (%.2f)" % [tag, cs["coast_index"][k]])
		_check(
			cs["size_ratio"] > SHAPE_MIN_SIZE_RATIO, "%s: нет крошечных континентов (%.2f)" % [tag, cs["size_ratio"]]
		)
		if cfg[1] == 4:
			_check(
				cs["size_ratio"] < 0.5,
				"%s: крупный континент хотя бы вдвое больше мелкого (%.2f)" % [tag, cs["size_ratio"]]
			)
	var solid := solid_sum / maxf(1.0, count)
	var coast := coast_sum / maxf(1.0, count)
	_check(solid < SHAPE_MAX_SOLIDITY, "в среднем заливы и полуострова: выпуклость %.2f" % solid)
	_check(coast > SHAPE_MIN_MEAN_COAST, "в среднем берег изрезан: %.2f" % coast)
	_done()


## Ночной прогон истории (#47): правила тревог и метрики короткого прогона.
func test_history_alarms() -> void:
	var pop := {"id": "deer", "title": "олени", "min": 0.0, "max": 1000.0, "population": true}
	var share := {"id": "forest", "title": "лес", "min": 0.0, "max": 1.0}
	_check(HistoryRun.check(pop, 100.0, 120.0, 5).is_empty(), "обычная численность — без тревоги")
	_check(HistoryRun.check(pop, 0.0, 120.0, 5).contains("вымерли"), "вид вымер — тревога")
	_check(HistoryRun.check(pop, 990.0, 90.0, 5).contains("рост"), "рост в 10 раз — тревога")
	_check(HistoryRun.check(pop, 2000.0, 1500.0, 5).contains("вне пределов"), "выше предела — тревога")
	_check(HistoryRun.check(share, -0.1, 0.5, 5).contains("вне пределов"), "доля меньше 0 — тревога")
	_check(HistoryRun.check(share, NAN, 0.5, 5).contains("не число"), "не число — тревога")
	_check(HistoryRun.check(share, 0.0, 0.0, 5).is_empty(), "ноль у доли — не «вымерли»")
	var hr = HistoryRun.new()
	var res: Dictionary = hr.run_world(1, 1, 2)
	_check(res["alarms"].is_empty(), "короткий прогон seed 1 без тревог: %s" % str(res["alarms"]))
	var lines: PackedStringArray = String(res["csv"]).strip_edges().split("\n")
	_check(lines.size() == 4, "CSV: заголовок и строка на каждый год (0…2): %d" % lines.size())
	_check(lines[0].begins_with("year,temperature") and lines[0].contains("deer"), "в CSV есть климат и звери")
	_check(lines[0].contains("people") and lines[0].contains("satiety"), "в CSV есть люди и сытость (G2)")
	_check(lines[0].contains("crowding"), "в CSV есть теснота общин")
	var cols: PackedStringArray = lines[0].split(",")
	var crowd0 := float(lines[1].split(",")[cols.find("crowding")])
	_check(crowd0 > 0.0 and crowd0 < HistoryRun.CROWD_MAX, "теснота в начале — в пределах: %.2f" % crowd0)
	var crowded: Dictionary = hr.run_world(1, 1, 1, "crowding")
	_check(crowded["alarms"].size() == 1, "сломанная теснота даёт тревогу: %s" % str(crowded["alarms"]))
	var broken: Dictionary = hr.run_world(1, 1, 1, "wolf")
	_check(broken["alarms"].size() == 1, "сломанная метрика даёт одну тревогу: %s" % str(broken["alarms"]))
	hr.free()
	_done()


## Бенчмарк скорости и памяти (#45): замер даёт все числа, сравнение ловит замедление и не шумит.
func test_benchmark() -> void:
	var small := {"width": 128, "height": 64, "chunk_size": 32}
	var r: Dictionary = Benchmark.measure([77], 1, 1, small)
	var ms: Dictionary = r["measures"]
	for key in Benchmark.MEASURES:
		_check(ms.has(key), "в замере есть %s" % key)
		if ms.has(key):
			_check(float(ms[key]["value"]) >= 0.0, "%s не отрицательный" % key)
	_check(ms.has("worldgen_ms") and float(ms["worldgen_ms"]["value"]) > 0.0, "генерация мира заняла время")
	_check(ms.has("peak_memory_mb") and float(ms["peak_memory_mb"]["value"]) > 0.0, "пиковая память больше нуля")
	_check(is_equal_approx(Benchmark.median([5, 1, 3]), 3.0), "медиана нечётного списка")
	_check(is_equal_approx(Benchmark.median([4, 1, 3, 2]), 2.5), "медиана чётного списка")
	# Сравнение на подставных числах: медиана по запускам, порог, шум, состав систем.
	var base := [
		_bench({"worldgen_ms": 2000.0, "step_day_us": 1.0}), _bench({"worldgen_ms": 2100.0, "step_day_us": 1.0})
	]
	base.append(_bench({"worldgen_ms": 9000.0, "step_day_us": 1.0}))  # один выброс не решает
	var same: Dictionary = Benchmark.compare(base, [_bench({"worldgen_ms": 2150.0, "step_day_us": 3.0})])
	_check(same["regressions"] == 0, "+2% генерации и +2 мкс шага (шум) — не замедление")
	var slow: Dictionary = Benchmark.compare(base, [_bench({"worldgen_ms": 2700.0, "step_day_us": 1.0})])
	_check(slow["regressions"] == 1, "+29% генерации — замедление")
	_check(_bench_status(slow, "worldgen_ms") == "slower", "медленнее помечена генерация")
	var fast: Dictionary = Benchmark.compare(base, [_bench({"worldgen_ms": 1000.0, "step_day_us": 1.0})])
	_check(_bench_status(fast, "worldgen_ms") == "faster", "вдвое быстрее — «быстрее»")
	var other := _bench({"worldgen_ms": 2100.0, "step_day_us": 500.0, "system_animals_us": 800.0})
	other["measures"]["step_day_us"]["signature"] = "другие системы"
	var changed: Dictionary = Benchmark.compare(base, [other])
	_check(changed["regressions"] == 0, "новая система — не замедление")
	_check(_bench_status(changed, "step_day_us") == "systems_changed", "шаг с другим составом систем не сравнивается")
	_check(_bench_status(changed, "system_animals_us") == "new", "замер новой системы — «новый»")
	_check(Benchmark.report(base, [other]).contains("| Генерация мира"), "таблица было → стало")
	_done()


func _bench(values: Dictionary) -> Dictionary:
	var ms := {}
	for key in values:
		ms[key] = {"value": values[key], "signature": "день 0, месяц 0, год 0"}
	return {"measures": ms}


func _bench_status(c: Dictionary, key: String) -> String:
	for row in c["rows"]:
		if row["key"] == key:
			return row["status"]
	return ""

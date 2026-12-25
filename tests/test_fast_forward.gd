extends RefCounted
## Тесты перемотки до эпохи (#191): остановка ровно в день события, детерминированность (мир после перемотки —
## тот же, что прожил столько же дней обычным ходом), отмена и предел лет, сводка по вкладкам, окно перемотки.
## Подключены в run_tests.gd (test_fast_forward).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const FastForward = preload("res://scripts/sim/fast_forward.gd")
const FastForwardPanel = preload("res://scripts/view/ui/fast_forward_panel.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")

## Малый мир, где первое государство появляется быстро (около 80-го года).
const WORLD := {"seed": 77, "width": 128, "height": 64, "chunk_size": 32}
const TABS := ["states", "peoples", "faiths", "techs", "economy", "nature", "population"]
const LIMIT_YEARS := 2

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_targets()
	var w = GameWorld.new(WORLD)
	var ff := _run_to(w, FastForward.TARGET_STATE, 30)
	test_stops_on_event(ff)
	test_summary(ff)
	test_panel(ff)
	test_already_reached(w)
	test_era_target()
	test_cancel_and_limit()


## Перемотать мир w до цели target порциями по chunk дней.
static func _run_to(w, target: String, chunk: int) -> FastForward:
	var ff := FastForward.new()
	ff.start(w, target)
	while not ff.run(chunk):
		pass
	return ff


func test_targets() -> void:
	var ids: Array = []
	for t in FastForward.targets():
		ids.append(t["id"])
		runner._check(t["title"] != "" and t["title"] != t["id"], "у цели %s есть название" % t["id"])
	for id in ["tribe", "farmers", "copper", FastForward.TARGET_STATE, FastForward.TARGET_EARLY_STATE]:
		runner._check(ids.has(id), "цель перемотки «%s» есть в списке" % id)
	runner._check(not ids.has("clan"), "первой эпохи (она у всех с начала) среди целей нет")


## Перемотка останавливается в тот день, когда появилось первое государство: днём раньше его не было.
## Мир после перемотки (порциями по 30 дней) совпадает с миром, прожившим столько же дней обычным ходом.
func test_stops_on_event(ff: FastForward) -> void:
	runner._check(ff.status == FastForward.Status.REACHED, "перемотка до первого государства дошла до цели")
	var days := ff.days_passed()
	runner._check(days > 0, "перемотка прожила дни: %d" % days)
	runner._check(not ff.result.is_empty() and ff.result["who"] == "state", "цель достигло государство")
	runner._check(ff.world.states.alive_states().size() > 0, "в мире есть государство")
	var w2 = GameWorld.new(WORLD)
	w2.step_days(days - 1)
	runner._check(FastForward.reached(w2, FastForward.TARGET_STATE).is_empty(), "днём раньше государства не было")
	w2.step_day()
	var r := FastForward.reached(w2, FastForward.TARGET_STATE)
	runner._check(r == ff.result, "в день остановки государство есть, то же самое: %s" % str(r))
	runner._check(
		var_to_bytes(SaveCodec.encode(w2)) == var_to_bytes(SaveCodec.encode(ff.world)),
		"мир после перемотки совпадает с миром, прожившим %d дней обычным ходом" % days
	)
	# Порции другой длины — тот же день остановки.
	var ff3 := _run_to(GameWorld.new(WORLD), FastForward.TARGET_STATE, 7)
	runner._check(ff3.days_passed() == days, "порциями по 7 дней — тот же день: %d" % ff3.days_passed())
	runner._check(ff.result_text().contains(ff.result["name"]), "в итоге названо государство: " + ff.result_text())


## Сводка: семь вкладок, события только за перемотанный период, ряд населения от начала до конца.
func test_summary(ff: FastForward) -> void:
	var tabs := ff.summary()
	var ids: Array = []
	for tab in tabs:
		ids.append(tab["id"])
		runner._check(tab["title"] != "" and not tab["facts"].is_empty(), "вкладка %s: название и факты" % tab["id"])
		for e in tab["events"]:
			runner._check(e["year"] >= ff.start_year, "событие вкладки %s — из периода перемотки" % tab["id"])
		runner._check(tab["events"].size() <= FastForward.TAB_EVENTS, "событий на вкладке не больше предела")
	runner._check(ids == TABS, "вкладки сводки: %s" % str(ids))
	var states: Dictionary = tabs[0]
	var founded := false
	for e in states["events"]:
		founded = founded or e["kind"] == Chronicle.STATE_FOUNDED
	runner._check(founded, "на вкладке «Государства» — основание первого государства")
	var pop: Dictionary = tabs[-1]
	var series: Array = pop["series"]
	runner._check(series[0][0] == ff.start_year, "ряд населения начинается с года начала перемотки")
	runner._check(series[-1][0] == ff.world.calendar.year(), "и кончается нынешним годом")
	runner._check(series.size() <= FastForward.SERIES_POINTS, "точек ряда не больше предела")
	runner._check(ff.period_text().begins_with("Годы 1–"), "период: " + ff.period_text())
	var long: Array = []
	for k in 500:
		long.append([k, k])
	var thin := FastForward.thin(long)
	runner._check(thin.size() <= FastForward.SERIES_POINTS, "длинный ряд прореживается")
	runner._check(thin[0] == long[0] and thin[-1] == long[-1], "первая и последняя точки остаются")


## Окно: достигнутая цель неактивна; ход перемотки; сводка — вкладки и «Показать на карте».
func test_panel(ff: FastForward) -> void:
	var p := FastForwardPanel.new()
	p.show_targets(ff.world)
	runner._check(p.target_buttons.size() == FastForward.targets().size(), "кнопка на каждую цель")
	runner._check(p.target_buttons[FastForward.TARGET_STATE].disabled, "«Первое государство» уже есть — неактивна")
	var chosen := []
	p.target_chosen.connect(func(id: String) -> void: chosen.append(id))
	var early: Button = p.target_buttons[FastForward.TARGET_EARLY_STATE]
	if not early.disabled:
		early.pressed.emit()
		runner._check(chosen == [FastForward.TARGET_EARLY_STATE], "нажатие кнопки цели выбирает её")
	p.show_progress(ff)
	runner._check(p.mode == FastForwardPanel.Mode.PROGRESS and p.progress_label.text.begins_with("Год "), "ход")
	p.show_summary(ff)
	runner._check(p.tab_buttons.size() == TABS.size(), "кнопка на каждую вкладку")
	runner._check(p.current_tab == "states" and p.tab_pages["states"].visible, "сначала открыта «Государства»")
	p.select_tab("nature")
	runner._check(p.tab_pages["nature"].visible and not p.tab_pages["states"].visible, "вкладки переключаются")
	runner._check(p.tab_buttons["nature"].button_pressed, "кнопка открытой вкладки нажата")
	runner._check(not p.map_buttons.is_empty(), "у событий есть «Показать на карте»")
	var cells := []
	p.show_on_map.connect(func(c: Vector2i) -> void: cells.append(c))
	if not p.map_buttons.is_empty():
		p.map_buttons[0].pressed.emit()
		runner._check(cells.size() == 1 and ff.world.map.in_bounds(cells[0].x, cells[0].y), "клетка события на карте")
	p.free()


## Цель уже достигнута — перемотка сразу кончается, мир не меняется.
func test_already_reached(w) -> void:
	var days: int = w.calendar.total_days
	var ff := FastForward.new()
	ff.start(w, FastForward.TARGET_STATE)
	runner._check(ff.status == FastForward.Status.REACHED and ff.days_passed() == 0, "цель уже есть — сразу итог")
	runner._check(ff.run(100) and w.calendar.total_days == days, "и дни не идут")


## Эпоха «племя»: в день остановки род или государство в этой эпохе (или позже), днём раньше — никого.
func test_era_target() -> void:
	var ff := _run_to(GameWorld.new(WORLD), "tribe", 30)
	runner._check(ff.status == FastForward.Status.REACHED, "перемотка до эпохи «племя» дошла до цели")
	runner._check(FastForward.era_rank(ff.result["era"]) >= FastForward.era_rank("tribe"), "эпоха не раньше цели")
	var w2 = GameWorld.new(WORLD)
	w2.step_days(ff.days_passed() - 1)
	runner._check(FastForward.reached(w2, "tribe").is_empty(), "днём раньше эпохи «племя» не было ни у кого")
	runner._check(ff.result_text().contains("племя"), "итог: " + ff.result_text())


## Отмена — мир дальше не идёт; предел лет — перемотка встаёт ровно на нём.
func test_cancel_and_limit() -> void:
	var w = GameWorld.new(WORLD)
	var ff := FastForward.new()
	ff.start(w, FastForward.TARGET_EARLY_STATE)
	ff.run(40)
	ff.cancel()
	var days: int = w.calendar.total_days
	runner._check(ff.status == FastForward.Status.CANCELLED and ff.run(100), "после отмены перемотка закончена")
	runner._check(w.calendar.total_days == days and ff.days_passed() == 40, "после отмены дни не идут")
	runner._check(ff.result_text().contains("остановлена"), "итог отмены: " + ff.result_text())
	runner._check(ff.summary().size() == TABS.size(), "сводка есть и после отмены")
	var ff2 := FastForward.new()
	ff2.max_years = LIMIT_YEARS
	ff2.start(GameWorld.new(WORLD), FastForward.TARGET_EARLY_STATE)
	while not ff2.run(100):
		pass
	runner._check(ff2.status == FastForward.Status.LIMIT, "за %d года раннего государства нет — предел" % LIMIT_YEARS)
	runner._check(ff2.days_passed() == LIMIT_YEARS * Calendar.DAYS_PER_YEAR, "встала ровно на пределе лет")

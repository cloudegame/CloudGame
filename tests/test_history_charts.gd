extends RefCounted
## Тесты графиков истории (#192): ряды из снимков (scripts/sim/history_series.gd) и окно графиков
## (scripts/view/ui/history_charts.gd). Подключены в run_tests.gd (test_history_charts). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const HistorySeries = preload("res://scripts/sim/history_series.gd")
const HistoryCharts = preload("res://scripts/view/ui/history_charts.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")

const MEDIUM := {"width": 256, "height": 128}
const YEARS := 12

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_series_by_hand()
	test_series_of_world()
	test_window()
	test_nice_numbers()


## Снимки, собранные вручную: численность, государства (топ по пику), голод — прирост счётчиков общин,
## катаклизмы года, доли эпох.
func test_series_by_hand() -> void:
	var eras: Array = Tech.eras()
	var e0: String = eras[0]["id"]
	var e1: String = eras[1]["id"]
	var snaps := [
		{
			"year": 1,
			"population": 30,
			"communities":
			[{"id": 1, "size": 20, "starved": 0, "era": e0}, {"id": 2, "size": 10, "starved": 5, "era": e0}],
			"states": [],
			"events": [],
		},
		{
			"year": 2,
			"population": 40,
			"communities":
			[{"id": 1, "size": 30, "starved": 3, "era": e1}, {"id": 2, "size": 10, "starved": 9, "era": e0}],
			"states":
			[
				{"id": 7, "name": "Малое", "color": 1, "population": 10},
				{"id": 3, "name": "Большое", "color": 2, "population": 30},
			],
			"events": [{"kind": "drought"}, {"kind": "drought"}, {"kind": "cold_winter"}],
		},
		{
			"year": 3,
			"population": 35,
			"communities": [{"id": 1, "size": 35, "starved": 3, "era": e1}],
			"states": [{"id": 7, "name": "Малое Новое", "color": 1, "population": 35}],
			"events": [],
		},
	]
	var s: Dictionary = HistorySeries.build(snaps, 1)
	runner._check(s["years"] == PackedInt32Array([1, 2, 3]), "годы рядов: %s" % [s["years"]])
	runner._check(s["population"] == PackedFloat32Array([30, 40, 35]), "население: %s" % [s["population"]])
	runner._check(s["states_count"] == PackedFloat32Array([0, 2, 1]), "число государств: %s" % [s["states_count"]])
	# Голод: в первый снимок — 0 (не с чем сравнить); дальше прирост: (3−0)+(9−5)=7; потом 0.
	runner._check(s["starved"] == PackedFloat32Array([0, 7, 0]), "умершие от голода: %s" % [s["starved"]])
	runner._check(s["droughts"] == PackedFloat32Array([0, 2, 0]), "засухи: %s" % [s["droughts"]])
	runner._check(s["cold"] == PackedFloat32Array([0, 1, 0]), "холодные зимы: %s" % [s["cold"]])
	# Топ-1 по пику: «Малое» (35 в год 3) больше «Большого» (30); название — последнее.
	runner._check(s["states"].size() == 1, "государств в топе: %d" % s["states"].size())
	var top: Dictionary = s["states"][0]
	runner._check(top["id"] == 7 and top["name"] == "Малое Новое", "топ по пику: %s" % top["name"])
	runner._check(
		top["population"] == PackedFloat32Array([0, 10, 35]), "население государства: %s" % [top["population"]]
	)
	runner._check(s["eras"].size() == eras.size(), "все эпохи в рядах")
	runner._check(is_equal_approx(s["eras"][0]["share"][1], 0.25), "доля ранней эпохи: %.2f" % s["eras"][0]["share"][1])
	runner._check(is_equal_approx(s["eras"][1]["share"][1], 0.75), "доля «племени»: %.2f" % s["eras"][1]["share"][1])
	runner._check(is_equal_approx(s["eras"][1]["share"][2], 1.0), "в год 3 все — «племя»")
	var empty: Dictionary = HistorySeries.build([])
	runner._check(empty["years"].is_empty() and empty["states"].is_empty(), "без снимков — пустые ряды")


## Настоящий мир: ряд на каждый снимок, население совпадает со снимками, доли эпох в сумме 1.
func test_series_of_world() -> void:
	var d := {"seed": 1}
	d.merge(MEDIUM)
	var w = GameWorld.new(d)
	w.step_days(Calendar.DAYS_PER_YEAR * YEARS)
	var snaps: Array = w.history.snapshots
	var s: Dictionary = HistorySeries.build(snaps)
	runner._check(s["years"].size() == snaps.size(), "рядов столько же, сколько снимков: %d" % s["years"].size())
	runner._check(snaps.size() >= YEARS, "снимков за %d лет: %d" % [YEARS, snaps.size()])
	var ok := true
	var sums_ok := true
	for k in snaps.size():
		ok = ok and is_equal_approx(s["population"][k], float(snaps[k]["population"]))
		var sum := 0.0
		for e in s["eras"]:
			sum += e["share"][k]
		sums_ok = sums_ok and is_equal_approx(sum, 1.0)
	runner._check(ok, "население в рядах — как в снимках")
	runner._check(sums_ok, "доли эпох в каждый год в сумме 1")
	var neg := false
	for v in s["starved"]:
		neg = neg or v < 0.0
	runner._check(not neg, "умерших от голода не меньше нуля")


## Окно: вкладки переключаются, подсказка года, ряды дополняются новым годом.
func test_window() -> void:
	var d := {"seed": 2}
	d.merge(MEDIUM)
	var w = GameWorld.new(d)
	var win = HistoryCharts.new(w.history)
	win.refresh()
	runner._check(win.points() == 1, "в новом мире один снимок: %d" % win.points())
	runner._check(win.note.text.begins_with("История только начинается"), "пока снимок один — пояснение")
	w.step_days(Calendar.DAYS_PER_YEAR * 3)
	win.visible = true
	win._process(0.0)  # окно открыто — само видит новые снимки
	runner._check(win.points() == w.history.snapshots.size(), "новые годы попали в графики: %d" % win.points())
	for t in HistoryCharts.TAB_TITLES.size():
		win.select_tab(t)
		runner._check(win.tab == t and win.tab_bar.current_tab == t, "вкладка %d открыта" % t)
		runner._check(win.legend.get_child_count() > 0, "у вкладки %d есть подписи" % t)
	win.hover_fraction(1.0)
	runner._check(win._hover == win.points() - 1, "подсказка — последний год")
	win.hover_fraction(0.0)
	runner._check(win._hover == 0, "подсказка — первый год")
	runner._check(HistoryCharts.TAB_NAMES.size() == HistoryCharts.TAB_TITLES.size(), "у каждой вкладки имя для кадра")
	win.free()


func test_nice_numbers() -> void:
	runner._check(HistoryCharts.nice_max(0.0) == 1.0, "верх оси для нуля — 1")
	runner._check(is_equal_approx(HistoryCharts.nice_max(730.0), 1000.0), "730 → 1000")
	runner._check(is_equal_approx(HistoryCharts.nice_max(180.0), 200.0), "180 → 200")
	runner._check(is_equal_approx(HistoryCharts.nice_max(2.2), 2.5), "2.2 → 2.5")
	runner._check(is_equal_approx(HistoryCharts.nice_step(33.0), 50.0), "шаг лет 33 → 50")
	runner._check(
		HistoryCharts._short_number(1500.0) == "1,5 тыс.", "1500 → «%s»" % HistoryCharts._short_number(1500.0)
	)
	runner._check(HistoryCharts._short_number(2000.0) == "2 тыс.", "2000 → «%s»" % HistoryCharts._short_number(2000.0))
	runner._check(HistoryCharts._short_number(950.0) == "950", "950 → «%s»" % HistoryCharts._short_number(950.0))

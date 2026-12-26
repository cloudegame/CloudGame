extends RefCounted
## Тесты минимальной цели Iris Xe (#233): пресет «Низкое», автовыбор качества по видеокарте, маршрут и подсчёт
## проверки производительности, отчёт в файл, окно итога, кнопка в настройках. Подключены в run_tests.gd (test_perf).

const Settings = preload("res://scripts/view/settings.gd")
const SettingsPanel = preload("res://scripts/view/ui/settings_panel.gd")
const PerfTest = preload("res://scripts/view/perf_test.gd")
const PerfResultWindow = preload("res://scripts/view/ui/perf_result_window.gd")
const Lighting3D = preload("res://scripts/view/world3d/lighting3d.gd")

const TEST_CFG := "user://test_perf_settings.cfg"
const TEST_DIR := "user://test_perf"

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_low_preset()
	test_detect_quality()
	test_auto_quality_once()
	test_fps_stats()
	test_route()
	test_report()
	test_panel_button()
	DirAccess.remove_absolute(TEST_CFG)


## «Низкое»: масштаб рендера 0.67–0.77 с FSR, без SSAO и свечения, 2 каскада теней, меньше фигур и травы.
func test_low_preset() -> void:
	for q in Settings.QUALITY:
		for key in ["render_scale", "ssao", "glow", "shadow_splits", "figures", "grass"]:
			runner._check(q.has(key), "у уровня %s есть %s" % [q["name"], key])
	var low: Dictionary = Settings.QUALITY[Settings.LOW]
	var mid: Dictionary = Settings.QUALITY[1]
	runner._check(low["render_scale"] >= 0.67 and low["render_scale"] <= 0.77, "низкое — масштаб рендера 0.67–0.77")
	runner._check(mid["render_scale"] == 1.0, "среднее — полное разрешение")
	runner._check(not low["ssao"] and not low["glow"] and low["shadow_splits"] == 2, "низкое — без SSAO и свечения")
	runner._check(low["figures"] < mid["figures"] and low["grass"] < mid["grass"], "низкое — меньше фигур и травы")
	runner._check(low["distance"] < mid["distance"] and low["lod"] > mid["lod"], "низкое — ближе и проще")
	var s := Settings.new()
	s.quality = Settings.LOW
	var vp := SubViewport.new()
	s.apply_graphics(vp)
	runner._check(is_equal_approx(vp.scaling_3d_scale, low["render_scale"]), "масштаб рендера применён")
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		runner._check(vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR, "растяжение FSR")
	s.quality = 1
	s.apply_graphics(vp)
	runner._check(vp.scaling_3d_scale == 1.0, "среднее — масштаб 1")
	runner._check(vp.scaling_3d_mode == Viewport.SCALING_3D_MODE_BILINEAR, "среднее — без FSR")
	vp.free()
	# Свет 3D-карты: на «Низком» — 2 каскада, без SSAO и свечения; на «Среднем» — как было.
	var root := Node3D.new()
	var light := Lighting3D.new()
	light.setup(root)
	s.quality = Settings.LOW
	s.apply_3d(light)
	runner._check(light.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "2 каскада")
	runner._check(not light.env.ssao_enabled and not light.env.glow_enabled, "без SSAO и свечения")
	s.quality = 1
	s.apply_3d(light)
	runner._check(light.sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS, "4 каскада")
	runner._check(light.env.ssao_enabled and light.env.glow_enabled, "среднее — SSAO и свечение")
	s.apply_3d(null)  # нет 3D-карты — ничего
	root.free()
	runner._check(s.max_figures() == mid["figures"] and s.grass_density() == mid["grass"], "фигуры и трава")


## Автовыбор: встроенная графика, программная отрисовка и OpenGL — «Низкое», отдельная видеокарта — «Среднее».
func test_detect_quality() -> void:
	var fp := "forward_plus"
	var cases := [
		[RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "Intel(R) Iris(R) Xe Graphics", fp, Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, "AMD Radeon(TM) Graphics", fp, Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_CPU, "llvmpipe (LLVM 15.0.7, 256 bits)", fp, Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "NVIDIA GeForce RTX 3060", fp, 1],
		[RenderingDevice.DEVICE_TYPE_DISCRETE_GPU, "NVIDIA GeForce RTX 3060", "gl_compatibility", Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_OTHER, "Intel(R) UHD Graphics 620", "gl_compatibility", Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_OTHER, "Intel(R) Iris(R) Xe Graphics", fp, Settings.LOW],
		[RenderingDevice.DEVICE_TYPE_OTHER, "Intel(R) Arc(TM) A770", fp, 1],
		[RenderingDevice.DEVICE_TYPE_OTHER, "", fp, 1],
	]
	for c in cases:
		var pick: Array = Settings.detect_quality(c[0], c[1], c[2])
		runner._check(pick[0] == c[3], "%s (%s): качество %d" % [c[1], c[2], c[3]])
	runner._check(Settings.detect_quality(cases[0][0], cases[0][1], fp)[1] != "", "причина автовыбора словами")


## Автовыбор — один раз: нет файла или «Среднее» по умолчанию без отметки — выбирается; выбор игрока не трогает.
func test_auto_quality_once() -> void:
	DirAccess.remove_absolute(TEST_CFG)
	var s := Settings.new()
	s.load_from(TEST_CFG)
	runner._check(s.quality_unset, "нет файла — качество ещё не проверено")
	runner._check(s.auto_quality(), "первый запуск — выбрано по видеокарте")
	runner._check(not s.auto_quality(), "второй раз — нет")
	s.save_to(TEST_CFG)
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(not t.quality_unset and t.quality == s.quality, "после сохранения автовыбор не повторяется")
	runner._check(t.quality_auto == s.quality_auto, "причина автовыбора сохранена")
	# Играл до #233 («Среднее» по умолчанию, отметки нет) — проверяется один раз.
	var cfg := ConfigFile.new()
	cfg.set_value(Settings.SECTION_DISPLAY, "quality", Settings.DEFAULT_QUALITY)
	cfg.save(TEST_CFG)
	var old := Settings.new()
	old.load_from(TEST_CFG)
	runner._check(old.quality_unset, "старые настройки со «Средним» — проверить по видеокарте")
	# Выбрал «Высокое» сам — не трогаем.
	cfg.set_value(Settings.SECTION_DISPLAY, "quality", 2)
	cfg.save(TEST_CFG)
	var high := Settings.new()
	high.load_from(TEST_CFG)
	runner._check(not high.quality_unset and not high.auto_quality() and high.quality == 2, "выбор игрока остаётся")
	# Выбор в окне настроек снимает автовыбор.
	var u := Settings.new()
	u.quality_auto = "встроенная графика"
	var panel := SettingsPanel.new(u)
	panel.settings_path = TEST_CFG
	runner._check(panel.quality_option.tooltip_text.contains("встроенная графика"), "подсказка: выбрано автоматически")
	var changed := [0]
	panel.quality_changed.connect(func(): changed[0] += 1)
	panel.quality_option.item_selected.emit(2)
	runner._check(u.quality == 2 and u.quality_auto == "" and not u.quality_unset, "выбор игрока")
	runner._check(changed[0] == 1, "сигнал смены качества (3D-карта пересобирается)")
	var v := Settings.new()
	v.load_from(TEST_CFG)
	runner._check(v.quality == 2 and not v.quality_unset, "выбор игрока сохранён")
	panel.free()


## Средний, худший и «1 % худших» FPS.
func test_fps_stats() -> void:
	var ms := PackedFloat32Array()
	for i in 99:
		ms.append(20.0)  # 50 к/с
	ms.append(100.0)  # один рывок — 10 к/с
	var st := PerfTest.fps_stats(ms)
	runner._check(st["frames"] == 100, "кадров 100")
	runner._check(absf(st["avg_fps"] - 100000.0 / 2080.0) < 0.01, "средний FPS — по сумме времени")
	runner._check(is_equal_approx(st["worst_fps"], 10.0), "худший — самый долгий кадр")
	runner._check(is_equal_approx(st["low_fps"], 10.0), "1 % худших из 100 — один кадр")
	var empty := PerfTest.fps_stats(PackedFloat32Array())
	runner._check(empty["frames"] == 0 and empty["avg_fps"] == 0.0, "нет кадров — нули")


## Маршрут: четыре участка по времени (60 с), камера плавно от точки к точке, разгон в счёт не идёт.
func test_route() -> void:
	var p := PerfTest.new()
	var pts := {
		"far": [Vector2(10, 10), Vector2(30, 10)],
		"settlement": [Vector2(5, 5), Vector2(5, 5)],
	}
	p.setup(pts)
	runner._check(p.segments.size() == 4, "четыре участка: дальний, средний, ближний, поселение")
	runner._check(is_equal_approx(p.total_seconds(), PerfTest.SECONDS), "всего 60 секунд")
	runner._check(p.running() and p.pose()["key"] == "far", "начало — дальний масштаб")
	runner._check(p.pose()["cell"] == Vector2(10, 10) and p.pose()["yaw"] == 0.0, "в начале — точка «откуда»")
	runner._check(p.pose()["distance"] > PerfTest.SEGMENTS[2]["distance"], "дальний — выше ближнего")
	var frames := 0
	var keys := {}
	while p.running() and frames < 100000:
		keys[p.pose()["key"]] = true
		p.record(1000.0 / 60.0, 1000, 50, 100 << 20, 200 << 20)
		frames += 1
	runner._check(not p.running(), "маршрут кончается")
	runner._check(keys.size() == 4, "камера прошла все участки")
	runner._check(absf(frames - 60 * 60) <= 4, "60 секунд при 60 к/с ≈ 3600 кадров (%d)" % frames)
	var res := p.result()
	runner._check(absf(res["all"]["avg_fps"] - 60.0) < 0.1, "средний 60 к/с")
	var counted := int(res["all"]["frames"])
	runner._check(counted < frames and counted > frames * 0.8, "разгон участков не в счёт")
	runner._check(res["ok"], "60 к/с — цель достигнута")
	runner._check(is_equal_approx(res["mem_mb"], 100.0) and is_equal_approx(res["vmem_mb"], 200.0), "пик памяти")
	runner._check(res["segments"][0]["prims"] == 1000 and res["segments"][0]["draws"] == 50, "треугольники, вызовы")
	# Середина участка — середина пути (плавно), в конце — точка «куда».
	var q := PerfTest.new()
	q.setup(pts)
	q.record(PerfTest.SECONDS * 0.25 * 0.5 * 1000.0)
	runner._check(q.pose()["cell"].is_equal_approx(Vector2(20, 10)), "середина участка — середина пути")
	# Режим по числу кадров (кадр CI): участок — столько кадров.
	var r := PerfTest.new()
	r.frame_limit = 2
	r.setup(pts)
	var n := 0
	while r.running() and n < 100:
		r.record(2000.0)
		n += 1
	runner._check(n == 8, "по 2 кадра на участок")
	runner._check(r.result()["all"]["frames"] == 4, "первый кадр участка — разгон")
	runner._check(not r.result()["ok"], "0,5 к/с — ниже цели")


## Отчёт: итог, участки, машина; файл в папке отчётов; окно итога показывает то же.
func test_report() -> void:
	var p := PerfTest.new()
	p.frame_limit = 3
	p.setup({})
	while p.running():
		p.record(25.0, 10, 5, 1 << 20, 1 << 20)
	var res := p.result()
	var info := [["Видеокарта", "Intel(R) Iris(R) Xe Graphics"], ["Графика", "«Низкое»"]]
	var text := p.report_text(res, info)
	runner._check(text.contains("средний 40 к/с"), "в отчёте средний FPS")
	runner._check(text.contains("Iris(R) Xe"), "в отчёте видеокарта")
	runner._check(text.contains("Поселение") and text.contains("Дальний масштаб"), "в отчёте участки")
	runner._check(text.contains("Цель 30 к/с: достигнута"), "в отчёте итог по цели")
	var path := p.save(text, TEST_DIR)
	runner._check(path != "" and FileAccess.get_file_as_string(path) == text, "отчёт записан в файл")
	runner._check(path.get_file().begins_with("perf_") and path.ends_with(".txt"), "имя файла по дате")
	var w := PerfResultWindow.new()
	w.show_result(res, info, text, path)
	runner._check(w.verdict.text.contains("40 к/с"), "окно: средний FPS")
	runner._check(w.grid.get_child_count() == 4 * (1 + PerfTest.SEGMENTS.size()), "окно: таблица участков")
	runner._check(w.info_label.text.contains("Iris(R) Xe"), "окно: видеокарта")
	runner._check(w.path_label.text.contains("perf_"), "окно: где отчёт")
	w.show_result(res, info, text, "")
	runner._check(w.open_button.disabled, "отчёт не записан — папку не открыть")
	w.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(TEST_DIR)


## Кнопка «Проверить производительность» в настройках посылает сигнал.
func test_panel_button() -> void:
	var panel := SettingsPanel.new(Settings.new())
	var got := [0]
	panel.perf_test_requested.connect(func(): got[0] += 1)
	panel.perf_button.pressed.emit()
	runner._check(got[0] == 1, "кнопка проверки производительности")
	panel.free()

extends RefCounted
## Тесты графики первых эпох (задача #85): спрайты assets/sprites/early, точки привязки, кадры, пешеходы витрины.
## Ещё — графика государства вблизи (этап H, #151): спрайты assets/sprites/state, привязки, кадры знамени.
## Только отображение, без окна. Подключены в run_tests.gd (test_early).

const EarlyShowcase = preload("res://scripts/view/early_showcase.gd")
const StateShowcase = preload("res://scripts/view/state_showcase.gd")
const WALKERS := ["gatherer", "hunter"]

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_sprites_and_anchors()
	test_frames_same_size()
	test_walker_turns_back()
	test_mipmaps_enabled()
	test_state_sprites()
	test_banner_cycle()


## Каждый спрайт набора загружается, точка привязки лежит внутри картинки; README описывает все файлы.
func test_sprites_and_anchors() -> void:
	var readme := FileAccess.get_file_as_string(EarlyShowcase.DIR + "README.md")
	runner._check(readme != "", "есть README набора early")
	for file in EarlyShowcase.sprite_files():
		var path: String = EarlyShowcase.DIR + file + ".svg"
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
		runner._check(tex != null, "спрайт %s загружается" % path)
		runner._check(readme.contains("`%s`" % file), "README упоминает %s" % file)
		if tex == null:
			continue
		var anchor: Vector2 = EarlyShowcase.ANCHORS[_kind_of(file)]
		runner._check(
			Rect2(Vector2.ZERO, tex.get_size()).grow(0.5).has_point(anchor),
			"точка привязки %s внутри картинки %s" % [anchor, path]
		)
	# Огонь и шаг: ровно по три кадра.
	for kind in WALKERS:
		for i in 3:
			var frame := "%s_walk_%d" % [kind, i]
			runner._check(EarlyShowcase.FRAMES[kind].has(frame), "есть кадр шага %s" % frame)
	runner._check(EarlyShowcase.FRAMES["hearth"].size() == 3, "у костра три кадра огня")


## Кадры одного спрайта одного размера: смена кадра не дёргает картинку.
func test_frames_same_size() -> void:
	for kind in EarlyShowcase.FRAMES:
		var size := Vector2.ZERO
		for name in EarlyShowcase.FRAMES[kind]:
			var tex: Texture2D = load(EarlyShowcase.DIR + name + ".svg")
			if tex == null:
				continue
			if size == Vector2.ZERO:
				size = tex.get_size()
			runner._check(tex.get_size() == size, "кадр %s того же размера, что и первый кадр %s" % [name, kind])
	# Сменные пары тоже одного размера: костёр ↔ кострище, всходы ↔ колосья, корзины.
	for pair in [["hearth_0", "hearth_cold"], ["plot_sown", "plot_ripe"], ["basket_berries", "basket_empty"]]:
		var a: Texture2D = load(EarlyShowcase.DIR + pair[0] + ".svg")
		var b: Texture2D = load(EarlyShowcase.DIR + pair[1] + ".svg")
		runner._check(a != null and b != null and a.get_size() == b.get_size(), "%s и %s одного размера" % pair)


## Пешеход витрины доходит до конца отрезка, разворачивается и смотрит по ходу движения.
func test_walker_turns_back() -> void:
	var show = EarlyShowcase.new()
	for i in 3:
		show.textures["hunter_walk_%d" % i] = load(EarlyShowcase.DIR + "hunter_walk_%d.svg" % i)
	var s := Sprite2D.new()
	s.scale = Vector2.ONE * EarlyShowcase.SPRITE_SCALE
	var w := {
		"sprite": s,
		"kind": "hunter",
		"a": Vector2(0, 0),
		"b": Vector2(40, 0),
		"t": 0.9,
		"dir": 1.0,
		"frame": 0,
		"frame_timer": 0.0
	}
	show.walk_step(w, 0.2)
	runner._check(s.scale.x > 0.0, "идёт вправо — смотрит вправо")
	for i in 20:
		show.walk_step(w, 0.2)
	runner._check(w.dir < 0.0, "дошёл до конца и повернул обратно")
	runner._check(s.position.x >= 0.0 and s.position.x <= 40.0, "не уходит за конец тропы")
	runner._check(s.scale.x < 0.0, "идёт влево — отражён")
	runner._check(s.texture != null, "кадр шага выставлен")
	s.free()
	show.free()


## У всех спрайтов набора включены mipmaps (как в settlement/): иначе на дальнем масштабе рябь.
func test_mipmaps_enabled() -> void:
	for file in EarlyShowcase.sprite_files():
		var path: String = EarlyShowcase.DIR + file + ".svg.import"
		var cfg := ConfigFile.new()
		var err := cfg.load(path)
		runner._check(err == OK, "есть файл импорта %s" % path)
		if err != OK:
			continue
		runner._check(cfg.get_value("params", "mipmaps/generate", false) == true, "mipmaps включены в %s" % path)


func _kind_of(name: String) -> String:
	if EarlyShowcase.ANCHORS.has(name):
		return name
	for kind in EarlyShowcase.FRAMES:
		if name in EarlyShowcase.FRAMES[kind]:
			return kind
	return name


## Набор state: каждый спрайт грузится, привязка внутри картинки, README описывает файл, mipmaps включены;
## слои цвета государства (полотнище, ленты) одного размера с основой — ложатся ровно поверх неё.
func test_state_sprites() -> void:
	var readme := FileAccess.get_file_as_string(StateShowcase.STATE_DIR + "README.md")
	runner._check(readme != "", "есть README набора state")
	for file in StateShowcase.state_sprite_files():
		var path: String = StateShowcase.STATE_DIR + file + ".svg"
		var tex: Texture2D = load(path) if ResourceLoader.exists(path) else null
		runner._check(tex != null, "спрайт %s загружается" % path)
		runner._check(readme.contains("`%s`" % file), "README упоминает %s" % file)
		var cfg := ConfigFile.new()
		runner._check(cfg.load(path + ".import") == OK, "есть файл импорта %s" % path)
		runner._check(cfg.get_value("params", "mipmaps/generate", false) == true, "mipmaps включены в %s" % path)
		if tex == null:
			continue
		var anchor := StateShowcase.state_anchor(file)
		runner._check(
			Rect2(Vector2.ZERO, tex.get_size()).grow(0.5).has_point(anchor),
			"точка привязки %s внутри картинки %s" % [anchor, path]
		)
	for pair in [["banner_pole", "banner_cloth_0"], ["banner_pole", "banner_cloth_2"], ["totem", "totem_ribbons"]]:
		var a: Texture2D = load(StateShowcase.STATE_DIR + pair[0] + ".svg")
		var b: Texture2D = load(StateShowcase.STATE_DIR + pair[1] + ".svg")
		runner._check(a != null and b != null and a.get_size() == b.get_size(), "%s и %s одного размера" % pair)
	# Секции частокола и ворота одной ширины шага: ворота встают вместо секции.
	var h: Texture2D = load(StateShowcase.STATE_DIR + "palisade_h.svg")
	var g: Texture2D = load(StateShowcase.STATE_DIR + "palisade_gate.svg")
	runner._check(h != null and g != null and h.get_width() == g.get_width(), "ворота шириной с секцию частокола")


## Знамя колышется по кругу кадров 0 → 1 → 2 → 1 и снова 0.
func test_banner_cycle() -> void:
	var show = StateShowcase.new()
	for i in 3:
		show.textures["banner_cloth_%d" % i] = load(StateShowcase.STATE_DIR + "banner_cloth_%d.svg" % i)
	var s := Sprite2D.new()
	var b := {"sprite": s, "step": 0, "timer": 0.0}
	var seen: Array = []
	for i in 4:
		show.banner_step(b, 10.0)
		seen.append(StateShowcase.BANNER_CYCLE[b.step])
	runner._check(seen == [1, 2, 1, 0], "кадры знамени 1, 2, 1, 0 (вышло %s)" % str(seen))
	runner._check(s.texture == show.textures["banner_cloth_0"], "после круга — снова кадр 0")
	s.free()
	show.free()

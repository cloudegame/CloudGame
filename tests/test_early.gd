extends RefCounted
## Тесты графики первых эпох (задача #85): спрайты assets/sprites/early, точки привязки, кадры, пешеходы витрины.
## Только отображение, без окна. Подключены в run_tests.gd (test_early).

const EarlyShowcase = preload("res://scripts/view/early_showcase.gd")
const WALKERS := ["gatherer", "hunter"]

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_sprites_and_anchors()
	test_frames_same_size()
	test_walker_turns_back()
	test_mipmaps_enabled()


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

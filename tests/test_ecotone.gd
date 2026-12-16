extends RefCounted
## Тесты переходов между биомами (scripts/view/ecotone.gd, terrain_field.gd, nature_noise.gd).
## Подключены в run_tests.gd (test_ecotone). Только отображение, без окна.

const Ecotone = preload("res://scripts/view/ecotone.gd")
const TerrainField = preload("res://scripts/view/terrain_field.gd")
const NatureNoise = preload("res://scripts/view/nature_noise.gd")

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_noise_range_and_determinism()
	test_field_smooth()
	test_forest_thins_with_dryness()
	test_snow_and_beach_by_slope()
	test_swamp_replaces_beach()
	test_shader_params_match_uniforms()


func test_noise_range_and_determinism() -> void:
	for i in 200:
		var x := i * 1.37 - 50.0
		var y := i * 0.71 + 3.0
		var v := NatureNoise.fbm4(x, y)
		runner._check(v >= 0.0 and v <= 1.0, "шум в диапазоне 0..1 (%f)" % v)
		runner._check(v == NatureNoise.fbm4(x, y), "шум одинаков при повторе")


## Поле сглаживается без скачков: соседние точки через границу клеток почти равны.
func test_field_smooth() -> void:
	var f := TerrainField.new(6, 6, 32.0)
	for y in 6:
		for x in 6:
			f.set_cell(x, y, 0.5, 0.5, 1.0 if x >= 3 else 0.0, 0.5)
	# Постоянный параметр остаётся постоянным (веса сплайна в сумме 1).
	runner._check(absf(f.sample(Vector2(50, 70)).x - 0.5) < 0.0001, "постоянное поле не искажается")
	var prev := f.height_at(Vector2(0, 96))
	var max_step := 0.0
	for i in range(1, 192):
		var h := f.height_at(Vector2(i, 96))
		max_step = maxf(max_step, absf(h - prev))
		prev = h
	runner._check(max_step < 0.03, "нет ступенек на границе клеток (шаг %f)" % max_step)
	runner._check(f.slope_at(Vector2(96, 96)) > f.slope_at(Vector2(10, 96)), "крутизна больше на перепаде")


func test_forest_thins_with_dryness() -> void:
	var wet := Ecotone.describe(Vector4(0.85, 0.6, 0.5, 0.7), 0.0, Vector2.ZERO)
	var mid := Ecotone.describe(Vector4(0.5, 0.6, 0.5, 0.7), 0.0, Vector2.ZERO)
	var dry := Ecotone.describe(Vector4(0.25, 0.6, 0.5, 0.7), 0.0, Vector2.ZERO)
	runner._check(wet.forest > mid.forest and mid.forest > dry.forest, "лес редеет к степи")
	runner._check(dry.dryness > wet.dryness, "трава суше к степи")
	var desert := Ecotone.describe(Vector4(0.02, 0.8, 0.45, 0.4), 0.0, Vector2.ZERO)
	runner._check(desert.sand > 0.9 and desert.forest == 0.0, "в пустыне песок и нет леса")
	var cold := Ecotone.describe(Vector4(0.7, 0.2, 0.4, 0.5), 0.0, Vector2.ZERO)
	runner._check(cold.tree_size < wet.tree_size and cold.conifer > wet.conifer, "на севере ели мельче и их больше")


func test_snow_and_beach_by_slope() -> void:
	var flat := Ecotone.describe(Vector4(0.6, 0.0, 0.95, 0.5), 0.0, Vector2.ZERO)
	var steep := Ecotone.describe(Vector4(0.6, 0.0, 0.95, 0.5), 1.0, Vector2.ZERO)
	runner._check(flat.snow > 0.9, "снег на ровной вершине")
	runner._check(steep.snow < 0.1 and steep.rock > 0.9, "на круче снега нет, камень")
	# Немного выше уровня моря: на пологом берегу ещё пляж, на крутом — уже нет.
	var h := Ecotone.SEA_LEVEL + 0.01
	var gentle := Ecotone.describe(Vector4(0.6, 0.6, h, 0.5), 0.05, Vector2.ZERO)
	var cliff := Ecotone.describe(Vector4(0.6, 0.6, h, 0.5), 0.8, Vector2.ZERO)
	runner._check(gentle.beach > 0.9 and cliff.beach < 0.1, "ширина пляжа зависит от крутизны берега")


func test_swamp_replaces_beach() -> void:
	var d := Ecotone.describe(Vector4(0.97, 0.5, Ecotone.SEA_LEVEL + 0.01, 0.5), 0.0, Vector2.ZERO)
	runner._check(d.swamp > 0.9 and d.beach < 0.1, "у влажного низкого берега болото, а не пляж")


## Каждый порог из Ecotone.shader_params() есть в шейдере как uniform.
func test_shader_params_match_uniforms() -> void:
	var code: String = load("res://assets/shaders/terrain.gdshader").code
	for key in Ecotone.shader_params():
		var found := code.contains("uniform float " + key) or code.contains("uniform vec2 " + key)
		runner._check(found, "в terrain.gdshader есть uniform %s" % key)

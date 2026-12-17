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
	test_tropics_jungle_savanna_desert()
	test_savanna_turns_to_steppe_when_cooler()
	test_hot_desert_sand_rock_salt()
	test_tropical_map_palette()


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


## Тропики (#57): влажно — сплошные джунгли без хвойных, суше — саванна с редкими акациями, совсем сухо — пески.
func test_tropics_jungle_savanna_desert() -> void:
	var jungle := Ecotone.describe(Vector4(0.95, 0.95, 0.35, 0.6), 0.0, Vector2.ZERO)
	runner._check(jungle.jungle > 0.9 and jungle.canopy > 0.9, "в жарком и влажном — сплошные джунгли")
	runner._check(jungle.conifer < 0.01, "в джунглях нет хвойных")
	var savanna := Ecotone.describe(Vector4(0.35, 0.95, 0.35, 0.6), 0.0, Vector2.ZERO)
	runner._check(savanna.savanna > 0.9 and savanna.forest < 0.1, "суше — саванна, рощ почти нет")
	runner._check(savanna.acacia > 0.2 and savanna.grass > 0.9, "в саванне трава и акации")
	var desert := Ecotone.describe(Vector4(0.0, 0.95, 0.33, 0.5), 0.0, Vector2.ZERO)
	runner._check(desert.sand > 0.9 and desert.acacia < 0.01, "совсем сухо — пески без акаций")
	# Влажность убывает — джунгли плавно уступают саванне (без скачков).
	var prev: float = jungle.jungle
	var max_step := 0.0
	for i in range(1, 101):
		var d := Ecotone.describe(Vector4(0.95 - i * 0.0095, 0.95, 0.35, 0.6), 0.0, Vector2.ZERO)
		max_step = maxf(max_step, absf(d.jungle - prev))
		prev = d.jungle
	runner._check(max_step < 0.06, "переход джунгли → саванна плавный (шаг %f)" % max_step)


## Саванна к холоду переходит в степь; умеренный пояс тропики не трогают.
func test_savanna_turns_to_steppe_when_cooler() -> void:
	var hot := Ecotone.describe(Vector4(0.34, 0.95, 0.42, 0.6), 0.0, Vector2.ZERO)
	var mild := Ecotone.describe(Vector4(0.34, 0.6, 0.42, 0.6), 0.0, Vector2.ZERO)
	runner._check(hot.savanna > 0.9 and mild.savanna < 0.01, "саванна в жарком, степь в умеренном")
	runner._check(mild.tropic == 0.0 and mild.hamada == 0.0 and mild.jungle == 0.0, "в умеренном поясе нет тропиков")


## Жаркая пустыня: в низине пески, на плато щебень; бесплодная ровная сухая земля — солончак.
func test_hot_desert_sand_rock_salt() -> void:
	var low := Ecotone.describe(Vector4(0.05, 0.95, 0.33, 0.4), 0.0, Vector2.ZERO)
	var high := Ecotone.describe(Vector4(0.05, 0.98, 0.5, 0.4), 0.0, Vector2.ZERO)
	runner._check(low.sand > 0.8 and low.hamada < 0.1, "в низине — пески")
	runner._check(high.hamada > 0.8 and high.sand < 0.2, "на плато — каменистая пустыня")
	var salt := Ecotone.describe(Vector4(0.05, 0.95, 0.34, 0.0), 0.0, Vector2.ZERO)
	runner._check(salt.salt > 0.9 and salt.sand < 0.1 and salt.grass < 0.1, "бесплодная ровная низина — солончак")
	var slope := Ecotone.describe(Vector4(0.05, 0.95, 0.34, 0.0), 0.5, Vector2.ZERO)
	runner._check(slope.salt < 0.05, "на склоне соль не лежит")


## Палитра карты: у тропических биомов (10–13) свой цвет и узор в world_map.gdshader.
func test_tropical_map_palette() -> void:
	var MapData = load("res://scripts/view/map_data.gd")
	runner._check(MapData.Biome.SALT_FLAT == 13 and MapData.Biome.JUNGLE == 10, "номера тропических биомов карты")
	var code: String = load("res://assets/shaders/world_map.gdshader").code
	runner._check(code.contains("const int BIOME_COUNT = 14;"), "карта знает 14 биомов")
	var ground: String = load("res://assets/shaders/ground_materials.gdshaderinc").code
	for id in range(10, 14):
		runner._check(code.contains("id == %d" % id), "у биома %d есть цвет и узор на карте" % id)
		runner._check(ground.contains("id == %d" % id), "у биома %d есть материал земли" % id)

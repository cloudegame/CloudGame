extends RefCounted
## Фотоматериалы CC0 3D-карты (Poly Haven, см. assets/CREDITS.md; перенесены из пробы 3D, #198): цвет и нормали 1K,
## собраны в два массива текстур (Texture2DArray). Номер слоя — константа ниже, такая же —
## в assets/shaders/world3d/photo.gdshaderinc. Файлы JPG экспортируются как есть (импорт «keep») и читаются
## из пакета игры; mip-уровни строятся при загрузке. Массивы делаются один раз и кэшируются.

const DIR := "res://assets/world3d/textures/"
## Порядок слоёв = номера в photo.gdshaderinc.
const LAYERS := [
	"rocky_terrain_02",  # 0 трава сверху
	"forest_leaves_04",  # 1 подстилка леса
	"aerial_grass_rock",  # 2 альпийский луг, тундра
	"rock_face_03",  # 3 скалы гор
	"snow_02",  # 4 снег
	"coast_sand_01",  # 5 песок, дно, пустыня
	"pine_bark",  # 6 кора ели
	"bark_brown_02",  # 7 кора лиственных
	"mud_forest",  # 8 болото
]
const SIZE := 1024
## Поселение вблизи (#219, settlement_close.gd) — свой маленький массив (грузится, только когда к поселению
## спустились): трава вблизи, утоптанная земля, пашня, песок. Номера — в settle_ground.gdshader.
const CLOSE_LAYERS := ["sparse_grass", "brown_mud_02", "farm_soil", "coast_sand_01"]
## Материалы построек (#230; перенесены из пробы 3D, probe3d/scripts/photo.gd): свой массив поменьше
## (BUILD_SIZE), грузится только когда нужны постройки (buildings3d.gd). Порядок — номера PB_* в
## assets/shaders/world3d/buildings.gdshader и kit.gdshader (#246).
const BUILD_LAYERS := [
	"thatch_roof_angled",  # 0 солома
	"clay_plaster",  # 1 глина, мазанка
	"wooden_rough_planks",  # 2 бревна сруба
	"wood_planks_grey",  # 3 доски
	"rock_face",  # 4 камень
	"sparse_grass",  # 5 дёрн
	"brown_mud_02",  # 6 утоптанная земля
	"bark_brown_02",  # 7 кора (шалаш)
	"mud_forest",  # 8 грязь у цоколя
	"castle_wall_slates",  # 9 сухая кладка из сланца (модульные постройки, #246)
	"clay_block_wall",  # 10 саман
	"hessian_230",  # 11 грубая ткань, войлок
	"brown_leather",  # 12 кожа
]
const BUILD_SIZE := 512

static var _albedo: Texture2DArray
static var _normal: Texture2DArray
static var load_ms := 0
static var _close_albedo: Texture2DArray
static var _close_normal: Texture2DArray
static var _build_albedo: Texture2DArray
static var _build_normal: Texture2DArray


static func _load(path: String, fill: Color) -> Image:
	var img := Image.new()
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty() or img.load_jpg_from_buffer(bytes) != OK:
		push_error("world3d: нет текстуры %s" % path)
		img = Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
		img.fill(fill)
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != SIZE or img.get_height() != SIZE:
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return img


static func _build() -> void:
	var t0 := Time.get_ticks_msec()
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	for n in LAYERS:
		albedo.append(_load(DIR + n + "_diff_1k.jpg", Color(0.5, 0.5, 0.5)))
		normal.append(_load(DIR + n + "_nor_gl_1k.jpg", Color(0.5, 0.5, 1.0)))
	_albedo = Texture2DArray.new()
	_albedo.create_from_images(albedo)
	_normal = Texture2DArray.new()
	_normal.create_from_images(normal)
	load_ms = Time.get_ticks_msec() - t0


static func albedo() -> Texture2DArray:
	if _albedo == null:
		_build()
	return _albedo


static func normal() -> Texture2DArray:
	if _normal == null:
		_build()
	return _normal


## Забыть массивы (тесты: перед выходом из Godot ресурсы в статических переменных должны быть освобождены).
static func clear_cache() -> void:
	_albedo = null
	_normal = null
	_close_albedo = null
	_close_normal = null
	_build_albedo = null
	_build_normal = null


## Массивы поселения вблизи (CLOSE_LAYERS) — параметрам close_albedo и close_normal материала.
static func apply_close(mat: ShaderMaterial) -> void:
	if _close_albedo == null:
		var albedo: Array[Image] = []
		var normal: Array[Image] = []
		for n in CLOSE_LAYERS:
			albedo.append(_load(DIR + n + "_diff_1k.jpg", Color(0.5, 0.5, 0.5)))
			normal.append(_load(DIR + n + "_nor_gl_1k.jpg", Color(0.5, 0.5, 1.0)))
		_close_albedo = Texture2DArray.new()
		_close_albedo.create_from_images(albedo)
		_close_normal = Texture2DArray.new()
		_close_normal.create_from_images(normal)
	mat.set_shader_parameter("close_albedo", _close_albedo)
	mat.set_shader_parameter("close_normal", _close_normal)


## Массивы материалов построек: [цвет, нормали] (BUILD_LAYERS, BUILD_SIZE), один раз.
static func build_arrays() -> Array:
	if _build_albedo == null:
		var albedo: Array[Image] = []
		var normal: Array[Image] = []
		for n in BUILD_LAYERS:
			for pair in [
				[albedo, "_diff_1k.jpg", Color(0.5, 0.5, 0.5)], [normal, "_nor_gl_1k.jpg", Color(0.5, 0.5, 1.0)]
			]:
				var img := _load(DIR + n + pair[1], pair[2])
				img.clear_mipmaps()
				img.resize(BUILD_SIZE, BUILD_SIZE, Image.INTERPOLATE_LANCZOS)
				img.generate_mipmaps()
				pair[0].append(img)
		_build_albedo = Texture2DArray.new()
		_build_albedo.create_from_images(albedo)
		_build_normal = Texture2DArray.new()
		_build_normal.create_from_images(normal)
	return [_build_albedo, _build_normal]


## Отдать оба массива материалу (параметры photo_albedo и photo_normal из photo.gdshaderinc).
static func apply(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("photo_albedo", albedo())
	mat.set_shader_parameter("photo_normal", normal())


## Текстура с прозрачностью (карточки листвы) с mip-уровнями.
static func card(path: String) -> ImageTexture:
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		push_error("world3d: нет карточки %s" % path)
		img = Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.convert(Image.FORMAT_RGBA8)
	img.fix_alpha_edges()  # цвет под прозрачными краями — как у соседних листьев (без светлой каймы)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

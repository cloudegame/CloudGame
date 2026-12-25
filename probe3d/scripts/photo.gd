extends RefCounted
## Фотоматериалы CC0 (Poly Haven, см. assets/CREDITS.md): цвет и нормали 1K. Все материалы собраны
## в два массива текстур (Texture2DArray): цвет и нормали; номер слоя — константа ниже, такая же —
## в shaders/photo.gdshaderinc. Файлы читаются напрямую (папка assets/ скрыта от импорта: .gdignore),
## mip-уровни строятся при загрузке. Массивы делаются один раз и кэшируются.

const DIR := "res://assets/textures/"
## Порядок слоёв = номера в shaders/photo.gdshaderinc.
const LAYERS := [
	"rocky_terrain_02",  # 0 трава сверху (средний масштаб)
	"sparse_grass",  # 1 трава вблизи, дёрн
	"forest_leaves_04",  # 2 подстилка леса
	"aerial_grass_rock",  # 3 альпийский луг
	"brown_mud_02",  # 4 утоптанная земля, тропы
	"mud_forest",  # 5 грязь, грядки
	"rock_face_03",  # 6 скалы гор
	"rock_face",  # 7 камень (вблизи)
	"snow_02",  # 8 снег
	"coast_sand_01",  # 9 песок, дно
	"farm_soil",  # 10 пашня
	"pine_bark",  # 11 кора ели
	"bark_brown_02",  # 12 кора лиственных
	"thatch_roof_angled",  # 13 солома
	"clay_plaster",  # 14 глина / мазанка
	"wooden_rough_planks",  # 15 бревна сруба
	"wood_planks_grey",  # 16 доски
	"castle_wall_slates",  # 17 сухая кладка из сланца (горы, #236)
	"clay_block_wall",  # 18 саман — сырцовый кирпич (пустыня, #236)
	"hessian_230",  # 19 грубая ткань, войлок юрт (#236)
	"brown_leather",  # 20 кожа: шатры, шкуры (#236)
]

static var _albedo: Texture2DArray
static var _normal: Texture2DArray
static var load_ms := 0


static func _load(path: String, srgb_fix: bool) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		push_error("probe3d: нет текстуры %s" % path)
		img = Image.create(1024, 1024, false, Image.FORMAT_RGB8)
		img.fill(Color(0.5, 0.5, 1.0) if not srgb_fix else Color(0.5, 0.5, 0.5))
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() != 1024:
		img.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	return img


static func _build() -> void:
	var t0 := Time.get_ticks_msec()
	var albedo: Array[Image] = []
	var normal: Array[Image] = []
	for n in LAYERS:
		albedo.append(_load(DIR + n + "_diff_1k.jpg", true))
		normal.append(_load(DIR + n + "_nor_gl_1k.jpg", false))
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


## Отдать оба массива материалу (параметры photo_albedo и photo_normal из photo.gdshaderinc).
static func apply(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("photo_albedo", albedo())
	mat.set_shader_parameter("photo_normal", normal())


## Текстура с прозрачностью (карточки листвы) с mip-уровнями.
static func card(path: String) -> ImageTexture:
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	img.convert(Image.FORMAT_RGBA8)
	img.fix_alpha_edges()  # цвет под прозрачными краями — как у соседних листьев (без светлой каймы)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## HDRI-небо (Poly Haven, .hdr).
static func hdri(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))

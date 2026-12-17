extends Node2D
## Лаборатория природы: витрина материалов и анимаций природы для близкого масштаба.
## Только отображение, ядро симуляции не используется.
##
## Запуск:  godot --path . -- --art-lab
## Скриншот: godot --path . -- --art-lab --screenshot=res://shots/art_lab.png
##           [--view=water] [--zoom=3] [--center=X,Y] [--wait=1.5]
## Виды (--view): overview — всё сразу, biomes — текстуры биомов, water — море, река, озеро,
## flora — деревья и трава на ветру, combo — всё вместе как кусочек живого мира,
## animals — все кадры диких животных на всех биомах, animals_world — животные в живом лесу и на лугу.
## Переходы между биомами (ниже): forest_steppe, steppe_desert, taiga_tundra, mountains, coast, swamp,
## landscape — общий вид, landscape_far — он же издалека.
## Тропики: jungle_savanna, savanna_steppe, hot_desert, tropics — общий вид, tropics_far — издалека.
## --night (или клавиша N) — ночь: то же затемнение, что в витрине поселения.
##
## Масштаб тот же, что в игре: спрайты SVG рисуются втрое крупнее и уменьшаются (SPRITE_SCALE).

# Номера биомов — как в assets/shaders/ground.gdshader.
enum Biome { GRASS, FOREST, STEPPE, DESERT, SNOW, TUNDRA, SWAMP, MOUNTAIN, BEACH }

const CameraController = preload("res://scripts/view/camera_controller.gd")
const EcotoneLab = preload("res://scripts/view/ecotone_lab.gd")
const NatureNoise = preload("res://scripts/view/nature_noise.gd")

const SHADER_GROUND := preload("res://assets/shaders/ground.gdshader")
const SHADER_SEA := preload("res://assets/shaders/sea.gdshader")
const SHADER_RIVER := preload("res://assets/shaders/river.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")
const SHADER_WIND := preload("res://assets/shaders/wind_sway.gdshader")

const TEX_FIR := preload("res://assets/sprites/nature/tree_fir.svg")
const TEX_PINE := preload("res://assets/sprites/nature/tree_pine.svg")
const TEX_BIRCH := preload("res://assets/sprites/nature/tree_birch.svg")
const TEX_OAK := preload("res://assets/sprites/nature/tree_oak.svg")
const TEX_BUSH := preload("res://assets/sprites/nature/bush.svg")
const TEX_GRASS := preload("res://assets/sprites/nature/grass_tall.svg")
const TEX_GRASS_SMALL := preload("res://assets/sprites/nature/grass_tuft.svg")
const TEX_GRASS_DRY := preload("res://assets/sprites/nature/grass_dry.svg")
const TEX_REEDS := preload("res://assets/sprites/nature/reeds.svg")
const TEX_ROCK := preload("res://assets/sprites/nature/rock.svg")

const SPRITE_SCALE := 1.0 / 3.0
const SECTION := Vector2(640, 360)  # размер одного раздела лаборатории, пиксели мира
const TRANSITIONS_Y := SECTION.y * 3.0  # ниже основных разделов — переходы между биомами (ecotone_lab.gd)
const TRANSITIONS_H := 320.0 * 6.0 + 720.0  # шесть полос-разрезов и общий вид
const LAB_SIZE := Vector2(SECTION.x * 2.0, TRANSITIONS_Y + TRANSITIONS_H)
const COLOR_NIGHT := Color(0.32, 0.37, 0.6)  # CanvasModulate ночью (как в витрине поселения)
const CELL_PX := 64.0  # клетка карты биомов в лаборатории
const DECOR_SEED := 20261216
const GROUND_BORDER_WARP := 0.75  # border_warp в ground.gdshader (по умолчанию)

const BIOME_NAMES := [
	"Трава", "Лесная подстилка", "Степь", "Песок пустыни", "Снег", "Тундра", "Болото", "Камень гор", "Пляж"
]

# Точка основания (в пикселях SVG) и сила ветра для каждого спрайта.
const ANCHORS := {
	"fir": Vector2(48, 108),
	"pine": Vector2(48, 108),
	"birch": Vector2(48, 108),
	"oak": Vector2(60, 112),
	"bush": Vector2(36, 48),
	"grass": Vector2(20, 32),
	"grass_small": Vector2(12, 17),
	"grass_dry": Vector2(20, 30),
	"reeds": Vector2(20, 52),
	"rock": Vector2(24, 30),
}

# Разделы лаборатории: левый верхний угол и вид камеры.
const VIEWS := {
	"overview": [Vector2(640, 540), 2.0 / 3.0],
	"biomes": [Vector2(320, 180), 2.0],
	"water": [Vector2(960, 180), 2.0],
	"flora": [Vector2(320, 540), 2.0],
	"combo": [Vector2(960, 540), 2.0],
	"animals": [Vector2(320, 900), 2.0],
	"animals_world": [Vector2(960, 900), 2.0],
	# Переходы между биомами: каждый разрез целиком (масштаб 1) и общий вид.
	"forest_steppe": [Vector2(640, TRANSITIONS_Y + 160), 1.0],
	"steppe_desert": [Vector2(640, TRANSITIONS_Y + 480), 1.0],
	"taiga_tundra": [Vector2(640, TRANSITIONS_Y + 800), 1.0],
	"mountains": [Vector2(640, TRANSITIONS_Y + 1120), 1.0],
	"coast": [Vector2(640, TRANSITIONS_Y + 1440), 1.0],
	"swamp": [Vector2(640, TRANSITIONS_Y + 1760), 1.0],
	"landscape": [Vector2(640, TRANSITIONS_Y + 2280), 1.0],
	"landscape_far": [Vector2(640, TRANSITIONS_Y + 2280), 0.5],
	# Тропики (#57): разрезы и общий вид ниже общего вида умеренного пояса.
	"jungle_savanna": [Vector2(640, TRANSITIONS_Y + 2800), 1.0],
	"savanna_steppe": [Vector2(640, TRANSITIONS_Y + 3120), 1.0],
	"hot_desert": [Vector2(640, TRANSITIONS_Y + 3440), 1.0],
	"tropics": [Vector2(640, TRANSITIONS_Y + 3960), 1.0],
	"tropics_far": [Vector2(640, TRANSITIONS_Y + 3960), 0.5],
}

# Дикие животные (assets/sprites/animals/, README там же): точка основания в пикселях SVG и кадры.
const ANIMAL_DIR := "res://assets/sprites/animals/"
const ANIMAL_ANCHORS := {
	"deer": Vector2(39, 72),
	"hare": Vector2(24, 40),
	"wolf": Vector2(33, 50),
	"bear": Vector2(42, 63),
}
const ANIMAL_FRAMES := {
	"deer": ["stand", "walk_0", "walk_1", "walk_2", "eat", "sleep"],
	"hare": ["stand", "walk_0", "walk_1", "eat", "sleep"],
	"wolf": ["stand", "walk_0", "walk_1", "walk_2", "hunt", "sleep"],
	"bear": ["stand", "walk_0", "walk_1", "walk_2", "hunt", "sleep"],
}
const WALK_FPS := {"deer": 6.0, "hare": 5.0, "wolf": 7.0, "bear": 4.5}  # кадров шага в секунду
const WALK_SPEED := {"deer": 9.0, "hare": 14.0, "wolf": 12.0, "bear": 6.0}  # пикселей мира в секунду
const MAP_ICON_ANCHOR := Vector2(36, 36)

# Карта биомов раздела «Биомы»: 10×6 клеток, соседи подобраны так, чтобы были видны переходы.
const MAP_BIOMES := [
	[4, 4, 4, 7, 7, 5, 5, 5, 1, 1],
	[4, 4, 7, 7, 7, 5, 5, 1, 1, 1],
	[5, 5, 7, 7, 0, 0, 1, 1, 1, 6],
	[2, 2, 0, 0, 0, 0, 0, 6, 6, 6],
	[2, 2, 2, 3, 3, 0, 8, 8, 6, 6],
	[2, 3, 3, 3, 3, 8, 8, 8, 8, 6],
]
# Подписи биомов: клетка, где стоит подпись.
const BIOME_LABELS := [
	[Biome.SNOW, Vector2(0.9, 0.7)],
	[Biome.MOUNTAIN, Vector2(3.4, 1.0)],
	[Biome.TUNDRA, Vector2(5.9, 0.6)],
	[Biome.FOREST, Vector2(8.2, 1.4)],
	[Biome.GRASS, Vector2(4.6, 3.0)],
	[Biome.SWAMP, Vector2(8.6, 3.4)],
	[Biome.STEPPE, Vector2(0.9, 3.8)],
	[Biome.DESERT, Vector2(3.0, 5.0)],
	[Biome.BEACH, Vector2(6.6, 4.9)],
]
# Раздел «Вода»: трава, у моря пляж (песок продолжается под водой).
const MAP_WATER := [
	[0, 0, 0, 0, 0, 8, 8, 8, 8, 8],
	[0, 0, 0, 0, 0, 8, 8, 8, 8, 8],
	[0, 0, 0, 0, 0, 0, 8, 8, 8, 8],
	[0, 0, 0, 0, 0, 0, 8, 8, 8, 8],
	[0, 0, 0, 0, 0, 8, 8, 8, 8, 8],
	[0, 0, 0, 0, 8, 8, 8, 8, 8, 8],
]
# Раздел «Флора»: трава, лес, степь.
const MAP_FLORA := [
	[0, 0, 0, 0, 1, 1, 1, 2, 2, 2],
	[0, 0, 0, 0, 1, 1, 1, 2, 2, 2],
	[0, 0, 0, 1, 1, 1, 1, 2, 2, 2],
	[0, 0, 0, 0, 1, 1, 2, 2, 2, 2],
	[0, 0, 0, 0, 0, 1, 2, 2, 2, 2],
	[0, 0, 0, 0, 0, 0, 2, 2, 2, 2],
]
# Раздел «Животные»: каждая колонка — свой биом, чтобы проверить, как звери читаются на любой земле.
const ANIMAL_COLUMN_BIOMES := [0, 1, 2, 3, 4, 5, 6, 7, 8, 0]
const ANIMAL_ROWS := [["deer", 96.0], ["hare", 166.0], ["wolf", 250.0], ["bear", 340.0]]
# Раздел «Животные в мире»: лес слева, луг, степь справа внизу, тундра справа вверху.
const MAP_ANIMALS_WORLD := [
	[1, 1, 1, 0, 0, 0, 0, 5, 5, 4],
	[1, 1, 1, 0, 0, 0, 0, 0, 5, 5],
	[1, 1, 0, 0, 0, 0, 0, 0, 0, 5],
	[1, 1, 0, 0, 0, 0, 0, 0, 2, 2],
	[6, 1, 1, 0, 0, 0, 0, 2, 2, 2],
	[6, 6, 1, 0, 0, 0, 2, 2, 2, 2],
]
# Раздел «Всё вместе»: горы со снегом, тундра, лес, луг, болото.
const MAP_COMBO := [
	[1, 1, 1, 0, 5, 5, 7, 7, 4, 4],
	[1, 1, 1, 0, 0, 5, 7, 7, 7, 4],
	[1, 1, 0, 0, 0, 0, 5, 7, 7, 7],
	[6, 1, 0, 0, 0, 0, 0, 5, 7, 7],
	[6, 6, 0, 0, 0, 0, 0, 2, 2, 5],
	[6, 6, 6, 0, 0, 0, 2, 2, 2, 2],
]

var camera: Camera2D
var view_title: Label
var rng := RandomNumberGenerator.new()
var wind_material: ShaderMaterial
var night_modulate: CanvasModulate
var walkers: Array = []  # идущие звери: спрайт, вид, кадр, таймер, скорость
var animal_textures := {}
var ecotones: Node2D


func _ready() -> void:
	var shot_path := ""
	var view := "overview"
	var zoom_override := 0.0
	var center_override: Variant = null
	var wait := 1.5
	var night := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
		elif arg.begins_with("--zoom="):
			zoom_override = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var xy := arg.get_slice("=", 1).split(",")
			center_override = Vector2(xy[0].to_float(), xy[1].to_float())
		elif arg.begins_with("--wait="):
			wait = arg.get_slice("=", 1).to_float()
		elif arg == "--night":
			night = true

	rng.seed = DECOR_SEED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wind_material = ShaderMaterial.new()
	wind_material.shader = SHADER_WIND

	_build_biomes(Vector2.ZERO)
	_build_water(Vector2(SECTION.x, 0))
	_build_flora(Vector2(0, SECTION.y))
	_build_combo(SECTION)
	_build_animals(Vector2(0, SECTION.y * 2.0))
	_build_animals_world(Vector2(SECTION.x, SECTION.y * 2.0))
	ecotones = EcotoneLab.new()
	add_child(ecotones)
	ecotones.build(Vector2(0, TRANSITIONS_Y))

	night_modulate = CanvasModulate.new()
	add_child(night_modulate)
	night_modulate.color = COLOR_NIGHT if night else Color.WHITE

	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, LAB_SIZE)
	camera.zoom_min = 0.25  # переходы биомов проверяем на любом масштабе
	camera.zoom_max = 6.0
	add_child(camera)
	camera.make_current()
	_set_view(view if VIEWS.has(view) else "overview")
	if zoom_override > 0.0:
		camera.zoom = Vector2(zoom_override, zoom_override)
	if center_override != null:
		camera.position = center_override

	var hud := CanvasLayer.new()
	add_child(hud)
	view_title = _make_label("", 18)
	view_title.position = Vector2(10, 690)
	hud.add_child(view_title)
	_update_title()

	if shot_path != "":
		_take_screenshot(shot_path, wait)


func _unhandled_input(event: InputEvent) -> void:
	# Клавиши 1–7 переключают разделы, N — день/ночь.
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N:
			night_modulate.color = Color.WHITE if night_modulate.color != Color.WHITE else COLOR_NIGHT
			return
		var keys := VIEWS.keys()
		var idx: int = event.keycode - KEY_1
		if idx >= 0 and idx < keys.size():
			_set_view(keys[idx])
			_update_title()


func _set_view(view: String) -> void:
	camera.position = VIEWS[view][0]
	camera.zoom = Vector2.ONE * VIEWS[view][1]


func _update_title() -> void:
	view_title.text = "Лаборатория природы   1–7 — разделы, N — ночь, колесо — масштаб, ПКМ — двигать"


func _take_screenshot(path: String, wait: float) -> void:
	# Ждём немного, чтобы волны и ветер успели сдвинуться с начального положения.
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()


# ---------- Разделы ----------


func _build_biomes(origin: Vector2) -> void:
	_ground(origin, MAP_BIOMES)
	for item in BIOME_LABELS:
		var cell: Vector2 = item[1]
		_world_label(BIOME_NAMES[item[0]], origin + cell * CELL_PX, 12)
	_section_title("Биомы: бесшовные текстуры и плавные переходы", origin)


func _build_water(origin: Vector2) -> void:
	_ground(origin, MAP_WATER)
	var decor := _decor_layer()
	# Озеро с камышом и кувшинками.
	var lake_rect := Rect2(origin + Vector2(30, 200), Vector2(170, 110))
	var lake := ColorRect.new()
	lake.position = lake_rect.position
	lake.size = lake_rect.size
	lake.material = _shader_material(SHADER_LAKE)
	add_child(lake)
	for i in 22:
		var a := rng.randf() * TAU
		if a > PI * 1.15 and a < PI * 1.85 and rng.randf() < 0.6:
			continue  # с верхней стороны камыш реже, чтобы гладь была видна
		var r := lake_rect.size * 0.5 * rng.randf_range(0.88, 1.02)
		_put(decor, "reeds", lake_rect.get_center() + Vector2(cos(a) * r.x, sin(a) * r.y), rng.randf_range(0.8, 1.1))
	# Река: от верхнего края раздела, петляя, к морю.
	var river := Line2D.new()
	river.points = PackedVector2Array(
		[
			origin + Vector2(120, -10),
			origin + Vector2(135, 40),
			origin + Vector2(190, 80),
			origin + Vector2(245, 95),
			origin + Vector2(285, 140),
			origin + Vector2(300, 190),
			origin + Vector2(345, 225),
			origin + Vector2(375, 230),
		]
	)
	river.width = 16.0
	river.joint_mode = Line2D.LINE_JOINT_ROUND
	river.texture_mode = Line2D.LINE_TEXTURE_TILE
	river.texture = _white_texture()
	river.material = _shader_material(
		SHADER_RIVER, {"width_px": river.width, "length_uv": _line_length(river) / river.width}
	)
	add_child(river)
	# Море с картой глубины: береговая линия изгибается.
	var sea := TextureRect.new()
	sea.position = origin + Vector2(300, 0)
	sea.size = Vector2(SECTION.x - 300, SECTION.y)
	sea.texture = _sea_depth_texture(sea.size, 100.0)
	sea.stretch_mode = TextureRect.STRETCH_SCALE
	sea.material = _shader_material(SHADER_SEA, {"depth_map": sea.texture})
	add_child(sea)
	# Немного зелени по берегам.
	for p in [
		Vector2(40, 40), Vector2(70, 120), Vector2(230, 30), Vector2(215, 175), Vector2(250, 300), Vector2(12, 150)
	]:
		_put(decor, ["birch", "oak", "bush"][rng.randi() % 3], origin + p)
	for i in 40:
		var p := origin + Vector2(rng.randf_range(10, 330), rng.randf_range(10, 350))
		if not lake_rect.grow(14).has_point(p):
			_put(decor, "grass" if rng.randf() < 0.5 else "grass_small", p)
	_world_label("Озеро", lake_rect.get_center() + Vector2(0, -4), 11)
	_world_label("Река", origin + Vector2(262, 120), 11)
	_world_label("Море", origin + Vector2(560, 180), 12)
	_section_title("Вода: море, река, озеро", origin)


func _build_flora(origin: Vector2) -> void:
	_ground(origin, MAP_FLORA)
	var decor := _decor_layer()
	# Ряд образцов с подписями.
	var samples := [
		["birch", "Берёза", Vector2(40, 120)],
		["oak", "Дуб", Vector2(110, 120)],
		["bush", "Куст", Vector2(175, 120)],
		["fir", "Пихта", Vector2(300, 120)],
		["pine", "Ель", Vector2(370, 120)],
		["grass_dry", "Ковыль", Vector2(480, 120)],
		["rock", "Валун", Vector2(560, 120)],
	]
	for s in samples:
		_put(decor, s[0], origin + s[2], 1.5)
		_world_label(s[1], origin + s[2] + Vector2(0, 12), 10)
	_put(decor, "grass", origin + Vector2(208, 120), 1.5)
	_world_label("Трава", origin + Vector2(208, 132), 10)
	_put(decor, "reeds", origin + Vector2(248, 120), 1.5)
	_world_label("Камыш", origin + Vector2(250, 132), 10)
	# Ниже — «живой» участок: роща, опушка и степь; порыв ветра проходит по всем по очереди.
	for i in 70:
		var p := origin + Vector2(rng.randf_range(8, 632), rng.randf_range(160, 352))
		var b := _biome_at(MAP_FLORA, p - origin)
		match b:
			Biome.FOREST:
				_put(decor, ["fir", "pine", "pine", "bush"][rng.randi() % 4], p)
				for j in 2:
					_put(
						decor,
						["fir", "pine"][rng.randi() % 2],
						p + Vector2(rng.randf_range(-22, 22), rng.randf_range(-16, 16))
					)
			Biome.GRASS:
				_put(decor, ["birch", "oak", "bush", "grass", "grass"][rng.randi() % 5], p)
			_:
				_put(decor, "grass_dry", p)
	for i in 90:
		var p := origin + Vector2(rng.randf_range(8, 632), rng.randf_range(150, 355))
		var b := _biome_at(MAP_FLORA, p - origin)
		_put(decor, "grass_dry" if b == Biome.STEPPE else ("grass_small" if rng.randf() < 0.5 else "grass"), p)
	_section_title("Деревья, кусты и трава на ветру", origin)


func _build_combo(origin: Vector2) -> void:
	_ground(origin, MAP_COMBO)
	var decor := _decor_layer()
	# Горный ручей в озеро.
	var lake_rect := Rect2(origin + Vector2(250, 150), Vector2(120, 80))
	var river := Line2D.new()
	river.points = PackedVector2Array(
		[
			origin + Vector2(520, 60),
			origin + Vector2(470, 85),
			origin + Vector2(440, 130),
			origin + Vector2(390, 150),
			origin + Vector2(345, 180),
		]
	)
	river.width = 10.0
	river.joint_mode = Line2D.LINE_JOINT_ROUND
	river.texture_mode = Line2D.LINE_TEXTURE_TILE
	river.texture = _white_texture()
	river.material = _shader_material(
		SHADER_RIVER, {"width_px": river.width, "flow_speed": 0.6, "length_uv": _line_length(river) / river.width}
	)
	add_child(river)
	var lake := ColorRect.new()
	lake.position = lake_rect.position
	lake.size = lake_rect.size
	lake.material = _shader_material(SHADER_LAKE, {"lily_amount": 0.3})
	add_child(lake)
	for i in 260:
		var p := origin + Vector2(rng.randf_range(6, 634), rng.randf_range(6, 356))
		if lake_rect.grow(10).has_point(p):
			continue
		match _biome_at(MAP_COMBO, p - origin):
			Biome.FOREST:
				_put(decor, ["fir", "pine", "pine", "fir", "bush"][rng.randi() % 5], p)
			Biome.GRASS:
				if rng.randf() < 0.25:
					_put(decor, ["birch", "oak", "bush"][rng.randi() % 3], p)
				else:
					_put(decor, "grass" if rng.randf() < 0.5 else "grass_small", p)
			Biome.STEPPE:
				_put(decor, "grass_dry", p)
			Biome.SWAMP:
				if rng.randf() < 0.6:
					_put(decor, "reeds", p)
			Biome.TUNDRA:
				if rng.randf() < 0.3:
					_put(decor, "rock", p, rng.randf_range(0.6, 0.9))
				elif rng.randf() < 0.4:
					_put(decor, "grass_dry", p, 0.7)
			Biome.MOUNTAIN:
				if rng.randf() < 0.35:
					_put(decor, "rock", p, rng.randf_range(0.7, 1.2))
	_section_title("Всё вместе", origin)


func _process(delta: float) -> void:
	ecotones.set_camera_zoom(camera.zoom.x)
	step_walkers(delta)


## Идущие звери: перебираем кадры шага и двигаем по разделу (у края — разворот).
func step_walkers(delta: float) -> void:
	for w in walkers:
		var s: Sprite2D = w.sprite
		w.timer -= delta
		if w.timer <= 0.0:
			# После долгого кадра не «догоняем» пропущенные шаги: следующий кадр шага через обычный промежуток.
			var period: float = 1.0 / WALK_FPS[w.kind]
			w.timer = period if w.timer <= -period else w.timer + period
			w.frame = (w.frame + 1) % w.frames.size()
			s.texture = _animal_tex(w.kind, w.frames[w.frame])
		var step := walk_step(s.position.x, w.dir, WALK_SPEED[w.kind] * delta, w.min_x, w.max_x)
		s.position.x = step.x
		if int(step.y) != w.dir:
			w.dir = int(step.y)
			s.scale.x = absf(s.scale.x) * w.dir


## Шаг идущего зверя по дорожке [min_x, max_x]: возвращает (новый x, новое направление).
## Направление у края задаётся по стороне (левее min_x — вправо, правее max_x — влево), а позиция
## возвращается в пределы: даже после очень долгого кадра зверь не застревает за краем (баг #42).
static func walk_step(x: float, dir: int, dist: float, min_x: float, max_x: float) -> Vector2:
	x += dir * dist
	if x < min_x:
		dir = 1
	elif x > max_x:
		dir = -1
	return Vector2(clampf(x, min_x, max_x), dir)


func _build_animals(origin: Vector2) -> void:
	var map := []
	for y in 6:
		map.append(ANIMAL_COLUMN_BIOMES.duplicate())
	_ground(origin, map)
	var layer := _decor_layer()
	for i in ANIMAL_COLUMN_BIOMES.size():
		_world_label(BIOME_NAMES[ANIMAL_COLUMN_BIOMES[i]], origin + Vector2(i * CELL_PX + CELL_PX * 0.5, 30), 8)
	for r in ANIMAL_ROWS.size():
		var kind: String = ANIMAL_ROWS[r][0]
		var frames: Array = ANIMAL_FRAMES[kind]
		for i in ANIMAL_COLUMN_BIOMES.size():
			# Сдвиг по строкам: каждый кадр попадает на разные биомы.
			var frame: String = frames[(i + r) % frames.size()]
			_put_animal(layer, kind, frame, origin + Vector2(i * CELL_PX + CELL_PX * 0.5, ANIMAL_ROWS[r][1]))
	_section_title("Животные: все кадры на всех биомах", origin)


func _build_animals_world(origin: Vector2) -> void:
	_ground(origin, MAP_ANIMALS_WORLD)
	var decor := _decor_layer()
	# Лес и опушка, трава на лугу, ковыль в степи.
	for i in 150:
		var p := origin + Vector2(rng.randf_range(6, 634), rng.randf_range(24, 356))
		match _biome_at(MAP_ANIMALS_WORLD, p - origin):
			Biome.FOREST:
				_put(decor, ["fir", "pine", "pine", "birch", "bush"][rng.randi() % 5], p)
			Biome.GRASS:
				if rng.randf() < 0.06:
					_put(decor, ["oak", "birch", "bush"][rng.randi() % 3], p)
				else:
					_put(decor, "grass" if rng.randf() < 0.5 else "grass_small", p)
			Biome.STEPPE:
				_put(decor, "grass_dry", p)
			Biome.SWAMP:
				_put(decor, "reeds", p)
			Biome.TUNDRA:
				if rng.randf() < 0.3:
					_put(decor, "rock", p, 0.7)
	# Стадо оленей пасётся на лугу, один идёт к стаду.
	var herd := [
		[Vector2(300, 150), "eat", false],
		[Vector2(335, 170), "stand", true],
		[Vector2(270, 185), "eat", true],
		[Vector2(318, 205), "sleep", false],
		[Vector2(360, 138), "eat", false]
	]
	for d in herd:
		_put_animal(decor, "deer", d[1], origin + d[0], d[2])
	add_walker(decor, "deer", origin + Vector2(410, 230), -1, origin.x + 340.0, origin.x + 470.0)
	# Зайцы по краю луга и в степи.
	for h in [
		[Vector2(200, 250), "eat", false],
		[Vector2(214, 262), "stand", true],
		[Vector2(505, 300), "sleep", false],
		[Vector2(460, 95), "stand", false]
	]:
		_put_animal(decor, "hare", h[1], origin + h[0], h[2])
	add_walker(decor, "hare", origin + Vector2(540, 250), 1, origin.x + 470.0, origin.x + 620.0)
	# Волчья стая выходит из леса к стаду: вожак бросается вперёд.
	_put_animal(decor, "wolf", "hunt", origin + Vector2(205, 140))
	add_walker(decor, "wolf", origin + Vector2(160, 120), 1, origin.x + 120.0, origin.x + 200.0)
	add_walker(decor, "wolf", origin + Vector2(150, 160), 1, origin.x + 110.0, origin.x + 190.0)
	_put_animal(decor, "wolf", "sleep", origin + Vector2(70, 60))
	# Медведь в лесу: один бредёт по опушке, другой спит, третий встал на дыбы на краю болота.
	add_walker(decor, "bear", origin + Vector2(90, 250), 1, origin.x + 60.0, origin.x + 150.0)
	_put_animal(decor, "bear", "sleep", origin + Vector2(40, 140))
	_put_animal(decor, "bear", "hunt", origin + Vector2(120, 330), true)
	# Значки для карты мира (масштаб 1 — как на карте).
	for icon in [["herd", "Стадо", Vector2(560, 50)], ["pack", "Стая", Vector2(604, 50)]]:
		var s := Sprite2D.new()
		s.texture = load(ANIMAL_DIR + "map_%s.svg" % icon[0])
		s.centered = false
		s.offset = -MAP_ICON_ANCHOR
		s.scale = Vector2.ONE * SPRITE_SCALE
		s.position = origin + icon[2]
		s.z_index = 5
		add_child(s)
		_world_label(icon[1], origin + icon[2] + Vector2(0, 18), 8)
	_section_title("Животные в мире; значки карты", origin)


## Зверь в кадре frame; точка pos — середина под ногами (как у всех спрайтов).
func _put_animal(layer: Node2D, kind: String, frame: String, pos: Vector2, flip := false) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _animal_tex(kind, frame)
	s.centered = false
	s.offset = -ANIMAL_ANCHORS[kind]
	s.position = pos
	s.scale = Vector2(SPRITE_SCALE * (-1.0 if flip else 1.0), SPRITE_SCALE)
	layer.add_child(s)
	return s


## Идущий зверь: ходит туда-обратно между min_x и max_x (координаты мира).
func add_walker(layer: Node2D, kind: String, pos: Vector2, dir: int, min_x: float, max_x: float) -> void:
	var frames: Array = []
	for fr in ANIMAL_FRAMES[kind]:
		if fr.begins_with("walk_"):
			frames.append(fr)
	var s := _put_animal(layer, kind, frames[0], pos, dir < 0)
	walkers.append(
		{
			"sprite": s,
			"kind": kind,
			"frames": frames,
			"frame": rng.randi() % frames.size(),
			"timer": rng.randf() / WALK_FPS[kind],
			"dir": dir,
			"min_x": min_x,
			"max_x": max_x
		}
	)


func _animal_tex(kind: String, frame: String) -> Texture2D:
	var key := kind + "_" + frame
	if not animal_textures.has(key):
		animal_textures[key] = load(ANIMAL_DIR + key + ".svg")
	return animal_textures[key]


# ---------- Строительные блоки ----------


## Земля раздела: прямоугольник с шейдером биомов и картой клеток.
func _ground(origin: Vector2, map: Array) -> void:
	var h := map.size()
	var w: int = map[0].size()
	var img := Image.create(w, h, false, Image.FORMAT_R8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(map[y][x] / 255.0, 0, 0))
	var rect := ColorRect.new()
	rect.position = origin
	rect.size = SECTION
	rect.material = _shader_material(
		SHADER_GROUND,
		{
			"biome_map": ImageTexture.create_from_image(img),
			"map_cells": Vector2(w, h),
			"cell_px": CELL_PX,
		}
	)
	add_child(rect)


## Слой спрайтов с сортировкой по высоте (дальние рисуются раньше ближних).
func _decor_layer() -> Node2D:
	var layer := Node2D.new()
	layer.y_sort_enabled = true
	add_child(layer)
	return layer


func _put(layer: Node2D, kind: String, pos: Vector2, k := 1.0) -> void:
	var tex: Texture2D = {
		"fir": TEX_FIR,
		"pine": TEX_PINE,
		"birch": TEX_BIRCH,
		"oak": TEX_OAK,
		"bush": TEX_BUSH,
		"grass": TEX_GRASS,
		"grass_small": TEX_GRASS_SMALL,
		"grass_dry": TEX_GRASS_DRY,
		"reeds": TEX_REEDS,
		"rock": TEX_ROCK,
	}[kind]
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = -ANCHORS[kind]
	s.position = pos
	var size_k := k * rng.randf_range(0.9, 1.1)
	s.scale = Vector2(
		SPRITE_SCALE * size_k * (-1.0 if rng.randf() < 0.5 and kind != "rock" else 1.0), SPRITE_SCALE * size_k
	)
	if kind != "rock":
		s.material = wind_material
	layer.add_child(s)


func _shader_material(shader: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for key in params:
		m.set_shader_parameter(key, params[key])
	return m


## Биом под точкой — с тем же изгибом границ, что рисует ground.gdshader (шум перенесён в NatureNoise),
## поэтому деревья и трава не выстраиваются «ступеньками» по клеткам, а повторяют край на земле.
func _biome_at(map: Array, local: Vector2) -> int:
	var k := 1.0 / (CELL_PX * 1.1)
	var wx := NatureNoise.fbm4(local.x * k, local.y * k)
	var wy := NatureNoise.fbm4(local.x * k + 31.7, local.y * k + 31.7)
	var warp := Vector2(wx, wy) - Vector2(0.5, 0.5)
	var fx := NatureNoise.fbm3(local.x / 11.0, local.y / 11.0)
	var fy := NatureNoise.fbm3(local.x / 11.0 + 7.7, local.y / 11.0 + 7.7)
	var fringe := Vector2(fx, fy) - Vector2(0.5, 0.5)
	var c := local / CELL_PX + warp * 2.0 * GROUND_BORDER_WARP + fringe * 0.22
	var cx := clampi(floori(c.x), 0, map[0].size() - 1)
	var cy := clampi(floori(c.y), 0, map.size() - 1)
	return map[cy][cx]


## Карта глубины моря: 0 у берега, 1 вдали. Берег слева, линия берега изгибается.
func _sea_depth_texture(size: Vector2, shelf_px: float) -> ImageTexture:
	var w := int(size.x / 4.0)
	var h := int(size.y / 4.0)
	var img := Image.create(w, h, false, Image.FORMAT_RF)
	for y in h:
		var py := y * 4.0
		var coast := 90.0 + 28.0 * sin(py / 55.0) + 14.0 * sin(py / 23.0 + 1.3)
		for x in w:
			var d := clampf((x * 4.0 - coast) / (size.x - coast - 20.0), 0.0, 1.0)
			# Пологая отмель у берега (до глубины 0.35), затем склон в глубину.
			var shelf := shelf_px / (size.x - coast)
			var depth := d / shelf * 0.35 if d < shelf else 0.35 + (d - shelf) / (1.0 - shelf) * 0.65
			img.set_pixel(x, y, Color(clampf(depth, 0.0, 1.0), 0, 0))
	return ImageTexture.create_from_image(img)


func _line_length(line: Line2D) -> float:
	var total := 0.0
	for i in range(1, line.points.size()):
		total += line.points[i - 1].distance_to(line.points[i])
	return total


func _white_texture() -> ImageTexture:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


func _make_label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color("f4ecd8"))
	l.add_theme_color_override("font_outline_color", Color("2b2116"))
	l.add_theme_constant_override("outline_size", 4)
	return l


## Подпись в мире, по центру точки.
func _world_label(text: String, center: Vector2, font_size: int) -> void:
	var l := _make_label(text, font_size * 2)
	l.scale = Vector2(0.5, 0.5)  # шрифт вдвое крупнее и вдвое меньше — чётче при приближении
	l.z_index = 10
	add_child(l)
	l.position = center - l.get_combined_minimum_size() * 0.25


func _section_title(text: String, origin: Vector2) -> void:
	var l := _make_label(text, 28)
	l.scale = Vector2(0.5, 0.5)
	l.position = origin + Vector2(6, 4)
	l.z_index = 10
	add_child(l)

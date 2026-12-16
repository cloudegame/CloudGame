extends Node2D
## Витрина деталей поселения: вручную собранная деревня из всех спрайтов assets/sprites/settlement
## и полоса «трава и цветы по биомам». Только отображение, ядро симуляции не используется.
##
## Запуск:  godot --path . -- --showcase
## Скриншот: godot --path . -- --showcase --screenshot=res://shots/showcase.png [--view=yard] [--night]
##           [--zoom=3] [--center=X,Y] [--wait=1.5]
## Виды (--view): village — вся деревня, yard — площадь и дворы крупно, farm — поля, мельница, загон,
## work — кузница, лесоруб, мостки; biomes — трава, кусты и цветы по биомам.
## Клавиши 1–5 — виды, N — день/ночь, колесо — масштаб, ПКМ — двигать.
##
## Масштаб как в игре: SVG нарисованы втрое крупнее и уменьшаются (SPRITE_SCALE).
## Точки привязки спрайтов — в assets/sprites/settlement/README.md (здесь те же числа).

const CameraController = preload("res://scripts/view/camera_controller.gd")

const SHADER_GROUND := preload("res://assets/shaders/ground.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")
const SHADER_PATH := preload("res://assets/shaders/path.gdshader")
const SHADER_WIND := preload("res://assets/shaders/wind_sway.gdshader")
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")

const DIR := "res://assets/sprites/settlement/"
const SPRITE_SCALE := 1.0 / 3.0
const CELL_PX := 64.0
const VILLAGE := Vector2(640, 384)          # деревня: 10×6 клеток земли
const STRIP_Y := 384.0                      # ниже — полоса биомов
const STRIP_ROWS := 4
const WORLD := Vector2(640, 384 + 64 * STRIP_ROWS)
const DECOR_SEED := 1212

const COLOR_NIGHT := Color(0.32, 0.37, 0.6)     # CanvasModulate ночью
const COLOR_WINDOW := Color("ffcf73")
const COLOR_FORGE := Color("ff9a3c")
const HOUSE_WINDOWS := [Vector2(32, 90), Vector2(88, 90)]   # окна избы в пикселях SVG
const FORGE_POS := Vector2(43, 98)                           # горн в smithy.svg
const SAILS_AXIS := Vector2(66, 44)                          # ось крыльев в windmill.svg
const SAILS_SPEED := 0.6                                     # рад/с
const ANIM_FRAME_TIME := Vector2(0.5, 1.6)                   # смена кадра животных: от и до, секунды
const PATH_WIDTH := 9.0
const STREET_WIDTH := 16.0
const FENCE_STEP := 24.0                                     # шаг секции забора в пикселях мира

# Точка основания каждого спрайта в пикселях SVG (см. README набора).
const ANCHORS := {
	"bench": Vector2(30, 30), "well": Vector2(36, 76), "woodpile": Vector2(42, 48),
	"barrel": Vector2(15, 32), "haystack": Vector2(36, 64), "cart": Vector2(48, 54),
	"fence_wattle_h": Vector2(4, 40), "fence_wattle_v": Vector2(12, 26),
	"pen_rail_h": Vector2(4, 40), "pen_rail_v": Vector2(12, 26),
	"garden": Vector2(75, 102), "field_plowed": Vector2(96, 144), "field_sprouts": Vector2(96, 144),
	"field_ripe": Vector2(96, 144), "stump": Vector2(20, 30), "sawhorse": Vector2(33, 42),
	"logs": Vector2(45, 42), "smithy": Vector2(75, 124), "windmill": Vector2(66, 178),
	"barn": Vector2(84, 130), "pier": Vector2(33, 144),
	"cow": Vector2(33, 46), "sheep": Vector2(22, 33), "pig": Vector2(23, 32),
	"chicken": Vector2(12, 22), "hen_brown": Vector2(12, 22),
	"grass_tint_a": Vector2(20, 32), "grass_tint_b": Vector2(12, 20),
	"flowers_daisy": Vector2(21, 36), "flowers_cornflower": Vector2(21, 36),
	"flowers_poppy": Vector2(21, 36), "flowers_buttercup": Vector2(21, 36),
	"flowers_bluebell": Vector2(21, 36), "flowers_fireweed": Vector2(21, 36),
	"shrub_tint": Vector2(36, 47), "shrub_lilac": Vector2(36, 55), "path_patch": Vector2(60, 45),
	# Спрайты из других папок.
	"house": Vector2(60, 114), "market": Vector2(120, 162),
	"birch": Vector2(48, 108), "oak": Vector2(60, 112), "fir": Vector2(48, 108), "pine": Vector2(48, 108),
	"reeds": Vector2(20, 52), "bush": Vector2(36, 48), "rock": Vector2(24, 30),
}
const OTHER_PATHS := {
	"house": "res://assets/sprites/buildings/house.svg",
	"market": "res://assets/sprites/buildings/market_stall.svg",
	"birch": "res://assets/sprites/nature/tree_birch.svg", "oak": "res://assets/sprites/nature/tree_oak.svg",
	"fir": "res://assets/sprites/nature/tree_fir.svg", "pine": "res://assets/sprites/nature/tree_pine.svg",
	"reeds": "res://assets/sprites/nature/reeds.svg", "bush": "res://assets/sprites/nature/bush.svg",
	"rock": "res://assets/sprites/nature/rock.svg",
}
const ANIMALS := ["cow", "sheep", "pig", "chicken", "hen_brown"]
const SWAYING := ["grass_tint_a", "grass_tint_b", "flowers_daisy", "flowers_cornflower", "flowers_poppy",
	"flowers_buttercup", "flowers_bluebell", "flowers_fireweed", "shrub_tint", "shrub_lilac",
	"birch", "oak", "fir", "pine", "reeds", "bush"]

# Палитры травы по биомам — те же, что в docs/art-style.md («Трава и кусты по биомам»).
# grass — цвета modulate для grass_tint_*, shrub — для shrub_tint, flowers — какие цветы растут.
const BIOME_PALETTES := [
	{"name": "Луг", "ground": 0, "grass": ["8fb558", "7fa34c", "9cbf62"], "shrub": "9cc45e",
		"flowers": ["daisy", "buttercup", "cornflower", "poppy", "bluebell"]},
	{"name": "Смеш. лес", "ground": 1, "grass": ["6f9346", "7a9a4e", "63863f"], "shrub": "7ea456",
		"flowers": ["bluebell", "daisy"]},
	{"name": "Тайга", "ground": 1, "grass": ["64804c", "728d56", "587244"], "shrub": "688c52",
		"flowers": ["fireweed", "bluebell"]},
	{"name": "Степь", "ground": 2, "grass": ["d2b86c", "c2aa62", "b4b07a"], "shrub": "b8b878",
		"flowers": ["poppy", "buttercup"]},
	{"name": "Пустыня", "ground": 3, "grass": ["c9b27a", "b8a06a", "a8a070"], "shrub": "a8a470",
		"flowers": []},
	{"name": "Тундра", "ground": 5, "grass": ["a09a72", "8e946a", "b0a27c"], "shrub": "989c70",
		"flowers": ["fireweed", "daisy"]},
	{"name": "Снег", "ground": 4, "grass": ["c8ccbc", "b4bca8", "d4d2c4"], "shrub": "84947c",
		"flowers": []},
	{"name": "Болото", "ground": 6, "grass": ["7a8a48", "6a7a3e", "8a9452"], "shrub": "789048",
		"flowers": ["buttercup", "fireweed"]},
	{"name": "Горы", "ground": 7, "grass": ["8a9466", "7c8a5e", "98a070"], "shrub": "869464",
		"flowers": ["bluebell"]},
	{"name": "Пляж", "ground": 8, "grass": ["b4b67c", "a4a870", "c2be86"], "shrub": "a6b078",
		"flowers": []},
]

const VIEWS := {
	"village": [Vector2(320, 192), 2.0],
	"yard": [Vector2(250, 205), 4.0],
	"farm": [Vector2(330, 112), 3.5],
	"work": [Vector2(300, 300), 3.0],
	"biomes": [Vector2(320, 460), 2.0],
}

var rng := RandomNumberGenerator.new()
var camera: Camera2D
var wind_material: ShaderMaterial
var textures := {}
var decor: Node2D                 # спрайты с сортировкой по высоте
var glow_layer: CanvasLayer       # свет окон и горна: поверх ночного затемнения
var night_modulate: CanvasModulate
var occupied: Array[Rect2] = []   # занятые места: здесь трава не растёт
var paths: Array = []             # [PackedVector2Array, ширина]
var animals: Array = []           # [{sprite, kind, timer, frame}]
var sails: Sprite2D
var forge_glows: Array[Sprite2D] = []
var time := 0.0


func _ready() -> void:
	var shot_path := ""
	var view := "village"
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
	_load_textures()

	# Земля полосы биомов кладётся до спрайтов деревни, иначе закроет их.
	_build_biome_ground(Vector2(0, STRIP_Y))
	_build_village()
	_build_biome_strip(Vector2(0, STRIP_Y))

	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD)
	add_child(camera)
	camera.make_current()
	_set_view(view if VIEWS.has(view) else "village")
	if zoom_override > 0.0:
		camera.zoom = Vector2(zoom_override, zoom_override)
	if center_override != null:
		camera.position = center_override

	night_modulate = CanvasModulate.new()
	add_child(night_modulate)
	_set_night(night)

	var hud := CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var title := _make_label("Витрина поселения   1–5 — виды, N — ночь, колесо — масштаб, ПКМ — двигать", 18)
	title.position = Vector2(10, 690)
	hud.add_child(title)

	if shot_path != "":
		_take_screenshot(shot_path, wait)


func _process(delta: float) -> void:
	time += delta
	if sails:
		sails.rotation = time * SAILS_SPEED
	for a in animals:
		a.timer -= delta
		if a.timer <= 0.0:
			a.frame = 1 - a.frame
			a.sprite.texture = textures["%s_%d" % [a.kind, a.frame]]
			a.timer = rng.randf_range(ANIM_FRAME_TIME.x, ANIM_FRAME_TIME.y)
	# Огонь в горне мерцает.
	var flicker := 0.8 + 0.12 * sin(time * 9.0) + 0.08 * sin(time * 23.0 + 1.3)
	for g in forge_glows:
		g.modulate.a = flicker


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N:
			_set_night(not glow_layer.visible)
			return
		var keys := VIEWS.keys()
		var idx: int = event.keycode - KEY_1
		if idx >= 0 and idx < keys.size():
			_set_view(keys[idx])


func _set_view(view: String) -> void:
	camera.position = VIEWS[view][0]
	camera.zoom = Vector2.ONE * VIEWS[view][1]


func _set_night(on: bool) -> void:
	night_modulate.color = COLOR_NIGHT if on else Color.WHITE
	glow_layer.visible = on


func _take_screenshot(path: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()


func _load_textures() -> void:
	for kind in ANCHORS:
		if OTHER_PATHS.has(kind):
			textures[kind] = load(OTHER_PATHS[kind])
		elif kind in ANIMALS:
			textures[kind + "_0"] = load(DIR + kind + "_0.svg")
			textures[kind + "_1"] = load(DIR + kind + "_1.svg")
		else:
			textures[kind] = load(DIR + kind + ".svg")
	textures["windmill_sails"] = load(DIR + "windmill_sails.svg")


# ---------- Деревня ----------

func _build_village() -> void:
	_ground(Vector2.ZERO, _filled_map(10, 6, 0))
	# Озеро с мостками (правый нижний угол).
	var lake_rect := Rect2(470, 282, 190, 110)
	var lake := ColorRect.new()
	lake.position = lake_rect.position
	lake.size = lake_rect.size
	lake.material = _shader_material(SHADER_LAKE, {"lily_amount": 0.35})
	add_child(lake)
	occupied.append(lake_rect.grow(6))

	# Дорожки: сначала тропы, сверху — мощёная улица.
	var path_layer := Node2D.new()
	add_child(path_layer)
	_path(path_layer, [Vector2(118, 202), Vector2(112, 150), Vector2(124, 108)], PATH_WIDTH)          # к полям
	_path(path_layer, [Vector2(20, 104), Vector2(130, 106), Vector2(236, 102)], PATH_WIDTH * 0.8)    # межа под полями
	_path(path_layer, [Vector2(300, 182), Vector2(306, 140), Vector2(330, 120), Vector2(372, 118)], PATH_WIDTH)  # к амбару
	_path(path_layer, [Vector2(306, 140), Vector2(292, 116)], PATH_WIDTH * 0.8)                        # к мельнице
	_path(path_layer, [Vector2(515, 202), Vector2(505, 150), Vector2(489, 106)], PATH_WIDTH)          # к загону
	_path(path_layer, [Vector2(332, 206), Vector2(338, 250), Vector2(316, 302)], PATH_WIDTH)          # к кузнице
	_path(path_layer, [Vector2(440, 206), Vector2(476, 246), Vector2(545, 280)], PATH_WIDTH)          # к мосткам
	_path(path_layer, [Vector2(196, 206), Vector2(188, 270), Vector2(150, 318), Vector2(120, 336)], PATH_WIDTH)  # к лесоруба
	_patch(path_layer, Vector2(296, 184), Vector2(2.6, 1.9))   # площадь у колодца
	_patch(path_layer, Vector2(300, 306), Vector2(1.7, 1.1))   # двор кузницы
	_patch(path_layer, Vector2(128, 326), Vector2(1.9, 1.3))   # делянка лесоруба
	_patch(path_layer, Vector2(489, 84), Vector2(2.2, 1.3))    # вытоптано в загоне
	_path(path_layer, [Vector2(-10, 206), Vector2(120, 200), Vector2(250, 208), Vector2(380, 202),
		Vector2(520, 206), Vector2(650, 198)], STREET_WIDTH, 1)

	decor = Node2D.new()
	decor.y_sort_enabled = true
	add_child(decor)
	glow_layer = CanvasLayer.new()
	glow_layer.layer = 2
	glow_layer.follow_viewport_enabled = true
	add_child(glow_layer)

	# Поля (три состояния) и межа.
	_put("field_plowed", Vector2(60, 96))
	_put("field_sprouts", Vector2(128, 96))
	_put("field_ripe", Vector2(196, 96))
	# Мельница с крыльями, амбар, стога.
	var mill := _put("windmill", Vector2(282, 112))
	sails = Sprite2D.new()
	sails.texture = textures["windmill_sails"]
	sails.position = SAILS_AXIS - ANCHORS["windmill"]   # в пикселях SVG мельницы
	mill.add_child(sails)
	_put("barn", Vector2(376, 112))
	_put("haystack", Vector2(244, 128))
	_put("haystack", Vector2(420, 120), 0.85)
	_put("cart", Vector2(330, 132), 1.0, true)
	_put("barrel", Vector2(404, 116))

	# Загон из жердей: коровы и овцы.
	_fence("pen_rail", Vector2(441, 56), 4, 2, 2)
	_animal("cow", Vector2(466, 86), false)
	_animal("cow", Vector2(512, 70), true)
	_animal("sheep", Vector2(462, 66), false)
	_animal("sheep", Vector2(500, 96), true)
	_animal("sheep", Vector2(522, 92), false)
	_put("haystack", Vector2(566, 98), 0.8)

	# Избы вдоль улицы (север).
	for x in [60.0, 170.0, 470.0, 560.0]:
		_house(Vector2(x, 180))
	_put("garden", Vector2(220, 182))
	_fence("fence_wattle", Vector2(195, 146), 2, 0, -1, true)
	_put("shrub_lilac", Vector2(610, 178))
	_put("shrub_lilac", Vector2(28, 178), 0.9)
	_put("woodpile", Vector2(596, 182), 0.9)
	_put("barrel", Vector2(510, 178))
	_put("barrel", Vector2(98, 176))
	_put("bench", Vector2(92, 186))

	# Площадь: колодец, скамейки, рынок, телега.
	_put("well", Vector2(296, 180))
	_put("bench", Vector2(262, 192))
	_put("bench", Vector2(330, 166), 1.0, true)
	_put("market", Vector2(392, 184))
	_put("cart", Vector2(436, 232))
	_put("barrel", Vector2(354, 184))
	_put("barrel", Vector2(360, 188))

	# Южная сторона: избы, свинарник, кузница.
	_house(Vector2(60, 270))
	_house(Vector2(150, 274))
	_house(Vector2(392, 272))
	_put("woodpile", Vector2(100, 262), 0.9)
	_put("shrub_lilac", Vector2(420, 270), 0.85)
	_fence("fence_wattle", Vector2(206, 232), 2, 2, 0)
	_animal("pig", Vector2(222, 254), false)
	_animal("pig", Vector2(238, 270), true)
	var smithy_base := Vector2(300, 300)
	_put("smithy", smithy_base)
	_glow(smithy_base + (FORGE_POS - ANCHORS["smithy"]) * SPRITE_SCALE, 30.0, Color(COLOR_FORGE, 0.9))
	forge_glows.append(glow_layer.get_child(glow_layer.get_child_count() - 1))
	_put("barrel", Vector2(336, 296))
	_put("logs", Vector2(262, 318), 0.7)
	for p in [Vector2(116, 232), Vector2(130, 238), Vector2(348, 232), Vector2(424, 250), Vector2(105, 244)]:
		_animal("hen_brown" if rng.randf() < 0.5 else "chicken", p, rng.randf() < 0.5)

	# Лесоруб у опушки.
	_put("stump", Vector2(104, 330))
	_put("sawhorse", Vector2(146, 344))
	_put("logs", Vector2(176, 326))
	_put("stump", Vector2(86, 352), 0.8)
	for p in [Vector2(18, 310), Vector2(42, 328), Vector2(14, 352), Vector2(50, 372), Vector2(70, 300),
			Vector2(30, 290), Vector2(210, 380), Vector2(186, 368)]:
		_put(["fir", "pine"][rng.randi() % 2], p, rng.randf_range(0.9, 1.15), rng.randf() < 0.5)

	# Мостки и камыш на озере.
	_put("pier", Vector2(546, 286), 1.0, false, Color.WHITE, true)
	var lake_c := lake_rect.get_center()
	for i in 14:
		var a := rng.randf() * TAU
		if a > PI * 1.3 and a < PI * 1.7:
			continue   # у мостков камыша нет
		var r := lake_rect.size * 0.5 * rng.randf_range(0.86, 0.98)
		_put("reeds", lake_c + Vector2(cos(a) * r.x, sin(a) * r.y), rng.randf_range(0.8, 1.05), rng.randf() < 0.5)

	# Деревья по краям деревни.
	for p in [Vector2(14, 40), Vector2(256, 30), Vector2(612, 40), Vector2(628, 130), Vector2(600, 240),
			Vector2(440, 160), Vector2(178, 236), Vector2(354, 360), Vector2(420, 372), Vector2(250, 372)]:
		_put(["birch", "oak", "birch"][rng.randi() % 3], p, rng.randf_range(0.85, 1.1), rng.randf() < 0.5)
	_put("bush", Vector2(596, 150))
	_put("shrub_tint", Vector2(270, 360), 1.0, false, _tint(BIOME_PALETTES[0].shrub))
	_put("shrub_tint", Vector2(458, 142), 0.9, false, _tint(BIOME_PALETTES[1].shrub))
	_put("rock", Vector2(236, 60), 0.8)

	# Трава и цветы по лугу — где свободно.
	var meadow: Dictionary = BIOME_PALETTES[0]
	_scatter_grass(Rect2(Vector2.ZERO, VILLAGE), meadow, 520, 70)


func _house(base: Vector2) -> void:
	_put("house", base)
	for w in HOUSE_WINDOWS:
		_glow(base + (w - ANCHORS["house"]) * SPRITE_SCALE, 22.0, Color(COLOR_WINDOW, 0.7))


## Забор-прямоугольник из секций: nx секций по горизонтали, ny по вертикали.
## gate — номер нижней секции, которую пропустить (калитка), -1 — без калитки.
## open_bottom — только верхняя линия (например, плетень за огородом).
func _fence(kind: String, top_left: Vector2, nx: int, ny: int, gate := -1, top_only := false) -> void:
	for i in nx:
		_put(kind + "_h", top_left + Vector2(i * FENCE_STEP, 0))
		if not top_only and i != gate:
			_put(kind + "_h", top_left + Vector2(i * FENCE_STEP, ny * FENCE_STEP))
	if top_only:
		return
	for j in ny:
		_put(kind + "_v", top_left + Vector2(0, j * FENCE_STEP))
		_put(kind + "_v", top_left + Vector2(nx * FENCE_STEP, j * FENCE_STEP))
	occupied.append(Rect2(top_left - Vector2(2, 14), Vector2(nx, ny) * FENCE_STEP + Vector2(4, 16)))


func _animal(kind: String, pos: Vector2, flip: bool) -> void:
	var frame := rng.randi() % 2
	var s := _put(kind + "_%d" % frame, pos, 1.0, flip, Color.WHITE, false, ANCHORS[kind])
	animals.append({"sprite": s, "kind": kind, "frame": frame,
		"timer": rng.randf_range(ANIM_FRAME_TIME.x, ANIM_FRAME_TIME.y)})


# ---------- Полоса биомов ----------

func _build_biome_ground(origin: Vector2) -> void:
	var map := []
	for y in STRIP_ROWS:
		var row := []
		for pal in BIOME_PALETTES:
			row.append(pal.ground)
		map.append(row)
	_ground(origin, map)


func _build_biome_strip(origin: Vector2) -> void:
	var cols := BIOME_PALETTES.size()
	for i in cols:
		var pal: Dictionary = BIOME_PALETTES[i]
		var cell := Rect2(origin + Vector2(i * CELL_PX, 18), Vector2(CELL_PX, CELL_PX * STRIP_ROWS - 22))
		_world_label(pal.name, origin + Vector2(i * CELL_PX + CELL_PX * 0.5, 9), 10)
		# Два куста и плотный ковёр травы с цветами этого биома.
		_put("shrub_tint", cell.position + Vector2(18, 60), 1.0, false, _tint(pal.shrub))
		_put("shrub_tint", cell.position + Vector2(44, 150), 0.8, true, _tint(pal.shrub))
		_scatter_grass(cell.grow_individual(-4, 0, -4, 0), pal, 60, 12)


## Пучки травы (раскраска по биому) и цветы на свободных местах прямоугольника.
func _scatter_grass(area: Rect2, pal: Dictionary, grass_count: int, flower_count: int) -> void:
	var placed := 0
	var tries := 0
	while placed < grass_count and tries < grass_count * 6:
		tries += 1
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		if not _is_free(p):
			continue
		var kind := "grass_tint_a" if rng.randf() < 0.55 else "grass_tint_b"
		var col := _tint(pal.grass[rng.randi() % pal.grass.size()])
		_put(kind, p, rng.randf_range(0.85, 1.15), rng.randf() < 0.5, col)
		placed += 1
	if pal.flowers.is_empty():
		return
	placed = 0
	tries = 0
	while placed < flower_count and tries < flower_count * 8:
		tries += 1
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		if not _is_free(p):
			continue
		# Цветы растут куртинками: 1–3 пучка рядом.
		var kind: String = "flowers_" + pal.flowers[rng.randi() % pal.flowers.size()]
		for k in rng.randi_range(1, 3):
			var q := p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4))
			if _is_free(q):
				_put(kind, q, rng.randf_range(0.8, 1.05), rng.randf() < 0.5)
		placed += 1


func _is_free(p: Vector2) -> bool:
	for r in occupied:
		if r.has_point(p):
			return false
	for item in paths:
		var pts: PackedVector2Array = item[0]
		var half: float = item[1] * 0.5 + 3.0
		for i in range(1, pts.size()):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i])) < half:
				return false
	return true


# ---------- Строительные блоки ----------

func _filled_map(w: int, h: int, biome: int) -> Array:
	var map := []
	for y in h:
		var row := []
		row.resize(w)
		row.fill(biome)
		map.append(row)
	return map


func _ground(origin: Vector2, map: Array, size := Vector2.ZERO) -> void:
	var h := map.size()
	var w: int = map[0].size()
	var img := Image.create(w, h, false, Image.FORMAT_R8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(map[y][x] / 255.0, 0, 0))
	var rect := ColorRect.new()
	rect.position = origin
	rect.size = size if size != Vector2.ZERO else Vector2(w, h) * CELL_PX
	rect.material = _shader_material(SHADER_GROUND, {
		"biome_map": ImageTexture.create_from_image(img),
		"map_cells": Vector2(w, h),
		"cell_px": CELL_PX,
	})
	add_child(rect)


## Дорожка: Line2D с шейдером path.gdshader. style 0 — тропа, 1 — мостовая.
func _path(layer: Node2D, points: Array, width: float, style := 0) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array(points)
	line.width = width
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture = _white_texture()
	line.material = _shader_material(SHADER_PATH, {"style": style})
	layer.add_child(line)
	paths.append([line.points, width])


func _patch(layer: Node2D, center: Vector2, k: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = textures["path_patch"]
	s.position = center
	s.scale = k * SPRITE_SCALE
	layer.add_child(s)


## Поставить спрайт так, чтобы его точка привязки попала в pos. Возвращает спрайт.
func _put(kind: String, pos: Vector2, k := 1.0, flip := false, tint := Color.WHITE, flip_v := false,
		anchor_override := Vector2(-1, -1)) -> Sprite2D:
	var anchor: Vector2 = anchor_override if anchor_override.x >= 0.0 else ANCHORS[kind]
	var tex: Texture2D = textures[kind]
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = -anchor
	s.position = pos
	s.scale = Vector2(SPRITE_SCALE * k * (-1.0 if flip else 1.0), SPRITE_SCALE * k * (-1.0 if flip_v else 1.0))
	s.modulate = tint
	if kind in SWAYING:
		s.material = wind_material
	decor.add_child(s)
	# Крупные постройки занимают место: трава под ними не растёт.
	var size := tex.get_size() * SPRITE_SCALE * k
	if size.x > 30.0 and not kind.begins_with("grass") and not kind.begins_with("flowers"):
		var top_left := pos - anchor * SPRITE_SCALE * k
		if flip_v:
			top_left.y = pos.y
		occupied.append(Rect2(top_left + Vector2(0, size.y * 0.35), Vector2(size.x, size.y * 0.65)))
	return s


func _glow(pos: Vector2, size: float, color: Color) -> void:
	var g := Sprite2D.new()
	g.texture = TEX_GLOW
	g.position = pos
	g.scale = Vector2.ONE * size / TEX_GLOW.get_size().x
	g.modulate = color
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = m
	glow_layer.add_child(g)


func _tint(hex: String) -> Color:
	return Color(hex)


func _shader_material(shader: Shader, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for key in params:
		m.set_shader_parameter(key, params[key])
	return m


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


func _world_label(text: String, center: Vector2, font_size: int) -> void:
	var l := _make_label(text, font_size * 2)
	l.scale = Vector2(0.5, 0.5)
	l.z_index = 10
	add_child(l)
	l.position = center - l.get_combined_minimum_size() * 0.25

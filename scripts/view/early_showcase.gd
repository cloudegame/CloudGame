extends Node2D
## Витрина графики первых эпох (родовая община): стоянки племени в лесу, у реки и в степи,
## первые земледельцы и каталог всех спрайтов assets/sprites/early. Только отображение.
##
## Запуск:  godot --path . -- --early
## Скриншот: godot --path . -- --early --screenshot=res://shots/early.png [--view=forest] [--night]
##           [--zoom=3] [--center=X,Y] [--wait=1.5]
## Виды (--view): overview — всё сразу, forest — стоянка в лесу, river — у реки, steppe — в степи,
## farmers — первые земледельцы, people — люди (все кадры), details — жилища и следы деятельности,
## fire — костёр крупно. Клавиши 1–8 — виды, N — день/ночь, колесо — масштаб, ПКМ — двигать.
##
## Масштаб как в игре: SVG нарисованы втрое крупнее и уменьшаются (SPRITE_SCALE).
## Точки привязки — в assets/sprites/early/README.md (здесь те же числа).

const CameraController = preload("res://scripts/view/camera_controller.gd")

const SHADER_GROUND := preload("res://assets/shaders/ground.gdshader")
const SHADER_PATH := preload("res://assets/shaders/path.gdshader")
const SHADER_RIVER := preload("res://assets/shaders/river.gdshader")
const SHADER_WIND := preload("res://assets/shaders/wind_sway.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")

const DIR := "res://assets/sprites/early/"
const SPRITE_SCALE := 1.0 / 3.0
const CELL_PX := 64.0
const CAMP := Vector2(384, 320)  # размер одной стоянки
const WORLD := Vector2(1152, 640)
const DECOR_SEED := 8585

const COLOR_NIGHT := Color(0.3, 0.34, 0.56)  # CanvasModulate ночью
const COLOR_FIRE := Color("ff9a3c")
const COLOR_WINDOW := Color("ffcf73")
const FIRE_FRAME_TIME := 0.12  # смена кадра огня, секунды
const WALK_FPS := 6.0  # кадров шага в секунду
const WALK_SPEED := 9.0  # px мира в секунду
const FIRE_LIGHT := Vector2(24, 30)  # центр огня в hearth_*.svg
const MAZANKA_WINDOW := Vector2(81, 70)  # окно мазанки
const PATH_WIDTH := 6.0  # тропинки стоянки уже деревенских
const FENCE_STEP := 24.0
const FIRE_GLOW_SIZE := 90.0  # пятно света костра ночью, px мира
const CATALOG_STEP := 26.0  # шаг между людьми в каталоге

# Точка основания каждого спрайта в пикселях SVG (см. README набора).
const ANCHORS := {
	"shelter_branch": Vector2(45, 77),
	"hut_hide": Vector2(54, 99),
	"pit_house": Vector2(66, 86),
	"mazanka": Vector2(54, 94),
	"hearth": Vector2(24, 46),
	"hearth_cold": Vector2(24, 46),
	"drying_rack": Vector2(54, 77),
	"camp_patch": Vector2(90, 60),
	"basket_berries": Vector2(18, 27),
	"basket_empty": Vector2(18, 27),
	"hide_frame": Vector2(33, 67),
	"bones": Vector2(24, 23),
	"brushwood": Vector2(30, 25),
	"plot_sown": Vector2(66, 86),
	"plot_ripe": Vector2(66, 86),
	"wattle_low_h": Vector2(4, 31),
	"wattle_low_v": Vector2(12, 22),
	"gatherer": Vector2(24, 55),
	"hunter": Vector2(24, 55),
	"sitter": Vector2(24, 55),
	"sleeper": Vector2(35, 33),
	# Природа из других наборов.
	"fir": Vector2(48, 108),
	"pine": Vector2(48, 108),
	"birch": Vector2(48, 108),
	"oak": Vector2(60, 112),
	"bush": Vector2(36, 48),
	"reeds": Vector2(20, 52),
	"rock": Vector2(24, 30),
	"grass_dry": Vector2(20, 30),
	"fern": Vector2(30, 38),
	"grass_tint_a": Vector2(20, 32),
	"grass_tint_b": Vector2(12, 20),
	"flowers_daisy": Vector2(21, 36),
	"flowers_bluebell": Vector2(21, 36),
	"flowers_poppy": Vector2(21, 36),
}
const OTHER_PATHS := {
	"fir": "res://assets/sprites/nature/tree_fir.svg",
	"pine": "res://assets/sprites/nature/tree_pine.svg",
	"birch": "res://assets/sprites/nature/tree_birch.svg",
	"oak": "res://assets/sprites/nature/tree_oak.svg",
	"bush": "res://assets/sprites/nature/bush.svg",
	"reeds": "res://assets/sprites/nature/reeds.svg",
	"rock": "res://assets/sprites/nature/rock.svg",
	"grass_dry": "res://assets/sprites/nature/grass_dry.svg",
	"fern": "res://assets/sprites/nature/fern.svg",
	"grass_tint_a": "res://assets/sprites/settlement/grass_tint_a.svg",
	"grass_tint_b": "res://assets/sprites/settlement/grass_tint_b.svg",
	"flowers_daisy": "res://assets/sprites/settlement/flowers_daisy.svg",
	"flowers_bluebell": "res://assets/sprites/settlement/flowers_bluebell.svg",
	"flowers_poppy": "res://assets/sprites/settlement/flowers_poppy.svg",
}
# Спрайты с несколькими кадрами: имя → список файлов (без .svg).
const FRAMES := {
	"hearth": ["hearth_0", "hearth_1", "hearth_2"],
	"gatherer": ["gatherer_stand", "gatherer_walk_0", "gatherer_walk_1", "gatherer_walk_2"],
	"hunter": ["hunter_stand", "hunter_walk_0", "hunter_walk_1", "hunter_walk_2"],
}
const SWAYING := ["fir", "pine", "birch", "oak", "bush", "reeds", "grass_dry", "fern", "grass_tint_a", "grass_tint_b"]
const GRASS_FOREST := ["6f9346", "7a9a4e", "63863f"]
const GRASS_MEADOW := ["8fb558", "7fa34c", "9cbf62"]
const GRASS_STEPPE := ["d2b86c", "c2aa62", "b4b07a"]

const VIEWS := {
	"overview": [Vector2(576, 320), 1.0],
	"forest": [Vector2(196, 168), 3.4],
	"river": [Vector2(584, 160), 3.4],
	"steppe": [Vector2(960, 160), 3.4],
	"farmers": [Vector2(200, 480), 3.4],
	"people": [Vector2(696, 380), 4.6],
	"details": [Vector2(720, 460), 2.0],
	"fire": [Vector2(192, 168), 7.0],
}

var rng := RandomNumberGenerator.new()
var camera: Camera2D
var wind_material: ShaderMaterial
var textures := {}
var decor: Node2D  # спрайты с сортировкой по высоте
var path_layer: Node2D
var glow_layer: CanvasLayer  # свет костров и окон: поверх ночного затемнения
var night_modulate: CanvasModulate
var occupied: Array[Rect2] = []  # занятые места: здесь трава и деревья не растут
var paths: Array = []  # [PackedVector2Array, ширина]
var fires: Array = []  # [{sprite, timer, frame, glow}]
var walkers: Array = []  # [{sprite, kind, a, b, t, dir, frame_timer, frame}]
var time := 0.0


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
	_load_textures()

	# Земля: верхний ряд — лес, луг у реки, степь; нижний — луг земледельцев и каталога.
	_build_ground()
	path_layer = Node2D.new()
	add_child(path_layer)
	decor = Node2D.new()
	decor.y_sort_enabled = true
	add_child(decor)
	glow_layer = CanvasLayer.new()
	glow_layer.layer = 2
	glow_layer.follow_viewport_enabled = true
	add_child(glow_layer)

	_build_forest_camp(Vector2.ZERO)
	_build_river_camp(Vector2(CAMP.x, 0))
	_build_steppe_camp(Vector2(CAMP.x * 2, 0))
	_build_farmers(Vector2(0, CAMP.y))
	_build_catalog(Vector2(CAMP.x, CAMP.y))

	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD)
	add_child(camera)
	camera.make_current()
	_set_view(view if VIEWS.has(view) else "overview")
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
	var title := _make_label("Первые эпохи   1–8 — виды, N — ночь, колесо — масштаб, ПКМ — двигать", 18)
	title.position = Vector2(10, 690)
	hud.add_child(title)

	if shot_path != "":
		_take_screenshot(shot_path, wait)


func _process(delta: float) -> void:
	time += delta
	# Огонь: кадры по кругу 0→1→2→0, свет мерцает.
	for f in fires:
		f.timer -= delta
		if f.timer <= 0.0:
			f.frame = (f.frame + 1) % 3
			f.sprite.texture = textures["hearth_%d" % f.frame]
			f.timer = FIRE_FRAME_TIME * rng.randf_range(0.8, 1.25)
		f.glow.modulate.a = 0.62 + 0.12 * sin(time * 8.0 + f.phase) + 0.08 * sin(time * 21.0 + f.phase * 2.0)
	for w in walkers:
		walk_step(w, delta)


## Шаг пешехода: идёт от a к b и обратно, смотрит по ходу, кадры шага по кругу.
func walk_step(w: Dictionary, delta: float) -> void:
	var a: Vector2 = w.a
	var b: Vector2 = w.b
	var length := maxf(a.distance_to(b), 1.0)
	w.t = clampf(w.t + w.dir * WALK_SPEED * delta / length, 0.0, 1.0)
	if w.t >= 1.0 or w.t <= 0.0:
		w.dir = -w.dir
	var s: Sprite2D = w.sprite
	s.position = a.lerp(b, w.t)
	var going_right: bool = (b.x - a.x) * w.dir >= 0.0
	s.scale.x = absf(s.scale.x) * (1.0 if going_right else -1.0)
	w.frame_timer -= delta
	if w.frame_timer <= 0.0:
		w.frame = (w.frame + 1) % 3
		w.frame_timer = 1.0 / WALK_FPS
		s.texture = textures["%s_walk_%d" % [w.kind, w.frame]]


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


## Все файлы набора early (для теста и загрузки).
static func sprite_files() -> Array:
	var files := []
	for kind in ANCHORS:
		if OTHER_PATHS.has(kind):
			continue
		if FRAMES.has(kind):
			files.append_array(FRAMES[kind])
		else:
			files.append(kind)
	return files


func _load_textures() -> void:
	for kind in OTHER_PATHS:
		textures[kind] = load(OTHER_PATHS[kind])
	for file in sprite_files():
		textures[file] = load(DIR + file + ".svg")


# ---------- Стоянки ----------


func _build_ground() -> void:
	var top := []
	for y in 5:
		var row := []
		for x in 18:
			row.append([1, 0, 2][int(x / 6.0)])
		top.append(row)
	_ground(Vector2.ZERO, top)
	_ground(Vector2(0, CAMP.y), _filled_map(18, 5, 0))


## Общая середина стоянки: вытоптанная площадка, костёр, люди у огня.
func _camp_core(c: Vector2, patch_k: Vector2, sitters: int) -> void:
	_patch(c + Vector2(0, -4), patch_k)
	_hearth(c)
	var spots := [Vector2(-16, 2), Vector2(15, -1), Vector2(2, -13)]
	for i in sitters:
		_put("sitter", c + spots[i], 1.0, spots[i].x > 0.0)


func _build_forest_camp(o: Vector2) -> void:
	var c := o + Vector2(192, 170)
	# Тропы: в лес на северо-запад, к ручью на юг, к соседям у реки.
	_path([o + Vector2(-8, 70), o + Vector2(60, 96), o + Vector2(120, 130), c + Vector2(-30, -10)], PATH_WIDTH)
	_path([c + Vector2(20, 20), o + Vector2(250, 250), o + Vector2(270, 330)], PATH_WIDTH)
	_path([c + Vector2(30, -10), o + Vector2(300, 120), o + Vector2(392, 96)], PATH_WIDTH * 0.8)
	_camp_core(c, Vector2(2.7, 2.3), 2)
	_put("shelter_branch", c + Vector2(-58, -30))
	_put("shelter_branch", c + Vector2(-66, 36), 0.9, true)
	_put("hut_hide", c + Vector2(48, -42))
	_put("shelter_branch", c + Vector2(66, 34), 0.95)
	_put("drying_rack", c + Vector2(-4, -54), 0.9)
	_put("hide_frame", c + Vector2(-38, 52))
	_put("brushwood", c + Vector2(-34, 6))
	_put("brushwood", c + Vector2(-28, 14), 0.9, true)
	_put("bones", c + Vector2(30, 50))
	_put("basket_berries", c + Vector2(14, 16))
	_put("basket_empty", c + Vector2(28, 2))
	_put("sleeper", c + Vector2(20, -20), 0.95)
	_put("hunter_stand", c + Vector2(42, 4), 1.0, true, Color.WHITE, ANCHORS["hunter"])
	_walker("gatherer", o + Vector2(250, 250), c + Vector2(26, 22))
	_walker("hunter", o + Vector2(66, 98), o + Vector2(124, 132))
	_forest(Rect2(o, CAMP), c, 118.0, 80)
	_scatter_grass(Rect2(o, CAMP), GRASS_FOREST, 220, [], 0)
	for p in [Vector2(40, 200), Vector2(330, 60), Vector2(310, 280), Vector2(70, 290), Vector2(200, 40)]:
		_put("fern", o + p, rng.randf_range(0.8, 1.1), rng.randf() < 0.5)


func _build_river_camp(o: Vector2) -> void:
	# Река с севера на юг по правому краю и впадает в озеро; стоянка на высоком берегу.
	var river := [o + Vector2(300, 0), o + Vector2(316, 80), o + Vector2(296, 170), o + Vector2(312, 244)]
	river.append(o + Vector2(310, 268))
	_river(river, 26.0)
	_lake(Rect2(o + Vector2(248, 232), Vector2(124, 78)))  # поверх устья реки
	var c := o + Vector2(170, 158)
	# Тропы: к воде, в лес, к земледельцам.
	_path([c + Vector2(20, 4), o + Vector2(240, 170), o + Vector2(282, 176)], PATH_WIDTH)
	_path([c + Vector2(-20, -10), o + Vector2(80, 100), o + Vector2(20, 40), o + Vector2(-10, 20)], PATH_WIDTH)
	_path([c + Vector2(0, 20), o + Vector2(150, 250), o + Vector2(130, 330)], PATH_WIDTH * 0.8)
	_camp_core(c, Vector2(3.0, 2.4), 3)
	_put("pit_house", c + Vector2(-62, -38))
	_put("hut_hide", c + Vector2(44, -46), 0.95)
	_put("pit_house", c + Vector2(-70, 44), 0.9)
	_put("shelter_branch", c + Vector2(52, 40), 0.9, true)
	_put("drying_rack", o + Vector2(250, 120))
	_put("hide_frame", c + Vector2(-22, 50), 0.9)
	_put("bones", c + Vector2(22, 34))
	_put("brushwood", c + Vector2(-38, 4))
	_put("basket_berries", c + Vector2(-8, 22))
	_put("sleeper", c + Vector2(6, -26), 0.95)
	_walker("gatherer", c + Vector2(26, 6), o + Vector2(276, 174))
	_walker("hunter", o + Vector2(60, 86), o + Vector2(10, 34))
	# Камыш по берегам, деревья по краю луга.
	for p in [Vector2(286, 30), Vector2(330, 60), Vector2(282, 140), Vector2(334, 206), Vector2(252, 262)]:
		for k in 3:
			_put("reeds", o + p + Vector2(rng.randf_range(-6, 6), k * 7), rng.randf_range(0.8, 1.05), rng.randf() < 0.5)
	var trees := [Vector2(20, 140), Vector2(40, 250), Vector2(90, 300), Vector2(220, 300), Vector2(200, 30)]
	for p in trees + [Vector2(110, 20)]:
		_put(["birch", "oak", "birch"][rng.randi() % 3], o + p, rng.randf_range(0.85, 1.1), rng.randf() < 0.5)
	_put("bush", o + Vector2(250, 60))
	_put("bush", o + Vector2(60, 200), 0.9)
	_scatter_grass(Rect2(o, Vector2(CAMP.x - 90, CAMP.y)), GRASS_MEADOW, 260, ["daisy", "bluebell"], 16)


func _build_steppe_camp(o: Vector2) -> void:
	var c := o + Vector2(192, 166)
	# Тропы: к реке и на охоту.
	_path([c + Vector2(-20, 0), o + Vector2(80, 180), o + Vector2(-8, 196)], PATH_WIDTH)
	_path([c + Vector2(20, 10), o + Vector2(300, 230), o + Vector2(392, 260)], PATH_WIDTH * 0.8)
	_camp_core(c, Vector2(3.2, 2.6), 3)
	# Чумы кругом: в степи нет леса на шалаши.
	for p in [Vector2(-66, -36), Vector2(6, -62), Vector2(70, -34), Vector2(74, 44), Vector2(-74, 40)]:
		_put("hut_hide", c + p, rng.randf_range(0.9, 1.0), rng.randf() < 0.5)
	_put("hide_frame", c + Vector2(-28, 56))
	_put("hide_frame", c + Vector2(30, 60), 0.9, true)
	_put("drying_rack", c + Vector2(110, 0), 0.9)
	_put("bones", c + Vector2(-40, 14))
	_put("bones", c + Vector2(46, 18), 0.8, true)
	_put("brushwood", c + Vector2(-20, -24), 0.9)
	_put("basket_empty", c + Vector2(22, -20))
	_put("sleeper", c + Vector2(-4, 30))
	_walker("hunter", c + Vector2(30, 14), o + Vector2(330, 244))
	_walker("gatherer", o + Vector2(70, 184), c + Vector2(-30, 2))
	for i in 7:
		_put("rock", o + Vector2(rng.randf_range(10, 370), rng.randf_range(10, 310)), rng.randf_range(0.6, 1.0))
	for p in [Vector2(40, 60), Vector2(330, 90), Vector2(320, 300)]:
		_put("bush", o + p, rng.randf_range(0.7, 0.9))
	for i in 140:
		var p := o + Vector2(rng.randf() * CAMP.x, rng.randf() * CAMP.y)
		if _is_free(p):
			_put("grass_dry", p, rng.randf_range(0.8, 1.15), rng.randf() < 0.5)
	_scatter_grass(Rect2(o, CAMP), GRASS_STEPPE, 160, ["poppy"], 8)


func _build_farmers(o: Vector2) -> void:
	# Мост к деревне: мазанки, делянки на подсеке, низкий плетень, рядом ещё старый шалаш.
	_path([o + Vector2(-8, 60), o + Vector2(100, 90), o + Vector2(190, 120), o + Vector2(300, 110)], PATH_WIDTH)
	_path([o + Vector2(160, -10), o + Vector2(170, 50), o + Vector2(190, 120)], PATH_WIDTH * 0.8)
	_path([o + Vector2(190, 120), o + Vector2(210, 200), o + Vector2(230, 266)], PATH_WIDTH * 0.8)
	_patch(o + Vector2(190, 132), Vector2(2.0, 1.6))
	_mazanka(o + Vector2(140, 118), 1.0)
	_mazanka(o + Vector2(250, 124), 0.95)
	_hearth(o + Vector2(196, 136))
	_put("sitter", o + Vector2(181, 138))
	_put("shelter_branch", o + Vector2(330, 100), 0.85, true)
	# Делянки за плетнём; в плетне проход-калитка, к нему тропинка от общей тропы.
	_put("plot_sown", o + Vector2(78, 222))
	_fence(o + Vector2(54, 186), 2, 2, 1)
	_path([o + Vector2(90, 236), o + Vector2(140, 256), o + Vector2(226, 252)], PATH_WIDTH * 0.7)
	_put("plot_ripe", o + Vector2(300, 234))
	_fence(o + Vector2(276, 198), 2, 2, 0)
	_path([o + Vector2(228, 254), o + Vector2(264, 254), o + Vector2(288, 248)], PATH_WIDTH * 0.7)
	_put("basket_empty", o + Vector2(250, 222))
	_put("gatherer_stand", o + Vector2(304, 256), 1.0, true, Color.WHITE, ANCHORS["gatherer"])
	_put("basket_berries", o + Vector2(118, 272))
	_put("brushwood", o + Vector2(96, 120))
	_put("hide_frame", o + Vector2(290, 140), 0.85)
	_walker("gatherer", o + Vector2(196, 150), o + Vector2(232, 250))
	var trees := [Vector2(20, 20), Vector2(60, 10), Vector2(20, 120), Vector2(340, 30), Vector2(370, 180)]
	for p in trees + [Vector2(150, 300)]:
		_put(["birch", "oak", "pine"][rng.randi() % 3], o + p, rng.randf_range(0.85, 1.1), rng.randf() < 0.5)
	_scatter_grass(Rect2(o, Vector2(CAMP.x, 320)), GRASS_MEADOW, 280, ["daisy", "poppy"], 16)


## Каталог: все спрайты набора в ряд с подписями.
func _build_catalog(o: Vector2) -> void:
	var people := [
		["gatherer_stand", "собирает"],
		["gatherer_walk_0", "шаг 0"],
		["gatherer_walk_1", "шаг 1"],
		["gatherer_walk_2", "шаг 2"],
		["hunter_stand", "охотник"],
		["hunter_walk_0", "шаг 0"],
		["hunter_walk_1", "шаг 1"],
		["hunter_walk_2", "шаг 2"],
		["sitter", "у костра"],
		["sleeper", "спит"],
	]
	for i in people.size():
		var p := o + Vector2(196 + i * CATALOG_STEP, 66)
		var kind: String = people[i][0]
		var anchor: Vector2 = ANCHORS[kind.get_slice("_", 0)] if not ANCHORS.has(kind) else ANCHORS[kind]
		_put(kind, p, 1.0, false, Color.WHITE, anchor)
		_world_label(people[i][1], p + Vector2(0, 7), 5)
	var items := [
		["shelter_branch", "шалаш", 40],
		["hut_hide", "хижина из шкур", 46],
		["pit_house", "полуземлянка", 52],
		["drying_rack", "навес для сушки", 44],
		["hearth_0", "костёр", 22],
		["hearth_cold", "кострище", 22],
		["hide_frame", "шкура на распорке", 50],
		["mazanka", "мазанка", 46],
		["plot_sown", "делянка: всходы", 50],
		["plot_ripe", "делянка: колосья", 50],
	]
	var x := 60.0
	for it in items:
		x += it[2] * 0.5
		var p := o + Vector2(x, 160)
		var kind: String = it[0]
		_put(kind, p, 1.0, false, Color.WHITE, ANCHORS["hearth"] if kind == "hearth_0" else ANCHORS[kind])
		_world_label(it[1], p + Vector2(0, 8), 6)
		x += it[2] * 0.5 + 12.0
	var small := [
		["basket_berries", "корзина с ягодами"],
		["basket_empty", "корзина"],
		["bones", "кости"],
		["brushwood", "хворост"],
		["wattle_low_h", "плетень"],
	]
	for i in small.size():
		var p := o + Vector2(150 + i * 70, 222)
		var kind: String = small[i][0]
		_put(kind, p)
		_world_label(small[i][1], p + Vector2(0, 7), 6)
	_patch(o + Vector2(560, 214), Vector2(1.4, 1.0))
	_world_label("площадка стоянки", o + Vector2(560, 238), 6)
	_scatter_grass(Rect2(o, Vector2(768, 320)), GRASS_MEADOW, 90, [], 0)


# ---------- Строительные блоки ----------


func _hearth(pos: Vector2) -> void:
	var frame := rng.randi() % 3
	var s := _put("hearth_%d" % frame, pos, 1.0, false, Color.WHITE, ANCHORS["hearth"])
	_glow(pos + (FIRE_LIGHT - ANCHORS["hearth"]) * SPRITE_SCALE, FIRE_GLOW_SIZE, Color(COLOR_FIRE, 0.7))
	var g: Sprite2D = glow_layer.get_child(glow_layer.get_child_count() - 1)
	var fire := {"sprite": s, "frame": frame, "glow": g}
	fire.timer = rng.randf() * FIRE_FRAME_TIME
	fire.phase = rng.randf() * TAU
	fires.append(fire)
	occupied.append(Rect2(pos - Vector2(12, 12), Vector2(24, 16)))


## Мазанка с окном: ночью в окне тёплый свет.
func _mazanka(pos: Vector2, k: float) -> void:
	_put("mazanka", pos, k)
	_glow(pos + (MAZANKA_WINDOW - ANCHORS["mazanka"]) * SPRITE_SCALE * k, 16.0, Color(COLOR_WINDOW, 0.6))


func _walker(kind: String, a: Vector2, b: Vector2) -> void:
	var t := rng.randf()
	var s := _put(kind + "_walk_0", a.lerp(b, t), 1.0, false, Color.WHITE, ANCHORS[kind])
	walkers.append(
		{
			"sprite": s,
			"kind": kind,
			"a": a,
			"b": b,
			"t": t,
			"dir": 1.0 if rng.randf() < 0.5 else -1.0,
			"frame": rng.randi() % 3,
			"frame_timer": rng.randf() / WALK_FPS
		}
	)


## Плетень-прямоугольник из секций wattle_low (шаг 24 px мира); gate — пропущенная нижняя секция.
func _fence(top_left: Vector2, nx: int, ny: int, gate := -1) -> void:
	for i in nx:
		_put("wattle_low_h", top_left + Vector2(i * FENCE_STEP, 0))
		if i != gate:
			_put("wattle_low_h", top_left + Vector2(i * FENCE_STEP, ny * FENCE_STEP))
	for j in ny:
		_put("wattle_low_v", top_left + Vector2(0, j * FENCE_STEP))
		_put("wattle_low_v", top_left + Vector2(nx * FENCE_STEP, j * FENCE_STEP))
	occupied.append(Rect2(top_left - Vector2(2, 12), Vector2(nx, ny) * FENCE_STEP + Vector2(4, 14)))


## Лес вокруг стоянки: деревья по всему прямоугольнику, кроме круга радиуса clear у центра и троп.
func _forest(area: Rect2, center: Vector2, clear: float, count: int) -> void:
	var placed := 0
	var tries := 0
	while placed < count and tries < count * 10:
		tries += 1
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		if p.distance_to(center) < clear or not _is_free(p):
			continue
		var kind: String = ["fir", "pine", "fir", "birch"][rng.randi() % 4]
		_put(kind, p, rng.randf_range(0.85, 1.2), rng.randf() < 0.5)
		occupied.append(Rect2(p - Vector2(7, 6), Vector2(14, 8)))
		placed += 1


func _scatter_grass(area: Rect2, palette: Array, grass_count: int, flowers: Array, flower_count: int) -> void:
	var placed := 0
	var tries := 0
	while placed < grass_count and tries < grass_count * 6:
		tries += 1
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		if not _is_free(p):
			continue
		var kind := "grass_tint_a" if rng.randf() < 0.55 else "grass_tint_b"
		_put(kind, p, rng.randf_range(0.85, 1.15), rng.randf() < 0.5, Color(palette[rng.randi() % palette.size()]))
		placed += 1
	placed = 0
	tries = 0
	while placed < flower_count and tries < flower_count * 8 and not flowers.is_empty():
		tries += 1
		var p := area.position + Vector2(rng.randf() * area.size.x, rng.randf() * area.size.y)
		if _is_free(p):
			_put("flowers_" + flowers[rng.randi() % flowers.size()], p, rng.randf_range(0.8, 1.05), rng.randf() < 0.5)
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


func _filled_map(w: int, h: int, biome: int) -> Array:
	var map := []
	for y in h:
		var row := []
		row.resize(w)
		row.fill(biome)
		map.append(row)
	return map


func _ground(origin: Vector2, map: Array) -> void:
	var h := map.size()
	var w: int = map[0].size()
	var img := Image.create(w, h, false, Image.FORMAT_R8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color(map[y][x] / 255.0, 0, 0))
	var rect := ColorRect.new()
	rect.position = origin
	rect.size = Vector2(w, h) * CELL_PX
	var params := {"biome_map": ImageTexture.create_from_image(img), "map_cells": Vector2(w, h), "cell_px": CELL_PX}
	rect.material = _shader_material(SHADER_GROUND, params)
	add_child(rect)


func _path(points: Array, width: float) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array(points)
	line.width = width
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture = _white_texture()
	line.material = _shader_material(SHADER_PATH, {"style": 0})
	path_layer.add_child(line)
	paths.append([line.points, width])


func _river(points: Array, width: float) -> void:
	var line := Line2D.new()
	line.points = PackedVector2Array(points)
	line.width = width
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.texture_mode = Line2D.LINE_TEXTURE_TILE
	line.texture = _white_texture()
	line.material = _shader_material(SHADER_RIVER, {"width_px": width})
	add_child(line)
	move_child(line, path_layer.get_index())  # под тропами и спрайтами: камыш стоит в воде
	paths.append([line.points, width + 6.0])


## Озеро: овал lake.gdshader на весь прямоугольник, под тропами и спрайтами (поверх реки, если вызвано после неё).
func _lake(rect: Rect2) -> void:
	var lake := ColorRect.new()
	lake.position = rect.position
	lake.size = rect.size
	lake.material = _shader_material(SHADER_LAKE, {"lily_amount": 0.3})
	add_child(lake)
	move_child(lake, path_layer.get_index())
	occupied.append(rect.grow(4))


func _patch(center: Vector2, k: Vector2) -> void:
	var s := Sprite2D.new()
	s.texture = textures["camp_patch"]
	s.position = center
	s.scale = k * SPRITE_SCALE
	path_layer.add_child(s)
	var half := Vector2(60, 40) * k * 0.8
	occupied.append(Rect2(center - half, half * 2.0))


## Поставить спрайт так, чтобы его точка привязки попала в pos. Возвращает спрайт.
func _put(
	kind: String, pos: Vector2, k := 1.0, flip := false, tint := Color.WHITE, anchor_override := Vector2(-1, -1)
) -> Sprite2D:
	var anchor: Vector2 = anchor_override if anchor_override.x >= 0.0 else ANCHORS[kind]
	var tex: Texture2D = textures[kind]
	var s := Sprite2D.new()
	s.texture = tex
	s.centered = false
	s.offset = -anchor
	s.position = pos
	s.scale = Vector2(SPRITE_SCALE * k * (-1.0 if flip else 1.0), SPRITE_SCALE * k)
	s.modulate = tint
	if kind in SWAYING or kind.begins_with("flowers"):
		s.material = wind_material
	decor.add_child(s)
	# Крупные постройки занимают место: трава под ними не растёт.
	var size := tex.get_size() * SPRITE_SCALE * k
	if size.x > 20.0 and not kind.begins_with("grass") and not kind.begins_with("flowers"):
		var top_left := pos - anchor * SPRITE_SCALE * k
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
	var l := _make_label(text, font_size * 4)
	l.scale = Vector2(0.25, 0.25)
	l.z_index = 10
	add_child(l)
	l.position = center - l.get_combined_minimum_size() * 0.125

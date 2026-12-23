extends Node2D
## Прототип деревни: отображение и управление (рынок, сон, вселение).
## Скрыт из игры, запускается аргументом --prototype (см. scripts/view/main.gd).
## Вся логика живёт в scripts/sim, здесь только картинка и ввод.

const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const Showcase = preload("res://scripts/view/settlement_showcase.gd")

const BASE_TICKS_PER_SECOND := 3.0  # на скорости x1 игровые сутки длятся ~48 секунд
const SPEEDS := [1.0, 3.0, 10.0]
const PLAYER_SPEED := 140.0  # пикселей в секунду, когда игрок управляет телом
const PICK_RADIUS := 14.0  # радиус клика по жителю в пикселях мира
const WORLD_SIZE := World.VILLAGE_SIZE  # размер карты деревни в пикселях мира

const COLOR_NIGHT := Color("0a0f2e")
const COLOR_WINDOW_LIGHT := Color("ffcf73")
const COLOR_POSSESS_GLOW := Color(1.0, 0.95, 0.75, 0.9)
const COLOR_LABEL := Color("f4ecd8")
const COLOR_LABEL_OUTLINE := Color("2b2116")
const COLOR_HUD_BACK := Color(0.05, 0.06, 0.08, 0.6)  # полупрозрачная подложка под подсказкой (#20)
const COLOR_WATER := Color("3d6f8e")
const COLOR_WATER_DEEP := Color("2f5a78")
const COLOR_SHORE := Color("b9a878")
const SHORE_WIDTH := 7.0
const HUD_PADDING := Vector2(8, 4)  # отступы текста подсказки от края подложки

# Земля и трава по биому (#13): цвет земли и номер палитры травы в Showcase.BIOME_PALETTES
# (те же цвета, что в docs/art-style.md, «Трава и кусты по биомам»).
const BIOME_LOOK := {
	"meadow": {"ground": Color("5b7f3a"), "palette": 0, "name": "луг"},
	"forest": {"ground": Color("4f7334"), "palette": 1, "name": "смешанный лес"},
	"taiga": {"ground": Color("4a683c"), "palette": 2, "name": "тайга"},
	"steppe": {"ground": Color("97904f"), "palette": 3, "name": "степь"},
}

# Спрайты (SVG нарисованы в 3 раза крупнее экранного размера, см. docs/art-style.md).
const TEX_FARMER := preload("res://assets/sprites/villagers/farmer_awake.svg")
const TEX_FARMER_SLEEP := preload("res://assets/sprites/villagers/farmer_sleeping.svg")
const TEX_WOODCUTTER := preload("res://assets/sprites/villagers/woodcutter_awake.svg")
const TEX_WOODCUTTER_SLEEP := preload("res://assets/sprites/villagers/woodcutter_sleeping.svg")
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")
const SHADER_PATH := preload("res://assets/shaders/path.gdshader")
const SETTLEMENT_DIR := "res://assets/sprites/settlement/"
const OTHER_TEXTURES := {
	"house": "res://assets/sprites/buildings/house.svg",
	"market": "res://assets/sprites/buildings/market_stall.svg",
	"birch": "res://assets/sprites/nature/tree_birch.svg",
	"oak": "res://assets/sprites/nature/tree_oak.svg",
	"fir": "res://assets/sprites/nature/tree_fir.svg",
	"pine": "res://assets/sprites/nature/tree_pine.svg",
}
const FIELD_STAGES := ["field_plowed", "field_sprouts", "field_ripe"]
const FIELD_STAGE_DAYS := 10  # поле меняется: пашня → всходы → колосья
const ANIMAL_FRAME_TIME := Vector2(0.5, 1.6)  # смена кадра животного: от и до, секунды

const SPRITE_SCALE := 1.0 / 3.0  # во сколько раз уменьшать SVG при отрисовке
# Точки привязки в пикселях исходного SVG: она совпадает с позицией объекта в мире.
const ANCHOR_AWAKE := Vector2(24, 40)  # середина тела жителя
const ANCHOR_SLEEP := Vector2(30, 26)  # середина спящего на подстилке
const HOUSE_WINDOWS := [Vector2(32, 90), Vector2(88, 90)]  # окна избы в пикселях SVG
const WINDOW_GLOW_SIZE := 22.0
const POSSESS_GLOW_SIZE := 58.0
const POSSESS_PULSE := 0.12  # сияние вселения слегка «дышит»
const SLEEP_SCALE := 1.2  # спящих чуть крупнее, чтобы легче попасть кликом
const FENCE_STEP := 24.0
const DETAIL_ZOOM := 0.8  # трава, цветы, куры, бочки — только при таком приближении и ближе
const WALK_BOB := 0.9  # покачивание при ходьбе, пикселей
const NIGHT_TINT := Color(0.72, 0.78, 1.0)  # оттенок жителей глубокой ночью
const SMALL_DETAILS := ["barrel", "bench"]

var world
var speed_index := 0
var paused := false
var accumulator := 0.0
var hud: Label
var hud_back: PanelContainer
var camera: CameraController
var message := ""
var message_time := 0.0
var layout  # планировка деревни (world.layout)
var look: Dictionary  # земля и трава биома
var textures := {}
var ground: Node2D  # земля, вода, поля и площадь — под дорожками
var path_layer: Node2D  # дорожки (Line2D с шейдером) — над землёй, под постройками
var props: Array = []  # [y, вид, позиция, флаги] — постройки, предметы, деревья; отсортированы по y
var facing := {}  # id жителя -> 1 или -1 (смотрит вправо/влево)
var anim_time := 0.0


func _ready() -> void:
	# Аргументы для режима скриншотов (см. CLAUDE.md):
	# godot --path . -- --prototype --screenshot=res://shots/day.png --ticks=300 --seed=1 --possess
	var shot_path := ""
	var shot_ticks := 0
	var shot_possess := false
	var seed_value := -1
	var biome := "meadow"
	var water := ""
	var shot_zoom := 0.0
	var shot_center := Vector2(-1, -1)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--ticks="):
			shot_ticks = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg == "--possess":
			shot_possess = true
		elif arg.begins_with("--biome="):
			biome = arg.get_slice("=", 1)
		elif arg == "--water":
			water = "south"
		elif arg.begins_with("--zoom="):
			shot_zoom = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var xy := arg.get_slice("=", 1).split(",")
			if xy.size() == 2:
				shot_center = Vector2(xy[0].to_float(), xy[1].to_float())

	randomize()
	world = World.new(seed_value if seed_value >= 0 else randi(), 24, biome, water)
	layout = world.layout
	look = BIOME_LOOK.get(world.biome, BIOME_LOOK["meadow"])
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_load_textures()
	_build_scenery()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD_SIZE)
	add_child(camera)
	camera.make_current()
	if shot_zoom > 0.0:
		camera.zoom = Vector2.ONE * clampf(shot_zoom, camera.zoom_min, camera.zoom_max)
	if shot_center.x >= 0.0:
		camera.position = shot_center

	# HUD в отдельном слое: не масштабируется и не двигается вместе с камерой.
	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)
	# Подложка под подсказкой: текст не сливается с подписями и избами под ним (#20).
	hud_back = PanelContainer.new()
	hud_back.position = Vector2(4, 4)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_HUD_BACK
	style.set_corner_radius_all(4)
	style.content_margin_left = HUD_PADDING.x
	style.content_margin_right = HUD_PADDING.x
	style.content_margin_top = HUD_PADDING.y
	style.content_margin_bottom = HUD_PADDING.y
	hud_back.add_theme_stylebox_override("panel", style)
	hud_layer.add_child(hud_back)
	hud = Label.new()
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud_back.add_child(hud)

	if shot_path != "":
		_take_screenshot(shot_path, shot_ticks, shot_possess)


## Прокрутить мир на нужное число тиков, сохранить кадр в PNG и выйти.
func _take_screenshot(path: String, ticks: int, possess: bool) -> void:
	paused = true
	for i in ticks:
		world.tick()
	if possess:
		for v in world.villagers:
			if world.possess(v.id):
				break
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s, %s)" % [abs_path, world.clock.time_string(), error_string(err)])
	get_tree().quit()


func _process(delta: float) -> void:
	if not paused:
		accumulator += delta * BASE_TICKS_PER_SECOND * SPEEDS[speed_index]
		var steps := 0
		while accumulator >= 1.0 and steps < 200:
			world.tick()
			accumulator -= 1.0
			steps += 1
	_move_player(delta)
	var pv = world.possessed_villager()
	camera.follow_target = pv.position if pv != null else null
	message_time = maxf(message_time - delta, 0.0)
	anim_time += delta
	_update_hud()
	queue_redraw()
	ground.queue_redraw()


func _move_player(delta: float) -> void:
	var v = world.possessed_villager()
	if v == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if dir != Vector2.ZERO:
		var p: Vector2 = v.position + dir.normalized() * PLAYER_SPEED * delta
		p = p.clamp(Vector2.ZERO, WORLD_SIZE)
		v.position = p
		v.prev_position = p
		v.state = Villager.State.WALKING
	elif v.state == Villager.State.WALKING:
		v.state = Villager.State.IDLE


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_try_possess(camera.screen_to_world(event.position))
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				paused = not paused
			KEY_1:
				speed_index = 0
			KEY_2:
				speed_index = 1
			KEY_3:
				speed_index = 2
			KEY_ESCAPE:
				if world.possessed_id >= 0:
					world.release()
					_say("Ты покинул тело")
			KEY_E:
				var v = world.possessed_villager()
				if v != null:
					_say(v.player_action(world))


func _try_possess(pos: Vector2) -> void:
	var best = null
	var best_dist := PICK_RADIUS
	for v in world.villagers:
		var d: float = v.position.distance_to(pos)
		if d < best_dist:
			best = v
			best_dist = d
	if best == null:
		return
	if world.possess(best.id):
		_say("Ты вселился в: %s (%s)" % [best.name, best.profession_name()])
	elif not best.possessed:
		_say("%s не спит. Вселиться можно только в спящего." % best.name)


func _say(text: String) -> void:
	message = text
	message_time = 3.0


func _update_hud() -> void:
	var m = world.market
	var lines: PackedStringArray = []
	lines.append(
		(
			"%s   Скорость x%d%s   Местность: %s"
			% [world.clock.time_string(), int(SPEEDS[speed_index]), "  [ПАУЗА]" if paused else "", look.name]
		)
	)
	lines.append(
		(
			"Фермеров: %d   Лесорубов: %d"
			% [
				world.count_by_profession(Villager.Profession.FARMER),
				world.count_by_profession(Villager.Profession.WOODCUTTER)
			]
		)
	)
	lines.append(
		(
			"Рынок: еда %.1f (запас %d), дрова %.1f (запас %d)"
			% [m.prices["food"], m.stock["food"], m.prices["wood"], m.stock["wood"]]
		)
	)
	var v = world.possessed_villager()
	if v != null:
		lines.append("")
		lines.append("Ты — %s, %s" % [v.name, v.profession_name()])
		lines.append(
			(
				"Голод %d   Силы %d   Деньги %.1f   Еда %d   Дрова %d"
				% [int(v.hunger), int(v.energy), v.money, v.food, v.wood]
			)
		)
		lines.append("WASD — идти, E — действие, Esc — покинуть тело")
		lines.append("Камера следует за тобой, колесо — масштаб")
	else:
		lines.append("Клик по спящему (z) — вселиться.  1/2/3 — скорость, Пробел — пауза")
		lines.append("Камера: колесо — масштаб, правая/средняя кнопка или стрелки — двигать")
	if message_time > 0.0:
		lines.append("")
		lines.append(message)
	var text := "\n".join(lines)
	if text != hud.text:
		hud.text = text
		hud_back.reset_size()  # подложка сжимается, когда строк стало меньше


func _load_textures() -> void:
	for kind in Showcase.ANCHORS:
		var path: String = OTHER_TEXTURES.get(kind, SETTLEMENT_DIR + kind + ".svg")
		if kind in Showcase.ANIMALS:
			for f in 2:
				textures["%s_%d" % [kind, f]] = load(SETTLEMENT_DIR + "%s_%d.svg" % [kind, f])
		elif ResourceLoader.exists(path):
			textures[kind] = load(path)


## Земля, дорожки и список построек, предметов и деревьев по планировке. Один раз при запуске.
func _build_scenery() -> void:
	ground = Node2D.new()
	ground.z_index = -2
	ground.draw.connect(_draw_ground)
	add_child(ground)
	path_layer = Node2D.new()
	path_layer.z_index = -1
	add_child(path_layer)
	var white := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	white.fill(Color.WHITE)
	var white_tex := ImageTexture.create_from_image(white)
	# Тропинки сначала, мощёная улица поверх (см. README набора).
	var sorted_paths: Array = layout.paths.duplicate()
	sorted_paths.sort_custom(func(p, q): return p.style < q.style)
	for p in sorted_paths:
		var line := Line2D.new()
		line.points = p.points
		line.width = p.width
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture = white_tex
		var m := ShaderMaterial.new()
		m.shader = SHADER_PATH
		m.set_shader_parameter("style", p.style)
		line.material = m
		path_layer.add_child(line)

	var pal: Dictionary = Showcase.BIOME_PALETTES[look.palette]
	for h in layout.houses:
		props.append([h.base.y, "house", h.base, false, false, Color.WHITE, false])
	props.append([layout.market.pos.y, "market", layout.market.pos, false, false, Color.WHITE, false])
	for o in layout.objects:
		props.append([o.pos.y, o.kind, o.pos, o.flip, o.flip_v, Color.WHITE, o.kind in SMALL_DETAILS])
	for w in layout.workplaces:
		if w.prop != "":
			props.append([w.pos.y, w.prop, w.pos, false, false, Color.WHITE, false])
	for t in layout.trees:
		props.append([t.pos.y, t.kind, t.pos, t.flip, false, Color.WHITE, false, t.scale])
	for pen in layout.pens:
		var tl: Vector2 = pen.rect.position
		for i in pen.nx:
			if i != pen.gate:
				props.append([tl.y, "pen_rail_h", tl + Vector2(i * FENCE_STEP, 0), false, false, Color.WHITE, false])
			var bottom := tl + Vector2(i * FENCE_STEP, pen.ny * FENCE_STEP)
			props.append([bottom.y, "pen_rail_h", bottom, false, false, Color.WHITE, false])
		for j in pen.ny:
			for side in [0, pen.nx]:
				var p: Vector2 = tl + Vector2(side * FENCE_STEP, j * FENCE_STEP)
				props.append([p.y + FENCE_STEP, "pen_rail_v", p, false, false, Color.WHITE, false])
		for a in pen.animals:
			props.append([a.pos.y, a.kind, a.pos, a.flip, false, Color.WHITE, false, 1.0, a.phase])
	for f in layout.fowl:
		props.append([f.pos.y, f.kind, f.pos, f.flip, false, Color.WHITE, true, 1.0, f.phase])
	for pl in layout.plants:
		var tint := Color.WHITE
		if pl.kind.begins_with("grass"):
			tint = Color(pal.grass[pl.tint % pal.grass.size()])
		elif pl.kind == "shrub_tint":
			tint = Color(pal.shrub)
		props.append([pl.pos.y, pl.kind, pl.pos, pl.flip, false, tint, true])
	props.sort_custom(func(p, q): return p[0] < q[0])


func _draw_ground() -> void:
	var screen_rect: Rect2 = camera.visible_world_rect().merge(Rect2(Vector2.ZERO, WORLD_SIZE))
	ground.draw_rect(screen_rect, look.ground)
	if layout.water_side == "south":
		var w: Rect2 = layout.water_rect
		var deep := Rect2(w.position.x - 2000.0, w.position.y, w.size.x + 4000.0, 2000.0)
		ground.draw_rect(deep, COLOR_WATER_DEEP)
		ground.draw_rect(Rect2(deep.position, Vector2(deep.size.x, w.size.y * 0.5)), COLOR_WATER)
		ground.draw_rect(Rect2(deep.position, Vector2(deep.size.x, SHORE_WIDTH)), COLOR_SHORE)
	# Площадь у рынка — утоптанный пятачок.
	var tex_patch: Texture2D = textures["path_patch"]
	var pr: Rect2 = layout.plaza.rect.grow(10.0)
	ground.draw_texture_rect(tex_patch, pr, false)
	# Поля: пашня, всходы, колосья — по дням.
	var stage: String = FIELD_STAGES[(world.clock.day() / FIELD_STAGE_DAYS) % FIELD_STAGES.size()]
	var tex_field: Texture2D = textures[stage]
	for w in layout.workplaces:
		if w.kind == "field":
			ground.draw_texture_rect(tex_field, w.rect, false)


## Нарисовать спрайт так, чтобы точка anchor исходного SVG попала в pos.
func _sprite(
	tex: Texture2D, pos: Vector2, anchor: Vector2, k := 1.0, flip := false, tint := Color.WHITE, flip_v := false
) -> void:
	var size := tex.get_size() * SPRITE_SCALE * k
	var a := anchor * SPRITE_SCALE * k
	var rect := Rect2(pos - a, size)
	if flip:
		rect.position.x = pos.x + a.x
		rect.size.x = -size.x
	if flip_v:
		rect.position.y = pos.y + a.y
		rect.size.y = -size.y
	draw_texture_rect(tex, rect, false, tint)


func _glow(pos: Vector2, size: float, color: Color) -> void:
	draw_texture_rect(TEX_GLOW, Rect2(pos - Vector2(size, size) * 0.5, Vector2(size, size)), false, color)


func _label(font: Font, pos: Vector2, text: String) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, 4, COLOR_LABEL_OUTLINE)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, COLOR_LABEL)


func _draw() -> void:
	var screen_rect: Rect2 = camera.visible_world_rect().merge(Rect2(Vector2.ZERO, WORLD_SIZE))
	var font := ThemeDB.fallback_font
	var view := camera.visible_world_rect().grow(80.0)
	var details := camera.zoom.x >= DETAIL_ZOOM

	# Постройки, предметы, загоны, животные, деревья и трава — по возрастанию y.
	for pr in props:
		if pr[6] and not details:
			continue
		var pos: Vector2 = pr[2]
		if not view.has_point(pos):
			continue
		var kind: String = pr[1]
		var k: float = pr[7] if pr.size() > 7 else 1.0
		if pr.size() > 8:
			# Животные: два кадра, у каждого свой ритм.
			var period: float = lerpf(ANIMAL_FRAME_TIME.x, ANIMAL_FRAME_TIME.y, fmod(pr[8], 1.0))
			var frame := int((anim_time + pr[8]) / period) % 2
			_sprite(textures["%s_%d" % [kind, frame]], pos, Showcase.ANCHORS[kind], k, pr[3], pr[5])
		else:
			_sprite(textures[kind], pos, Showcase.ANCHORS[kind], k, pr[3], pr[5], pr[4])

	# Ночь: затемнение и тёплый свет в окнах.
	var darkness := _darkness(world.clock.hour())
	if darkness > 0.0:
		draw_rect(screen_rect, Color(COLOR_NIGHT, darkness))
		var light := Color(COLOR_WINDOW_LIGHT, clampf(darkness * 2.0, 0.0, 1.0))
		for h in layout.houses:
			var top_left: Vector2 = h.base - Showcase.ANCHORS["house"] * SPRITE_SCALE
			for w in HOUSE_WINDOWS:
				var wp: Vector2 = top_left + w * SPRITE_SCALE
				draw_rect(Rect2(wp - Vector2(2.5, 1.8), Vector2(5, 3.6)), light)
				_glow(wp, WINDOW_GLOW_SIZE, Color(light, light.a * 0.55))

	_label(font, world.field_pos + Vector2(-40, -150), "Поля")
	_label(font, world.forest_pos + Vector2(-40, -150), "Лес")
	_label(font, layout.market.pos + Vector2(-40, -62), "Рынок")

	# Жители. Позиция плавно интерполируется между тиками.
	var alpha := 0.0 if paused else clampf(accumulator, 0.0, 1.0)
	var tint := Color.WHITE.lerp(NIGHT_TINT, darkness / 0.45)
	var sorted_villagers: Array = world.villagers.duplicate()
	sorted_villagers.sort_custom(func(a, b): return a.position.y < b.position.y)
	for v in sorted_villagers:
		var pos: Vector2 = v.prev_position.lerp(v.position, alpha)
		var farmer: bool = v.profession == Villager.Profession.FARMER
		var dx: float = v.position.x - v.prev_position.x
		if absf(dx) > 0.01:
			facing[v.id] = 1 if dx > 0.0 else -1
		var flip: bool = facing.get(v.id, 1) < 0
		if v.possessed:
			var pulse := 1.0 + sin(anim_time * 3.0) * POSSESS_PULSE
			_glow(pos, POSSESS_GLOW_SIZE * pulse, COLOR_POSSESS_GLOW)
		if v.state == Villager.State.SLEEPING:
			_sprite(TEX_FARMER_SLEEP if farmer else TEX_WOODCUTTER_SLEEP, pos, ANCHOR_SLEEP, SLEEP_SCALE, false, tint)
		else:
			var bob := 0.0
			if v.state == Villager.State.WALKING or v.state == Villager.State.WORKING:
				bob = -absf(sin(anim_time * 10.0 + v.id)) * WALK_BOB
			_sprite(TEX_FARMER if farmer else TEX_WOODCUTTER, pos + Vector2(0, bob), ANCHOR_AWAKE, 1.0, flip, tint)


func _darkness(hour: int) -> float:
	if hour >= 22 or hour < 5:
		return 0.45
	if hour >= 20:
		return 0.2
	if hour < 7:
		return 0.2
	return 0.0

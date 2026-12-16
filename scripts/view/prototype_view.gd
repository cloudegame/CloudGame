extends Node2D
## Прототип деревни: отображение и управление (рынок, сон, вселение).
## Скрыт из игры, запускается аргументом --prototype (см. scripts/view/main.gd).
## Вся логика живёт в scripts/sim, здесь только картинка и ввод.

const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

const BASE_TICKS_PER_SECOND := 3.0  # на скорости x1 игровые сутки длятся ~48 секунд
const SPEEDS := [1.0, 3.0, 10.0]
const PLAYER_SPEED := 140.0  # пикселей в секунду, когда игрок управляет телом
const PICK_RADIUS := 14.0  # радиус клика по жителю в пикселях мира
const WORLD_SIZE := Vector2(1280, 720)  # размер карты деревни в пикселях мира

const COLOR_GRASS := Color("5b7f3a")
const COLOR_NIGHT := Color("0a0f2e")
const COLOR_WINDOW_LIGHT := Color("ffcf73")
const COLOR_POSSESS_GLOW := Color(1.0, 0.95, 0.75, 0.9)
const COLOR_LABEL := Color("f4ecd8")
const COLOR_LABEL_OUTLINE := Color("2b2116")
const COLOR_HUD_BACK := Color(0.05, 0.06, 0.08, 0.6)  # полупрозрачная подложка под подсказкой (#20)
const HUD_PADDING := Vector2(8, 4)  # отступы текста подсказки от края подложки

# Спрайты (SVG нарисованы в 3 раза крупнее экранного размера, см. docs/art-style.md).
const TEX_FARMER := preload("res://assets/sprites/villagers/farmer_awake.svg")
const TEX_FARMER_SLEEP := preload("res://assets/sprites/villagers/farmer_sleeping.svg")
const TEX_WOODCUTTER := preload("res://assets/sprites/villagers/woodcutter_awake.svg")
const TEX_WOODCUTTER_SLEEP := preload("res://assets/sprites/villagers/woodcutter_sleeping.svg")
const TEX_HOUSE := preload("res://assets/sprites/buildings/house.svg")
const TEX_MARKET := preload("res://assets/sprites/buildings/market_stall.svg")
const TEX_FIELD := preload("res://assets/sprites/nature/field.svg")
const TEX_PLAZA := preload("res://assets/sprites/nature/plaza.svg")
const TEX_TUFT := preload("res://assets/sprites/nature/grass_tuft.svg")
const TEX_TREES := [
	preload("res://assets/sprites/nature/tree_pine.svg"),
	preload("res://assets/sprites/nature/tree_fir.svg"),
	preload("res://assets/sprites/nature/tree_birch.svg"),
]
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")

const SPRITE_SCALE := 1.0 / 3.0  # во сколько раз уменьшать SVG при отрисовке
# Точки привязки в пикселях исходного SVG: она совпадает с позицией объекта в мире.
const ANCHOR_AWAKE := Vector2(24, 40)  # середина тела жителя
const ANCHOR_SLEEP := Vector2(30, 26)  # середина спящего на подстилке
const ANCHOR_HOUSE := Vector2(60, 133)  # точка у крыльца: спящий лежит прямо перед дверью
const ANCHOR_TREE := Vector2(48, 108)  # основание ствола
const HOUSE_WINDOWS := [Vector2(32, 90), Vector2(88, 90)]  # окна избы в пикселях SVG
const WINDOW_GLOW_SIZE := 22.0
const POSSESS_GLOW_SIZE := 58.0
const POSSESS_PULSE := 0.12  # сияние вселения слегка «дышит»
const SLEEP_SCALE := 1.2  # спящих чуть крупнее, чтобы легче попасть кликом
const FOREST_TREES := 44
const FOREST_HALF_SIZE := Vector2(145, 100)
const GRASS_TUFTS := 160
const SCENERY_SEED := 20261215  # декор не влияет на симуляцию, поэтому свой генератор
const WALK_BOB := 0.9  # покачивание при ходьбе, пикселей
const NIGHT_TINT := Color(0.72, 0.78, 1.0)  # оттенок жителей глубокой ночью

var world
var speed_index := 0
var paused := false
var accumulator := 0.0
var hud: Label
var hud_back: PanelContainer
var camera: CameraController
var message := ""
var message_time := 0.0
var trees: Array = []  # [{pos, tex, scale, flip}], отсортированы по y
var tufts: Array = []  # позиции пучков травы
var facing := {}  # id жителя -> 1 или -1 (смотрит вправо/влево)
var anim_time := 0.0


func _ready() -> void:
	# Аргументы для режима скриншотов (см. CLAUDE.md):
	# godot --path . -- --prototype --screenshot=res://shots/day.png --ticks=300 --seed=1 --possess
	var shot_path := ""
	var shot_ticks := 0
	var shot_possess := false
	var seed_value := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--ticks="):
			shot_ticks = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg == "--possess":
			shot_possess = true

	randomize()
	world = World.new(seed_value if seed_value >= 0 else randi(), 24)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_build_scenery()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD_SIZE)
	add_child(camera)
	camera.make_current()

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
		"%s   Скорость x%d%s" % [world.clock.time_string(), int(SPEEDS[speed_index]), "  [ПАУЗА]" if paused else ""]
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


## Расставить декор: деревья леса и пучки травы. Один раз при запуске.
func _build_scenery() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = SCENERY_SEED
	for i in FOREST_TREES:
		var off := Vector2(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0)) * FOREST_HALF_SIZE
		# Ели чаще, берёзы реже — опушка смешанного леса.
		var kind := 2 if r.randf() < 0.2 else r.randi_range(0, 1)
		(
			trees
			. append(
				{
					"pos": world.forest_pos + off,
					"tex": TEX_TREES[kind],
					"scale": r.randf_range(1.0, 1.45),
					"flip": r.randf() < 0.5,
				}
			)
		)
	trees.sort_custom(func(a, b): return a.pos.y < b.pos.y)
	var no_tufts := [
		Rect2(world.field_pos - Vector2(115, 85), Vector2(230, 170)),
		Rect2(world.market_pos - Vector2(85, 60), Vector2(170, 120)),
	]
	while tufts.size() < GRASS_TUFTS:
		var p := Vector2(r.randf_range(0, WORLD_SIZE.x), r.randf_range(0, WORLD_SIZE.y))
		if not no_tufts.any(func(rect): return rect.has_point(p)):
			tufts.append(p)


## Нарисовать спрайт так, чтобы точка anchor исходного SVG попала в pos.
func _sprite(tex: Texture2D, pos: Vector2, anchor: Vector2, k := 1.0, flip := false, tint := Color.WHITE) -> void:
	var size := tex.get_size() * SPRITE_SCALE * k
	var a := anchor * SPRITE_SCALE * k
	if flip:
		a.x = size.x - a.x
		draw_texture_rect(tex, Rect2(pos - a + Vector2(size.x, 0), Vector2(-size.x, size.y)), false, tint)
	else:
		draw_texture_rect(tex, Rect2(pos - a, size), false, tint)


func _glow(pos: Vector2, size: float, color: Color) -> void:
	draw_texture_rect(TEX_GLOW, Rect2(pos - Vector2(size, size) * 0.5, Vector2(size, size)), false, color)


func _label(font: Font, pos: Vector2, text: String) -> void:
	draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, 4, COLOR_LABEL_OUTLINE)
	draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_CENTER, 80, 14, COLOR_LABEL)


func _draw() -> void:
	# Фон и затемнение рисуем на всю видимую область, а не только на карту.
	var screen_rect: Rect2 = camera.visible_world_rect().merge(Rect2(Vector2.ZERO, WORLD_SIZE))
	var font := ThemeDB.fallback_font
	draw_rect(screen_rect, COLOR_GRASS)
	for p in tufts:
		_sprite(TEX_TUFT, p, Vector2(12, 17))

	# Земля: поле и утоптанная площадь рынка.
	_sprite(TEX_FIELD, world.field_pos, TEX_FIELD.get_size() * 0.5)
	_sprite(TEX_PLAZA, world.market_pos + Vector2(0, 8), TEX_PLAZA.get_size() * 0.5)

	# Избы, прилавок и деревья — по возрастанию y, чтобы ближние перекрывали дальние.
	var props: Array = []
	for v in world.villagers:
		props.append([v.home.y, TEX_HOUSE, v.home, ANCHOR_HOUSE, 1.0, false])
	props.append([world.market_pos.y + 30.0, TEX_MARKET, world.market_pos, TEX_MARKET.get_size() * 0.5, 1.0, false])
	for t in trees:
		props.append([t.pos.y, t.tex, t.pos, ANCHOR_TREE, t.scale, t.flip])
	props.sort_custom(func(a, b): return a[0] < b[0])
	for pr in props:
		_sprite(pr[1], pr[2], pr[3], pr[4], pr[5])

	# Ночь: затемнение и тёплый свет в окнах.
	var darkness := _darkness(world.clock.hour())
	if darkness > 0.0:
		draw_rect(screen_rect, Color(COLOR_NIGHT, darkness))
		var light := Color(COLOR_WINDOW_LIGHT, clampf(darkness * 2.0, 0.0, 1.0))
		for v in world.villagers:
			var top_left: Vector2 = v.home - ANCHOR_HOUSE * SPRITE_SCALE
			for w in HOUSE_WINDOWS:
				var wp: Vector2 = top_left + w * SPRITE_SCALE
				draw_rect(Rect2(wp - Vector2(2.5, 1.8), Vector2(5, 3.6)), light)
				_glow(wp, WINDOW_GLOW_SIZE, Color(light, light.a * 0.55))

	# Подпись поля — под ним: над полем лежит подсказка в левом верхнем углу (#20).
	_label(font, world.field_pos + Vector2(-40, 72), "Поле")
	_label(font, world.forest_pos + Vector2(-40, -108), "Лес")
	_label(font, world.market_pos + Vector2(-40, -36), "Рынок")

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

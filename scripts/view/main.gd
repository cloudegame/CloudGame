extends Node2D
## Отображение мира и управление. Вся логика живёт в scripts/sim, здесь только картинка и ввод.

const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

const BASE_TICKS_PER_SECOND := 3.0   # на скорости x1 игровые сутки длятся ~48 секунд
const SPEEDS := [1.0, 3.0, 10.0]
const PLAYER_SPEED := 140.0          # пикселей в секунду, когда игрок управляет телом
const PICK_RADIUS := 14.0           # радиус клика по жителю в пикселях мира
const WORLD_SIZE := Vector2(1280, 720)  # размер карты деревни в пикселях мира

const COLOR_GRASS := Color("5b7f3a")
const COLOR_FIELD := Color("c9a646")
const COLOR_FOREST := Color("2f4f2a")
const COLOR_MARKET := Color("8a5a3b")
const COLOR_HOUSE := Color("6b4a32")
const COLOR_FARMER := Color("f2d36b")
const COLOR_WOODCUTTER := Color("c0643c")

var world
var speed_index := 0
var paused := false
var accumulator := 0.0
var hud: Label
var camera: CameraController
var message := ""
var message_time := 0.0


func _ready() -> void:
	# Аргументы для режима скриншотов (см. CLAUDE.md):
	# godot --path . -- --screenshot=res://shots/day.png --ticks=300 --seed=1 --possess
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
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD_SIZE)
	add_child(camera)
	camera.make_current()

	# HUD в отдельном слое: не масштабируется и не двигается вместе с камерой.
	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)
	hud = Label.new()
	hud.position = Vector2(10, 8)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud_layer.add_child(hud)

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
	_update_hud()
	queue_redraw()


func _move_player(delta: float) -> void:
	var v = world.possessed_villager()
	if v == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): dir.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): dir.x += 1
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
			KEY_SPACE: paused = not paused
			KEY_1: speed_index = 0
			KEY_2: speed_index = 1
			KEY_3: speed_index = 2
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
	lines.append("%s   Скорость x%d%s" % [world.clock.time_string(), int(SPEEDS[speed_index]), "  [ПАУЗА]" if paused else ""])
	lines.append("Фермеров: %d   Лесорубов: %d" % [
		world.count_by_profession(Villager.Profession.FARMER),
		world.count_by_profession(Villager.Profession.WOODCUTTER)])
	lines.append("Рынок: еда %.1f (запас %d), дрова %.1f (запас %d)" % [
		m.prices["food"], m.stock["food"], m.prices["wood"], m.stock["wood"]])
	var v = world.possessed_villager()
	if v != null:
		lines.append("")
		lines.append("Ты — %s, %s" % [v.name, v.profession_name()])
		lines.append("Голод %d   Силы %d   Деньги %.1f   Еда %d   Дрова %d" % [int(v.hunger), int(v.energy), v.money, v.food, v.wood])
		lines.append("WASD — идти, E — действие, Esc — покинуть тело")
		lines.append("Камера следует за тобой, колесо — масштаб")
	else:
		lines.append("Клик по спящему (z) — вселиться.  1/2/3 — скорость, Пробел — пауза")
		lines.append("Камера: колесо — масштаб, правая/средняя кнопка или стрелки — двигать")
	if message_time > 0.0:
		lines.append("")
		lines.append(message)
	hud.text = "\n".join(lines)


func _draw() -> void:
	# Фон и затемнение рисуем на всю видимую область, а не только на карту.
	var screen_rect: Rect2 = camera.visible_world_rect().merge(Rect2(Vector2.ZERO, WORLD_SIZE))
	var font := ThemeDB.fallback_font
	draw_rect(screen_rect, COLOR_GRASS)

	# Поле, лес, рынок.
	draw_rect(Rect2(world.field_pos - Vector2(110, 80), Vector2(220, 160)), COLOR_FIELD)
	for i in 12:
		var off := Vector2(-90 + (i % 4) * 60, -60 + (i / 4) * 55)
		draw_circle(world.forest_pos + off, 26.0, COLOR_FOREST)
	draw_rect(Rect2(world.market_pos - Vector2(40, 30), Vector2(80, 60)), COLOR_MARKET)
	draw_string(font, world.field_pos + Vector2(-20, -88), "Поле", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(font, world.forest_pos + Vector2(-16, -95), "Лес", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	draw_string(font, world.market_pos + Vector2(-24, -36), "Рынок", HORIZONTAL_ALIGNMENT_LEFT, -1, 14)

	for v in world.villagers:
		draw_rect(Rect2(v.home - Vector2(9, 9), Vector2(18, 18)), COLOR_HOUSE)

	# Ночь: затемнение.
	var darkness := _darkness(world.clock.hour())
	if darkness > 0.0:
		draw_rect(screen_rect, Color(0.02, 0.03, 0.12, darkness))

	# Жители. Позиция плавно интерполируется между тиками.
	var alpha := 0.0 if paused else clampf(accumulator, 0.0, 1.0)
	for v in world.villagers:
		var pos: Vector2 = v.prev_position.lerp(v.position, alpha)
		var color := COLOR_FARMER if v.profession == Villager.Profession.FARMER else COLOR_WOODCUTTER
		if v.state == Villager.State.SLEEPING:
			color = color.darkened(0.45)
			draw_string(font, pos + Vector2(6, -8), "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.8, 0.9, 1.0))
		if v.possessed:
			draw_circle(pos, 11.0, Color.WHITE)
		draw_circle(pos, 7.0, color)


func _darkness(hour: int) -> float:
	if hour >= 22 or hour < 5:
		return 0.45
	if hour >= 20:
		return 0.2
	if hour < 7:
		return 0.2
	return 0.0

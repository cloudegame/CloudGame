extends Camera2D
## Камера мира: приближение колесом к точке под курсором, перетаскивание
## правой/средней кнопкой, стрелки (когда игрок не вселён) и плавное следование
## за телом игрока. Только отображение: ядро симуляции не трогает.

const ZOOM_MIN := 0.5
const ZOOM_MAX := 3.0
const ZOOM_STEP := 1.15  # во сколько раз меняется масштаб за один щелчок колеса
const PAN_SPEED := 600.0  # пикселей экрана в секунду при движении стрелками
const FOLLOW_SHARPNESS := 5.0  # чем больше, тем быстрее камера догоняет тело
const FLY_SHARPNESS := 4.0  # перелёт к месту (#190): чем больше, тем быстрее камера долетает
const FLY_DONE_PX := 0.5  # перелёт закончен: до цели меньше стольких пикселей экрана
const FLY_DONE_ZOOM := 0.002  # и масштаб отличается от нужного меньше чем на эту долю

## Пределы масштаба (по умолчанию — для деревни; карта мира задаёт свои).
var zoom_min := ZOOM_MIN
var zoom_max := ZOOM_MAX
## Границы мира: центр камеры не уходит за них.
var world_rect := Rect2(0, 0, 1280, 720)
## Цель, за которой камера плавно следует (позиция тела игрока). null — не следовать.
var follow_target: Variant = null
## Перелёт к месту (#190: клик по событию ленты или строке списка): точка мира и масштаб. null — не летим.
## Колесо мыши и перетаскивание перелёт прерывают.
var fly_target: Variant = null
var fly_zoom := 1.0

var _dragging := false


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	position = world_rect.get_center()


## Перевести точку экрана (координаты окна) в координаты мира.
func screen_to_world(screen_pos: Vector2) -> Vector2:
	return screen_to_world_at(screen_pos, position, zoom.x, get_viewport_rect().size)


## Чистая формула перевода экран → мир (для тестов и расчётов).
static func screen_to_world_at(screen_pos: Vector2, cam_pos: Vector2, z: float, view_size: Vector2) -> Vector2:
	return cam_pos + (screen_pos - view_size * 0.5) / z


## Новая позиция камеры при смене масштаба так, чтобы точка мира под курсором осталась на месте.
static func zoom_about(
	screen_pos: Vector2, cam_pos: Vector2, old_zoom: float, new_zoom: float, view_size: Vector2
) -> Vector2:
	var before := screen_to_world_at(screen_pos, cam_pos, old_zoom, view_size)
	var after := screen_to_world_at(screen_pos, cam_pos, new_zoom, view_size)
	return cam_pos + (before - after)


## Плавно перелететь к точке мира pos; масштаб — z (0 — не менять).
func fly_to(pos: Vector2, z := 0.0) -> void:
	fly_target = pos.clamp(world_rect.position, world_rect.end)
	fly_zoom = clampf(z, zoom_min, zoom_max) if z > 0.0 else zoom.x


## Один шаг перелёта за delta секунд; true — долетели (перелёт закончен).
func fly_step(delta: float) -> bool:
	if fly_target == null:
		return true
	var t := 1.0 - exp(-FLY_SHARPNESS * delta)
	var z := lerpf(zoom.x, fly_zoom, t)
	position = position.lerp(fly_target, t)
	zoom = Vector2(z, z)
	var near: bool = (position - fly_target).length() * z < FLY_DONE_PX
	if near and absf(z - fly_zoom) < fly_zoom * FLY_DONE_ZOOM:
		position = fly_target
		zoom = Vector2(fly_zoom, fly_zoom)
		fly_target = null
	_clamp_position()
	return fly_target == null


## Изменить масштаб в factor раз относительно точки экрана.
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	fly_target = null
	var old_zoom := zoom.x
	var new_zoom := clampf(old_zoom * factor, zoom_min, zoom_max)
	if is_equal_approx(old_zoom, new_zoom):
		return
	position = zoom_about(screen_pos, position, old_zoom, new_zoom, get_viewport_rect().size)
	zoom = Vector2(new_zoom, new_zoom)
	_clamp_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					zoom_at(event.position, ZOOM_STEP)
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					zoom_at(event.position, 1.0 / ZOOM_STEP)
					get_viewport().set_input_as_handled()
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_dragging = event.pressed
				fly_target = null
	elif event is InputEventMouseMotion and _dragging:
		# Тянем мир за курсором. Пока игрок вселён, камера сама следует за телом.
		if follow_target == null:
			position -= event.relative / zoom.x
			_clamp_position()


func _process(delta: float) -> void:
	if follow_target != null:
		var t := 1.0 - exp(-FOLLOW_SHARPNESS * delta)
		position = position.lerp(follow_target, t)
		_clamp_position()
		return
	if fly_target != null:
		fly_step(delta)
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if dir != Vector2.ZERO:
		position += dir.normalized() * PAN_SPEED * delta / zoom.x
		_clamp_position()


## Видимая часть мира (для отрисовки фона и затемнения на весь экран).
func visible_world_rect() -> Rect2:
	var size := get_viewport_rect().size / zoom.x
	return Rect2(position - size * 0.5, size)


func _clamp_position() -> void:
	position = position.clamp(world_rect.position, world_rect.end)

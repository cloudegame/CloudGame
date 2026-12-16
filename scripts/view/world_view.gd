extends Node2D
## Карта мира версии 0.1: биомы со светотенью рельефа, озёра, реки (ширина по расходу воды),
## сетка участков вблизи, дата и скорость времени.
## Только отображение и ввод: мир живёт в scripts/sim (GameWorld), здесь он только читается.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const TimeControl = preload("res://scripts/sim/time_control.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

const CELL_PX := 8.0  # размер клетки карты в пикселях мира
const FIT_MARGIN := 0.96  # карта целиком занимает 96% экрана
const ZOOM_OUT_LIMIT := 0.8  # насколько можно отдалиться сильнее, чем «карта целиком»
const ZOOM_IN_MAX := 6.0  # максимальное приближение (клетка = 48 пикселей экрана)
const CHUNK_GRID_ZOOM := 0.9  # с этого приближения видна сетка участков
const COLOR_CHUNK_GRID := Color(1, 1, 1, 0.18)
const COLOR_BACKGROUND := Color("0b1d33")
const HILLSHADE := 2.2  # сила светотени рельефа
const HILLSHADE_MIN := 0.72
const HILLSHADE_MAX := 1.22

# Цвета моря по глубине: [верхняя граница высоты относительно уровня моря, цвет].
const SEA_COLORS := [
	[-0.45, Color("16365c")],  # глубокое море
	[-0.1, Color("1f4f7f")],  # море
	[0.0, Color("3a78a6")],  # шельф, мелководье у берега
]
const COLOR_LAKE := Color("4f8fb8")
const COLOR_RIVER := Color("3f80b4")
const RIVER_MIN_PX := 1.5  # самая тонкая река — не тоньше стольких пикселей мира

# Подписи географических объектов (временные, до настоящей карты #34): размер шрифта на экране
# и с какого приближения (доля от масштаба «карта целиком») видна подпись. 0 — видна всегда.
const LABEL_STYLES := {
	"continent": [22, 0.0, Color("fff4d6")],
	"ocean": [20, 0.0, Color("cfe6ff")],
	"sea": [14, 0.0, Color("cfe6ff")],
	"bay": [12, 1.6, Color("cfe6ff")],
	"island": [12, 1.6, Color("fff4d6")],
	"range": [13, 0.0, Color("f0dcc0")],
	"peak": [11, 2.5, Color("f0dcc0")],
	"river": [11, 1.6, Color("d6ecff")],
	"lake": [11, 2.5, Color("d6ecff")],
	"forest": [12, 1.6, Color("dff0c8")],
	"desert": [12, 1.6, Color("fff0c0")],
}
const RIVER_MAJOR_ZOOM := 1.0        # главные реки видны с этого масштаба (доля от «карта целиком»), притоки — по стилю
const LABEL_OUTLINE := 4
const COLOR_LABEL_OUTLINE := Color(0, 0, 0, 0.75)
const PEAK_MARK_PX := 3.0            # значок вершины на экране

# Цвета биомов на карте (номер биома в WorldMap → цвет). Гамма — из docs/art-style.md.
const BIOME_COLORS := [
	Color("3a78a6"),  # вода
	Color("a3a07c"),  # тундра
	Color("35573a"),  # тайга
	Color("4c7a3a"),  # смешанный лес
	Color("62903f"),  # широколиственный лес
	Color("c4ad66"),  # степь
	Color("dcc78f"),  # пустыня
	Color("5f7048"),  # болото
	Color("8a7d70"),  # горы
	Color("eef0f2"),  # снега
	Color("d8c78e"),  # побережье
]

var world
var time := TimeControl.new()
var camera: CameraController
var map_texture: ImageTexture
var hud: Label
var river_lines: Array = []  # [ширина в пикселях мира, PackedVector2Array отрезков]
var labels: Array = []  # [текст, точка в пикселях мира, угол, размер шрифта, мин. масштаб, цвет, вид]
var fit_zoom := 1.0


func _ready() -> void:
	var seed_value := -1
	var shot_path := ""
	var shot_days := 0
	var shot_zoom := 0.0
	var shot_center := Vector2i(-1, -1)
	var continents := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--continents="):
			continents = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--days="):
			shot_days = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--zoom="):
			shot_zoom = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var parts := arg.get_slice("=", 1).split(",")
			if parts.size() == 2:
				shot_center = Vector2i(parts[0].to_int(), parts[1].to_int())

	if seed_value < 0:
		randomize()
		seed_value = randi() % 1000000
	var started := Time.get_ticks_msec()
	world = GameWorld.new({"seed": seed_value, "continents": continents})
	print(
		(
			"Мир seed=%d (%dx%d) создан за %d мс"
			% [seed_value, world.map.width, world.map.height, Time.get_ticks_msec() - started]
		)
	)
	map_texture = ImageTexture.create_from_image(_render_map_image())
	river_lines = _build_river_lines()
	labels = _build_labels()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	var map_size := _map_size_px()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, map_size)
	add_child(camera)
	camera.make_current()
	var view := get_viewport_rect().size
	var fit := minf(view.x / map_size.x, view.y / map_size.y) * FIT_MARGIN
	fit_zoom = fit
	camera.zoom_min = fit * ZOOM_OUT_LIMIT
	camera.zoom_max = ZOOM_IN_MAX
	camera.zoom = Vector2(fit, fit)

	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)
	hud = Label.new()
	hud.position = Vector2(10, 8)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud_layer.add_child(hud)

	if shot_path != "":
		_take_screenshot(shot_path, shot_days, shot_zoom, shot_center)


## Прокрутить дни, поставить камеру, сохранить кадр в PNG и выйти.
func _take_screenshot(path: String, days: int, zoom_value: float, center: Vector2i) -> void:
	time.paused = true
	world.step_days(days)
	if zoom_value > 0.0:
		var z := clampf(zoom_value, camera.zoom_min, camera.zoom_max)
		camera.zoom = Vector2(z, z)
		if center.x < 0:
			center = _coast_near_center()
		camera.position = (Vector2(center) + Vector2(0.5, 0.5)) * CELL_PX
	_update_hud(Vector2i(-1, -1))
	queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s, %s)" % [abs_path, world.calendar.date_string(), error_string(err)])
	get_tree().quit()


func _process(delta: float) -> void:
	world.step_days(time.advance(delta))
	var mouse_cell := _cell_at(camera.screen_to_world(get_viewport().get_mouse_position()))
	_update_hud(mouse_cell)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				time.toggle_pause()
			KEY_1:
				time.set_speed_index(0)
			KEY_2:
				time.set_speed_index(1)
			KEY_3:
				time.set_speed_index(2)


func _map_size_px() -> Vector2:
	return Vector2(world.map.width, world.map.height) * CELL_PX


func _cell_at(world_pos: Vector2) -> Vector2i:
	var c := Vector2i(floori(world_pos.x / CELL_PX), floori(world_pos.y / CELL_PX))
	return c if world.map.in_bounds(c.x, c.y) else Vector2i(-1, -1)


func _update_hud(cell: Vector2i) -> void:
	var lines: PackedStringArray = []
	lines.append(
		"%s   Скорость x%d%s" % [world.calendar.date_string(), time.speed(), "   [ПАУЗА]" if time.paused else ""]
	)
	var m = world.map
	lines.append(
		(
			"Мир: seed %d, %d×%d клеток, участков %d×%d"
			% [world.params.seed_value, m.width, m.height, m.chunks_x, m.chunks_y]
		)
	)
	if cell.x >= 0:
		var ch: Vector2i = m.chunk_of(cell.x, cell.y)
		var i: int = m.index(cell.x, cell.y)
		var kind: String = (
			"море" if m.is_sea(cell.x, cell.y) else ("озеро" if m.is_lake(cell.x, cell.y) else m.biome_name(i))
		)
		if m.is_river(cell.x, cell.y):
			kind += ", река"
		lines.append(
			(
				"Клетка %d,%d (участок %d,%d): %s, высота %.2f, %.0f °C, влажность %.2f"
				% [cell.x, cell.y, ch.x, ch.y, kind, m.heights[i], m.temperature[i], m.moisture[i]]
			)
		)
		var sea: Dictionary = m.sea_at(cell.x, cell.y)
		if not sea.is_empty():
			lines.append(sea["title"])
		if not m.is_water(cell.x, cell.y) or m.is_river(cell.x, cell.y):
			lines.append("Лесистость %.2f, плодородие %.2f" % [m.forest[i], m.fertility[i]])
	lines.append("1/2/3 — скорость, Пробел — пауза.  Колесо — масштаб, правая кнопка или стрелки — двигать")
	hud.text = "\n".join(lines)


func _draw() -> void:
	var view_rect := camera.visible_world_rect()
	draw_rect(view_rect.grow(CELL_PX), COLOR_BACKGROUND)
	draw_texture_rect(map_texture, Rect2(Vector2.ZERO, _map_size_px()), false)
	for item in river_lines:
		draw_multiline(item[1], COLOR_RIVER, item[0])
	if camera.zoom.x >= CHUNK_GRID_ZOOM:
		_draw_chunk_grid(view_rect)
	_draw_labels(view_rect)


## Подписи объектов: постоянного размера на экране, мелкие объекты — только при приближении.
func _draw_labels(view_rect: Rect2) -> void:
	var font := ThemeDB.fallback_font
	var z := camera.zoom.x
	var rel := z / fit_zoom
	var inv := 1.0 / z
	for l in labels:
		if rel < l[4] or not view_rect.has_point(l[1]):
			continue
		if l[6] == "peak":
			draw_set_transform(l[1], 0.0, Vector2(inv, inv))
			var r := PEAK_MARK_PX
			draw_colored_polygon(PackedVector2Array([Vector2(0, -r), Vector2(r, r * 0.8), Vector2(-r, r * 0.8)]), l[5])
			draw_set_transform(l[1] + Vector2(0, -r * 2.0 * inv), 0.0, Vector2(inv, inv))
		else:
			draw_set_transform(l[1], l[2], Vector2(inv, inv))
		var size := font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[3])
		var pos := Vector2(-size.x * 0.5, size.y * 0.3)
		draw_string_outline(font, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[3], LABEL_OUTLINE, COLOR_LABEL_OUTLINE)
		draw_string(font, pos, l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[3], l[5])
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Подписи из списка географических объектов мира (названия даёт генератор мира).
func _build_labels() -> Array:
	var out := []
	for f in world.map.features:
		var style: Array = LABEL_STYLES.get(f["kind"], [])
		if style.is_empty() or f.get("title", "") == "":
			continue
		var min_zoom: float = style[1]
		if f["kind"] == "river" and not f.has("tributary_of"):
			min_zoom = RIVER_MAJOR_ZOOM
		out.append([f["title"], f["label"] * CELL_PX, f["label_angle"], style[0], min_zoom, style[2], f["kind"]])
	return out


## Границы участков — только те, что попадают в кадр.
func _draw_chunk_grid(view_rect: Rect2) -> void:
	var m = world.map
	var step: float = m.chunk_size * CELL_PX
	var size := _map_size_px()
	var line_w := 1.0 / camera.zoom.x  # одна линия в пиксель экрана при любом масштабе
	var x0 := maxi(1, int(ceil(view_rect.position.x / step)))
	var x1 := mini(m.chunks_x - 1, int(floor(view_rect.end.x / step)))
	for cx in range(x0, x1 + 1):
		draw_line(Vector2(cx * step, 0), Vector2(cx * step, size.y), COLOR_CHUNK_GRID, line_w)
	var y0 := maxi(1, int(ceil(view_rect.position.y / step)))
	var y1 := mini(m.chunks_y - 1, int(floor(view_rect.end.y / step)))
	for cy in range(y0, y1 + 1):
		draw_line(Vector2(0, cy * step), Vector2(size.x, cy * step), COLOR_CHUNK_GRID, line_w)


## Картинка карты: одна точка на клетку, цвет по биому со светотенью рельефа (свет с северо-запада).
func _render_map_image() -> Image:
	var m = world.map
	var sea: float = world.params.sea_level
	var data := PackedByteArray()
	data.resize(m.width * m.height * 3)
	for y in m.height:
		for x in m.width:
			var i: int = y * m.width + x
			var hgt: float = m.heights[i]
			var c: Color
			if m.is_sea(x, y):
				c = _band_color(SEA_COLORS, hgt - sea)
			elif m.is_lake(x, y):
				c = COLOR_LAKE
			else:
				c = BIOME_COLORS[m.biome[i]]
				var nw: float = m.heights[maxi(y - 1, 0) * m.width + maxi(x - 1, 0)]
				var shade := clampf(1.0 + (hgt - nw) * HILLSHADE * 10.0, HILLSHADE_MIN, HILLSHADE_MAX)
				c = Color(c.r * shade, c.g * shade, c.b * shade)
			data[i * 3] = clampi(int(c.r * 255.0), 0, 255)
			data[i * 3 + 1] = clampi(int(c.g * 255.0), 0, 255)
			data[i * 3 + 2] = clampi(int(c.b * 255.0), 0, 255)
	return Image.create_from_data(m.width, m.height, false, Image.FORMAT_RGB8, data)


## Реки — отрезки от клетки к клетке ниже по течению, сгруппированные по ширине (меньше вызовов отрисовки).
func _build_river_lines() -> Array:
	var m = world.map
	var groups := {}
	for i in m.cell_count():
		var width_cells: float = m.river_width(i)
		if width_cells <= 0.0:
			continue
		var to: int = m.flow_to[i]
		if to < 0:
			continue
		var px := maxf(width_cells * CELL_PX, RIVER_MIN_PX)
		var key := snappedf(px, 0.5)
		if not groups.has(key):
			groups[key] = PackedVector2Array()
		var a := (Vector2(i % m.width, i / m.width) + Vector2(0.5, 0.5)) * CELL_PX
		var b := (Vector2(to % m.width, to / m.width) + Vector2(0.5, 0.5)) * CELL_PX
		groups[key].append(a)
		groups[key].append(b)
	var out := []
	for key in groups:
		out.append([key, groups[key]])
	return out


static func _band_color(bands: Array, h: float) -> Color:
	for b in bands:
		if h < b[0]:
			return b[1]
	return bands[-1][1]


## Клетка берега (суша рядом с морем), ближайшая к центру карты — для приближенного кадра.
func _coast_near_center() -> Vector2i:
	var m = world.map
	var mid := Vector2i(m.width / 2, m.height / 2)
	var best := mid
	var best_d := INF
	for y in range(1, m.height - 1):
		for x in range(1, m.width - 1):
			if m.is_sea(x, y):
				continue
			if not (m.is_sea(x + 1, y) or m.is_sea(x - 1, y) or m.is_sea(x, y + 1) or m.is_sea(x, y - 1)):
				continue
			var d := Vector2(x - mid.x, y - mid.y).length_squared()
			if d < best_d:
				best_d = d
				best = Vector2i(x, y)
	return best

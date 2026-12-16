extends Node2D
## Лаборатория карты мира (художник, этап D): как выглядит мир при отдалении и как карта переходит в местность.
## Только отображение. Мир создаётся настоящим генератором (GameWorld) и только читается.
## Биомы, реки, озёра, государства, столицы и подписи здесь ФИКТИВНЫЕ (считаются в этом файле для показа):
## в ядре их ещё нет (этапы B, C, H). Когда появятся настоящие — программист подаёт их в те же картинки.
##
## Запуск:   godot --path . -- --map-lab [--seed=1]
## Скриншот: godot --path . -- --map-lab --screenshot=res://shots/map_world.png [--view=world] [--seed=1] [--zoom=0.2] [--center=X,Y]
## Виды (--view, клавиши 1–6): world — природная карта целиком, mid — средний масштаб, political — политическая карта,
## political_mid — политическая вблизи, transition — середина перехода карта → местность, close — местность.
## Клавиша M — природная/политическая карта. Колесо — масштаб, ПКМ или стрелки — двигать.
##
## Слои снизу вверх:
##   1. Местность (ground.gdshader), море (sea.gdshader), реки (river.gdshader на Line2D) — видны только вблизи;
##   2. Природная карта (world_map.gdshader) — растворяется при приближении (параметр fade);
##   3. Политический слой (political_map.gdshader) — в режиме «политика»;
##   4. Подписи и значки — постоянного размера на экране, каждая группа появляется на своём масштабе.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")

const SHADER_MAP := preload("res://assets/shaders/world_map.gdshader")
const SHADER_POLITICAL := preload("res://assets/shaders/political_map.gdshader")
const SHADER_GROUND := preload("res://assets/shaders/ground.gdshader")
const SHADER_SEA := preload("res://assets/shaders/sea.gdshader")
const SHADER_RIVER := preload("res://assets/shaders/river.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")

## Клетка карты в пикселях мира — как в лаборатории природы: при масштабе 1 местность в натуральную величину.
const CELL_PX := 64.0
const FIT_MARGIN := 0.96
const ZOOM_IN_MAX := 1.5
const WATER_SCALE := 4                  # картинка рек и озёр вчетверо подробнее карты

# ---------- Переход между масштабами (масштаб камеры = пикселей экрана на пиксель мира) ----------
## Карта целиком при 1280×720 — около 0.037 (клетка ≈ 2.4 пикселя экрана).
const DETAIL_ZOOM_FROM := 0.14          # клетка ≈ 9 px: из-под карты начинает проступать местность
const DETAIL_ZOOM_TO := 0.36            # клетка ≈ 23 px: карты больше нет, только местность
const POLITICAL_CLOSE_OPACITY := 0.55   # вблизи политический слой бледнее, чтобы не красить траву
const STATE_LABEL_FADE := [0.09, 0.16]  # названия государств гаснут при приближении
const TOWN_LABEL_SHOW := [0.05, 0.075]  # названия городов появляются при приближении
const NATURE_LABEL_FADE := [0.16, 0.3] # названия морей и гор гаснут вместе с картой

# ---------- Фиктивные данные для показа ----------
enum Biome { MEADOW, FOREST, STEPPE, DESERT, SNOW, TUNDRA, SWAMP, MOUNTAIN, BEACH, TAIGA }
const RIVER_SOURCES := 150
const RIVER_SOURCE_SPACING := 12        # клеток между истоками
const RIVER_MIN_LEN := 16
const RIVER_MAX_LEN := 700
const RIVER_BREACH := 0.0               # река течёт только вниз: в яме разливается озером (без петель)
const LAKE_RADIUS := 1.6                # клеток
const STATE_COUNT := 6
const STATE_MIN_DIST := 75
const STATE_REACH := 190                # «стоимость» пути от столицы, дальше — ничья земля
const TOWNS_PER_STATE := 4
const TOWN_MIN_DIST := 16
const STATE_NAMES := ["Велеславия", "Заречье", "Белогорье", "Степной край", "Лесовина", "Поморье", "Ярославец", "Чернолесье"]
const CAPITAL_NAMES := ["Велеград", "Заречинск", "Белоград", "Ковыльск", "Дубравец", "Беломорск", "Ярград", "Чернец"]
const TOWN_NAMES := ["Ольховка", "Ручьи", "Сосновка", "Камень", "Броды", "Липецы", "Горелово", "Мшанка",
	"Ковыли", "Тихий Яр", "Березань", "Пески", "Медведка", "Озерки", "Вязьма", "Каменка", "Ивняк", "Ракитно",
	"Ельня", "Зимовье", "Сухой Лог", "Кручи", "Боровое", "Холмы", "Светлица", "Глинка", "Порог", "Осинки",
	"Лучки", "Студенец", "Кремень", "Ясени"]
const SEA_NAMES := ["Студёное море", "Тёплый залив", "Великий океан", "Туманное море"]
const MOUNTAIN_NAME := "Белые горы"

# Палитра государств: спокойные «акварельные» цвета, различимые рядом друг с другом.
const STATE_COLORS := [Color("c8553d"), Color("3f7cac"), Color("8e6bb0"), Color("d39b2a"), Color("3c9a6e"),
	Color("b8487a"), Color("5c6fc2"), Color("9c7a4a")]

# Подписи: размер шрифта в пикселях экрана, цвета.
const FONT_STATE := 20
const FONT_CAPITAL := 15
const FONT_TOWN := 12
const FONT_SEA := 17
const FONT_MOUNTAIN := 14
const COLOR_PAPER := Color("f6eed9")
const COLOR_BACKGROUND := Color("0e2236")
const COLOR_INK := Color("2e2a24")
const COLOR_SEA_TEXT := Color(0.86, 0.93, 0.95, 0.85)
const COLOR_SEA_OUTLINE := Color(0.08, 0.2, 0.32, 0.45)
const COLOR_MOUNTAIN_TEXT := Color("3b2f24")

# Виды: [режим, масштаб (0 — карта целиком), куда смотреть].
const VIEWS := {
	"world": ["nature", 0.0, "center"],
	"mid": ["nature", 0.1, "capital"],
	"political": ["political", 0.0, "center"],
	"political_mid": ["political", 0.1, "capital"],
	"transition": ["nature", 0.24, "mouth"],
	"close": ["nature", 0.8, "mouth"],
}

var world
var camera: CameraController
var political := false
var map_rect: ColorRect
var political_rect: ColorRect
var ground_rect: ColorRect
var sea_rect: ColorRect
var river_lines: Node2D
var overlay: Node2D
var hud: Label
var fit_zoom := 0.05
var _last_zoom := -1.0

var rng := RandomNumberGenerator.new()
var biomes := PackedByteArray()
var regions := PackedByteArray()
var river_cells := PackedByteArray()
var water_img := PackedByteArray()
var rivers: Array = []          # PackedVector2Array в координатах клеток (сглаженные)
var river_ends: Array = []      # чем кончается река: sea, join, lake
var lakes: Array = []           # Vector2 — центр озера, клетки
var states: Array = []          # {name, color, capital: Vector2i, capital_name, label_cell: Vector2}
var towns: Array = []           # {name, cell: Vector2i, state}
var sea_labels: Array = []      # [name, Vector2 клетка]
var mountain_label := Vector2(-1, -1)


func _ready() -> void:
	var shot_path := ""
	var view := "world"
	var seed_value := 1
	var zoom_override := 0.0
	var center_override: Variant = null
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
		elif arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--zoom="):
			zoom_override = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var xy := arg.get_slice("=", 1).split(",")
			center_override = (Vector2(xy[0].to_float(), xy[1].to_float()) + Vector2(0.5, 0.5)) * CELL_PX

	var started := Time.get_ticks_msec()
	world = GameWorld.new({"seed": seed_value})
	rng.seed = seed_value * 7919 + 13
	_build_biomes()
	_build_rivers()
	_build_states()
	_build_labels()
	print("Лаборатория карты: seed=%d, рек %d, озёр %d, государств %d, за %d мс" % [
		seed_value, rivers.size(), lakes.size(), states.size(), Time.get_ticks_msec() - started])
	RenderingServer.set_default_clear_color(COLOR_BACKGROUND)
	_build_layers()

	var map_size := _map_size_px()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, map_size)
	add_child(camera)
	camera.make_current()
	var vp := get_viewport_rect().size
	fit_zoom = minf(vp.x / map_size.x, vp.y / map_size.y) * FIT_MARGIN
	camera.zoom_min = fit_zoom * 0.8
	camera.zoom_max = ZOOM_IN_MAX

	var hud_layer := CanvasLayer.new()
	add_child(hud_layer)
	hud = Label.new()
	hud.position = Vector2(10, 8)
	hud.add_theme_font_size_override("font_size", 14)
	hud.add_theme_color_override("font_color", Color.WHITE)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 4)
	hud_layer.add_child(hud)

	_set_view(view if VIEWS.has(view) else "world")
	if zoom_override > 0.0:
		camera.zoom = Vector2.ONE * clampf(zoom_override, camera.zoom_min, camera.zoom_max)
	if center_override != null:
		camera.position = center_override
	_apply_zoom()

	if shot_path != "":
		_take_screenshot(shot_path)


func _process(_delta: float) -> void:
	if not is_equal_approx(camera.zoom.x, _last_zoom):
		_apply_zoom()
	overlay.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_M:
			political = not political
			_apply_zoom()
			return
		var keys := VIEWS.keys()
		var idx: int = event.keycode - KEY_1
		if idx >= 0 and idx < keys.size():
			_set_view(keys[idx])
			_apply_zoom()


func _set_view(view: String) -> void:
	var v: Array = VIEWS[view]
	political = v[0] == "political"
	var z: float = v[1] if v[1] > 0.0 else fit_zoom
	camera.zoom = Vector2.ONE * z
	match v[2]:
		"capital":
			camera.position = (Vector2(states[0].capital) + Vector2(0.5, 0.5)) * CELL_PX if not states.is_empty() else _map_size_px() * 0.5
		"mouth":
			camera.position = _river_mouth() * CELL_PX
		_:
			camera.position = _map_size_px() * 0.5
	hud.text = "Лаборатория карты (%s)   1–6 — виды, M — природа/политика, колесо — масштаб, ПКМ — двигать" % view


## Прозрачность слоёв по масштабу камеры: карта растворяется, местность проступает.
func _apply_zoom() -> void:
	var z := camera.zoom.x
	_last_zoom = z
	var detail := smoothstep(DETAIL_ZOOM_FROM, DETAIL_ZOOM_TO, z)
	(map_rect.material as ShaderMaterial).set_shader_parameter("fade", 1.0 - detail)
	map_rect.visible = detail < 0.999
	ground_rect.visible = detail > 0.001
	sea_rect.visible = ground_rect.visible
	river_lines.visible = ground_rect.visible
	political_rect.visible = political
	(political_rect.material as ShaderMaterial).set_shader_parameter("opacity", lerpf(1.0, POLITICAL_CLOSE_OPACITY, detail))
	overlay.queue_redraw()


func _take_screenshot(path: String) -> void:
	# Немного ждём, чтобы волны и ветер сдвинулись с начального положения.
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()


func _map_size_px() -> Vector2:
	return Vector2(world.map.width, world.map.height) * CELL_PX


# ---------- Слои ----------

func _build_layers() -> void:
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	var size := _map_size_px()
	var cells := Vector2(w, h)

	var height_tex := ImageTexture.create_from_image(
		Image.create_from_data(w, h, false, Image.FORMAT_RF, m.heights.to_byte_array()))
	var biome_tex := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, biomes))
	var water_tex := ImageTexture.create_from_image(
		Image.create_from_data(w * WATER_SCALE, h * WATER_SCALE, false, Image.FORMAT_R8, water_img))
	var region_tex := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, regions))
	var pal := Image.create(16, 1, false, Image.FORMAT_RGBA8)
	for i in STATE_COLORS.size():
		pal.set_pixel(i, 0, STATE_COLORS[i])

	# Местность для близкого масштаба: тайга (9) в ground.gdshader — лесная подстилка (1).
	var ground_biomes := biomes.duplicate()
	for i in ground_biomes.size():
		if ground_biomes[i] == Biome.TAIGA:
			ground_biomes[i] = Biome.FOREST
	ground_rect = _rect(size, SHADER_GROUND, {
		"biome_map": ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, ground_biomes)),
		"map_cells": cells,
		"cell_px": CELL_PX,
	})
	sea_rect = _rect(size, SHADER_SEA, {"depth_map": _sea_depth_texture()})
	river_lines = Node2D.new()
	add_child(river_lines)
	for path in rivers:
		_add_river_line(path)
	# Озёра вблизи — овалы с lake.gdshader (форма на весь прямоугольник).
	for c in lakes:
		var lake := ColorRect.new()
		var d := Vector2(LAKE_RADIUS * 2.6, LAKE_RADIUS * 2.0) * CELL_PX
		lake.size = d
		lake.position = c * CELL_PX - d * 0.5
		var lm := ShaderMaterial.new()
		lm.shader = SHADER_LAKE
		lake.material = lm
		river_lines.add_child(lake)

	map_rect = _rect(size, SHADER_MAP, {
		"height_map": height_tex,
		"biome_map": biome_tex,
		"water_map": water_tex,
		"map_cells": cells,
		"sea_level": world.params.sea_level,
	})
	political_rect = _rect(size, SHADER_POLITICAL, {
		"region_map": region_tex,
		"palette": ImageTexture.create_from_image(pal),
		"map_cells": cells,
	})
	overlay = Node2D.new()
	add_child(overlay)
	overlay.draw.connect(_draw_overlay.bind(overlay))


func _rect(size: Vector2, shader: Shader, params: Dictionary) -> ColorRect:
	var r := ColorRect.new()
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	for key in params:
		mat.set_shader_parameter(key, params[key])
	r.material = mat
	add_child(r)
	return r


## Карта глубины для sea.gdshader: 0 — берег, 1 — глубоко. Озёра — мелкая вода.
func _sea_depth_texture() -> ImageTexture:
	var m = world.map
	var sea: float = world.params.sea_level
	var depth := PackedFloat32Array()
	depth.resize(m.width * m.height)
	for i in depth.size():
		depth[i] = clampf((sea - m.heights[i]) / 0.45, 0.0, 1.0)
	return ImageTexture.create_from_image(
		Image.create_from_data(m.width, m.height, false, Image.FORMAT_RF, depth.to_byte_array()))


func _add_river_line(path: PackedVector2Array) -> void:
	# Ширина растёт к устью; линию режем на 3 куска разной ширины.
	var parts := 3
	var n := path.size()
	for k in parts:
		var a := int(float(n - 1) * k / parts)
		var b := int(float(n - 1) * (k + 1) / parts)
		var line := Line2D.new()
		var pts := PackedVector2Array()
		for i in range(a, b + 1):
			pts.append(path[i] * CELL_PX)
		line.points = pts
		line.width = lerpf(14.0, 34.0, float(k) / float(parts - 1))
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture = _white_texture()
		var length := 0.0
		for i in range(1, pts.size()):
			length += pts[i - 1].distance_to(pts[i])
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_RIVER
		mat.set_shader_parameter("width_px", line.width)
		mat.set_shader_parameter("length_uv", length / line.width if k == parts - 1 else 0.0)
		line.material = mat
		river_lines.add_child(line)


var _white: ImageTexture
func _white_texture() -> ImageTexture:
	if _white == null:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white


# ---------- Подписи и значки (постоянного размера на экране) ----------

func _draw_overlay(c: Node2D) -> void:
	var z := camera.zoom.x
	var nature_a := 1.0 - smoothstep(NATURE_LABEL_FADE[0], NATURE_LABEL_FADE[1], z)
	if nature_a > 0.01:
		for s in sea_labels:
			_text(c, s[1], s[0], FONT_SEA, COLOR_SEA_TEXT, COLOR_SEA_OUTLINE, 3.0, -0.22, nature_a, Vector2.ZERO, 2)
		if mountain_label.x >= 0.0 and not political:
			_text(c, mountain_label, MOUNTAIN_NAME, FONT_MOUNTAIN, COLOR_MOUNTAIN_TEXT, Color(COLOR_PAPER, 0.95), 2.0, 0.0, nature_a)
	if not political:
		return
	var town_a := smoothstep(TOWN_LABEL_SHOW[0], TOWN_LABEL_SHOW[1], z)
	for t in towns:
		var p := (Vector2(t.cell) + Vector2(0.5, 0.5))
		_icon_town(c, p)
		if town_a > 0.01:
			_text(c, p + Vector2(0, 0), t.name, FONT_TOWN, COLOR_INK, Color(COLOR_PAPER, 0.85), 0.0, 0.0, town_a, Vector2(0, -12))
	for s in states:
		var p := (Vector2(s.capital) + Vector2(0.5, 0.5))
		_icon_capital(c, p, s.color)
		_text(c, p, s.capital_name, FONT_CAPITAL, COLOR_INK, Color(COLOR_PAPER, 0.9), 0.0, 0.0, 1.0, Vector2(0, -15))
	var state_a := 1.0 - smoothstep(STATE_LABEL_FADE[0], STATE_LABEL_FADE[1], z)
	if state_a > 0.01:
		for s in states:
			_text(c, s.label_cell, s.name.to_upper(), FONT_STATE, (s.color as Color).darkened(0.55),
				Color(COLOR_PAPER, 0.8), 5.0, 0.0, state_a)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


## Подпись в точке карты (клетки): по центру, с обводкой, разрядкой букв и наклоном (курсив для воды).
func _text(c: Node2D, cell: Vector2, text: String, size: int, color: Color, outline: Color,
		spacing := 0.0, skew := 0.0, alpha := 1.0, offset := Vector2.ZERO, outline_px := 4) -> void:
	var font := ThemeDB.fallback_font
	var z := camera.zoom.x
	var pos := cell * CELL_PX
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(skew / z, 1.0 / z), pos))
	var widths: Array = []
	var total := 0.0
	for ch in text:
		var wch := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		widths.append(wch)
		total += wch + spacing
	total -= spacing
	var base := Vector2(-total * 0.5, size * 0.35) + offset
	var col := Color(color, color.a * alpha)
	var out := Color(outline, outline.a * alpha)
	# Сначала обводка всех букв, потом сами буквы — чтобы обводка не перекрывала соседнюю букву.
	for pass_i in 2:
		var x := base.x
		var i := 0
		for ch in text:
			if pass_i == 0:
				c.draw_string_outline(font, Vector2(x, base.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_px, out)
			else:
				c.draw_string(font, Vector2(x, base.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			x += widths[i] + spacing
			i += 1


func _icon_capital(c: Node2D, cell: Vector2, color: Color) -> void:
	var z := camera.zoom.x
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(0.0, 1.0 / z), cell * CELL_PX))
	c.draw_circle(Vector2(1, 1.5), 7.0, Color(0, 0, 0, 0.25))
	c.draw_circle(Vector2.ZERO, 6.5, COLOR_PAPER)
	c.draw_arc(Vector2.ZERO, 6.0, 0.0, TAU, 24, COLOR_INK, 1.6, true)
	c.draw_circle(Vector2.ZERO, 3.2, color.darkened(0.25))


func _icon_town(c: Node2D, cell: Vector2) -> void:
	var z := camera.zoom.x
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(0.0, 1.0 / z), cell * CELL_PX))
	c.draw_circle(Vector2.ZERO, 3.6, COLOR_PAPER)
	c.draw_circle(Vector2.ZERO, 2.4, COLOR_INK)


# ---------- Фиктивные данные: биомы, реки, государства ----------

## Временная раскраска биомов по высоте, температуре и влажности (настоящие биомы — этап B).
func _build_biomes() -> void:
	var m = world.map
	var sea: float = world.params.sea_level
	biomes.resize(m.cell_count())
	for y in m.height:
		for x in m.width:
			var i: int = m.index(x, y)
			biomes[i] = _classify(x, y, m.heights[i] - sea, m.temperature[i], m.moisture[i])


func _classify(x: int, y: int, a: float, t: float, wet: float) -> int:
	# Пороги подобраны под временный генератор (он холодный: половина суши ниже −4 °C).
	if a < 0.0:
		return Biome.BEACH
	if a > 0.64 or (a > 0.5 and t < -15.0):
		return Biome.SNOW
	if a > 0.5:
		return Biome.MOUNTAIN
	if a < 0.03 and _near_sea(x, y):
		return Biome.BEACH
	if t < -17.0:
		return Biome.SNOW
	if t < -12.0:
		return Biome.TUNDRA
	if t < -5.0:
		return Biome.TAIGA if wet > 0.32 else Biome.TUNDRA
	if t < 7.0:
		if wet > 0.64 and a < 0.2:
			return Biome.SWAMP
		if wet > 0.47:
			return Biome.FOREST
		if wet > 0.3:
			return Biome.MEADOW
		return Biome.STEPPE
	if wet < 0.36:
		return Biome.DESERT
	if wet < 0.48:
		return Biome.STEPPE
	if wet > 0.64:
		return Biome.FOREST
	return Biome.MEADOW


func _near_sea(x: int, y: int) -> bool:
	var m = world.map
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(-2, 0), Vector2i(0, 2), Vector2i(0, -2)]:
		var nx: int = x + d.x
		var ny: int = y + d.y
		if m.in_bounds(nx, ny) and m.is_sea(nx, ny):
			return true
	return false


## Реки: из высоких влажных мест вниз по самому крутому склону до моря, в другую реку или в озеро.
func _build_rivers() -> void:
	var m = world.map
	var w: int = m.width
	var sea: float = world.params.sea_level
	river_cells.resize(m.cell_count())
	water_img.resize(m.cell_count() * WATER_SCALE * WATER_SCALE)
	var candidates: Array = []
	for y in range(4, m.height - 4, 3):
		for x in range(4, w - 4, 3):
			var i: int = m.index(x, y)
			if m.heights[i] - sea > 0.28 and m.heights[i] - sea < 0.6 and m.moisture[i] > 0.38:
				candidates.append(Vector2i(x, y))
	_shuffle(candidates)
	var sources: Array = []
	for c in candidates:
		if sources.size() >= RIVER_SOURCES:
			break
		var ok := true
		for s in sources:
			if (c - s).length() < RIVER_SOURCE_SPACING:
				ok = false
				break
		if ok:
			sources.append(c)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
	for s in sources:
		var path: Array = [s]
		var seen := {s: true}
		var cur: Vector2i = s
		var ending := ""
		for step in RIVER_MAX_LEN:
			var best := cur
			var best_h := INF
			for d in dirs:
				var nb: Vector2i = cur + d
				if not m.in_bounds(nb.x, nb.y) or seen.has(nb):
					continue
				var hn: float = m.get_height(nb.x, nb.y)
				if hn < best_h:
					best_h = hn
					best = nb
			if best == cur or best_h >= m.get_height(cur.x, cur.y) + RIVER_BREACH:
				ending = "lake"
				break
			cur = best
			seen[cur] = true
			path.append(cur)
			if m.is_sea(cur.x, cur.y):
				ending = "sea"
				break
			if river_cells[m.index(cur.x, cur.y)] != 0:
				ending = "join"
				break
		if path.size() < RIVER_MIN_LEN or ending == "":
			continue
		for p in path:
			river_cells[m.index(p.x, p.y)] = 1
		if ending == "lake":
			# Хвост, петляющий по дну ямы, заменяем озером.
			var lake_c := Vector2(cur) + Vector2(0.5, 0.5)
			while path.size() > RIVER_MIN_LEN and (Vector2(path[path.size() - 1]) + Vector2(0.5, 0.5)).distance_to(lake_c) < LAKE_RADIUS + 1.5:
				path.pop_back()
			path.append(cur)
			lakes.append(lake_c)
			_stamp_disc(lake_c, LAKE_RADIUS * WATER_SCALE)
		var smooth := _smooth_path(path)
		river_ends.append(ending)
		if ending == "sea":
			# Устье немного заходит в море, чтобы река вблизи доходила до воды.
			var last := smooth[smooth.size() - 1]
			smooth.append(last + (last - smooth[smooth.size() - 4]).normalized() * 1.5)
		rivers.append(smooth)
		var count := smooth.size()
		for i in range(1, count):
			var t := float(i) / float(count - 1)
			var r := lerpf(0.2, 1.3, t)   # в пикселях картинки рек (¼ клетки)
			var a: Vector2 = smooth[i - 1]
			var b: Vector2 = smooth[i]
			var steps := maxi(1, int(a.distance_to(b) * WATER_SCALE))
			for k in steps:
				_stamp_disc(a.lerp(b, float(k) / steps), r)


## Сгладить ломаную по клеткам: лёгкий сдвиг точек и два прохода Чайкина.
func _smooth_path(path: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in path.size():
		var p := Vector2(path[i]) + Vector2(0.5, 0.5)
		if i > 0 and i < path.size() - 1:
			p += Vector2(rng.randf_range(-0.45, 0.45), rng.randf_range(-0.45, 0.45))
		pts.append(p)
	for it in 2:
		var out := PackedVector2Array([pts[0]])
		for i in range(pts.size() - 1):
			out.append(pts[i].lerp(pts[i + 1], 0.25))
			out.append(pts[i].lerp(pts[i + 1], 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


## Мягкий круг в картинке рек: 255 внутри радиуса r, к краю (ещё 2 пикселя) плавно до 0.
func _stamp_disc(center_cells: Vector2, r: float) -> void:
	var m = world.map
	var ww: int = m.width * WATER_SCALE
	var wh: int = m.height * WATER_SCALE
	var c := center_cells * WATER_SCALE
	var x0 := maxi(0, int(c.x - r - 2.0))
	var x1 := mini(ww - 1, int(c.x + r + 2.0))
	var y0 := maxi(0, int(c.y - r - 2.0))
	var y1 := mini(wh - 1, int(c.y + r + 2.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var v := int(clampf(1.0 - (d - r) * 0.5, 0.0, 1.0) * 255.0)
			var idx := y * ww + x
			if v > water_img[idx]:
				water_img[idx] = v


## Государства: столицы на удобной земле, территория растёт от столицы, горы и реки мешают.
func _build_states() -> void:
	var m = world.map
	var n: int = m.cell_count()
	regions.resize(n)
	for i in n:
		regions[i] = 0 if (m.water[i] & m.WATER_SEA) != 0 else 1
	var candidates: Array = []
	for y in range(10, m.height - 10, 4):
		for x in range(10, m.width - 10, 4):
			var b := biomes[m.index(x, y)]
			if not m.is_sea(x, y) and b in [Biome.MEADOW, Biome.FOREST, Biome.STEPPE] and river_cells[m.index(x, y)] == 0:
				candidates.append(Vector2i(x, y))
	_shuffle(candidates)
	var capitals: Array = []
	for c in candidates:
		if capitals.size() >= STATE_COUNT:
			break
		var ok := true
		for o in capitals:
			if (c - o).length() < STATE_MIN_DIST:
				ok = false
				break
		if ok:
			capitals.append(c)

	# Рост территорий: поиск по стоимости пути с «корзинами» (стоимость шага — целое число).
	var cost := PackedInt32Array()
	cost.resize(n)
	cost.fill(1 << 30)
	var buckets: Array = []
	for i in STATE_REACH + 1:
		buckets.append([])
	for k in capitals.size():
		var ci: int = m.index(capitals[k].x, capitals[k].y)
		cost[ci] = 0
		regions[ci] = k + 2
		buckets[0].append(ci)
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for c in STATE_REACH + 1:
		var bucket: Array = buckets[c]
		var j := 0
		while j < bucket.size():
			var i: int = bucket[j]
			j += 1
			if cost[i] != c:
				continue
			var x: int = i % m.width
			var y: int = i / m.width
			for d in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if not m.in_bounds(nx, ny):
					continue
				var ni: int = m.index(nx, ny)
				if regions[ni] == 0:
					continue
				var nc: int = c + _step_cost(ni)
				if nc <= STATE_REACH and nc < cost[ni]:
					cost[ni] = nc
					regions[ni] = regions[i]
					buckets[nc].append(ni)
		buckets[c] = []

	# Названия, подписи по «центру тяжести» территории, города.
	var sums: Array = []
	var counts: Array = []
	for k in capitals.size():
		sums.append(Vector2.ZERO)
		counts.append(0)
	for i in n:
		var r := regions[i]
		if r >= 2:
			sums[r - 2] += Vector2(i % m.width, i / m.width)
			counts[r - 2] += 1
	for k in capitals.size():
		var centroid: Vector2 = sums[k] / maxf(1.0, counts[k])
		states.append({
			"name": STATE_NAMES[k % STATE_NAMES.size()],
			"color": STATE_COLORS[k % STATE_COLORS.size()],
			"capital": capitals[k],
			"capital_name": CAPITAL_NAMES[k % CAPITAL_NAMES.size()],
			"label_cell": _state_label_cell(k + 2, centroid, capitals[k]),
		})
	_separate_state_labels()
	var town_spots: Array = []
	for y in range(3, m.height - 3, 3):
		for x in range(3, m.width - 3, 3):
			var r := regions[m.index(x, y)]
			if r >= 2 and not (biomes[m.index(x, y)] in [Biome.SNOW, Biome.MOUNTAIN]):
				town_spots.append(Vector2i(x, y))
	_shuffle(town_spots)
	var taken: Array = capitals.duplicate()
	var per_state := {}
	var name_i := 0
	for p in town_spots:
		var r := regions[m.index(p.x, p.y)]
		if per_state.get(r, 0) >= TOWNS_PER_STATE:
			continue
		var ok := true
		for o in taken:
			if (p - o).length() < TOWN_MIN_DIST:
				ok = false
				break
		if not ok:
			continue
		taken.append(p)
		per_state[r] = per_state.get(r, 0) + 1
		towns.append({"name": TOWN_NAMES[name_i % TOWN_NAMES.size()], "cell": p, "state": r - 2})
		name_i += 1


## Подписи соседних государств не должны налезать друг на друга: раздвигаем по вертикали.
func _separate_state_labels() -> void:
	for it in 4:
		for a in states.size():
			for b in range(a + 1, states.size()):
				var pa: Vector2 = states[a].label_cell
				var pb: Vector2 = states[b].label_cell
				if absf(pa.x - pb.x) < 60.0 and absf(pa.y - pb.y) < 9.0:
					var push := 5.0 if pb.y >= pa.y else -5.0
					states[b].label_cell = pb + Vector2(0, push)
					states[a].label_cell = pa - Vector2(0, push)


func _step_cost(i: int) -> int:
	var b := biomes[i]
	var c := 2
	if b == Biome.MOUNTAIN:
		c += 8
	elif b == Biome.SNOW:
		c += 12
	elif b == Biome.SWAMP or b == Biome.DESERT:
		c += 2
	if river_cells[i] != 0:
		c += 5
	return c


## Место подписи государства: у «центра тяжести», но не на столице (иначе подписи налезают друг на друга).
func _state_label_cell(region: int, centroid: Vector2, capital: Vector2i) -> Vector2:
	var cell := _nearest_cell_of(region, centroid)
	var cap := Vector2(capital)
	if absf(cell.y - cap.y) < 14.0 and absf(cell.x - cap.x) < 45.0:
		var down := _nearest_cell_of(region, cap + Vector2(0, 17))
		var up := _nearest_cell_of(region, cap + Vector2(0, -20))
		cell = down if down.distance_to(cap + Vector2(0, 17)) <= up.distance_to(cap + Vector2(0, -20)) else up
	return cell + Vector2(0.5, 0.5)


func _nearest_cell_of(region: int, target: Vector2) -> Vector2:
	var m = world.map
	var best := target
	var best_d := INF
	for y in range(0, m.height, 2):
		for x in range(0, m.width, 2):
			if regions[m.index(x, y)] == region:
				var d := Vector2(x, y).distance_squared_to(target)
				if d < best_d:
					best_d = d
					best = Vector2(x, y)
	return best


## Подписи природы: самые глубокие места в разных частях моря и самая высокая гора.
func _build_labels() -> void:
	var m = world.map
	var parts := [Rect2i(0, 0, m.width / 3, m.height), Rect2i(m.width / 3, m.height / 2, m.width / 3, m.height / 2),
		Rect2i(2 * m.width / 3, 0, m.width / 3, m.height), Rect2i(m.width / 3, 0, m.width / 3, m.height / 2)]
	var k := 0
	for part in parts:
		var best := Vector2i(-1, -1)
		var best_score := -INF
		for y in range(part.position.y + 12, part.end.y - 12, 4):
			for x in range(part.position.x + 40, part.end.x - 40, 4):
				# Глубина с поправкой: место должно быть далеко от суши во все стороны.
				var score := 0.0
				var all_sea := true
				for d in [Vector2i(0, 0), Vector2i(18, 0), Vector2i(-18, 0), Vector2i(0, 8), Vector2i(0, -8)]:
					var px: int = x + d.x
					var py: int = y + d.y
					if not m.is_sea(px, py):
						all_sea = false
						break
					score -= m.get_height(px, py)
				if all_sea and score > best_score:
					best_score = score
					best = Vector2i(x, y)
		if best.x >= 0:
			sea_labels.append([SEA_NAMES[k % SEA_NAMES.size()], Vector2(best) + Vector2(0.5, 0.5)])
			k += 1
	var top := -INF
	for y in m.height:
		for x in m.width:
			var hh: float = m.get_height(x, y)
			if hh > top:
				top = hh
				mountain_label = Vector2(x + 0.5, y + 12.5)


## Устье самой длинной реки в тёплых краях — туда смотрит камера на видах перехода.
func _river_mouth() -> Vector2:
	var m = world.map
	var best := Vector2(m.width, m.height) * 0.5
	var best_len := 0
	for ri in rivers.size():
		var r: PackedVector2Array = rivers[ri]
		if river_ends[ri] != "sea":
			continue
		var mouth: Vector2 = r[r.size() - 1]
		var inland: Vector2 = r[maxi(0, r.size() - 24)]
		var b := biomes[m.index(int(inland.x), int(inland.y))]
		if not (b in [Biome.MEADOW, Biome.FOREST, Biome.STEPPE]) or m.temperature[m.index(int(mouth.x), int(mouth.y))] < 0.0:
			continue
		if r.size() > best_len:
			best_len = r.size()
			best = r[r.size() - 1] + Vector2(-4.0, -2.0)
	return best


func _shuffle(arr: Array) -> void:
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp

extends Node2D
## Лаборатория карты мира (художник, этап D): как выглядит мир при отдалении и как карта переходит в местность.
## Только отображение. Мир создаётся настоящим генератором (GameWorld) и только читается.
## Рельеф, биомы, реки и озёра — настоящие (генератор мира, этап B). Государства, столицы, города и названия
## здесь ФИКТИВНЫЕ (считаются в этом файле для показа): в ядре их ещё нет (этапы C, H).
##
## Запуск:   godot --path . -- --map-lab [--seed=1]
## Скриншот: godot --path . -- --map-lab --screenshot=res://shots/map_world.png [--view=world] [--seed=1]
##           [--zoom=0.2] [--center=X,Y]
## Виды (--view, клавиши 1–6): world — природная карта целиком, mid — средний масштаб, political — политическая карта,
## political_mid — политическая вблизи, transition — середина перехода карта → местность, close — местность.
## Клавиша M — природная/политическая карта. Колесо — масштаб, ПКМ или стрелки — двигать.
##
## Слои снизу вверх:
##   1. Местность (ground.gdshader), море (sea.gdshader), реки (river.gdshader на Line2D) — видны только вблизи;
##   2. Природная карта (world_map.gdshader) — растворяется при приближении (параметр fade);
##   3. Политический слой (political_map.gdshader) — в режиме «политика»;
##   4. Подписи и значки — постоянного размера на экране, каждая группа появляется на своём масштабе.

# Биомы карты (номера в world_map.gdshader), те же, что MapData.Biome.
# 10–13 — тропики (#57): джунгли, саванна, каменистая пустыня, солончак.
enum Biome {
	MEADOW,
	FOREST,
	STEPPE,
	DESERT,
	SNOW,
	TUNDRA,
	SWAMP,
	MOUNTAIN,
	BEACH,
	TAIGA,
	JUNGLE,
	SAVANNA,
	ROCK_DESERT,
	SALT_FLAT,
}

const GameWorld = preload("res://scripts/sim/game_world.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const NatureNoise = preload("res://scripts/view/nature_noise.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")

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

# ---------- Переход между масштабами (масштаб камеры = пикселей экрана на пиксель мира) ----------
## Карта целиком при 1280×720 — около 0.037 (клетка ≈ 2.4 пикселя экрана).
const DETAIL_ZOOM_FROM := 0.14  # клетка ≈ 9 px: из-под карты начинает проступать местность
const DETAIL_ZOOM_TO := 0.36  # клетка ≈ 23 px: карты больше нет, только местность
const POLITICAL_CLOSE_OPACITY := 0.55  # вблизи политический слой бледнее, чтобы не красить траву
const STATE_LABEL_FADE := [0.09, 0.16]  # названия государств гаснут при приближении
const TOWN_LABEL_SHOW := [0.05, 0.075]  # названия городов появляются при приближении
const NATURE_LABEL_FADE := [0.16, 0.3]  # названия морей и гор гаснут вместе с картой

# ---------- Данные для показа (государства и названия фиктивные) ----------
const GROUND_DETAIL := 4  # во сколько раз карта биомов местности подробнее клеток
const GROUND_BORDER_WARP := 1.4  # изрезанность границы биомов местности (в под-клетках)
const GROUND_BLEND := 0.3  # ширина перехода биомов местности (доля под-клетки)
const STATE_COUNT := 6
const STATE_MIN_DIST := 75
const STATE_REACH := 190  # «стоимость» пути от столицы, дальше — ничья земля
const TOWNS_PER_STATE := 4
const TOWN_MIN_DIST := 16
const STATE_NAMES := [
	"Велеславия", "Заречье", "Белогорье", "Степной край", "Лесовина", "Поморье", "Ярославец", "Чернолесье"
]
const CAPITAL_NAMES := ["Велеград", "Заречинск", "Белоград", "Ковыльск", "Дубравец", "Беломорск", "Ярград", "Чернец"]
const TOWN_NAMES := [
	"Ольховка",
	"Ручьи",
	"Сосновка",
	"Камень",
	"Броды",
	"Липецы",
	"Горелово",
	"Мшанка",
	"Ковыли",
	"Тихий Яр",
	"Березань",
	"Пески",
	"Медведка",
	"Озерки",
	"Вязьма",
	"Каменка",
	"Ивняк",
	"Ракитно",
	"Ельня",
	"Зимовье",
	"Сухой Лог",
	"Кручи",
	"Боровое",
	"Холмы",
	"Светлица",
	"Глинка",
	"Порог",
	"Осинки",
	"Лучки",
	"Студенец",
	"Кремень",
	"Ясени"
]
const SEA_NAMES := ["Студёное море", "Тёплый залив", "Великий океан", "Туманное море"]
const MOUNTAIN_NAME := "Белые горы"

# Палитра государств: спокойные «акварельные» цвета, различимые рядом друг с другом.
const STATE_COLORS := [
	Color("c8553d"),
	Color("3f7cac"),
	Color("8e6bb0"),
	Color("d39b2a"),
	Color("3c9a6e"),
	Color("b8487a"),
	Color("5c6fc2"),
	Color("9c7a4a")
]

# Подписи: размер шрифта в пикселях экрана, цвета.
const FONT_STATE := 20
const FONT_CAPITAL := 15
const FONT_TOWN := 12
const FONT_SEA := 17
const FONT_MOUNTAIN := 14
const CAPITAL_LABEL_OFFSET := Vector2(0, -18)  # название столицы над значком (кольцо частокола ~10 px)
const COLOR_PAPER := Color("f6eed9")
const COLOR_BACKGROUND := Color("0e2236")
const COLOR_INK := Color("2e2a24")
const COLOR_SEA_TEXT := Color(0.86, 0.93, 0.95, 0.85)
const COLOR_SEA_OUTLINE := Color(0.08, 0.2, 0.32, 0.45)
const COLOR_MOUNTAIN_TEXT := Color("3b2f24")
const SPACING_STATE := 5.0
const SPACING_SEA := 3.0
const SKEW_SEA := -0.22
## Если название государства не помещается в его земли — пробуем мельче и плотнее: [размер шрифта, разрядка].
const STATE_LABEL_TIERS := [[FONT_STATE, SPACING_STATE], [17, 3.0], [14, 1.5]]
const LABEL_PAD_PX := 4.0  # запас вокруг подписи в пикселях экрана
const LABEL_GAP_PX := 12.0  # зазор между соседними подписями в пикселях экрана
const LABEL_MAP_MARGIN := 2.0  # клеток от края карты
const LABEL_MISS_ALLOWED := 0.03  # доля точек под подписью, которые могут попасть «не туда» (шум границы)
const SEA_LABEL_MIN_DIST := 110.0  # клеток между названиями морей
const SEA_LABEL_EDGE := 5.0  # клеток от края карты до названия моря
const MOUNTAIN_LABEL_REACH := 40  # клеток от вершины, где ищем место под «Белые горы»
const HUD_BG := Color(0.05, 0.1, 0.16, 0.78)

# Виды: [режим, масштаб (0 — карта целиком), куда смотреть].
const VIEWS := {
	"world": ["nature", 0.0, "center"],
	"mid": ["nature", 0.1, "capital"],
	"political": ["political", 0.0, "center"],
	"political_mid": ["political", 0.1, "capital"],
	"transition": ["nature", 0.24, "mouth"],
	"close": ["nature", 0.8, "mouth"],
}
# --tropics: пробная раскраска юга карты тропическими биомами (пока генератор их не делает, задача #54).
const TROPICS_FROM := 0.6  # доля высоты карты, с которой начинаются «тропики»
const TROPICS_JUNGLE_M := 0.55  # влажность, с которой лес становится джунглями
const TROPICS_SALT_FERT := 0.03  # пустыня с плодородием ниже — солончак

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

var rng := RandomNumberGenerator.new()
var biomes := PackedByteArray()
var regions := PackedByteArray()
var map_data := MapData.new()  # биомы, реки, озёра и глубина моря для карты (общие с картой мира)
var river_cells := PackedByteArray()
var rivers: Array = []  # PackedVector2Array в координатах клеток (сглаженные)
var river_ends: Array = []  # чем кончается река: sea, join, lake
var lakes: Array = []  # Vector2 — центр озера, клетки
var lake_sizes: Array = []  # радиус озера в клетках (по числу его клеток)
var states: Array = []  # {name, color, capital: Vector2i, capital_name, centroid, label_cell: Vector2, font, spacing}
var towns: Array = []  # {name, cell: Vector2i, state}
var sea_labels: Array = []  # [name, Vector2 клетка]
var label_boxes: Array = []  # Rect2 в клетках: места, занятые подписями и значками (при масштабе «карта целиком»)
var mountain_label := Vector2(-1, -1)

var _last_zoom := -1.0
var _white: ImageTexture


func _ready() -> void:
	var shot_path := ""
	var view := "world"
	var seed_value := 1
	var zoom_override := 0.0
	var center_override: Variant = null
	var tropics := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
		elif arg == "--tropics":
			tropics = true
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
	# Масштаб «карта целиком» нужен заранее: по нему подписи примеряются к земле (там они крупнее всего в клетках).
	var vp := get_viewport_rect().size
	fit_zoom = minf(vp.x / _map_size_px().x, vp.y / _map_size_px().y) * FIT_MARGIN
	map_data.build(world, rng)
	biomes = map_data.biomes
	river_cells = map_data.river_cells
	rivers = map_data.rivers
	river_ends = map_data.river_ends
	lakes = map_data.lakes
	lake_sizes = map_data.lake_sizes
	_build_states()
	_build_labels()
	print(
		(
			"Лаборатория карты: seed=%d, рек %d, озёр %d, государств %d, за %d мс"
			% [seed_value, rivers.size(), lakes.size(), states.size(), Time.get_ticks_msec() - started]
		)
	)
	if tropics:
		_fake_tropics()
	RenderingServer.set_default_clear_color(COLOR_BACKGROUND)
	_build_layers()

	var map_size := _map_size_px()
	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, map_size)
	add_child(camera)
	camera.make_current()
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
	# Подложка: строка подсказки читается и на снегу, и на море.
	var bg := StyleBoxFlat.new()
	bg.bg_color = HUD_BG
	bg.set_corner_radius_all(4)
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	bg.content_margin_top = 3
	bg.content_margin_bottom = 4
	hud.add_theme_stylebox_override("normal", bg)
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
			camera.position = (
				(Vector2(states[0].capital) + Vector2(0.5, 0.5)) * CELL_PX
				if not states.is_empty()
				else _map_size_px() * 0.5
			)
		"mouth":
			camera.position = _river_mouth() * CELL_PX
		_:
			camera.position = _map_size_px() * 0.5
	hud.text = "Лаборатория карты (%s)   1–6 — виды, M — природа/политика, колесо — масштаб, ПКМ — двигать" % view


## Пробные тропики для проверки палитры карты: на юге лес и луг — джунгли или саванна (по влажности),
## степь — саванна, пустыня — пески, каменистая пустыня (пятнами) или солончак (бесплодная или у озера).
## Только картинка: государства и подписи уже расставлены по настоящим биомам.
func _fake_tropics() -> void:
	var m = world.map
	for y in m.height:
		if float(y) / m.height < TROPICS_FROM:
			continue
		for x in m.width:
			var i: int = m.index(x, y)
			var b := biomes[i]
			if b == Biome.MEADOW or b == Biome.FOREST or b == Biome.TAIGA:
				biomes[i] = Biome.JUNGLE if m.moisture[i] >= TROPICS_JUNGLE_M else Biome.SAVANNA
			elif b == Biome.STEPPE:
				biomes[i] = Biome.SAVANNA
			elif b == Biome.DESERT:
				if m.fertility[i] < TROPICS_SALT_FERT or _near_lake(x, y):
					biomes[i] = Biome.SALT_FLAT
				elif NatureNoise.fbm3(x * 0.08, y * 0.08) > 0.55:
					biomes[i] = Biome.ROCK_DESERT


func _near_lake(x: int, y: int) -> bool:
	var m = world.map
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			var nx := clampi(x + dx, 0, m.width - 1)
			var ny := clampi(y + dy, 0, m.height - 1)
			if (m.water[m.index(nx, ny)] & m.WATER_LAKE) != 0:
				return true
	return false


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
	(political_rect.material as ShaderMaterial).set_shader_parameter(
		"opacity", lerpf(1.0, POLITICAL_CLOSE_OPACITY, detail)
	)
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

	var height_tex := map_data.height_texture()
	var region_tex := ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, regions))
	var pal := Image.create(16, 1, false, Image.FORMAT_RGBA8)
	for i in STATE_COLORS.size():
		pal.set_pixel(i, 0, STATE_COLORS[i])

	# Местность для близкого масштаба: тайга (9) в ground.gdshader — лесная подстилка (1).
	var ground_biomes := biomes.duplicate()
	for i in ground_biomes.size():
		if ground_biomes[i] == Biome.TAIGA:
			ground_biomes[i] = Biome.FOREST
	# Карта биомов вчетверо подробнее: граница биома — плавная кривая, а не край клетки («лесенка» вблизи).
	var fine := _upsample_ids(ground_biomes, w, h, GROUND_DETAIL)
	ground_rect = _rect(
		size,
		SHADER_GROUND,
		{
			"biome_map":
			ImageTexture.create_from_image(
				Image.create_from_data(w * GROUND_DETAIL, h * GROUND_DETAIL, false, Image.FORMAT_R8, fine)
			),
			"map_cells": cells * GROUND_DETAIL,
			"cell_px": CELL_PX / GROUND_DETAIL,
			"border_warp": GROUND_BORDER_WARP,
			"blend_width": GROUND_BLEND,
		}
	)
	var sea_tex := map_data.sea_depth_texture()
	sea_rect = _rect(size, SHADER_SEA, {"depth_map": sea_tex})
	river_lines = Node2D.new()
	add_child(river_lines)
	for path in rivers:
		_add_river_line(path)
	# Озёра вблизи — овалы с lake.gdshader (форма на весь прямоугольник).
	for li in lakes.size():
		var lake := ColorRect.new()
		var d := Vector2(2.3, 2.0) * float(lake_sizes[li]) * CELL_PX
		lake.size = d
		lake.position = lakes[li] * CELL_PX - d * 0.5
		var lm := ShaderMaterial.new()
		lm.shader = SHADER_LAKE
		lake.material = lm
		river_lines.add_child(lake)

	map_rect = _rect(size, SHADER_MAP, map_data.map_shader_params())
	political_rect = _rect(
		size,
		SHADER_POLITICAL,
		{
			"region_map": region_tex,
			"palette": ImageTexture.create_from_image(pal),
			"height_map": height_tex,
			"sea_level": world.params.sea_level,
			"map_cells": cells,
		}
	)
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


## Увеличить карту номеров в k раз со сглаживанием границ: в каждой под-клетке побеждает номер с наибольшим
## весом билинейной интерполяции соседних клеток. Внутри однородных областей — просто заливка.
func _upsample_ids(ids: PackedByteArray, w: int, h: int, k: int) -> PackedByteArray:
	var out := PackedByteArray()
	var fw := w * k
	out.resize(fw * h * k)
	for y in h:
		for x in w:
			var id: int = ids[y * w + x]
			var uniform := true
			for d in [
				Vector2i(-1, 0),
				Vector2i(1, 0),
				Vector2i(0, -1),
				Vector2i(0, 1),
				Vector2i(-1, -1),
				Vector2i(1, -1),
				Vector2i(-1, 1),
				Vector2i(1, 1)
			]:
				var nx := clampi(x + d.x, 0, w - 1)
				var ny := clampi(y + d.y, 0, h - 1)
				if ids[ny * w + nx] != id:
					uniform = false
					break
			for sy in k:
				var row := (y * k + sy) * fw + x * k
				for sx in k:
					var v := id
					if not uniform:
						# Точка в координатах клеток (центры клеток — целые числа).
						var px := x + (sx + 0.5) / k - 0.5
						var py := y + (sy + 0.5) / k - 0.5
						var x0 := floori(px)
						var y0 := floori(py)
						var fx := px - x0
						var fy := py - y0
						var wts := {}
						for c in 4:
							var cx := clampi(x0 + (c & 1), 0, w - 1)
							var cy := clampi(y0 + (c >> 1), 0, h - 1)
							var wt := (fx if (c & 1) == 1 else 1.0 - fx) * (fy if (c >> 1) == 1 else 1.0 - fy)
							var cid: int = ids[cy * w + cx]
							wts[cid] = wts.get(cid, 0.0) + wt
						var best := -1.0
						for cid in wts:
							if wts[cid] > best:
								best = wts[cid]
								v = cid
					out[row + sx] = v
	return out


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
		var sea_style := Vector2(SPACING_SEA, SKEW_SEA)
		for s in sea_labels:
			_text(c, s[1], s[0], FONT_SEA, COLOR_SEA_TEXT, COLOR_SEA_OUTLINE, sea_style, nature_a, Vector2.ZERO, 2)
		if mountain_label.x >= 0.0 and not political:
			var paper := Color(COLOR_PAPER, 0.95)
			_text(
				c,
				mountain_label,
				MOUNTAIN_NAME,
				FONT_MOUNTAIN,
				COLOR_MOUNTAIN_TEXT,
				paper,
				Vector2(2.0, 0.0),
				nature_a,
				Vector2.ZERO,
				5
			)
	if not political:
		return
	var town_a := smoothstep(TOWN_LABEL_SHOW[0], TOWN_LABEL_SHOW[1], z)
	for t in towns:
		var p := Vector2(t.cell) + Vector2(0.5, 0.5)
		_icon_town(c, p, t.tier)
		if town_a > 0.01:
			_text(c, p, t.name, FONT_TOWN, COLOR_INK, Color(COLOR_PAPER, 0.85), Vector2.ZERO, town_a, Vector2(0, -12))
	for s in states:
		var p := Vector2(s.capital) + Vector2(0.5, 0.5)
		_icon_capital(c, p, s.color, s.chiefdom)
		var paper := Color(COLOR_PAPER, 0.9)
		_text(c, p, s.capital_name, FONT_CAPITAL, COLOR_INK, paper, Vector2.ZERO, 1.0, CAPITAL_LABEL_OFFSET)
	var state_a := 1.0 - smoothstep(STATE_LABEL_FADE[0], STATE_LABEL_FADE[1], z)
	if state_a > 0.01:
		for s in states:
			var ink := (s.color as Color).darkened(0.55)
			_text(
				c,
				s.label_cell,
				s.name.to_upper(),
				s.font,
				ink,
				Color(COLOR_PAPER, 0.8),
				Vector2(s.spacing, 0.0),
				state_a
			)
	c.draw_set_transform_matrix(Transform2D.IDENTITY)


## Подпись в точке карты (клетки): по центру, с обводкой, разрядкой букв и наклоном (курсив для воды).
## style — разрядка букв (x, пиксели экрана) и наклон (y).
func _text(
	c: Node2D,
	cell: Vector2,
	text: String,
	size: int,
	color: Color,
	outline: Color,
	style := Vector2.ZERO,
	alpha := 1.0,
	offset := Vector2.ZERO,
	outline_px := 4
) -> void:
	var spacing := style.x
	var skew := style.y
	var font := ThemeDB.fallback_font
	var z := camera.zoom.x
	var pos := cell * CELL_PX
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(skew / z, 1.0 / z), pos))
	var widths: Array = []
	for ch in text:
		widths.append(font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x)
	var total := _text_width(text, size, spacing)
	var base := Vector2(-total * 0.5, size * 0.35) + offset
	var col := Color(color, color.a * alpha)
	var out := Color(outline, outline.a * alpha)
	# Сначала обводка всех букв, потом сами буквы — чтобы обводка не перекрывала соседнюю букву.
	for pass_i in 2:
		var x := base.x
		var i := 0
		for ch in text:
			if pass_i == 0:
				c.draw_string_outline(
					font, Vector2(x, base.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline_px, out
				)
			else:
				c.draw_string(font, Vector2(x, base.y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			x += widths[i] + spacing
			i += 1


## Ширина подписи в пикселях экрана — буква за буквой с разрядкой, ровно как её рисует _text().
func _text_width(text: String, size: int, spacing: float) -> float:
	var font := ThemeDB.fallback_font
	var total := 0.0
	for ch in text:
		total += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return maxf(0.0, total - spacing)


## Прямоугольник подписи в клетках при масштабе «карта целиком»: при нём подпись занимает больше всего клеток.
## offset_px — сдвиг текста от точки в пикселях экрана (как в _text()).
func _label_box(
	center: Vector2, text: String, size: int, spacing: float, skew := 0.0, offset_px := Vector2.ZERO
) -> Rect2:
	var px_per_cell := fit_zoom * CELL_PX
	var w := _text_width(text, size, spacing) + absf(skew) * size + LABEL_PAD_PX * 2.0
	var h := size * 1.0 + LABEL_PAD_PX * 2.0
	var half := Vector2(w, h) * 0.5 / px_per_cell
	return Rect2(center + offset_px / px_per_cell - half, half * 2.0)


func _box_in_map(box: Rect2) -> bool:
	var m = world.map
	return (
		box.position.x >= LABEL_MAP_MARGIN
		and box.position.y >= LABEL_MAP_MARGIN
		and box.end.x <= m.width - LABEL_MAP_MARGIN
		and box.end.y <= m.height - LABEL_MAP_MARGIN
	)


## Свободно ли место: подпись не задевает другие подписи и значки, между ними зазор LABEL_GAP_PX пикселей экрана.
func _box_free(box: Rect2) -> bool:
	var gap := LABEL_GAP_PX / (fit_zoom * CELL_PX)
	var grown := box.grow(gap)
	for other in label_boxes:
		if grown.intersects(other):
			return false
	return true


## Подходят ли клетки под подписью (кроме доли miss_allowed). kind: "sea" — море, "region" — земли государства
## region, "highland" — суша без снега и голого камня. Проверка с шагом около клетки, с ранним выходом.
func _box_fits(box: Rect2, kind: String, region := 0, miss_allowed := LABEL_MISS_ALLOWED) -> bool:
	var m = world.map
	var nx := maxi(2, int(ceil(box.size.x)) + 1)
	var ny := maxi(2, int(ceil(box.size.y)) + 1)
	var max_miss := int(float(nx * ny) * miss_allowed)
	var miss := 0
	for j in ny:
		var y := clampi(int(box.position.y + box.size.y * j / (ny - 1)), 0, m.height - 1)
		for i in nx:
			var x := clampi(int(box.position.x + box.size.x * i / (nx - 1)), 0, m.width - 1)
			var ok := false
			if kind == "sea":
				ok = m.is_sea(x, y)
			elif kind == "region":
				ok = regions[m.index(x, y)] == region
			else:
				ok = not m.is_sea(x, y) and not (biomes[m.index(x, y)] in [Biome.SNOW, Biome.MOUNTAIN])
			if not ok:
				miss += 1
				if miss > max_miss:
					return false
	return true


## Доля клеток под подписью, принадлежащих государству region.
func _box_cover(box: Rect2, region: int) -> float:
	var m = world.map
	var nx := maxi(2, int(ceil(box.size.x)) + 1)
	var ny := maxi(2, int(ceil(box.size.y)) + 1)
	var hit := 0
	for j in ny:
		var y := clampi(int(box.position.y + box.size.y * j / (ny - 1)), 0, m.height - 1)
		for i in nx:
			var x := clampi(int(box.position.x + box.size.x * i / (nx - 1)), 0, m.width - 1)
			if regions[m.index(x, y)] == region:
				hit += 1
	return float(hit) / float(nx * ny)


## Значок столицы (MapMarks): кольцо частокола цвета государства или шатёр ставки вождя.
func _icon_capital(c: Node2D, cell: Vector2, color: Color, chiefdom := false) -> void:
	var z := camera.zoom.x
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(0.0, 1.0 / z), cell * CELL_PX))
	MapMarks.draw_capital(c, color, MapMarks.Capital.CHIEFDOM if chiefdom else MapMarks.Capital.STATE)


## Значок поселения (MapMarks) размера tier: 0 — стоянка … 3 — город.
func _icon_town(c: Node2D, cell: Vector2, tier := 1) -> void:
	var z := camera.zoom.x
	c.draw_set_transform_matrix(Transform2D(Vector2(1.0 / z, 0.0), Vector2(0.0, 1.0 / z), cell * CELL_PX))
	MapMarks.draw_settlement(c, tier)


# ---------- Данные: биомы, реки и озёра генератора; государства фиктивные ----------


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
			if (
				not m.is_sea(x, y)
				and b in [Biome.MEADOW, Biome.FOREST, Biome.STEPPE]
				and river_cells[m.index(x, y)] == 0
			):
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
		(
			states
			. append(
				{
					"name": STATE_NAMES[k % STATE_NAMES.size()],
					"color": STATE_COLORS[k % STATE_COLORS.size()],
					"capital": capitals[k],
					"capital_name": CAPITAL_NAMES[k % CAPITAL_NAMES.size()],
					# для показа: каждое третье — ещё союз племён (ставка вождя), остальные — ранние государства
					"chiefdom": k % 3 == 2,
					"centroid": centroid,
					"label_cell": centroid,
					"font": FONT_STATE,
					"spacing": SPACING_STATE,
				}
			)
		)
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
		# размер поселения для показа: от стоянки до города (у первого в государстве — крупнее)
		var tier: int = 3 - per_state[r] if per_state[r] <= 2 else name_i % 2
		towns.append({"name": TOWN_NAMES[name_i % TOWN_NAMES.size()], "cell": p, "state": r - 2, "tier": tier})
		name_i += 1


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


## Подписи: сначала моря, потом государства, потом горы. Каждая подпись примеряется по реальной ширине текста
## (с разрядкой, при масштабе «карта целиком») и встаёт только туда, где целиком лежит на своём месте
## и не задевает другие подписи, значки столиц и край карты.
func _build_labels() -> void:
	# Значки и названия столиц заняты заранее: на них подписи не ставим.
	for s in states:
		var cap := Vector2(s.capital) + Vector2(0.5, 0.5)
		label_boxes.append(_label_box(cap, s.capital_name, FONT_CAPITAL, 0.0, 0.0, CAPITAL_LABEL_OFFSET))
		label_boxes.append(_label_box(cap, "OO", 8, 0.0))
	_build_sea_labels()
	_build_state_labels()
	_build_mountain_label()


## Моря: самое глубокое место в каждой части карты, где подпись целиком лежит на воде.
func _build_sea_labels() -> void:
	var m = world.map
	var parts := [
		Rect2i(0, 0, m.width / 3, m.height),
		Rect2i(m.width / 3, m.height / 2, m.width / 3, m.height / 2),
		Rect2i(2 * m.width / 3, 0, m.width / 3, m.height),
		Rect2i(m.width / 3, 0, m.width / 3, m.height / 2)
	]
	var k := 0
	for part in parts:
		var sea_name: String = SEA_NAMES[k % SEA_NAMES.size()]
		var best := Vector2(-1, -1)
		var best_box := Rect2()
		var best_score := -INF
		for y in range(part.position.y, part.end.y, 3):
			for x in range(part.position.x, part.end.x, 3):
				if not m.is_sea(x, y):
					continue
				# Глубина: чем дальше от суши, тем лучше.
				var score: float = -m.get_height(x, y)
				if score <= best_score:
					continue
				var p := Vector2(x, y) + Vector2(0.5, 0.5)
				if _near_sea_label(p):
					continue
				var box := _label_box(p, sea_name, FONT_SEA, SPACING_SEA, SKEW_SEA)
				if (
					_box_in_map(box.grow(SEA_LABEL_EDGE - LABEL_MAP_MARGIN))
					and _box_free(box)
					and _box_fits(box.grow(1.0), "sea", 0, 0.0)
				):
					best_score = score
					best = p
					best_box = box
		if best.x >= 0.0:
			sea_labels.append([sea_name, best])
			label_boxes.append(best_box)
			k += 1


## Названия морей не должны стоять кучей: между ними не меньше SEA_LABEL_MIN_DIST клеток.
func _near_sea_label(p: Vector2) -> bool:
	for sl in sea_labels:
		if (sl[1] as Vector2).distance_to(p) < SEA_LABEL_MIN_DIST:
			return true
	return false


## Государства: ближайшее к «центру тяжести» место, где название целиком лежит на своей земле.
## Не помещается — пробуем шрифт мельче и разрядку плотнее.
func _build_state_labels() -> void:
	var m = world.map
	for k in states.size():
		var s: Dictionary = states[k]
		var region := k + 2
		var text: String = s.name.to_upper()
		var centroid: Vector2 = s.centroid
		var cells: Array = []
		for y in range(0, m.height, 2):
			for x in range(0, m.width, 2):
				if regions[m.index(x, y)] == region:
					cells.append(Vector2(x, y) + Vector2(0.5, 0.5))
		cells.sort_custom(
			func(a: Vector2, b: Vector2) -> bool:
				return a.distance_squared_to(centroid) < b.distance_squared_to(centroid)
		)
		var tiers: Array = STATE_LABEL_TIERS.duplicate()
		# Последняя попытка: самым мелким шрифтом, допуская больше «чужих» клеток под подписью.
		tiers.append([STATE_LABEL_TIERS[-1][0], STATE_LABEL_TIERS[-1][1], 0.15])
		var placed := false
		for tier in tiers:
			var miss: float = tier[2] if tier.size() > 2 else LABEL_MISS_ALLOWED
			for p in cells:
				var box := _label_box(p, text, tier[0], tier[1])
				if _box_in_map(box) and _box_free(box) and _box_fits(box, "region", region, miss):
					s.label_cell = p
					s.font = tier[0]
					s.spacing = tier[1]
					label_boxes.append(box)
					placed = true
					break
			if placed:
				break
		if not placed:
			# Совсем маленькая страна: самым мелким шрифтом туда, где под подписью больше всего её земли,
			# но всё так же не на других подписях, не на столицах и не за краем карты.
			var font_min: int = STATE_LABEL_TIERS[-1][0]
			var spacing_min: float = STATE_LABEL_TIERS[-1][1]
			var best := Vector2(s.capital) + Vector2(0.5, 3.5)
			var best_cover := -1.0
			var best_box := Rect2()
			for p in cells:
				var box := _label_box(p, text, font_min, spacing_min)
				if not (_box_in_map(box) and _box_free(box)):
					continue
				var cover := _box_cover(box, region)
				if cover > best_cover:
					best_cover = cover
					best = p
					best_box = box
			s.label_cell = best
			s.font = font_min
			s.spacing = spacing_min
			if best_cover >= 0.0:
				label_boxes.append(best_box)


## Горы: рядом с самой высокой вершиной, но у подножия — на тёмной земле без снега и светлого камня:
## там тёмные буквы на светлой обводке читаются.
func _build_mountain_label() -> void:
	var m = world.map
	var peak := Vector2i(-1, -1)
	var top := -INF
	for y in m.height:
		for x in m.width:
			var hh: float = m.get_height(x, y)
			if hh > top:
				top = hh
				peak = Vector2i(x, y)
	if peak.x < 0:
		return
	var target := Vector2(peak) + Vector2(0.5, 6.5)  # чуть ниже вершины: склон под ней
	var cells: Array = []
	for y in range(maxi(0, peak.y - MOUNTAIN_LABEL_REACH), mini(m.height, peak.y + MOUNTAIN_LABEL_REACH), 2):
		for x in range(maxi(0, peak.x - MOUNTAIN_LABEL_REACH), mini(m.width, peak.x + MOUNTAIN_LABEL_REACH), 2):
			cells.append(Vector2(x, y) + Vector2(0.5, 0.5))
	cells.sort_custom(
		func(a: Vector2, b: Vector2) -> bool: return a.distance_squared_to(target) < b.distance_squared_to(target)
	)
	# Подписи гор и государств не видны одновременно: сверяемся только с морями.
	var sea_boxes: Array = []
	for sl in sea_labels:
		sea_boxes.append(_label_box(sl[1], sl[0], FONT_SEA, SPACING_SEA, SKEW_SEA))
	for p in cells:
		var box := _label_box(p, MOUNTAIN_NAME, FONT_MOUNTAIN, 2.0)
		var free := true
		for sb in sea_boxes:
			if box.intersects(sb):
				free = false
				break
		if free and _box_in_map(box) and _box_fits(box, "highland", 0, 0.1):
			mountain_label = p
			return
	# Места без снега рядом нет — ставим под вершиной, но в пределах карты.
	var half := _label_box(target, MOUNTAIN_NAME, FONT_MOUNTAIN, 2.0).size * 0.5 + Vector2.ONE * LABEL_MAP_MARGIN
	mountain_label = target.clamp(half, Vector2(m.width, m.height) - half)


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
		if (
			not (b in [Biome.MEADOW, Biome.FOREST, Biome.STEPPE])
			or m.temperature[m.index(int(mouth.x), int(mouth.y))] < 0.0
		):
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

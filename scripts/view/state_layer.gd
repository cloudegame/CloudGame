extends Node2D
## Политическая карта (этап H1, #148): государства мира поверх природной карты — заливка своими цветами,
## кайма и граница (political_map.gdshader художника, лаборатория карты), значки столиц и названия государств.
## Только отображение: читает world.states (территория — regions, пересчитывается раз в несколько лет).
## Сам узел — слой заливки (под значками общин); значки столиц и названия — отдельный узел overlay,
## его world_view кладёт поверх значков общин.

const SHADER_POLITICAL := preload("res://assets/shaders/political_map.gdshader")
const MapLab = preload("res://scripts/view/map_lab.gd")
const RegionCenter = preload("res://scripts/sim/region_center.gd")

const CLOSE_OPACITY := 0.55  # вблизи (на местности) слой бледнее, чтобы не красить траву (как в лаборатории)
## Названия государств: размер шрифта и разрядка; если не влезает в земли — мельче (как в лаборатории карты).
const NAME_TIERS := [[20, 5.0], [17, 3.0], [14, 1.5], [12, 1.0]]
const NAME_FIT := 1.15  # название может быть шире земель государства на экране во столько раз
const NAME_FADE := [1.4, 2.2]  # масштаб камеры: названия гаснут при приближении (дальше — местность)
const NAME_INK_DARKEN := 0.55
const COLOR_PAPER := Color("f6eed9")
const COLOR_INK := Color("2e2a24")
const NAME_OUTLINE_PX := 4
## Сдвиги названия от середины земель (пиксели экрана), по порядку: сначала по вертикали, затем и вбок.
const NAME_SHIFTS := [
	Vector2(0, 0),
	Vector2(0, 22),
	Vector2(0, -22),
	Vector2(0, 40),
	Vector2(0, -40),
	Vector2(-40, 0),
	Vector2(40, 0),
	Vector2(-40, 22),
	Vector2(40, 22),
	Vector2(-40, -22),
	Vector2(40, -22),
	Vector2(0, 58),
	Vector2(0, -58),
]
const BADGE_OFFSET := Vector2(10, -13)  # значок столицы: правее и выше значка общины (пиксели экрана)
const BADGE_R := 6.5
const PALETTE_W := 16  # ширина картинки палитры (так читает шейдер)

var world
var cell_px := 8.0
var political := false
var overlay: Node2D  # значки столиц и названия (в координатах мира, размер постоянный на экране)
var rect: ColorRect
var labels: Array = []  # {state, cell: Vector2 (середина земель), width: клеток по ширине земель}
var _version := -1
var _zoom := 1.0
var _alpha := 1.0  # прозрачность значков и названий (вблизи гаснут)
var _icon_rects: Array = []  # места значков общин на экране (названия их обходят)
var _name_rects: Array = []  # места названий на экране (для подписей карты)
var _region_img: Image
var _region_tex: ImageTexture


func setup(w, world_cell_px: float, height_tex: Texture2D) -> void:
	world = w
	cell_px = world_cell_px
	var m = world.map
	_region_img = Image.create(m.width, m.height, false, Image.FORMAT_R8)
	_region_tex = ImageTexture.create_from_image(_region_img)
	var pal := Image.create(PALETTE_W, 1, false, Image.FORMAT_RGBA8)
	for i in MapLab.STATE_COLORS.size():
		pal.set_pixel(i, 0, MapLab.STATE_COLORS[i])
	rect = ColorRect.new()
	rect.size = Vector2(m.width, m.height) * cell_px
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_POLITICAL
	mat.set_shader_parameter("region_map", _region_tex)
	mat.set_shader_parameter("palette", ImageTexture.create_from_image(pal))
	mat.set_shader_parameter("height_map", height_tex)
	mat.set_shader_parameter("sea_level", world.params.sea_level)
	mat.set_shader_parameter("map_cells", Vector2(m.width, m.height))
	rect.material = mat
	add_child(rect)
	overlay = Node2D.new()
	overlay.draw.connect(_draw_overlay)
	refresh()
	set_political(false)


## Включить или выключить политический режим карты.
func set_political(v: bool) -> void:
	political = v
	visible = v
	if overlay != null:
		overlay.visible = v
		overlay.queue_redraw()


## Цвет государства на карте.
static func color_of(s) -> Color:
	return MapLab.STATE_COLORS[s.color % MapLab.STATE_COLORS.size()]


## Территория государств пересчитана — обновить текстуру областей и места названий.
func refresh() -> void:
	var st = world.states
	if st.version == _version:
		return
	_version = st.version
	var m = world.map
	var n: int = m.cell_count()
	var data := PackedByteArray()
	data.resize(n)
	var by_id := {}
	for s in st.alive_states():
		by_id[s.id] = s
	var cells := {}  # id государства → его клетки
	for i in n:
		if (m.water[i] & m.WATER_SEA) != 0:
			continue  # море — 0
		var id: int = st.regions[i]
		if id < 0 or not by_id.has(id):
			data[i] = 1  # ничья земля
			continue
		data[i] = 2 + by_id[id].color
		if not cells.has(id):
			cells[id] = PackedInt32Array()
		cells[id].append(i)
	_region_img.set_data(m.width, m.height, false, Image.FORMAT_R8, data)
	_region_tex.update(_region_img)
	labels = []
	for id in cells:
		var list: PackedInt32Array = cells[id]
		var lo := Vector2i(m.width, m.height)
		var hi := Vector2i(-1, -1)
		for i in list:
			lo = Vector2i(mini(lo.x, i % m.width), mini(lo.y, i / m.width))
			hi = Vector2i(maxi(hi.x, i % m.width), maxi(hi.y, i / m.width))
		labels.append(
			{"state": by_id[id], "cell": RegionCenter.deepest_cell(list, m.width), "width": float(hi.x - lo.x + 1)}
		)


## Кадр: масштаб z, сколько видно местности (blend 0…1), места значков общин на экране.
func update_view(z: float, blend: float, icon_rects: Array) -> void:
	refresh()
	_zoom = z
	_alpha = 1.0 - blend
	_icon_rects = icon_rects
	(rect.material as ShaderMaterial).set_shader_parameter("opacity", lerpf(1.0, CLOSE_OPACITY, blend))
	if overlay != null and political:
		overlay.queue_redraw()


## Места названий государств на экране (подписи карты их обходят). Пусто вне политического режима.
func name_rects() -> Array:
	return _name_rects if political else []


## Шрифт и разрядка названия, чтобы оно влезло в земли шириной width_px пикселей экрана.
static func name_style(text: String, width_px: float) -> Array:
	for tier in NAME_TIERS:
		if text_width(text, tier[0], tier[1]) <= width_px * NAME_FIT:
			return tier
	return NAME_TIERS[-1]


## Ширина подписи в пикселях экрана — буква за буквой с разрядкой.
static func text_width(text: String, size: int, spacing: float) -> float:
	var font := ThemeDB.fallback_font
	var total := 0.0
	for ch in text:
		total += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing
	return maxf(0.0, total - spacing)


func _draw_overlay() -> void:
	_name_rects = []
	if not political or world == null:
		return
	var k := 1.0 / maxf(_zoom, 0.001)  # пиксель экрана в пикселях мира
	var view := overlay.get_viewport().get_canvas_transform() if overlay.is_inside_tree() else Transform2D()
	if _alpha > 0.01:
		for s in world.states.alive_states():
			var cap = world.people.community_by_id(s.capital_id)
			if cap != null:
				_draw_badge((Vector2(cap.cell) + Vector2(0.5, 0.5)) * cell_px, color_of(s), k)
	var name_a := 1.0 - smoothstep(NAME_FADE[0], NAME_FADE[1], _zoom)
	if name_a <= 0.01:
		overlay.draw_set_transform_matrix(Transform2D.IDENTITY)
		return
	var taken: Array = _icon_rects.duplicate()
	# Значки столиц тоже заняты.
	for s in world.states.alive_states():
		var cap = world.people.community_by_id(s.capital_id)
		if cap != null:
			var p: Vector2 = view * ((Vector2(cap.cell) + Vector2(0.5, 0.5)) * cell_px) + BADGE_OFFSET
			taken.append(Rect2(p - Vector2(BADGE_R, BADGE_R), Vector2(BADGE_R, BADGE_R) * 2.0))
	for l in labels:
		var s = l["state"]
		var text: String = s.name.to_upper()
		var style: Array = name_style(text, l["width"] * cell_px * _zoom)
		var size: int = style[0]
		var spacing: float = style[1]
		var w := text_width(text, size, spacing)
		var center: Vector2 = view * (l["cell"] * cell_px)
		# Название не ложится на значки общин, подписи катаклизмов и другие названия: пробуем чуть ниже или выше;
		# если занято везде — место, где перекрыто меньше всего.
		var box := Rect2()
		var best_cover := INF
		for shift in NAME_SHIFTS:
			var b := Rect2(center + shift - Vector2(w * 0.5, size * 0.6), Vector2(w, size * 1.2))
			var cover := 0.0
			for r in taken:
				cover += b.intersection(r).get_area()
			if cover < best_cover:
				best_cover = cover
				box = b
			if cover <= 0.0:
				break
		taken.append(box)
		_name_rects.append(box)
		var ink := color_of(s).darkened(NAME_INK_DARKEN)
		_draw_name(view.affine_inverse() * box.get_center(), text, size, spacing, ink, name_a, k)
	overlay.draw_set_transform_matrix(Transform2D.IDENTITY)


## Значок столицы (как в лаборатории карты): светлый круг с тёмным ободом и цветом государства внутри.
func _draw_badge(pos: Vector2, color: Color, k: float) -> void:
	overlay.draw_set_transform_matrix(Transform2D(Vector2(k, 0.0), Vector2(0.0, k), pos))
	var a := _alpha
	var p := BADGE_OFFSET
	overlay.draw_circle(p + Vector2(1, 1.5), BADGE_R + 0.5, Color(0, 0, 0, 0.25 * a))
	overlay.draw_circle(p, BADGE_R, Color(COLOR_PAPER, a))
	overlay.draw_arc(p, BADGE_R - 0.5, 0.0, TAU, 24, Color(COLOR_INK, a), 1.6, true)
	overlay.draw_circle(p, BADGE_R * 0.5, Color(color.darkened(0.25), a))


## Название государства прописными с разрядкой и светлой обводкой; середина — в точке мира pos.
func _draw_name(pos: Vector2, text: String, size: int, spacing: float, ink: Color, a: float, k: float) -> void:
	var font := ThemeDB.fallback_font
	overlay.draw_set_transform_matrix(Transform2D(Vector2(k, 0.0), Vector2(0.0, k), pos))
	var x := -text_width(text, size, spacing) * 0.5
	var y := size * 0.35
	var out := Color(COLOR_PAPER, 0.8 * a)
	var col := Color(ink, a)
	# Сначала обводка всех букв, потом буквы — обводка не перекрывает соседнюю букву.
	for pass_i in 2:
		var cx := x
		for ch in text:
			if pass_i == 0:
				overlay.draw_string_outline(
					font, Vector2(cx, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, NAME_OUTLINE_PX, out
				)
			else:
				overlay.draw_string(font, Vector2(cx, y), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)
			cx += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + spacing

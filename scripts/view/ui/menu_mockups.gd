extends Control
## Макеты главного меню без «ИИшности» (#225) для лаборатории интерфейса:
##   godot --path . -- --ui-lab --view=menu_a|menu_b|menu_c|menu_new
## a — «Летопись»: название слева вверху, пункты простым текстом слева внизу, вечерний облёт;
## b — «Атлас»: название разреженными заглавными, главный пункт крупнее, подпись места как на листе атласа;
## c — «Тишина»: дневной свет, название и пункты в одну строку внизу;
## new — «Новый мир»: лист бумаги справа, превью карты по seed, переключатели текстом.
## Система стиля (цвета, шрифты, отступы, состояния) — docs/ui-style.md; константы ниже — её значения.
## Фон — кадр облёта из пробы 3D (probe3d --menu-flight) с медленным дрейфом; в игре его заменит сам 3D-облёт.

const WorldMap = preload("res://scripts/sim/world_map.gd")
const WorldParams = preload("res://scripts/sim/world_params.gd")
const WorldGenerator = preload("res://scripts/sim/world_generator.gd")
const BACKDROP_SHADER := preload("res://assets/shaders/menu_backdrop.gdshader")

const FONT_TITLE := "res://assets/ui/fonts/CormorantGaramond-Variable.ttf"
const FONT_TEXT := "res://assets/ui/fonts/EBGaramond-Variable.ttf"
const FONT_ITALIC := "res://assets/ui/fonts/EBGaramond-Italic-Variable.ttf"
const FONT_CAPS := "res://assets/ui/fonts/AlegreyaSC-Regular.ttf"
const BG := {
	"evening": "res://assets/ui/textures/menu_bg_evening.jpg",
	"coast": "res://assets/ui/textures/menu_bg_coast.jpg",
	"day": "res://assets/ui/textures/menu_bg_day.jpg",
}

# ---------------------------------------------------------------- система стиля (docs/ui-style.md)
## Текст на тёмном фоне (3D-мир)
const INK := Color("f2ebdd")  # тёплая белая бумага
const INK_DIM := Color(0.949, 0.922, 0.867, 0.66)  # пункты без наведения
const INK_OFF := Color(0.949, 0.922, 0.867, 0.32)  # неактивно
const ACCENT := Color("c9a45c")  # потёртая латунь: линия наведения, выбранное
const ACCENT_PRESSED := Color("a8843f")
const TEXT_SHADOW := Color(0.0, 0.0, 0.0, 0.42)
# мелкие подписи (подзаголовок, версия) на светлом небе: ярче и с плотной тенью
const INK_SMALL := Color(0.949, 0.922, 0.867, 0.9)
const TEXT_SHADOW_SMALL := Color(0.02, 0.02, 0.03, 0.62)
const SHADOW_SMALL_SIZE := 9
## Бумага (панели поверх мира)
const PAPER := Color(0.918, 0.882, 0.8, 0.94)
const PAPER_INK := Color("2a241d")
const PAPER_INK_DIM := Color("6e604f")
const PAPER_RULE := Color(0.165, 0.141, 0.114, 0.24)
const PAPER_ACCENT := Color("8a5a24")  # латунь на бумаге темнее, чтобы читалась
## Размеры шрифтов (px при масштабе 1, экран 1280×720)
const SIZE_TITLE := 104
const SIZE_TITLE_CAPS := 60
const SIZE_ITEM := 30
const SIZE_ITEM_MAIN := 38
const SIZE_HEADING := 44
const SIZE_BODY := 19
const SIZE_CAPS := 14
const SIZE_SMALL := 13
## Насыщенность (ось wght переменных шрифтов)
const WGHT_TITLE := 400
const WGHT_TITLE_CAPS := 500
const WGHT_ITEM := 420
## Разрядка (px между буквами)
const TRACK_TITLE := 2
const TRACK_TITLE_CAPS := 16
const TRACK_CAPS := 3
## Отступы: шаг сетки 8 px
const GRID := 8.0
const MARGIN_X := 0.075  # доля ширины экрана от левого края до текста
const MARGIN_BOTTOM := 0.12
const ITEM_GAP := 4  # между пунктами меню
const HOVER_LINE := 22.0  # длина линии наведения слева от пункта
const HOVER_LINE_GAP := 14.0
const PANEL_WIDTH := 0.43  # лист «Новый мир», доля ширины экрана

# ---------------------------------------------------------------- превью карты
const PREVIEW_SEED := 7
const PREVIEW_CONTINENTS := 3
const PREVIEW_CELLS := Vector2i(256, 128)
const PREVIEW_UPSCALE := 3  # карта сглаживается до втрое большего размера: берег ровный, без ступенек
const PREVIEW_SHADE := 5.0  # сила отмывки рельефа
const MAP_SEA := Color("c9d2cb")
const MAP_SEA_DEEP := Color("aebdbb")
const MAP_COAST_INK := Color("3b3328")
## Акварель биомов на бумаге (номер биома WorldMap.BIOME_*)
const MAP_BIOMES := [
	Color("d9cfae"),  # нет
	Color("cdc9b2"),  # тундра
	Color("97a37f"),  # тайга
	Color("a3b088"),  # смешанный лес
	Color("acb88c"),  # широколиственный
	Color("d4c89a"),  # степь
	Color("dccca0"),  # пустыня
	Color("a0ab8f"),  # болото
	Color("b7a88e"),  # горы
	Color("ede9de"),  # снег
	Color("dcd2b0"),  # побережье
	Color("93a77e"),  # джунгли
	Color("d8c78f"),  # саванна
	Color("e3d0a0"),  # жаркая пустыня
]

const MENU_ITEMS := ["Новый мир", "Загрузить", "Настройки", "Выход"]

var variant := "a"
var _fonts := {}


func _init(p_variant := "a") -> void:
	variant = p_variant
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS


func _ready() -> void:
	match variant:
		"b":
			_build_b()
		"c":
			_build_c()
		"new":
			_build_new()
		_:
			_build_a()


# ---------------------------------------------------------------- шрифты


## Шрифт с нужной насыщенностью и разрядкой (кэш по ключу).
func font(path: String, wght := 0, track := 0) -> Font:
	var key := "%s|%d|%d" % [path, wght, track]
	if _fonts.has(key):
		return _fonts[key]
	var fv := FontVariation.new()
	fv.base_font = load(path)
	if wght > 0:
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	fv.spacing_glyph = track
	_fonts[key] = fv
	return fv


func _label(text: String, f: Font, px: int, color: Color, shadow := true) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if shadow:
		# тень только у текста поверх живого фона: мягкая, чтобы читалось на светлом небе
		l.add_theme_color_override("font_shadow_color", TEXT_SHADOW)
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 1)
		l.add_theme_constant_override("shadow_outline_size", 6)
	return l


## Плотнее тень у мелкой подписи поверх неба — чтобы читалась и на светлом.
func _small_contrast(l: Label) -> void:
	l.add_theme_color_override("font_shadow_color", TEXT_SHADOW_SMALL)
	l.add_theme_constant_override("shadow_outline_size", SHADOW_SMALL_SIZE)


# ---------------------------------------------------------------- фон


func _backdrop(bg: String, shade_side: Vector2, strength: float, width: float, start_time := 0.0) -> void:
	var rect := TextureRect.new()
	rect.texture = load(BG[bg])
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = BACKDROP_SHADER
	mat.set_shader_parameter("shade_side", shade_side)
	mat.set_shader_parameter("shade_strength", strength)
	mat.set_shader_parameter("shade_width", width)
	mat.set_shader_parameter("start_time", start_time)
	rect.material = mat
	add_child(rect)


# ---------------------------------------------------------------- вариант A — «Летопись»


func _build_a() -> void:
	_backdrop("evening", Vector2(1, 0), 0.62, 0.6)
	var s := _screen()
	var title := _label("Observer", font(FONT_TITLE, WGHT_TITLE, TRACK_TITLE), SIZE_TITLE, INK)
	title.position = Vector2(s.x * MARGIN_X - 6, s.y * 0.1)
	add_child(title)
	var sub := _label("мир живёт сам — вы наблюдаете", font(FONT_CAPS, 0, TRACK_CAPS), SIZE_CAPS + 2, INK_SMALL)
	_small_contrast(sub)
	sub.position = Vector2(s.x * MARGIN_X, s.y * 0.1 + SIZE_TITLE * 1.12)
	add_child(sub)
	var list := _menu_list(MENU_ITEMS, SIZE_ITEM, -1)
	list.position = Vector2(s.x * MARGIN_X, s.y * (1.0 - MARGIN_BOTTOM) - list.get_combined_minimum_size().y)
	add_child(list)
	_hover_demo(list, 0)
	_footer("версия 0.1.1", "")


# ---------------------------------------------------------------- вариант B — «Атлас»


func _build_b() -> void:
	_backdrop("coast", Vector2(1, 0), 0.7, 0.66, 20.0)
	var s := _screen()
	var x := s.x * MARGIN_X
	var title := _label("OBSERVER", font(FONT_TITLE, WGHT_TITLE_CAPS, TRACK_TITLE_CAPS), SIZE_TITLE_CAPS, INK)
	title.position = Vector2(x - 2, s.y * 0.2)
	add_child(title)
	var rule := ColorRect.new()
	rule.color = Color(ACCENT, 0.7)
	rule.position = Vector2(x, s.y * 0.2 + SIZE_TITLE_CAPS * 1.3)
	rule.size = Vector2(GRID * 5, 1)
	add_child(rule)
	var sub := _label("летопись мира, который живёт без вас", font(FONT_ITALIC, 420), SIZE_BODY + 1, INK_DIM)
	sub.position = Vector2(x, rule.position.y + GRID * 1.5)
	add_child(sub)
	# главный пункт крупнее, остальные — ниже через волосяную линию
	var main_item := _menu_list(["Новый мир"], SIZE_ITEM_MAIN, -1)
	var rest := _menu_list(["Продолжить", "Загрузить", "Настройки", "Выход"], SIZE_ITEM - 4, -1)
	var rest_h := rest.get_combined_minimum_size().y
	rest.position = Vector2(x, s.y * (1.0 - MARGIN_BOTTOM) - rest_h)
	var sep := ColorRect.new()
	sep.color = Color(INK, 0.22)
	sep.size = Vector2(GRID * 22, 1)
	sep.position = Vector2(x, rest.position.y - GRID * 2)
	main_item.position = Vector2(x, sep.position.y - GRID * 2 - main_item.get_combined_minimum_size().y)
	add_child(main_item)
	add_child(sep)
	add_child(rest)
	_hover_demo(rest, 0)
	# подпись места, как на листе атласа: фон — настоящий кусок мира
	_place_caption("Залив у Тлипана", "печильтлан · seed 5 · 200 лет истории")


# ---------------------------------------------------------------- вариант C — «Тишина»


func _build_c() -> void:
	_backdrop("day", Vector2(0, 1), 0.72, 0.5, 45.0)
	var s := _screen()
	var x := s.x * MARGIN_X
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GRID * 5))
	var items: Array[Control] = []
	for i in MENU_ITEMS.size():
		var item := MenuItem.new(self, MENU_ITEMS[i], SIZE_ITEM - 6, MenuItem.LINE_UNDER)
		item.disabled = i == 1  # «Загрузить» без сохранений — неактивно (показ состояния)
		row.add_child(item)
		items.append(item)
	var row_h := row.get_combined_minimum_size().y
	row.position = Vector2(x, s.y * (1.0 - MARGIN_BOTTOM * 0.75) - row_h)
	var title := _label("Observer", font(FONT_TITLE, WGHT_TITLE, TRACK_TITLE), SIZE_TITLE - 8, INK)
	title.position = Vector2(x - 5, row.position.y - GRID * 2 - (SIZE_TITLE - 8) * 1.25)
	add_child(title)
	add_child(row)
	(items[0] as MenuItem).hovered = true
	_footer("", "версия 0.1.1")


# ---------------------------------------------------------------- «Новый мир» — лист бумаги


func _build_new() -> void:
	_backdrop("evening", Vector2(1, 0), 0.62, 0.6)
	var s := _screen()
	# меню A остаётся слева, приглушённое: видно, откуда открыт лист
	var title := _label("Observer", font(FONT_TITLE, WGHT_TITLE, TRACK_TITLE), SIZE_TITLE, Color(INK, 0.55))
	title.position = Vector2(s.x * MARGIN_X - 6, s.y * 0.1)
	add_child(title)
	var list := _menu_list(MENU_ITEMS, SIZE_ITEM, 0)
	list.position = Vector2(s.x * MARGIN_X, s.y * (1.0 - MARGIN_BOTTOM) - list.get_combined_minimum_size().y)
	list.modulate = Color(1, 1, 1, 0.55)
	add_child(list)

	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PAPER
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = 28
	sb.content_margin_left = GRID * 5
	sb.content_margin_right = GRID * 5
	sb.content_margin_top = GRID * 4
	sb.content_margin_bottom = GRID * 4
	panel.add_theme_stylebox_override("panel", sb)
	var pw := s.x * PANEL_WIDTH
	panel.position = Vector2(s.x - pw - s.x * 0.05, s.y * 0.07)
	panel.custom_minimum_size = Vector2(pw, s.y * 0.86)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(GRID * 1.5))
	panel.add_child(box)
	box.add_child(_label("Новый мир", font(FONT_TITLE, 500, 1), SIZE_HEADING, PAPER_INK, false))
	var hint := _label(
		"Один и тот же seed — один и тот же мир. Число или слово.",
		font(FONT_ITALIC, 420),
		SIZE_BODY - 2,
		PAPER_INK_DIM,
		false
	)
	box.add_child(hint)
	# превью карты — тонкая рамка-«обрез» листа атласа, без скруглений
	var map_rect := TextureRect.new()
	map_rect.texture = ImageTexture.create_from_image(preview_image(PREVIEW_SEED, PREVIEW_CONTINENTS))
	map_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	map_rect.custom_minimum_size = Vector2(0, (pw - GRID * 10) * 0.5)
	box.add_child(map_rect)
	var neat := ReferenceRect.new()
	neat.border_color = Color(PAPER_INK, 0.55)
	neat.border_width = 1.0
	neat.editor_only = false
	neat.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_rect.add_child(neat)
	box.add_child(_gap(GRID * 0.5))
	box.add_child(_field_row("seed", _seed_field("7"), "другой"))
	box.add_child(_field_row("материки", _toggle_row(["1", "2", "3", "4", "5", "6", "7", "8"], 2, 22), ""))
	box.add_child(_field_row("размер", _toggle_row(["малый", "обычный", "большой"], 1, SIZE_BODY), ""))
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(spacer)
	var rule := ColorRect.new()
	rule.color = PAPER_RULE
	rule.custom_minimum_size = Vector2(0, 1)
	box.add_child(rule)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	var back := MenuItem.new(self, "Назад", SIZE_BODY + 2, MenuItem.LINE_UNDER, true)
	actions.add_child(back)
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(fill)
	actions.add_child(_label("поделиться seed", font(FONT_CAPS, 0, 1), SIZE_CAPS, PAPER_INK_DIM, false))
	actions.add_child(_gap_h(GRID * 3))
	var create := MenuItem.new(self, "Создать мир", SIZE_ITEM - 2, MenuItem.LINE_UNDER, true)
	create.hovered = true
	actions.add_child(create)


func _field_row(key: String, value: Control, action: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GRID * 2))
	var k := _label(key, font(FONT_CAPS, 0, TRACK_CAPS - 1), SIZE_CAPS, PAPER_INK_DIM, false)
	k.custom_minimum_size = Vector2(GRID * 13, 0)
	k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(k)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(value)
	if action != "":
		row.add_child(MenuItem.new(self, action, SIZE_BODY - 1, MenuItem.LINE_UNDER, true))
	return row


## Поле seed: только линия снизу, как строка в книге учёта.
func _seed_field(text: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.add_theme_font_override("font", font(FONT_TEXT, 450))
	e.add_theme_font_size_override("font_size", SIZE_BODY + 3)
	e.add_theme_color_override("font_color", PAPER_INK)
	e.add_theme_color_override("caret_color", PAPER_ACCENT)
	e.add_theme_color_override("selection_color", Color(PAPER_ACCENT, 0.25))
	for st in ["normal", "focus", "read_only"]:
		var line := StyleBoxFlat.new()
		line.bg_color = Color(0, 0, 0, 0)
		line.border_width_bottom = 1
		line.border_color = PAPER_ACCENT if st == "focus" else Color(PAPER_INK, 0.45)
		line.content_margin_left = 2
		line.content_margin_bottom = 4
		e.add_theme_stylebox_override(st, line)
	return e


## Переключатель текстом: выбранное — тёмные чернила и линия латуни под ним, остальное — бледнее.
func _toggle_row(options: Array, selected: int, px: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(GRID * 2.5))
	for i in options.size():
		var item := MenuItem.new(self, options[i], px, MenuItem.LINE_UNDER, true)
		item.selected = i == selected
		row.add_child(item)
	return row


# ---------------------------------------------------------------- общие части


func _menu_list(items: Array, px: int, selected: int) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", ITEM_GAP)
	for i in items.size():
		var item := MenuItem.new(self, items[i], px, MenuItem.LINE_LEFT)
		item.selected = i == selected
		list.add_child(item)
	return list


## На кадре показать наведение на пункт (мышь в CI не двигается).
func _hover_demo(list: Control, index: int) -> void:
	(list.get_child(index) as MenuItem).hovered = true


func _footer(left: String, right: String) -> void:
	var s := _screen()
	if right == "" and left != "":
		right = left
	var l := _label(right, font(FONT_CAPS, 0, 2), SIZE_SMALL, INK_DIM)
	_small_contrast(l)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size = Vector2(GRID * 40, SIZE_SMALL * 2)
	l.position = Vector2(s.x * (1.0 - MARGIN_X * 0.6) - l.size.x, s.y - GRID * 5)
	add_child(l)


func _place_caption(title: String, sub: String) -> void:
	var s := _screen()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	var t := _label(title, font(FONT_ITALIC, 450), SIZE_BODY + 3, INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(t)
	var st := _label(sub, font(FONT_CAPS, 0, 2), SIZE_SMALL, INK_DIM)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(st)
	var w := GRID * 50
	box.size = Vector2(w, 0)
	box.position = Vector2(
		s.x * (1.0 - MARGIN_X * 0.6) - w, s.y * (1.0 - MARGIN_BOTTOM) - box.get_combined_minimum_size().y
	)
	add_child(box)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _gap_h(w: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


func _screen() -> Vector2:
	return get_viewport_rect().size if is_inside_tree() else Vector2(1280, 720)


# ---------------------------------------------------------------- превью карты по seed


## Карта мира по seed для листа «Новый мир»: генерация малого мира (только рельеф и биомы, без людей; ~0,6 с)
## и раскраска акварелью на бумаге: бледное море, биомы, отмывка рельефа, берег тушью.
static func preview_image(seed_value: int, continents: int) -> Image:
	var p = WorldParams.from_dict(
		{"seed": seed_value, "continents": continents, "width": PREVIEW_CELLS.x, "height": PREVIEW_CELLS.y}
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = p.seed_value
	var m = WorldMap.new(p.width, p.height, p.chunk_size)
	WorldGenerator.generate(m, p, rng)
	var w: int = m.width
	var h: int = m.height
	var hi := Image.create_from_data(w, h, false, Image.FORMAT_RF, m.heights.to_byte_array())
	var big_w := w * PREVIEW_UPSCALE
	var big_h := h * PREVIEW_UPSCALE
	hi.resize(big_w, big_h, Image.INTERPOLATE_CUBIC)
	var hs := hi.get_data().to_float32_array()
	var sea: float = p.sea_level
	var out := Image.create(big_w, big_h, false, Image.FORMAT_RGB8)
	for y in big_h:
		for x in big_w:
			var i := y * big_w + x
			var v := hs[i]
			var c: Color
			if v < sea:
				c = MAP_SEA_DEEP.lerp(MAP_SEA, clampf(1.0 + (v - sea) * 4.0, 0.0, 1.0))
				# берег — тушью: соседняя клетка суша
				var land_near := false
				for o in [1, -1, big_w, -big_w]:
					var j: int = i + o
					if j >= 0 and j < hs.size() and hs[j] >= sea:
						land_near = true
						break
				if land_near:
					c = MAP_COAST_INK
			else:
				var cell := (y / PREVIEW_UPSCALE) * w + (x / PREVIEW_UPSCALE)
				c = MAP_BIOMES[clampi(m.biome[cell], 0, MAP_BIOMES.size() - 1)]
				# отмывка: свет сверху-слева
				var xl := hs[i - 1] if x > 0 else v
				var yu := hs[i - big_w] if y > 0 else v
				var shade := clampf((xl - v + yu - v) * PREVIEW_SHADE * PREVIEW_UPSCALE, -0.25, 0.2)
				c = c.lightened(shade) if shade > 0.0 else c.darkened(-shade)
			out.set_pixel(x, y, c)
	return out


# ---------------------------------------------------------------- пункт меню


## Пункт меню простым текстом. Состояния (docs/ui-style.md):
## обычное — приглушённые чернила; наведение — полные чернила и тонкая линия латуни (слева или снизу);
## нажатие — латунь темнее; выбранное — линия остаётся; неактивно — 32 % чернил, линии нет.
class MenuItem:
	extends Control
	const LINE_LEFT := 0
	const LINE_UNDER := 1

	var text := ""
	var px := 30
	var line_mode := LINE_LEFT
	var on_paper := false
	var hovered := false:
		set(v):
			hovered = v
			queue_redraw()
	var selected := false:
		set(v):
			selected = v
			queue_redraw()
	var pressed := false
	var disabled := false
	var _font: Font
	var _owner_ref

	func _init(owner_node, p_text: String, p_px: int, p_line: int, p_paper := false) -> void:
		_owner_ref = owner_node
		text = p_text
		px = p_px
		line_mode = p_line
		on_paper = p_paper
		_font = owner_node.font(owner_node.FONT_TEXT, owner_node.WGHT_ITEM)
		var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var lead: float = owner_node.HOVER_LINE + owner_node.HOVER_LINE_GAP if line_mode == LINE_LEFT else 0.0
		custom_minimum_size = Vector2(w + lead, px * 1.3)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func() -> void: hovered = not disabled)
		mouse_exited.connect(func() -> void: hovered = false)

	func _gui_input(event: InputEvent) -> void:
		if disabled or not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
			return
		pressed = event.pressed
		queue_redraw()

	func _draw() -> void:
		var o = _owner_ref
		var active := (hovered or selected) and not disabled
		var col: Color
		var accent: Color = o.PAPER_ACCENT if on_paper else o.ACCENT
		if pressed and not disabled:
			accent = o.ACCENT_PRESSED if not on_paper else o.PAPER_INK
		if on_paper:
			col = o.PAPER_INK if active else o.PAPER_INK_DIM
			if disabled:
				col = Color(o.PAPER_INK_DIM, 0.4)
		else:
			col = o.INK if active else o.INK_DIM
			if disabled:
				col = o.INK_OFF
		var lead: float = o.HOVER_LINE + o.HOVER_LINE_GAP if line_mode == LINE_LEFT else 0.0
		var base := px * 1.02
		if not on_paper:
			# мягкая тень под текстом на живом фоне
			draw_string(_font, Vector2(lead, base + 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, o.TEXT_SHADOW)
		draw_string(_font, Vector2(lead, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
		if not active:
			return
		if line_mode == LINE_LEFT:
			var y := px * 0.68
			draw_line(Vector2(0, y), Vector2(o.HOVER_LINE, y), accent, 1.0, true)
		else:
			var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var y2 := base + px * 0.2
			draw_line(Vector2(0, y2), Vector2(w, y2), accent, 1.0, true)

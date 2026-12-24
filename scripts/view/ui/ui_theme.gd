extends RefCounted
## Тема интерфейса наблюдателя (задача #33, художник): пергамент, тёмное дерево, чернила, рукописные акценты.
## Только отображение. Источник правды — этот файл; готовая тема сохраняется в assets/ui/observer_theme.tres
## командой:  godot --headless -s res://tools/build_ui_theme.gd
## Подключение в игре: корневому Control интерфейса  theme = preload("res://assets/ui/observer_theme.tres").
##
## Вариации типов (theme_type_variation у узла) — см. docs/art-style.md, раздел «Интерфейс»:
##   PanelContainer: (по умолчанию) пергамент, WoodPanel — доска, InsetPanel — углублённое поле на пергаменте;
##   Label: CardTitle, CardSubtitle, SectionHeader, FactKey, FactValue, ChronicleDate, ChronicleText, Caption,
##          WoodLabel, DateLabel;
##   Button: (по умолчанию) деревянная кнопка, IconButton — квадратная кнопка с иконкой.
##   LineEdit, SpinBox — поле ввода на пергаменте; OptionButton — деревянная кнопка, список — лист пергамента.

const FONT_REGULAR := preload("res://assets/ui/fonts/Lora-Variable.ttf")
const FONT_ITALIC := preload("res://assets/ui/fonts/Lora-Italic-Variable.ttf")
const TEX_PARCHMENT := preload("res://assets/ui/textures/parchment_panel.png")
const TEX_WOOD := preload("res://assets/ui/textures/wood_panel.png")
const TEX_BUTTON := preload("res://assets/ui/textures/wood_button_normal.png")
const TEX_BUTTON_HOVER := preload("res://assets/ui/textures/wood_button_hover.png")
const TEX_BUTTON_PRESSED := preload("res://assets/ui/textures/wood_button_pressed.png")
const TEX_BUTTON_DISABLED := preload("res://assets/ui/textures/wood_button_disabled.png")

# Палитра интерфейса (docs/art-style.md). Чернила на пергаменте — контраст ≈ 10:1.
const INK := Color("3b2a1a")
const INK_SOFT := Color("6b5236")
const INK_FAINT := Color(0.231, 0.165, 0.102, 0.35)
const PAPER := Color("eadab2")
const PAPER_LIGHT := Color("f4e8c8")
const PAPER_INSET := Color(0.83, 0.75, 0.56, 0.55)
const ACCENT := Color("8b2e1f")  # даты летописи, важное — киноварь
const HEADER := Color("7a4a1c")  # заголовки разделов — бурые чернила
const WOOD_TEXT := Color("f4e8c8")
const WOOD_TEXT_HOVER := Color("fff6dc")
const WOOD_TEXT_ACTIVE := Color("ffd98a")
const WOOD_TEXT_DISABLED := Color("b8a890")
const WOOD_SHADOW := Color(0.12, 0.07, 0.03, 0.85)
const OCHRE := Color("a8792a")
const SCROLL_TRACK := Color(0.55, 0.42, 0.25, 0.18)
const SCROLL_GRABBER := Color("8a5a3b")
const SCROLL_GRABBER_HOVER := Color("a3704a")

# Шрифт: Lora (OFL), переменный — насыщенность задаётся осью wght (400…700).
const WEIGHT_REGULAR := 400
const WEIGHT_SEMIBOLD := 600
const WEIGHT_BOLD := 700

# Размеры шрифта (px при масштабе интерфейса 1).
const SIZE_BODY := 15
const SIZE_SMALL := 13
const SIZE_TITLE := 26
const SIZE_SUBTITLE := 14
const SIZE_SECTION := 16
const SIZE_DATE := 19

# Поля текстур «девять кусков» — те же, что в tools/gen_ui_textures.py (MARGINS).
const PARCHMENT_MARGIN := 32
const WOOD_MARGIN := 16
const BUTTON_MARGIN := 12
# Внутренние отступы содержимого (от края текстуры).
const PARCHMENT_CONTENT := Vector4(26, 24, 28, 28)  # слева, сверху, справа, снизу (справа и снизу — тень)
const WOOD_CONTENT := Vector4(14, 8, 14, 8)
const BUTTON_CONTENT := Vector4(12, 6, 12, 7)
const ICON_BUTTON_CONTENT := Vector4(8, 6, 8, 7)


static func build() -> Theme:
	var t := Theme.new()
	var regular := font(false, WEIGHT_REGULAR)
	var semibold := font(false, WEIGHT_SEMIBOLD)
	var bold := font(false, WEIGHT_BOLD)
	var italic := font(true, WEIGHT_REGULAR)
	var italic_bold := font(true, WEIGHT_SEMIBOLD)
	t.default_font = regular
	t.default_font_size = SIZE_BODY

	_panels(t)
	_labels(t, semibold, bold, italic, italic_bold)
	_buttons(t, semibold)
	_misc(t, regular, bold, italic)
	_inputs(t, semibold)
	return t


## Начертание Lora: курсив или прямой, насыщенность по оси wght.
static func font(is_italic: bool, weight: int) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = FONT_ITALIC if is_italic else FONT_REGULAR
	var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
	f.variation_opentype = {wght: weight}
	return f


static func _texture_box(tex: Texture2D, margin: int, content: Vector4) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		sb.set_texture_margin(side, margin)
	# Узор повторяется, а не растягивается: шум текстур периодический, швов нет.
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	sb.content_margin_left = content.x
	sb.content_margin_top = content.y
	sb.content_margin_right = content.z
	sb.content_margin_bottom = content.w
	return sb


static func _flat(bg: Color, border: Color, border_w: int, radius: int, pad: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(pad)
	sb.anti_aliasing = true
	return sb


static func _panels(t: Theme) -> void:
	t.set_stylebox("panel", "PanelContainer", _texture_box(TEX_PARCHMENT, PARCHMENT_MARGIN, PARCHMENT_CONTENT))
	t.set_stylebox("panel", "Panel", _texture_box(TEX_PARCHMENT, PARCHMENT_MARGIN, PARCHMENT_CONTENT))
	t.set_type_variation("WoodPanel", "PanelContainer")
	t.set_stylebox("panel", "WoodPanel", _texture_box(TEX_WOOD, WOOD_MARGIN, WOOD_CONTENT))
	t.set_type_variation("InsetPanel", "PanelContainer")
	t.set_stylebox("panel", "InsetPanel", _flat(PAPER_INSET, Color(0.55, 0.42, 0.25, 0.55), 1, 4, 10))


static func _label(t: Theme, type: String, f: Font, size: int, color: Color) -> void:
	t.set_type_variation(type, "Label")
	t.set_font("font", type, f)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, color)


static func _labels(t: Theme, semibold: Font, bold: Font, italic: Font, italic_bold: Font) -> void:
	t.set_color("font_color", "Label", INK)
	t.set_constant("line_spacing", "Label", 1)
	_label(t, "CardTitle", bold, SIZE_TITLE, INK)
	_label(t, "CardSubtitle", italic, SIZE_SUBTITLE, INK_SOFT)
	# Заголовок раздела — «рукописный» курсив бурыми чернилами.
	_label(t, "SectionHeader", italic_bold, SIZE_SECTION, HEADER)
	_label(t, "FactKey", t.default_font, SIZE_SUBTITLE, INK_SOFT)
	_label(t, "FactValue", semibold, SIZE_BODY, INK)
	_label(t, "ChronicleDate", italic_bold, SIZE_SMALL, ACCENT)
	_label(t, "ChronicleText", t.default_font, SIZE_SUBTITLE, INK)
	_label(t, "Caption", italic, SIZE_SMALL - 1, INK_SOFT)
	# Текст на дереве: светлый с тёмной тенью, чтобы читался на любом месте доски.
	_label(t, "WoodLabel", semibold, SIZE_BODY, WOOD_TEXT)
	_label(t, "DateLabel", bold, SIZE_DATE, WOOD_TEXT)
	for type in ["WoodLabel", "DateLabel"]:
		t.set_color("font_shadow_color", type, WOOD_SHADOW)
		t.set_constant("shadow_offset_x", type, 1)
		t.set_constant("shadow_offset_y", type, 2)


static func _buttons(t: Theme, semibold: Font) -> void:
	for type in ["Button", "IconButton"]:
		var pad := BUTTON_CONTENT if type == "Button" else ICON_BUTTON_CONTENT
		t.set_stylebox("normal", type, _texture_box(TEX_BUTTON, BUTTON_MARGIN, pad))
		t.set_stylebox("hover", type, _texture_box(TEX_BUTTON_HOVER, BUTTON_MARGIN, pad))
		t.set_stylebox("pressed", type, _texture_box(TEX_BUTTON_PRESSED, BUTTON_MARGIN, pad))
		t.set_stylebox("hover_pressed", type, _texture_box(TEX_BUTTON_PRESSED, BUTTON_MARGIN, pad))
		t.set_stylebox("disabled", type, _texture_box(TEX_BUTTON_DISABLED, BUTTON_MARGIN, pad))
		# Фокус с клавиатуры — охристая рамка поверх кнопки.
		var focus := _flat(Color(0, 0, 0, 0), OCHRE, 2, 6, 0)
		focus.draw_center = false
		t.set_stylebox("focus", type, focus)
	t.set_type_variation("IconButton", "Button")
	t.set_font("font", "Button", semibold)
	t.set_font_size("font_size", "Button", SIZE_BODY)
	t.set_color("font_color", "Button", WOOD_TEXT)
	t.set_color("font_hover_color", "Button", WOOD_TEXT_HOVER)
	t.set_color("font_pressed_color", "Button", WOOD_TEXT_ACTIVE)
	t.set_color("font_hover_pressed_color", "Button", WOOD_TEXT_ACTIVE)
	t.set_color("font_focus_color", "Button", WOOD_TEXT)
	t.set_color("font_disabled_color", "Button", WOOD_TEXT_DISABLED)
	t.set_color("font_outline_color", "Button", WOOD_SHADOW)
	t.set_constant("outline_size", "Button", 3)
	t.set_color("icon_pressed_color", "Button", WOOD_TEXT_ACTIVE)
	t.set_color("icon_hover_pressed_color", "Button", WOOD_TEXT_ACTIVE)
	t.set_constant("icon_max_width", "Button", 24)
	t.set_constant("h_separation", "Button", 6)


static func _misc(t: Theme, regular: Font, bold: Font, italic: Font) -> void:
	# Разделитель — тонкая чернильная черта.
	var line := StyleBoxLine.new()
	line.color = INK_FAINT
	line.thickness = 1
	line.grow_begin = -2
	line.grow_end = -2
	t.set_stylebox("separator", "HSeparator", line)
	t.set_constant("separation", "HSeparator", 8)
	# Подсказка — маленький лист пергамента.
	var tip := _flat(PAPER_LIGHT, INK_SOFT, 1, 4, 8)
	tip.shadow_color = Color(0.08, 0.06, 0.1, 0.35)
	tip.shadow_size = 4
	tip.shadow_offset = Vector2(2, 3)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", INK)
	t.set_font_size("font_size", "TooltipLabel", SIZE_SMALL)
	# Полоса прокрутки летописи: тонкая, бегунок — дерево.
	var track := _flat(SCROLL_TRACK, Color(0, 0, 0, 0), 0, 3, 0)
	track.content_margin_left = 3
	track.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", track)
	t.set_stylebox("grabber", "VScrollBar", _flat(SCROLL_GRABBER, Color(0, 0, 0, 0), 0, 3, 0))
	t.set_stylebox("grabber_highlight", "VScrollBar", _flat(SCROLL_GRABBER_HOVER, Color(0, 0, 0, 0), 0, 3, 0))
	t.set_stylebox("grabber_pressed", "VScrollBar", _flat(SCROLL_GRABBER_HOVER, Color(0, 0, 0, 0), 0, 3, 0))
	# Летопись может быть RichTextLabel (даты выделяются тегами).
	t.set_color("default_color", "RichTextLabel", INK)
	t.set_font("normal_font", "RichTextLabel", regular)
	t.set_font("bold_font", "RichTextLabel", bold)
	t.set_font("italics_font", "RichTextLabel", italic)
	t.set_font_size("normal_font_size", "RichTextLabel", SIZE_SUBTITLE)
	t.set_font_size("bold_font_size", "RichTextLabel", SIZE_SUBTITLE)
	t.set_font_size("italics_font_size", "RichTextLabel", SIZE_SUBTITLE)


## Поля ввода (меню нового мира, #187): углублённое поле на пергаменте, чернильный текст, охристая рамка фокуса.
static func _inputs(t: Theme, semibold: Font) -> void:
	var field := _flat(PAPER_LIGHT, Color(0.55, 0.42, 0.25, 0.8), 1, 4, 6)
	field.content_margin_left = 10
	field.content_margin_right = 10
	var field_focus := _flat(PAPER_LIGHT, OCHRE, 2, 4, 6)
	field_focus.content_margin_left = 10
	field_focus.content_margin_right = 10
	t.set_stylebox("normal", "LineEdit", field)
	t.set_stylebox("focus", "LineEdit", field_focus)
	t.set_stylebox("read_only", "LineEdit", _flat(PAPER_INSET, INK_FAINT, 1, 4, 6))
	t.set_font("font", "LineEdit", semibold)
	t.set_font_size("font_size", "LineEdit", SIZE_BODY)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", INK_FAINT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(OCHRE, 0.35))
	# Выпадающий список — лист пергамента с подсветкой строки охрой.
	var popup := _flat(PAPER_LIGHT, INK_SOFT, 1, 4, 6)
	popup.shadow_color = Color(0.08, 0.06, 0.1, 0.35)
	popup.shadow_size = 4
	t.set_stylebox("panel", "PopupMenu", popup)
	t.set_stylebox("hover", "PopupMenu", _flat(Color(OCHRE, 0.3), Color(0, 0, 0, 0), 0, 3, 4))
	t.set_font("font", "PopupMenu", semibold)
	t.set_font_size("font_size", "PopupMenu", SIZE_BODY)
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)

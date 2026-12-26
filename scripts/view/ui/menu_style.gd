extends RefCounted
## Стиль главного меню (#226, docs/ui-style.md, вариант B «Атлас»): шрифты, тема «бумаги» для листов поверх
## мира (новый мир, сохранения, настройки, клавиши) и пункт меню простым текстом (TextItem).
## Цвета, размеры и отступы — константы макетов художника (menu_mockups.gd, #225): здесь они не повторяются.

const Mock = preload("res://scripts/view/ui/menu_mockups.gd")

## Размеры шрифтов листов-бумаги (px при масштабе 1): заголовок окна, текст, подписи.
const SHEET_TITLE := 34
const SHEET_TEXT := 19
const SHEET_CAPTION := 16
const SHEET_KEY := 13
const SHEET_MARGIN_X := 40  # поля листа (сетка 8 px)
const SHEET_MARGIN_Y := 32
const SHEET_SHADOW := 28


## Шрифт с нужной насыщенностью (ось wght) и разрядкой. Без кэша в статической переменной: шрифт,
## переживший дерево сцены до выхода из игры, мешает ей закрыться.
static func font(path: String, wght := 0, track := 0) -> Font:
	var fv := FontVariation.new()
	fv.base_font = load(path)
	if wght > 0:
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): wght}
	fv.spacing_glyph = track
	return fv


static func text_font() -> Font:
	return font(Mock.FONT_TEXT, Mock.WGHT_ITEM)


static func italic_font() -> Font:
	return font(Mock.FONT_ITALIC, 420)


static func caps_font(track := Mock.TRACK_CAPS) -> Font:
	return font(Mock.FONT_CAPS, 0, track)


## Надпись поверх живого мира: тёплые чернила и мягкая тень (без подложки).
static func world_label(text: String, f: Font, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Mock.TEXT_SHADOW_SMALL)
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("shadow_outline_size", Mock.SHADOW_SMALL_SIZE)
	return l


## Надпись на бумаге.
static func paper_label(text: String, f: Font, px: int, color := Mock.PAPER_INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	return l


## Лист бумаги: одна плоская панель без скруглений и рамок, с одной мягкой тенью.
static func paper_box() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Mock.PAPER
	sb.shadow_color = Color(0, 0, 0, 0.28)
	sb.shadow_size = SHEET_SHADOW
	sb.content_margin_left = SHEET_MARGIN_X
	sb.content_margin_right = SHEET_MARGIN_X
	sb.content_margin_top = SHEET_MARGIN_Y
	sb.content_margin_bottom = SHEET_MARGIN_Y
	return sb


## Волосяная линия снизу (поле ввода, наведение на кнопку на бумаге).
static func underline(color: Color, margin_x := 2.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_width_bottom = 1
	sb.border_color = color
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	return sb


static func _empty(margin_x := 2.0) -> StyleBoxEmpty:
	var sb := StyleBoxEmpty.new()
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	return sb


## Тема «бумаги» для окон меню (сохранения, настройки, клавиши): лист, чернила, кнопки текстом с линией
## под словом при наведении, поля одной линией. Чего нет в теме (значки переключателей, ползунок), берётся
## из темы игры выше по дереву.
static func paper_theme() -> Theme:
	var t := Theme.new()
	t.default_font = text_font()
	t.default_font_size = SHEET_TEXT
	t.set_stylebox("panel", "PanelContainer", paper_box())
	t.set_color("font_color", "Label", Mock.PAPER_INK)
	for v in [["CardTitle", font(Mock.FONT_TITLE, 500, 1), SHEET_TITLE, Mock.PAPER_INK]]:
		_label_variation(t, v[0], v[1], v[2], v[3])
	_label_variation(t, "Caption", italic_font(), SHEET_CAPTION, Mock.PAPER_INK_DIM)
	_label_variation(t, "FactKey", caps_font(Mock.TRACK_CAPS - 1), SHEET_KEY, Mock.PAPER_INK_DIM)
	for type in ["Button", "CheckButton", "OptionButton"]:
		t.set_color("font_color", type, Mock.PAPER_INK_DIM)
		t.set_color("font_hover_color", type, Mock.PAPER_INK)
		t.set_color("font_focus_color", type, Mock.PAPER_INK)
		t.set_color("font_pressed_color", type, Mock.PAPER_INK)
		t.set_color("font_hover_pressed_color", type, Mock.PAPER_INK)
		t.set_color("font_disabled_color", type, Color(Mock.PAPER_INK_DIM, 0.4))
		t.set_stylebox("disabled", type, _empty())
		t.set_constant("outline_size", type, 0)  # у темы игры буквы кнопок с обводкой — на бумаге она не нужна
	for type in ["Button", "CheckButton"]:
		t.set_stylebox("normal", type, _empty())
		t.set_stylebox("hover", type, underline(Mock.PAPER_ACCENT))
		t.set_stylebox("focus", type, underline(Mock.PAPER_ACCENT))
		t.set_stylebox("pressed", type, underline(Mock.PAPER_INK))
		t.set_stylebox("hover_pressed", type, underline(Mock.PAPER_INK))
	# выпадающий список — как поле: тонкая линия снизу, при наведении — латунь
	t.set_stylebox("normal", "OptionButton", underline(Color(Mock.PAPER_INK, 0.35)))
	t.set_stylebox("hover", "OptionButton", underline(Mock.PAPER_ACCENT))
	t.set_stylebox("focus", "OptionButton", underline(Mock.PAPER_ACCENT))
	t.set_stylebox("pressed", "OptionButton", underline(Mock.PAPER_INK))
	t.set_color("font_color", "OptionButton", Mock.PAPER_INK)
	t.set_color("font_color", "LineEdit", Mock.PAPER_INK)
	t.set_color("caret_color", "LineEdit", Mock.PAPER_ACCENT)
	t.set_color("selection_color", "LineEdit", Color(Mock.PAPER_ACCENT, 0.25))
	t.set_stylebox("normal", "LineEdit", underline(Color(Mock.PAPER_INK, 0.45)))
	t.set_stylebox("focus", "LineEdit", underline(Mock.PAPER_ACCENT))
	t.set_stylebox("read_only", "LineEdit", underline(Color(Mock.PAPER_INK, 0.2)))
	var rule := StyleBoxLine.new()
	rule.color = Mock.PAPER_RULE
	rule.thickness = 1
	t.set_stylebox("separator", "HSeparator", rule)
	t.set_constant("separation", "HSeparator", 9)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	return t


static func _label_variation(t: Theme, name: String, f: Font, px: int, color: Color) -> void:
	t.set_type_variation(name, "Label")
	t.set_font("font", name, f)
	t.set_font_size("font_size", name, px)
	t.set_color("font_color", name, color)


## Пункт меню простым текстом (docs/ui-style.md, «Состояния»): в покое — приглушённые чернила; наведение
## или фокус клавиатуры — полные чернила и тонкая линия латуни (слева от пункта в столбце меню или под словом
## на бумаге); нажатие — латунь темнее; выбранное (открытая страница, переключатель) — линия остаётся;
## неактивно — бледно, без линии. Это обычная кнопка: мышь, Tab, стрелки и Enter работают как у кнопок.
class TextItem:
	extends Button

	var line_left := true  # линия слева (столбец меню на мире) или под словом (бумага, строка)
	var on_paper := false
	var selected := false:
		set(v):
			selected = v
			queue_redraw()

	func _init(p_text: String, f: Font, px: int, p_line_left := true, p_paper := false) -> void:
		text = p_text
		line_left = p_line_left
		on_paper = p_paper
		flat = true
		alignment = HORIZONTAL_ALIGNMENT_LEFT
		focus_mode = Control.FOCUS_ALL
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		add_theme_font_override("font", f)
		add_theme_font_size_override("font_size", px)
		var dim: Color = Mock.PAPER_INK_DIM if on_paper else Mock.INK_DIM
		var ink: Color = Mock.PAPER_INK if on_paper else Mock.INK
		var off: Color = Color(Mock.PAPER_INK_DIM, 0.4) if on_paper else Mock.INK_OFF
		add_theme_color_override("font_color", dim)
		for state in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
			add_theme_color_override(state, ink)
		add_theme_color_override("font_disabled_color", off)
		add_theme_constant_override("outline_size", 0)
		var lead: float = Mock.HOVER_LINE + Mock.HOVER_LINE_GAP if line_left else 0.0
		for st in ["normal", "hover", "pressed", "focus", "disabled", "hover_pressed"]:
			var sb := StyleBoxEmpty.new()
			sb.content_margin_left = lead
			sb.content_margin_top = 0
			sb.content_margin_bottom = 2 if line_left else 6
			add_theme_stylebox_override(st, sb)

	func active() -> bool:
		return not disabled and (selected or is_hovered() or has_focus() or (toggle_mode and button_pressed))

	func _draw() -> void:
		if not active():
			return
		var accent: Color = Mock.PAPER_ACCENT if on_paper else Mock.ACCENT
		if is_pressed() and not toggle_mode:
			accent = Mock.PAPER_INK if on_paper else Mock.ACCENT_PRESSED
		var f := get_theme_font("font")
		var px := get_theme_font_size("font_size")
		if line_left:
			var y := size.y * 0.5 + 1.0
			draw_line(Vector2(0, y), Vector2(Mock.HOVER_LINE, y), accent, 1.0, true)
		else:
			var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
			var y2 := size.y - 3.0
			draw_line(Vector2(0, y2), Vector2(w, y2), accent, 1.0, true)

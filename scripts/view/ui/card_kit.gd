extends RefCounted
## Части карточек в стиле лаборатории интерфейса (ui_lab.gd, художник, #33): шапка с гербом и крестиком,
## строки «значок · ключ … значение», заголовки разделов, полосы долей, медальоны технологий, летопись.
## Только создаёт узлы интерфейса (Control); данные им даёт info_card.gd. Тема — observer_theme.tres
## (её ставит панель карточки, части её наследуют).

const ShareBar = preload("res://scripts/view/ui/share_bar.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")

const ICON_DIR := "res://assets/ui/icons/%s/%s.svg"
const STAT_ICON := 20.0
const TECH_ICON := 26.0
const ERA_ICON := 24.0
const EVENT_ICON := 20.0
const KEY_WIDTH := 96.0  # ширина колонки ключей в строках фактов
const SECTION_INK := Color("7a4a1c")  # значок заголовка раздела — бурыми чернилами
const CHRONICLE_MIN_H := 120.0  # летопись не ниже стольких пикселей (сведения выше прокручиваются)
const LINK_COLOR := Color("8b2e1f")  # ссылка (государство в карточке поселения) — киноварью, как даты летописи
const LINK_HOVER := Color("b8452a")
## Эпохи данных (data/tech/techs.json) → иконки художника (assets/ui/icons/era).
const ERA_ICONS := {"clan": "clan", "tribe": "tribe", "farmers": "first_farmers", "copper": "copper_age"}
## Технологии без своего медальона — ближайшая по смыслу иконка (группа/имя). Сейчас у всех технологий
## data/tech/techs.json медальоны есть (#161); запас — на случай, если файла нет.
const TECH_FALLBACK := {
	"fishing": "stat/river",
	"shelters": "stat/settlement",
	"hides": "tech/hunting",
	"herding": "stat/animals",
}
## Значок события летописи по виду (группа/имя); технология и эпоха — свои медальоны.
const EVENT_ICONS := {
	Chronicle.APPEARED: "stat/founded",
	Chronicle.SETTLED: "stat/settlement",
	Chronicle.SPLIT: "stat/settlement",
	Chronicle.ABANDONED: "stat/settlement",
	Chronicle.FAMINE: "stat/population",
	Chronicle.DROUGHT: "disaster/drought",
	Chronicle.COLD_WINTER: "disaster/cold_winter",
	Chronicle.EXCHANGE: "stat/culture",
	Chronicle.STATE_FOUNDED: "stat/founded",
	Chronicle.STATE_BROKE: "stat/founded",
	Chronicle.STATE_JOINED: "stat/settlement",
	Chronicle.STATE_LEFT: "stat/settlement",
	Chronicle.RULER_CHANGED: "stat/leader",
	Chronicle.STATE_RISE: "stat/capital",
	Chronicle.STATE_MERGED: "stat/capital",
	Chronicle.DECREE: "stat/religion",
}
const EVENT_DEFAULT := "stat/chronicle"


static func label(text: String, variation: String, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Иконка «группа/имя» (assets/ui/icons); нет такой — пустое место того же размера.
static func icon(path: String, px: float) -> TextureRect:
	var r := TextureRect.new()
	var file := ICON_DIR % Array(path.split("/"))
	if ResourceLoader.exists(file):
		r.texture = load(file)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r


static func tech_icon_path(id: String) -> String:
	if ResourceLoader.exists(ICON_DIR % ["tech", id]):
		return "tech/" + id
	return TECH_FALLBACK.get(id, "stat/founded")


static func era_icon_path(id: String) -> String:
	return "era/" + ERA_ICONS[id] if ERA_ICONS.has(id) else "stat/founded"


static func event_icon_path(e: Dictionary) -> String:
	match e.get("kind", ""):
		Chronicle.TECH:
			return tech_icon_path(e.get("tech", ""))
		Chronicle.STATE_ERA, Chronicle.ERA_FIRST:
			return era_icon_path(e.get("era", ""))
	return EVENT_ICONS.get(e.get("kind", ""), EVENT_DEFAULT)


## Шапка карточки: герб (или значок), название, подзаголовок, крестик. Возвращает [шапка, кнопка закрытия].
static func header(emblem: Control, title: String, subtitle: String) -> Array:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	head.add_child(emblem)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", -2)
	var t := label(title, "CardTitle")
	t.name = "Title"
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(t)
	var sub := label(subtitle, "CardSubtitle", true)
	sub.name = "Subtitle"
	names.add_child(sub)
	head.add_child(names)
	var close := Button.new()
	close.theme_type_variation = "IconButton"
	close.icon = load(ICON_DIR % ["control", "close"])
	close.tooltip_text = "Закрыть"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(32, 32)
	close.add_theme_constant_override("icon_max_width", 14)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(close)
	return [head, close]


## Строка «значок · ключ … значение». Значение переносится по словам.
static func fact(icon_path: String, key: String, value: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(icon("stat/" + icon_path if not icon_path.contains("/") else icon_path, STAT_ICON))
	var k := label(key, "FactKey")
	k.custom_minimum_size.x = KEY_WIDTH
	row.add_child(k)
	row.add_child(label(value, "FactValue", true))
	return row


## Строка «Эпоха» с медальоном эпохи.
static func fact_era(era_id: String, title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(icon("stat/founded", STAT_ICON))
	var k := label("Эпоха", "FactKey")
	k.custom_minimum_size.x = KEY_WIDTH
	row.add_child(k)
	row.add_child(icon(era_icon_path(era_id), ERA_ICON))
	row.add_child(label(title, "FactValue", true))
	return row


## Заголовок раздела: курсив бурыми чернилами и тонкая черта до края.
static func section(icon_name: String, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if icon_name != "":
		var ic := icon("stat/" + icon_name, 16)
		ic.modulate = SECTION_INK
		row.add_child(ic)
	row.add_child(label(text, "SectionHeader"))
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


## Полоса долей: list — [[имя, доля, цвет], …].
static func shares(list: Array) -> Control:
	var bar := ShareBar.new()
	bar.set_shares(list)
	return bar


## Технологии медальонами с названием в несколько колонок (have — освоенные id по порядку).
static func techs(have: Array, titles: Callable, columns := 2) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 0)
	for id in have:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 5)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(icon(tech_icon_path(id), TECH_ICON))
		cell.add_child(label(titles.call(id), "FactValue"))
		grid.add_child(cell)
	return grid


## Летопись: углублённое поле с прокруткой, свежие события сверху; дата киноварью, рядом значок события.
## Возвращает [поле, прокрутка].
static func chronicle(events: Array) -> Array:
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = CHRONICLE_MIN_H
	inset.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	if events.is_empty():
		list.add_child(label("Пока ничего не случилось.", "ChronicleText", true))
	for k in range(events.size() - 1, -1, -1):
		var e: Dictionary = events[k]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var ic := icon(event_icon_path(e), EVENT_ICON)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		col.add_child(label("Год %d" % e["year"], "ChronicleDate"))
		col.add_child(label(capitalized(Chronicle.what(e)), "ChronicleText", true))
		row.add_child(col)
		list.add_child(row)
	return [inset, scroll]


## Кнопка-ссылка (имя государства в карточке поселения): киноварь, подчёркнута при наведении.
static func link(text: String) -> LinkButton:
	var b := LinkButton.new()
	b.text = text
	b.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", LINK_COLOR)
	b.add_theme_color_override("font_hover_color", LINK_HOVER)
	b.add_theme_color_override("font_pressed_color", LINK_HOVER)
	b.add_theme_font_size_override("font_size", 15)
	return b


## Первая буква — заглавная (остальное как есть: имена собственные не трогаем).
static func capitalized(t: String) -> String:
	if t.is_empty():
		return t
	return t.substr(0, 1).to_upper() + t.substr(1)

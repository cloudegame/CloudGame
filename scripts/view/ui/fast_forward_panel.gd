extends PanelContainer
## Окно перемотки до эпохи (0.1.2, #191): выбор цели → ход перемотки (год, полоса, «Отмена») → сводка
## за перемотанный период по вкладкам (государства, народы и культуры, верования, технологии, экономика
## и обмен, природа и катаклизмы, население). У событий — кнопка «Показать на карте».
## Только интерфейс: считает мир FastForward (scripts/sim/fast_forward.gd), перемоткой управляет карта.

## Выбрана цель перемотки (id из FastForward.targets()).
signal target_chosen(id: String)
## Нажата «Отмена» во время перемотки.
signal cancel_pressed
## Нажата «Закрыть».
signal closed
## Нажата «Показать на карте» у события: клетка мира.
signal show_on_map(cell: Vector2i)

## Что показано: выбор цели, ход перемотки или сводка.
enum Mode { NONE, TARGETS, PROGRESS, SUMMARY }

const FastForward = preload("res://scripts/sim/fast_forward.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const CardKit = preload("res://scripts/view/ui/card_kit.gd")
const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")
const THEME := preload("res://assets/ui/observer_theme.tres")

const WIDTH := 660.0
const PAGE_HEIGHT := 250.0  # высота вкладки сводки (дальше — прокрутка)
const CHART_HEIGHT := 170.0
const TEXT_WIDTH := WIDTH - 8.0  # ширина переносимого текста: без неё перенос считается от нулевой ширины
const TARGETS_INFO := (
	"Мир будет считаться без отрисовки, пока один из родов или одно из государств не достигнет цели."
	+ " Потом — сводка за это время. Перемотку можно отменить."
)
const NO_EVENTS := "Событий этого рода за перемотанное время не было."

var mode := Mode.NONE
var box: VBoxContainer
var title_label: Label
var target_buttons := {}  # id цели → кнопка
var progress_label: Label
var progress_bar: ProgressBar
var cancel_button: Button
var close_button: Button
var tab_buttons := {}  # id вкладки → кнопка
var tab_pages := {}  # id вкладки → страница
var current_tab := ""
var map_buttons: Array[Button] = []  # кнопки «Показать на карте» (для тестов)


func _init() -> void:
	theme = THEME  # поверх карты окно не внутри HUD — тема своя
	mouse_filter = Control.MOUSE_FILTER_STOP
	box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)


## Выбор цели: кнопка на каждую цель; уже достигнутые в мире world — неактивны.
func show_targets(world) -> void:
	_clear("Перемотать до…")
	mode = Mode.TARGETS
	box.add_child(_wrapped(TARGETS_INFO, "Caption"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for t in FastForward.targets():
		var b := Button.new()
		b.text = t["title"]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		if not FastForward.reached(world, t["id"]).is_empty():
			b.disabled = true
			b.tooltip_text = "Уже есть в мире"
		else:
			b.tooltip_text = "Перемотать, пока кто-то не достигнет цели «%s»" % t["title"]
		b.pressed.connect(func() -> void: target_chosen.emit(t["id"]))
		grid.add_child(b)
		target_buttons[t["id"]] = b
	box.add_child(grid)
	_add_actions("Закрыть", func() -> void: closed.emit())


## Ход перемотки: год, сколько лет прошло, полоса до предела лет, «Отмена».
func show_progress(ff) -> void:
	if mode != Mode.PROGRESS:
		_clear("Перемотка до цели «%s»" % FastForward.target_title(ff.target))
		mode = Mode.PROGRESS
		progress_label = CardKit.label("", "FactValue")
		box.add_child(progress_label)
		progress_bar = ProgressBar.new()
		progress_bar.max_value = 1.0
		progress_bar.step = 0.0
		progress_bar.show_percentage = false
		progress_bar.custom_minimum_size = Vector2(0, 14)
		progress_bar.add_theme_stylebox_override("background", _bar_box(UiTheme.PAPER_INSET))
		progress_bar.add_theme_stylebox_override("fill", _bar_box(UiTheme.OCHRE))
		box.add_child(progress_bar)
		var hint := "Мир считается без отрисовки. Больше %s перемотка не идёт." % FastForward.years_text(ff.max_years)
		box.add_child(_wrapped(hint, "Caption"))
		cancel_button = _add_actions("Отмена", func() -> void: cancel_pressed.emit())
	progress_label.text = "Год %d — прошло %s" % [ff.world.calendar.year(), FastForward.years_text(ff.years_passed())]
	progress_bar.value = ff.progress()


## Сводка за перемотанный период: итог, вкладки по направлениям.
func show_summary(ff) -> void:
	_clear("Сводка перемотки")
	mode = Mode.SUMMARY
	box.add_child(_wrapped(ff.result_text(), "FactValue"))
	box.add_child(_wrapped(ff.period_text(), "CardSubtitle"))
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	tabs.add_theme_constant_override("v_separation", 6)
	box.add_child(tabs)
	var group := ButtonGroup.new()
	var pages := PanelContainer.new()
	pages.theme_type_variation = "InsetPanel"
	box.add_child(pages)
	var first := ""
	for tab in ff.summary():
		var b := Button.new()
		b.text = tab["title"]
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(select_tab.bind(tab["id"]))
		tabs.add_child(b)
		tab_buttons[tab["id"]] = b
		var page := _page(tab)
		page.visible = false
		pages.add_child(page)
		tab_pages[tab["id"]] = page
		if first == "":
			first = tab["id"]
	select_tab(first)
	_add_actions("Закрыть", func() -> void: closed.emit())


## Открыть вкладку сводки id.
func select_tab(id: String) -> void:
	if not tab_pages.has(id):
		return
	current_tab = id
	for k in tab_pages:
		tab_pages[k].visible = k == id
		tab_buttons[k].set_pressed_no_signal(k == id)


func _clear(title: String) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	target_buttons.clear()
	tab_buttons.clear()
	tab_pages.clear()
	map_buttons.clear()
	current_tab = ""
	title_label = CardKit.label(title, "CardTitle")
	box.add_child(title_label)
	box.add_child(HSeparator.new())
	reset_size()


func _add_actions(text: String, action: Callable) -> Button:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	row.add_child(b)
	box.add_child(row)
	close_button = b
	return b


## Страница вкладки: факты (ключ — значение), график населения, события с «Показать на карте».
func _page(tab: Dictionary) -> Control:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, PAGE_HEIGHT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	for f in tab["facts"]:
		grid.add_child(CardKit.label(f[0], "FactKey"))
		grid.add_child(CardKit.label(f[1], "FactValue"))
	col.add_child(grid)
	if tab.has("series"):
		var chart := PopulationChart.new()
		chart.series = tab["series"]
		chart.custom_minimum_size = Vector2(0, CHART_HEIGHT)
		col.add_child(chart)
		return scroll
	col.add_child(HSeparator.new())
	var events: Array = tab["events"]
	if events.is_empty():
		col.add_child(CardKit.label(NO_EVENTS, "ChronicleText", true))
	for k in range(events.size() - 1, -1, -1):  # свежие сверху, как в летописи карточек
		col.add_child(_event_row(events[k]))
	return scroll


func _event_row(e: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var ic := CardKit.icon(CardKit.event_icon_path(e), CardKit.EVENT_ICON)
	ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(ic)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", -2)
	text.add_child(CardKit.label("Год %d" % e["year"], "ChronicleDate"))
	text.add_child(CardKit.label(CardKit.capitalized(Chronicle.what(e)), "ChronicleText", true))
	row.add_child(text)
	var b := Button.new()
	b.text = "Показать на карте"
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func() -> void: show_on_map.emit(Vector2i(int(e["x"]), int(e["y"]))))
	row.add_child(b)
	map_buttons.append(b)
	return row


static func _wrapped(text: String, variation: String) -> Label:
	var l := CardKit.label(text, variation, true)
	l.custom_minimum_size.x = TEXT_WIDTH
	return l


static func _bar_box(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(4)
	return s


## График населения за перемотанный период: линия чернилами по годам, подписи краёв осей.
class PopulationChart:
	extends Control

	const PAD_LEFT := 52.0
	const PAD_BOTTOM := 20.0
	const PAD_TOP := 8.0
	const PAD_RIGHT := 10.0
	const FONT_SIZE := 12

	var series: Array = []  # [[год, население]]

	func _draw() -> void:
		var font := get_theme_default_font()
		var area := Rect2(Vector2(PAD_LEFT, PAD_TOP), size - Vector2(PAD_LEFT + PAD_RIGHT, PAD_TOP + PAD_BOTTOM))
		draw_line(area.position + Vector2(0, area.size.y), area.end, UiTheme.INK_SOFT, 1.0)
		draw_line(area.position, area.position + Vector2(0, area.size.y), UiTheme.INK_SOFT, 1.0)
		if series.is_empty() or area.size.x <= 0.0 or area.size.y <= 0.0:
			return
		var y0: int = series[0][0]
		var y1: int = series[-1][0]
		var top := 1
		for p in series:
			top = maxi(top, int(p[1]))
		var pts := PackedVector2Array()
		for p in series:
			var fx := 0.0 if y1 == y0 else float(p[0] - y0) / float(y1 - y0)
			var fy := float(p[1]) / float(top)
			pts.append(area.position + Vector2(fx * area.size.x, (1.0 - fy) * area.size.y))
		if pts.size() == 1:
			pts.append(pts[0] + Vector2(area.size.x, 0))
		draw_polyline(pts, UiTheme.ACCENT, 2.0, true)
		var ink := UiTheme.INK_SOFT
		draw_string(font, Vector2(2, PAD_TOP + FONT_SIZE), str(top), HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
		draw_string(font, Vector2(2, area.end.y), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
		var base := area.end.y + FONT_SIZE + 4
		draw_string(font, Vector2(area.position.x, base), "год %d" % y0, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
		var right := "год %d" % y1
		var w := font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		draw_string(font, Vector2(area.end.x - w, base), right, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)

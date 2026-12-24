extends PanelContainer
## Окно графиков истории (#192): население мира и самых больших государств, число государств,
## голод и катаклизмы, эпохи по времени. Данные — годовые снимки мира (History) через HistorySeries.
## Открывается клавишей G или кнопкой-значком на панели игры. Пока окно открыто, графики дополняются
## каждый новый год. Наведи мышь на график — год и значения.
## Вкладка «Население» станет вкладкой сводки перемотки (#191), когда та появится.

signal closed

enum Tab { POPULATION, STATES, FAMINE, ERAS }

const THEME := preload("res://assets/ui/observer_theme.tres")
const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")
const HistorySeries = preload("res://scripts/sim/history_series.gd")
const MapLab = preload("res://scripts/view/map_lab.gd")

const TAB_TITLES := ["Население", "Государства", "Голод и катаклизмы", "Эпохи"]
## Для кадра (--overlay=charts_<имя>): имя вкладки → номер.
const TAB_NAMES := {"population": Tab.POPULATION, "states": Tab.STATES, "famine": Tab.FAMINE, "eras": Tab.ERAS}

const PLOT_SIZE := Vector2(720, 330)
const MARGIN_LEFT := 58.0  # место под подписи оси значений
const MARGIN_RIGHT := 14.0
const MARGIN_TOP := 12.0
const MARGIN_BOTTOM := 30.0  # место под годы
const GRID_LINES := 4  # линий сетки по высоте (кроме нуля)
const YEAR_TICKS := 6  # подписей лет по ширине, примерно
const LINE_WORLD := 3.0
const LINE_STATE := 2.0
const EVENT_MARK := 3.0  # радиус точки засухи / холодной зимы
const EVENT_ROW := 9.0  # расстояние между рядами точек катаклизмов сверху графика
const FONT_SIZE := UiTheme.SIZE_SMALL
const HOVER_BOX_PAD := 6.0

## Цвета (чернила на пергаменте, как карточки).
const WORLD_COLOR := UiTheme.INK
const GRID_COLOR := Color(0.231, 0.165, 0.102, 0.18)
const AXIS_COLOR := Color(0.231, 0.165, 0.102, 0.55)
const FAMINE_COLOR := UiTheme.ACCENT
const DROUGHT_COLOR := Color("c08a2a")
const COLD_COLOR := Color("4a6f9a")
const COUNT_COLOR := UiTheme.HEADER
const HOVER_COLOR := Color(0.231, 0.165, 0.102, 0.45)
const HOVER_BOX := Color(0.957, 0.91, 0.784, 0.94)
## Эпохи по порядку Tech.eras(): родовая община, племя, первые земледельцы, медный век; дальше — по кругу.
const ERA_COLORS := [Color("c9b48a"), Color("8f9e5e"), Color("c79a3a"), Color("b0603a"), Color("7a5a8a")]

var history  # History мира (snapshots) или null
var series := {}
var tab := Tab.POPULATION
var tab_bar: TabBar
var plot: Control
var legend: HFlowContainer
var note: Label
var close_button: Button
var _count := -1  # сколько снимков было при последнем пересчёте
var _last_year := -1
var _hover := -1  # номер снимка под мышью или -1


func _init(p_history = null) -> void:
	history = p_history
	theme = THEME  # окно поверх карты, не внутри HUD — тема своя
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.theme_type_variation = "CardTitle"
	title.text = "Графики истории"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	close_button = Button.new()
	close_button.text = "Закрыть"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.pressed.connect(func() -> void: closed.emit())
	head.add_child(close_button)
	tab_bar = TabBar.new()
	for t in TAB_TITLES:
		tab_bar.add_tab(t)
	tab_bar.focus_mode = Control.FOCUS_NONE
	tab_bar.tab_changed.connect(select_tab)
	box.add_child(tab_bar)
	plot = Control.new()
	plot.custom_minimum_size = PLOT_SIZE
	plot.mouse_filter = Control.MOUSE_FILTER_STOP
	plot.draw.connect(_draw_plot)
	plot.gui_input.connect(_on_plot_input)
	plot.mouse_exited.connect(func() -> void: _set_hover(-1))
	box.add_child(plot)
	legend = HFlowContainer.new()
	legend.add_theme_constant_override("h_separation", 16)
	box.add_child(legend)
	note = Label.new()
	note.theme_type_variation = "Caption"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = PLOT_SIZE.x
	box.add_child(note)


## Открыть вкладку t (Tab).
func select_tab(t: int) -> void:
	tab = clampi(t, 0, TAB_TITLES.size() - 1)
	if tab_bar.current_tab != tab:
		tab_bar.set_current_tab(tab)
	_hover = -1
	_rebuild_legend()
	plot.queue_redraw()


## Пересчитать ряды из снимков истории.
func refresh() -> void:
	var snaps: Array = history.snapshots if history != null else []
	series = HistorySeries.build(snaps)
	_count = snaps.size()
	_last_year = int(snaps[-1]["year"]) if not snaps.is_empty() else -1
	_hover = -1
	_rebuild_legend()
	plot.queue_redraw()


func _process(_delta: float) -> void:
	if not visible or history == null:
		return
	var snaps: Array = history.snapshots
	var last := int(snaps[-1]["year"]) if not snaps.is_empty() else -1
	if snaps.size() != _count or last != _last_year:
		refresh()


## Число снимков в рядах.
func points() -> int:
	return series.get("years", PackedInt32Array()).size()


# --------------------------------------------------------------- подписи под графиком


func _rebuild_legend() -> void:
	for ch in legend.get_children():
		legend.remove_child(ch)
		ch.queue_free()
	match tab:
		Tab.POPULATION:
			_legend_item(WORLD_COLOR, "весь мир")
			for s in series.get("states", []):
				_legend_item(_state_color(s), s["name"])
			note.text = "Людей во всём мире и в самых населённых государствах (по их наибольшей численности)."
		Tab.STATES:
			_legend_item(COUNT_COLOR, "государств и союзов племён")
			note.text = "Сколько государств живёт в мире в каждый год."
		Tab.FAMINE:
			_legend_item(FAMINE_COLOR, "умерло от голода за год")
			_legend_item(DROUGHT_COLOR, "засуха")
			_legend_item(COLD_COLOR, "холодная зима")
			note.text = "Столбцы — умершие от голода; точки сверху — катаклизмы года (по одной на каждую область)."
		Tab.ERAS:
			for e in series.get("eras", []):
				_legend_item(_era_color(e), e["title"])
			note.text = "Какая доля людей живёт в каждой эпохе."
	if points() < 2:
		note.text = "История только начинается: графики появятся через год."


func _legend_item(color: Color, text: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var swatch := ColorRect.new()
	swatch.color = color
	swatch.custom_minimum_size = Vector2(14, 14)
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var l := Label.new()
	l.theme_type_variation = "Caption"
	l.text = text
	row.add_child(l)
	legend.add_child(row)


static func _state_color(s: Dictionary) -> Color:
	return MapLab.STATE_COLORS[int(s["color"]) % MapLab.STATE_COLORS.size()]


func _era_color(e: Dictionary) -> Color:
	var k: int = series["eras"].find(e)
	return ERA_COLORS[maxi(k, 0) % ERA_COLORS.size()]


# --------------------------------------------------------------- рисование


## Прямоугольник области графика (без подписей осей).
func _area() -> Rect2:
	var s := plot.size
	return Rect2(
		Vector2(MARGIN_LEFT, MARGIN_TOP), Vector2(s.x - MARGIN_LEFT - MARGIN_RIGHT, s.y - MARGIN_TOP - MARGIN_BOTTOM)
	)


func _draw_plot() -> void:
	var area := _area()
	var font := plot.get_theme_font("font", "Label")
	if points() < 2:
		return
	var top := 1.0
	match tab:
		Tab.POPULATION:
			top = nice_max(_max_of(series["population"]))
		Tab.STATES:
			top = nice_max(maxf(_max_of(series["states_count"]), 1.0))
		Tab.FAMINE:
			top = nice_max(maxf(_max_of(series["starved"]), 1.0))
	_draw_grid(area, top, font, tab == Tab.ERAS)
	match tab:
		Tab.POPULATION:
			for s in series["states"]:
				_draw_line(area, s["population"], top, _state_color(s), LINE_STATE)
			_draw_line(area, series["population"], top, WORLD_COLOR, LINE_WORLD)
		Tab.STATES:
			_draw_steps(area, series["states_count"], top, COUNT_COLOR)
		Tab.FAMINE:
			_draw_bars(area, series["starved"], top, FAMINE_COLOR)
			_draw_events(area, series["droughts"], 0, DROUGHT_COLOR)
			_draw_events(area, series["cold"], 1, COLD_COLOR)
		Tab.ERAS:
			_draw_eras(area)
	_draw_hover(area, font, top)


## Сетка, подписи значений слева и лет снизу. share — ось в процентах (0…100%).
func _draw_grid(area: Rect2, top: float, font: Font, share: bool) -> void:
	for i in GRID_LINES + 1:
		var v := top * i / GRID_LINES
		var y := area.end.y - area.size.y * i / GRID_LINES
		plot.draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), GRID_COLOR if i > 0 else AXIS_COLOR, 1.0)
		var text := "%d%%" % roundi(100.0 * i / GRID_LINES) if share else _short_number(v)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		plot.draw_string(
			font, Vector2(area.position.x - w - 6.0, y + FONT_SIZE * 0.35), text, 0, -1, FONT_SIZE, UiTheme.INK_SOFT
		)
	var years: PackedInt32Array = series["years"]
	var y0 := years[0]
	var y1 := years[-1]
	var step := nice_step(float(y1 - y0) / YEAR_TICKS)
	var first := int(ceil(float(y0) / step) * step)
	var yr := first
	while yr <= y1:
		var x := _x_of_year(area, yr)
		plot.draw_line(Vector2(x, area.end.y), Vector2(x, area.end.y + 4.0), AXIS_COLOR, 1.0)
		var text := str(yr)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		plot.draw_string(
			font, Vector2(x - w * 0.5, area.end.y + 6.0 + FONT_SIZE), text, 0, -1, FONT_SIZE, UiTheme.INK_SOFT
		)
		yr += int(step)


func _x_of_year(area: Rect2, year: int) -> float:
	var years: PackedInt32Array = series["years"]
	var span := maxf(float(years[-1] - years[0]), 1.0)
	return area.position.x + area.size.x * (year - years[0]) / span


func _point(area: Rect2, k: int, v: float, top: float) -> Vector2:
	return Vector2(_x_of_year(area, series["years"][k]), area.end.y - area.size.y * clampf(v / top, 0.0, 1.0))


func _draw_line(area: Rect2, values: PackedFloat32Array, top: float, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for k in values.size():
		pts.append(_point(area, k, values[k], top))
	plot.draw_polyline(pts, color, width, true)


## Ступеньки: число меняется скачком в начале года.
func _draw_steps(area: Rect2, values: PackedFloat32Array, top: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for k in values.size():
		var p := _point(area, k, values[k], top)
		if k > 0:
			pts.append(Vector2(p.x, pts[-1].y))
		pts.append(p)
	plot.draw_polyline(pts, color, LINE_WORLD, true)


func _draw_bars(area: Rect2, values: PackedFloat32Array, top: float, color: Color) -> void:
	var w := maxf(area.size.x / values.size() - 1.0, 1.0)
	for k in values.size():
		if values[k] <= 0.0:
			continue
		var p := _point(area, k, values[k], top)
		plot.draw_rect(Rect2(p.x - w * 0.5, p.y, w, area.end.y - p.y), color)


## Катаклизмы года — точки в ряду row сверху графика (несколько в один год — точка крупнее).
func _draw_events(area: Rect2, values: PackedFloat32Array, row: int, color: Color) -> void:
	var y := area.position.y + EVENT_MARK + row * EVENT_ROW
	for k in values.size():
		if values[k] > 0.0:
			var r := EVENT_MARK * minf(1.0 + 0.25 * (values[k] - 1.0), 2.0)
			plot.draw_circle(Vector2(_x_of_year(area, series["years"][k]), y), r, color)


## Доли эпох — слоями снизу вверх (ранняя эпоха внизу).
func _draw_eras(area: Rect2) -> void:
	var n := points()
	var below := PackedFloat32Array()
	below.resize(n)
	for e in series["eras"]:
		var share: PackedFloat32Array = e["share"]
		var color := _era_color(e)
		for k in n - 1:
			if share[k] <= 0.0 and share[k + 1] <= 0.0:
				continue
			var a0 := _point(area, k, below[k], 1.0)
			var b0 := _point(area, k + 1, below[k + 1], 1.0)
			var b1 := _point(area, k + 1, below[k + 1] + share[k + 1], 1.0)
			var a1 := _point(area, k, below[k] + share[k], 1.0)
			plot.draw_primitive(
				PackedVector2Array([a0, b0, b1, a1]), PackedColorArray([color, color, color, color]), []
			)
		for k in n:
			below[k] += share[k]


## Год под мышью: вертикальная черта и значения.
func _draw_hover(area: Rect2, font: Font, top: float) -> void:
	if _hover < 0 or _hover >= points():
		return
	var x := _x_of_year(area, series["years"][_hover])
	plot.draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), HOVER_COLOR, 1.0)
	var lines := PackedStringArray(["год %d" % series["years"][_hover]])
	match tab:
		Tab.POPULATION:
			lines.append("весь мир: %d" % roundi(series["population"][_hover]))
			for s in series["states"]:
				if s["population"][_hover] > 0.0:
					lines.append("%s: %d" % [s["name"], roundi(s["population"][_hover])])
		Tab.STATES:
			lines.append("государств: %d" % roundi(series["states_count"][_hover]))
		Tab.FAMINE:
			lines.append("умерло от голода: %d" % roundi(series["starved"][_hover]))
			if series["droughts"][_hover] > 0.0:
				lines.append("засух: %d" % roundi(series["droughts"][_hover]))
			if series["cold"][_hover] > 0.0:
				lines.append("холодных зим: %d" % roundi(series["cold"][_hover]))
		Tab.ERAS:
			for e in series["eras"]:
				if e["share"][_hover] > 0.0:
					lines.append("%s: %d%%" % [e["title"], roundi(100.0 * e["share"][_hover])])
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x)
	var h := lines.size() * (FONT_SIZE + 3.0) + HOVER_BOX_PAD * 2.0
	var box := Rect2(x + 8.0, area.position.y + 4.0, w + HOVER_BOX_PAD * 2.0, h)
	if box.end.x > area.end.x:
		box.position.x = x - 8.0 - box.size.x
	plot.draw_rect(box, HOVER_BOX)
	plot.draw_rect(box, AXIS_COLOR, false, 1.0)
	for i in lines.size():
		var y := box.position.y + HOVER_BOX_PAD + FONT_SIZE + i * (FONT_SIZE + 3.0)
		plot.draw_string(font, Vector2(box.position.x + HOVER_BOX_PAD, y), lines[i], 0, -1, FONT_SIZE, UiTheme.INK)
	if tab == Tab.POPULATION:
		plot.draw_circle(_point(area, _hover, series["population"][_hover], top), 3.5, WORLD_COLOR)


func _on_plot_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		hover_at(event.position.x)


## Мышь над точкой x графика: ближайший год.
func hover_at(x: float) -> void:
	var n := points()
	if n < 2:
		_set_hover(-1)
		return
	var area := _area()
	var years: PackedInt32Array = series["years"]
	var year := years[0] + (x - area.position.x) / area.size.x * (years[-1] - years[0])
	var best := 0
	for k in n:
		if absf(years[k] - year) < absf(years[best] - year):
			best = k
	_set_hover(best)


## Подсказка года на доле f (0…1) длины истории (для кадра: до первого кадра размеров графика ещё нет).
func hover_fraction(f: float) -> void:
	_set_hover(roundi(clampf(f, 0.0, 1.0) * (points() - 1)) if points() >= 2 else -1)


func _set_hover(k: int) -> void:
	if k != _hover:
		_hover = k
		plot.queue_redraw()


static func _max_of(values: PackedFloat32Array) -> float:
	var m := 0.0
	for v in values:
		m = maxf(m, v)
	return m


## Верх оси: ближайшее сверху «круглое» число (1, 2, 2.5, 5 × 10^k).
static func nice_max(v: float) -> float:
	if v <= 0.0:
		return 1.0
	var p := pow(10.0, floor(log(v) / log(10.0)))
	for m in [1.0, 2.0, 2.5, 5.0, 10.0]:
		if v <= m * p + 0.0001:
			return m * p
	return 10.0 * p


## Шаг подписей лет: круглое число не меньше want (1, 2, 5 × 10^k).
static func nice_step(want: float) -> float:
	if want <= 1.0:
		return 1.0
	var p := pow(10.0, floor(log(want) / log(10.0)))
	for m in [1.0, 2.0, 5.0, 10.0]:
		if want <= m * p:
			return m * p
	return 10.0 * p


## 1234 → «1,2 тыс.», 950 → «950».
static func _short_number(v: float) -> String:
	if v >= 10000.0:
		return "%d тыс." % roundi(v / 1000.0)
	if v >= 1000.0:
		return ("%.1f" % (v / 1000.0)).trim_suffix(".0").replace(".", ",") + " тыс."
	return str(roundi(v))

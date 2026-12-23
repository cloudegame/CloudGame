extends PanelContainer
## Легенда карты (этап I1, #150) на пергаменте справа: что значат цвета и значки природной или политической карты.
## Природная: цвета природных зон, вода, значки общин (стоянка, поселение, голод), кочевье, засуха и холодная зима.
## Политическая: земли государства и граница, ничьи земли, столицы (частокол, ставка вождя), поселения по размеру.
## Значки рисуются теми же функциями, что и на карте (PeopleLayer.draw_icon, MapMarks художника).
## Только отображение; кнопка «Легенда» и клавиша L (world_hud.gd).

const UI_THEME := preload("res://assets/ui/observer_theme.tres")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const MapLab = preload("res://scripts/view/map_lab.gd")
const CardKit = preload("res://scripts/view/ui/card_kit.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")

const WIDTH := 300.0
const SWATCH := Vector2(30, 22)  # место под образец слева от подписи
const ICON_SCALE := 0.8  # значок общины в легенде чуть мельче, чем на карте
const SWATCH_EDGE := Color("3b2a1a")
## Природные зоны: [название, цвет] — основные цвета world_map.gdshader (biome_base).
const BIOMES := [
	["луг", Color("93b062")],
	["лес", Color("6a944c")],
	["тайга", Color("527650")],
	["степь", Color("c6b673")],
	["пустыня", Color("e2c98c")],
	["тундра", Color("a9aa86")],
	["болото", Color("768c64")],
	["горы", Color("a39784")],
	["снега", Color("eef1f2")],
	["джунгли", Color("3f7a3c")],
	["саванна", Color("cfab58")],
	["солончак", Color("e2d8c4")],
]
const WATER := Color("5f8fb5")
const RIVER := Color("3f6f9a")
const PEOPLE_COLOR := Color("2f5d8a")  # кольцо народа на образце значка
const TRAIL := Color(1.0, 0.96, 0.84, 0.95)
const TRAIL_BACK := Color("6a944c")  # пунктир кочевья — на зелёном, как на карте
const DROUGHT := Color(0.7, 0.4, 0.08, 0.9)
const COLD := Color(0.45, 0.7, 0.95, 0.9)
const NO_LAND := Color("e9dfc4")  # ничьи земли: бумага карты без заливки
const POLITICAL_FILL := 0.28  # заливка земель в образце (на карте кайма ярче, внутри бледнее)
const SETTLEMENT_NAMES := ["стоянка, хутор", "деревня", "село", "город"]

var political := false
var _box: VBoxContainer


func _init() -> void:
	theme = UI_THEME
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size.x = WIDTH
	_rebuild()


## Природная (false) или политическая (true) легенда.
func set_political(v: bool) -> void:
	if v == political and _box != null:
		return
	political = v
	_rebuild()


func _rebuild() -> void:
	if _box != null:
		remove_child(_box)
		_box.queue_free()
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	add_child(_box)
	_box.add_child(CardKit.label("Легенда", "SectionHeader"))
	if political:
		_build_political()
	else:
		_build_nature()
	reset_size()


func _build_nature() -> void:
	var grid := _grid()
	for b in BIOMES:
		grid.add_child(_item(_swatch_fill.bind(b[1]), b[0]))
	grid.add_child(_item(_swatch_fill.bind(WATER), "море, озеро"))
	grid.add_child(_item(_swatch_river, "река"))
	_box.add_child(grid)
	_box.add_child(HSeparator.new())
	var people := _grid()
	people.add_child(_item(_swatch_community.bind(false, false), "род на стоянке"))
	people.add_child(_item(_swatch_community.bind(true, false), "поселение"))
	people.add_child(_item(_swatch_community.bind(false, true), "голодает"))
	people.add_child(_item(_swatch_trail, "кочевье"))
	people.add_child(_item(_swatch_ring.bind(DROUGHT), "засуха"))
	people.add_child(_item(_swatch_ring.bind(COLD), "холодная зима"))
	_box.add_child(people)
	_box.add_child(CardKit.label("Число под значком — люди рода.", "Caption", true))


func _build_political() -> void:
	var grid := _grid()
	grid.add_child(_item(_swatch_land.bind(MapLab.STATE_COLORS[0]), "земли государства"))
	grid.add_child(_item(_swatch_land.bind(MapLab.STATE_COLORS[1]), "у каждого свой цвет"))
	grid.add_child(_item(_swatch_fill.bind(NO_LAND), "ничьи земли"))
	grid.add_child(_item(_swatch_border, "граница"))
	grid.add_child(_item(_swatch_capital.bind(MapMarks.Capital.STATE), "столица государства"))
	grid.add_child(_item(_swatch_capital.bind(MapMarks.Capital.CHIEFDOM), "ставка вождя"))
	for tier in SETTLEMENT_NAMES.size():
		grid.add_child(_item(_swatch_settlement.bind(tier), SETTLEMENT_NAMES[tier]))
	_box.add_child(grid)
	_box.add_child(CardKit.label("Клик по землям — карточка государства.", "Caption", true))


func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 1)
	return g


## Строка легенды: образец (рисует draw_fn(холст, размер)) и подпись.
func _item(draw_fn: Callable, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sw := Control.new()
	sw.custom_minimum_size = SWATCH
	sw.draw.connect(func(): draw_fn.call(sw, SWATCH))
	row.add_child(sw)
	var l := CardKit.label(text, "FactKey")
	l.add_theme_font_size_override("font_size", 13)
	row.add_child(l)
	return row


## --------------------------------------------------------------- образцы (холст c, размер s)


func _swatch_fill(c: Control, s: Vector2, color: Color) -> void:
	var r := Rect2(Vector2(2, 3), s - Vector2(4, 6))
	c.draw_rect(r, color)
	c.draw_rect(r, SWATCH_EDGE, false, 1.0)


func _swatch_river(c: Control, s: Vector2) -> void:
	var pts := PackedVector2Array()
	for k in 9:
		var x := 2.0 + (s.x - 4.0) * k / 8.0
		pts.append(Vector2(x, s.y * 0.5 + sin(k * 0.9) * 3.0))
	c.draw_polyline(pts, RIVER, 2.5, true)


func _swatch_community(c: Control, s: Vector2, settled: bool, hungry: bool) -> void:
	c.draw_set_transform(s * 0.5, 0.0, Vector2(ICON_SCALE, ICON_SCALE))
	PeopleLayer.draw_icon(c, PEOPLE_COLOR, settled, hungry, false, 1.0)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _swatch_trail(c: Control, s: Vector2) -> void:
	c.draw_rect(Rect2(Vector2(1, 3), s - Vector2(2, 6)), TRAIL_BACK)
	var y := s.y * 0.5
	var x := 3.0
	while x < s.x - 4.0:
		c.draw_line(Vector2(x, y), Vector2(minf(x + 4.0, s.x - 3.0), y), TRAIL, 2.0)
		x += 7.0
	c.draw_circle(Vector2(3, y), 2.0, TRAIL)


func _swatch_ring(c: Control, s: Vector2, color: Color) -> void:
	c.draw_circle(s * 0.5, s.y * 0.42, Color(color, 0.25))
	c.draw_arc(s * 0.5, s.y * 0.42, 0.0, TAU, 24, color, 2.0, true)


func _swatch_land(c: Control, s: Vector2, color: Color) -> void:
	var r := Rect2(Vector2(2, 3), s - Vector2(4, 6))
	c.draw_rect(r, NO_LAND)
	c.draw_rect(r, Color(color, POLITICAL_FILL))
	c.draw_rect(r.grow(-1.5), Color(color, 0.7), false, 3.0)
	c.draw_rect(r, color.darkened(0.3), false, 1.2)


func _swatch_border(c: Control, s: Vector2) -> void:
	var r := Rect2(Vector2(2, 3), s - Vector2(4, 6))
	c.draw_rect(Rect2(r.position, Vector2(r.size.x * 0.5, r.size.y)), Color(MapLab.STATE_COLORS[0], 0.35))
	c.draw_rect(
		Rect2(r.position + Vector2(r.size.x * 0.5, 0), r.size * Vector2(0.5, 1)), Color(MapLab.STATE_COLORS[1], 0.35)
	)
	var mid := r.position.x + r.size.x * 0.5
	c.draw_line(Vector2(mid, r.position.y), Vector2(mid, r.end.y), MapMarks.COLOR_INK, 1.6)


func _swatch_capital(c: Control, s: Vector2, kind: int) -> void:
	c.draw_set_transform(s * 0.5, 0.0, Vector2.ONE)
	MapMarks.draw_capital(c, MapLab.STATE_COLORS[0], kind)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _swatch_settlement(c: Control, s: Vector2, tier: int) -> void:
	c.draw_set_transform(s * 0.5, 0.0, Vector2.ONE)
	MapMarks.draw_settlement(c, tier)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

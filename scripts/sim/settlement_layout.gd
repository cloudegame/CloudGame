extends RefCounted
## Планировка поселения (#13) — данные для близкого масштаба: избы вдоль улиц, тропинки, рабочие места
## по профессиям (поля фермеров, места лесорубов у леса), загоны с животными, колодец, огороды и детали.
## Только данные, без узлов Godot: отображение их рисует, жители ходят по графу дорожек (route()).
## Детерминирована: вся случайность — через переданный rng (в прототипе это world.rng).
##
## Схема (поля с одной стороны, лес с другой; сторону выбирает seed):
##   поля с межами | избы вдоль главной улицы и задних улиц, рынок и площадь с колодцем | места лесорубов, лес
## Избы стоят на северной стороне своей улицы, дверью к ней; задние улицы соединены с главной
## поперечными проулками по краям. Загоны — за самой южной улицей, мостки — у воды (если она есть).

# --- Участки и улицы ---
const LOT_W := 72.0  # ширина участка избы вдоль улицы
const ROW_SPACING := 120.0  # между параллельными улицами
const HOUSE_SETBACK := 26.0  # основание избы выше оси своей улицы
const DOOR_DROP := 6.0  # дверь (здесь спит житель) ниже основания избы
const STREET_WIDTH := 16.0  # главная улица (мощёная)
const PATH_WIDTH := 9.0  # тропинки, проулки, межи
const STYLE_TRAIL := 0  # вид дорожки в шейдере path.gdshader
const STYLE_STREET := 1
const MARGIN := 24.0  # отступ от края карты
const ZONE_GAP := 24.0  # между крайним участком и полями / местами лесорубов
const MARKET_LOTS := 2  # рынок и площадь занимают два средних участка
const PLAZA_DEPTH := 46.0  # площадь к югу от главной улицы

# --- Рабочие места ---
const FIELD_SIZE := Vector2(64, 50)
const FIELD_COL := 88.0  # шаг столбцов полей (поле + межа)
const FIELD_ROW := 62.0  # шаг рядов полей
const FIELD_ROWS_PER_SIDE := 2  # рядов полей по каждую сторону дороги
const FARMERS_PER_FIELD := 2
const WOOD_SPOT_SIZE := Vector2(40, 30)
const WOOD_COL := 70.0
const WOOD_ROW := 46.0
const WOOD_ROWS_PER_SIDE := 2
const WOODCUTTERS_PER_SPOT := 2
const ROAD_CLEAR := 12.0  # от оси дороги до края поля / места лесоруба
const WOOD_PROPS := ["stump", "sawhorse", "logs"]

# --- Лес, загоны, вода ---
const FOREST_DEPTH := 150.0  # глубина леса за местами лесорубов
const TREES_PER_AREA := 1.0 / 1500.0  # деревьев на квадратный пиксель (при густоте биома 1)
const EDGE_TREES := 14  # отдельные деревья по краям деревни
const PEN_SECTIONS := Vector2i(3, 2)  # загон 3×2 секции жердей
const FENCE_STEP := 24.0  # шаг секции забора (см. assets/sprites/settlement/README.md)
const HOUSES_PER_PEN := 8
const MAX_PENS := 3
const PEN_ANIMALS := Vector2i(2, 4)
const PEN_INNER_MARGIN := Vector2(16, 18)  # отступ точки животного от жердей (слева/справа, сверху/снизу)
const WATER_DEPTH := 90.0  # полоса воды у южного края, если поселение у воды

# --- Детали ---
const GARDEN_CHANCE := 0.55
const WOODPILE_CHANCE := 0.45
const BARREL_CHANCE := 0.25
const BENCH_CHANCE := 0.25
const LILAC_CHANCE := 0.2
const FOWL_CHANCE := 0.35  # куры у избы
const FLOWER_CLUSTERS_PER_HOUSE := 1
const GRASS_PER_AREA := 1.0 / 2200.0
const SHRUBS_PER_AREA := 1.0 / 26000.0
const PLACE_TRIES := 8

# Размер спрайта на экране и точка привязки (от левого верхнего угла), пиксели мира.
# Те же числа, что в assets/sprites/settlement/README.md (там — пиксели SVG, в 3 раза больше).
const FOOTPRINT := {
	"house": [Vector2(40, 40), Vector2(20, 38)],
	"market": [Vector2(80, 60), Vector2(40, 54)],
	"well": [Vector2(24, 28), Vector2(12, 25)],
	"bench": [Vector2(20, 12), Vector2(10, 10)],
	"woodpile": [Vector2(28, 18), Vector2(14, 16)],
	"barrel": [Vector2(10, 12), Vector2(5, 11)],
	"cart": [Vector2(32, 20), Vector2(16, 18)],
	"haystack": [Vector2(24, 24), Vector2(12, 21)],
	"garden": [Vector2(50, 36), Vector2(25, 34)],
	"stump": [Vector2(14, 12), Vector2(7, 10)],
	"sawhorse": [Vector2(22, 16), Vector2(11, 14)],
	"logs": [Vector2(30, 16), Vector2(15, 14)],
	"shrub_lilac": [Vector2(24, 21), Vector2(12, 18)],
	"pier": [Vector2(22, 50), Vector2(11, 48)],
	"field": [Vector2(64, 50), Vector2(32, 48)],
}
const TREE_FOOT := Vector2(22, 14)  # место под кроной у основания ствола: сюда не ставим другое

# Что растёт и кто пасётся в разных биомах. Цвета травы — у отображения (docs/art-style.md).
const BIOMES := {
	"meadow":
	{
		"trees": ["birch", "oak", "pine"],
		"density": 1.0,
		"flowers": ["daisy", "buttercup", "cornflower", "poppy", "bluebell"],
		"animals": ["cow", "sheep", "pig"],
	},
	"forest":
	{
		"trees": ["oak", "birch", "fir"],
		"density": 1.3,
		"flowers": ["bluebell", "daisy"],
		"animals": ["cow", "pig", "sheep"],
	},
	"taiga":
	{
		"trees": ["fir", "pine", "fir", "birch"],
		"density": 1.5,
		"flowers": ["fireweed", "bluebell"],
		"animals": ["cow", "sheep"],
	},
	"steppe":
	{
		"trees": ["oak", "birch"],
		"density": 0.35,
		"flowers": ["poppy", "buttercup"],
		"animals": ["sheep", "sheep", "cow"],
	},
}

var size := Vector2(1280, 720)
var biome := "meadow"
var water_side := ""  # "" — воды нет, "south" — река вдоль южного края
var water_rect := Rect2()
var mirrored := false  # поля справа, лес слева
var center := Vector2.ZERO  # перекрёсток у рынка
var market_spot := Vector2.ZERO  # где стоят торгующие (на главной улице у прилавка)
var farm_center := Vector2.ZERO
var forest_center := Vector2.ZERO

## Избы: {base — основание (точка привязки спрайта), door — у двери, rect}.
var houses: Array = []
## Рынок: {pos — основание прилавка, rect}; площадь — пятачок утоптанной земли.
var market := {}
var plaza := {}
## Рабочие места: {kind: "field"|"woodlot", profession: "farmer"|"woodcutter", pos, rect, spots, prop}.
var workplaces: Array = []
## Дорожки для отрисовки: {points: PackedVector2Array, width, style}.
var paths: Array = []
## Предметы (колодец, скамейки, огороды, поленницы, телега...): {kind, pos, rect, flip, flip_v}.
var objects: Array = []
## Загоны: {rect, nx, ny, gate, animals: [{kind, pos, flip, phase}]}.
var pens: Array = []
## Куры у изб: {kind, pos, flip, phase}.
var fowl: Array = []
## Трава, цветы, кусты (не мешают ходить): {kind, pos, tint, flip}. tint — номер цвета в палитре биома.
var plants: Array = []
## Деревья: {kind, pos, scale, flip}.
var trees: Array = []

## Граф дорожек: узлы и соседи (индексы). Рабочие места на поле — узлы без нарисованной тропы.
var nodes := PackedVector2Array()
var adjacency: Array = []
var edges: Array = []  # [i, j]

var _rng: RandomNumberGenerator
var _solids: Array[Rect2] = []
var _path_rects: Array[Rect2] = []
var _segments: Array = []  # [a, b] — всё, по чему можно ходить
var _node_index := {}
var _route_cache := {}
var _usable := Rect2()
var _cy := 0.0


func _init(rng: RandomNumberGenerator = null, params := {}) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
	_rng = rng
	size = params.get("size", size)
	biome = params.get("biome", "meadow")
	if not BIOMES.has(biome):
		biome = "meadow"
	water_side = params.get("water", "")
	var house_count: int = maxi(int(params.get("houses", 0)), 0)
	var farmers: int = maxi(int(params.get("farmers", 0)), 0)
	var woodcutters: int = maxi(int(params.get("woodcutters", 0)), 0)
	var usable_h := size.y
	if water_side == "south":
		usable_h -= WATER_DEPTH
		water_rect = Rect2(0, usable_h, size.x, WATER_DEPTH)
	_usable = Rect2(0, 0, size.x, usable_h)
	mirrored = _rng.randf() < 0.5
	_cy = roundf(usable_h * 0.5 + _rng.randf_range(-12.0, 12.0))
	_generate(house_count, ceili(farmers / float(FARMERS_PER_FIELD)), ceili(woodcutters / float(WOODCUTTERS_PER_SPOT)))
	_build_graph()


## Точки пути по дорожкам от точки from до точки to (последняя точка — сама to).
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	if nodes.is_empty():
		out.append(to)
		return out
	var s := nearest_node(from)
	var t := nearest_node(to)
	var key := s * 65536 + t
	if not _route_cache.has(key):
		_route_cache[key] = _shortest(s, t)
	for i in _route_cache[key]:
		out.append(nodes[i])
	if out.is_empty() or out[out.size() - 1] != to:
		out.append(to)
	return out


func nearest_node(p: Vector2) -> int:
	var best := -1
	var best_d := INF
	for i in nodes.size():
		var d := p.distance_squared_to(nodes[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Расстояние от точки до ближайшего ребра графа (для тестов: жители ходят по дорожкам).
func distance_to_graph(p: Vector2) -> float:
	var best := INF
	for e in edges:
		var q := Geometry2D.get_closest_point_to_segment(p, nodes[e[0]], nodes[e[1]])
		best = minf(best, p.distance_to(q))
	return best


## Рабочие места профессии (индексы в workplaces).
func workplaces_for(profession: String) -> Array:
	var out: Array = []
	for i in workplaces.size():
		if workplaces[i].profession == profession:
			out.append(i)
	return out


## Все занятые прямоугольники: избы, рынок, площадь, поля, места работы, загоны, предметы.
func solid_rects() -> Array[Rect2]:
	return _solids.duplicate()


## Строка с планировкой: тесты сравнивают её у двух планировок с одним seed.
func signature() -> String:
	var parts: PackedStringArray = []
	for h in houses:
		parts.append("h%s" % h.base)
	for w in workplaces:
		parts.append("w%s%s" % [w.kind, w.pos])
	for o in objects:
		parts.append("o%s%s" % [o.kind, o.pos])
	for p in pens:
		parts.append("p%s%d" % [p.rect, p.animals.size()])
	parts.append("n%d e%d t%d g%d" % [nodes.size(), edges.size(), trees.size(), plants.size()])
	return "|".join(parts)


# --- Генерация ---


func _generate(house_count: int, field_count: int, wood_count: int) -> void:
	var rows_f := 2 * FIELD_ROWS_PER_SIDE
	var rows_w := 2 * WOOD_ROWS_PER_SIDE
	var farm_cols := ceili(field_count / float(rows_f))
	var wood_cols := ceili(wood_count / float(rows_w))
	# Межа ближайшего к деревне столбца полей; дальше — участки изб, потом места лесорубов и лес.
	var farm_edge := MARGIN
	if farm_cols > 0:
		farm_edge = MARGIN + FIELD_SIZE.x * 0.5 + 44.0 + (farm_cols - 1) * FIELD_COL
	var wood_edge := size.x - MARGIN - FOREST_DEPTH - wood_cols * WOOD_COL
	var core_left := farm_edge + ZONE_GAP
	var core_right := wood_edge - ZONE_GAP
	var lots := maxi(int((core_right - core_left) / LOT_W), MARKET_LOTS)
	if lots % 2 == 1:
		lots -= 1
	var cx := roundf((core_left + core_right) * 0.5)
	var grid0 := cx - lots * LOT_W * 0.5
	core_left = grid0
	core_right = grid0 + lots * LOT_W
	center = _p(Vector2(cx, _cy))
	market_spot = center

	# Рынок на северной стороне главной улицы, площадь с колодцем — на южной.
	var market_base := Vector2(cx, _cy - 14.0)
	market = {"pos": _p(market_base), "rect": _foot_rect("market", market_base)}
	_solids.append(market.rect)
	var plaza_rect := Rect2(cx - LOT_W, _cy + 10.0, LOT_W * 2.0, PLAZA_DEPTH)
	plaza = {"pos": _p(plaza_rect.get_center()), "rect": _r(plaza_rect)}
	_add_path([Vector2(cx, _cy), Vector2(cx, _cy + 24.0)], PATH_WIDTH)

	# Избы по улицам: 0 — главная, затем −1 (севернее), +1 (южнее), −2, +2...
	var lane_lots := {}  # номер улицы -> занятые участки
	var placed := 0
	var lane := 0
	var lane_order: Array = [0]
	for k in range(1, 8):
		lane_order.append(-k)
		lane_order.append(k)
	for k in lane_order:
		if placed >= house_count:
			break
		var y: float = _cy + k * ROW_SPACING
		if y - HOUSE_SETBACK - 40.0 < MARGIN or y + 12.0 > _usable.end.y - MARGIN:
			continue
		var used: Array = []
		for i in _lots_from_center(lots):
			if placed >= house_count:
				break
			var mid := lots / 2
			# Средние участки главной и первой южной улицы — рынок и площадь.
			if (k == 0 or k == 1) and i >= mid - MARKET_LOTS / 2 and i < mid + MARKET_LOTS / 2:
				continue
			var x: float = grid0 + (i + 0.5) * LOT_W
			var base := Vector2(x, y - HOUSE_SETBACK)
			var door := base + Vector2(0, DOOR_DROP)
			var rect := _foot_rect("house", base)
			houses.append({"base": _p(base), "door": _p(door), "rect": rect, "lane": k})
			_solids.append(rect)
			_add_path([door, Vector2(x, y)], PATH_WIDTH)
			used.append(i)
			placed += 1
		if not used.is_empty():
			lane_lots[k] = used
			lane = k

	# Главная улица и дороги к полям и к лесу.
	_add_path([Vector2(core_left, _cy), Vector2(core_right, _cy)], STREET_WIDTH, STYLE_STREET)
	# Задние улицы во всю длину занятых участков, проулки по краям — к соседней улице ближе к главной.
	for k in lane_lots:
		if k == 0:
			continue
		var used: Array = lane_lots[k]
		var y: float = _cy + k * ROW_SPACING
		var x0: float = grid0 + used.min() * LOT_W
		var x1: float = grid0 + (used.max() + 1) * LOT_W
		_add_path([Vector2(x0, y), Vector2(x1, y)], PATH_WIDTH)
		var toward: float = _cy + (k - signi(k)) * ROW_SPACING
		_add_path([Vector2(x0, y), Vector2(x0, toward)], PATH_WIDTH)
		_add_path([Vector2(x1, y), Vector2(x1, toward)], PATH_WIDTH)

	_place_fields(field_count, farm_cols, farm_edge, core_left)
	_place_woodlots(wood_count, wood_cols, wood_edge, core_right)
	var south_lane: int = lane
	for k in lane_lots:
		south_lane = maxi(south_lane, k)
	_place_pens(house_count, south_lane, grid0, lots)
	_place_pier(south_lane, grid0, lots)
	_solids.append(plaza.rect)
	_place_plaza_details(cx)
	_place_yards()
	_place_trees(wood_edge, wood_cols)
	_place_ground_cover()


## Номера участков по удалению от середины улицы: 4, 3, 5, 2, 6...
func _lots_from_center(lots: int) -> Array:
	var out: Array = []
	var mid := lots / 2
	for d in mid:
		out.append(mid - 1 - d)
		out.append(mid + d)
	return out


func _place_fields(count: int, cols: int, farm_edge: float, core_left: float) -> void:
	if count == 0:
		return
	var rows := _row_order(FIELD_ROWS_PER_SIDE)
	var half := FIELD_SIZE * 0.5
	var track_end := farm_edge - (cols - 1) * FIELD_COL
	_add_path([Vector2(track_end, _cy), Vector2(core_left, _cy)], PATH_WIDTH)
	for c in cols:
		var mezha := farm_edge - c * FIELD_COL
		var fx := mezha - 44.0
		var y_min := _cy
		var y_max := _cy
		for r in rows:
			var n: int = c * rows.size() + rows.find(r)
			if n >= count:
				break
			var fy: float = _cy + signi(r) * (ROAD_CLEAR + half.y + (absi(r) - 1) * FIELD_ROW)
			y_min = minf(y_min, fy)
			y_max = maxf(y_max, fy)
			var rect := Rect2(Vector2(fx, fy) - half, FIELD_SIZE)
			var edge := Vector2(fx + half.x, fy)
			var spots := [Vector2(fx + 12.0, fy), Vector2(fx - 12.0, fy)]
			_add_path([Vector2(mezha, fy), edge], PATH_WIDTH)
			# По полю ходят без тропы: узлы графа, но не рисуются.
			_segments.append([_p(edge), _p(spots[0])])
			_segments.append([_p(spots[0]), _p(spots[1])])
			workplaces.append(
				{
					"kind": "field",
					"profession": "farmer",
					"pos": _p(Vector2(fx, rect.end.y - 2.0)),
					"rect": _r(rect),
					"spots": spots.map(func(s): return _p(s)),
					"prop": "",
				}
			)
			_solids.append(_r(rect))
		_add_cross_track(mezha, y_min, y_max)
	farm_center = _p(Vector2((track_end + farm_edge) * 0.5 - 44.0, _cy))


func _place_woodlots(count: int, cols: int, wood_edge: float, core_right: float) -> void:
	var track_end := wood_edge + maxi(cols - 1, 0) * WOOD_COL
	_add_path([Vector2(core_right, _cy), Vector2(track_end + (0.0 if cols > 0 else 40.0), _cy)], PATH_WIDTH)
	forest_center = _p(Vector2(minf(track_end + 60.0 + FOREST_DEPTH * 0.5, size.x - MARGIN), _cy))
	if count == 0:
		return
	var rows := _row_order(WOOD_ROWS_PER_SIDE)
	var half := WOOD_SPOT_SIZE * 0.5
	for c in cols:
		var track := wood_edge + c * WOOD_COL
		var wx := track + 30.0
		var y_min := _cy
		var y_max := _cy
		for r in rows:
			var n: int = c * rows.size() + rows.find(r)
			if n >= count:
				break
			var wy: float = _cy + signi(r) * (ROAD_CLEAR + half.y + (absi(r) - 1) * WOOD_ROW)
			y_min = minf(y_min, wy)
			y_max = maxf(y_max, wy)
			var rect := Rect2(Vector2(wx, wy) - half, WOOD_SPOT_SIZE)
			var edge := Vector2(wx - half.x, wy)
			var spots := [Vector2(wx - 6.0, wy), Vector2(wx + 8.0, wy)]
			_add_path([Vector2(track, wy), edge], PATH_WIDTH)
			_segments.append([_p(edge), _p(spots[0])])
			_segments.append([_p(spots[0]), _p(spots[1])])
			var prop: String = WOOD_PROPS[_rng.randi_range(0, WOOD_PROPS.size() - 1)]
			workplaces.append(
				{
					"kind": "woodlot",
					"profession": "woodcutter",
					"pos": _p(Vector2(wx + 2.0, wy - 3.0)),
					"rect": _r(rect),
					"spots": spots.map(func(s): return _p(s)),
					"prop": prop,
				}
			)
			_solids.append(_r(rect))
		_add_cross_track(track, y_min, y_max)


## Поперечная тропа (межа, тропа к местам лесорубов) через дорогу: точка на дороге — узел графа.
func _add_cross_track(x: float, y_min: float, y_max: float) -> void:
	var pts: Array = []
	if y_min < _cy:
		pts.append(Vector2(x, y_min))
	pts.append(Vector2(x, _cy))
	if y_max > _cy:
		pts.append(Vector2(x, y_max))
	if pts.size() > 1:
		_add_path(pts, PATH_WIDTH)


## Ряды по удалению от дороги: −1, 1, −2, 2...
func _row_order(per_side: int) -> Array:
	var out: Array = []
	for r in range(1, per_side + 1):
		out.append(-r)
		out.append(r)
	return out


func _place_pens(house_count: int, lane: int, grid0: float, lots: int) -> void:
	if house_count == 0:
		return
	var want := clampi(house_count / HOUSES_PER_PEN, 1, MAX_PENS)
	var y: float = _cy + lane * ROW_SPACING
	var pen_size := Vector2(PEN_SECTIONS) * FENCE_STEP
	var animals: Array = BIOMES[biome].animals
	# С краёв улицы к середине: загоны на околице.
	var order: Array = _lots_from_center(lots)
	order.reverse()
	for i in order:
		if pens.size() >= want:
			break
		var x0: float = grid0 + i * LOT_W
		var rect := Rect2(Vector2(x0, y + 16.0), pen_size)
		var gate_x := x0 + FENCE_STEP * 1.5
		var spur := _seg_rect(Vector2(gate_x, y), Vector2(gate_x, rect.position.y), PATH_WIDTH)
		if not _fits(_r(rect)) or not _fits_solids(_r(spur)):
			continue
		_solids.append(_r(rect))
		_add_path([Vector2(gate_x, y), Vector2(gate_x, rect.position.y)], PATH_WIDTH)
		var kind: String = animals[_rng.randi_range(0, animals.size() - 1)]
		var herd: Array = []
		for a in _rng.randi_range(PEN_ANIMALS.x, PEN_ANIMALS.y):
			# Животное (до 22 px шириной) целиком внутри жердей: точка привязки — середина низа.
			var inner := Rect2(rect.position + PEN_INNER_MARGIN, rect.size - PEN_INNER_MARGIN * 2.0)
			var pos := inner.position + Vector2(_rng.randf() * inner.size.x, _rng.randf() * inner.size.y)
			herd.append({"kind": kind, "pos": _p(pos), "flip": _rng.randf() < 0.5, "phase": _rng.randf() * 10.0})
		pens.append({"rect": _r(rect), "nx": PEN_SECTIONS.x, "ny": PEN_SECTIONS.y, "gate": 1, "animals": herd})
		# Стог сена у загона.
		for side in [1.0, -1.0]:
			var hx := rect.end.x + 16.0 if side > 0.0 else rect.position.x - 16.0
			if _try_object("haystack", Vector2(hx, rect.end.y - 4.0), false):
				break


func _place_pier(lane: int, grid0: float, lots: int) -> void:
	if water_side != "south":
		return
	var y: float = _cy + lane * ROW_SPACING
	var shore := _usable.end.y
	for i in _lots_from_center(lots):
		var x: float = grid0 + (i + 1) * LOT_W
		var a := Vector2(x, y)
		var b := Vector2(x, shore - 2.0)
		if not _fits_solids(_r(_seg_rect(a, b, PATH_WIDTH))):
			continue
		_add_path([a, b], PATH_WIDTH)
		var pier_rect := Rect2(x - 11.0, shore - 2.0, 22.0, 50.0)
		objects.append(
			{"kind": "pier", "pos": _p(Vector2(x, shore - 2.0)), "rect": _r(pier_rect), "flip": false, "flip_v": true}
		)
		_solids.append(_r(pier_rect))
		return


func _place_plaza_details(cx: float) -> void:
	_try_object("well", Vector2(cx + 34.0, _cy + 44.0), false, true)
	_try_object("bench", Vector2(cx - 40.0, _cy + 40.0), false, true)
	_try_object("cart", Vector2(cx + 66.0, _cy - 14.0), _rng.randf() < 0.5)
	_try_object("barrel", Vector2(cx - 52.0, _cy - 14.0), false)
	_try_object("barrel", Vector2(cx - 62.0, _cy - 12.0), false)


func _place_yards() -> void:
	var flowers: Array = BIOMES[biome].flowers
	for h in houses:
		var base := _lp(h.base)
		if _rng.randf() < GARDEN_CHANCE:
			_try_object("garden", base + Vector2(0, -42.0), false)
		if _rng.randf() < WOODPILE_CHANCE:
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			if not _try_object("woodpile", base + Vector2(side * 36.0, -6.0), false):
				_try_object("woodpile", base + Vector2(-side * 36.0, -6.0), false)
		if _rng.randf() < BARREL_CHANCE:
			_try_object("barrel", base + Vector2(24.0, 4.0), false)
		if _rng.randf() < BENCH_CHANCE:
			_try_object("bench", base + Vector2(-17.0, 10.0), false)
		if _rng.randf() < LILAC_CHANCE:
			_try_object("shrub_lilac", base + Vector2(-30.0, -24.0), false)
		if _rng.randf() < FOWL_CHANCE:
			for n in _rng.randi_range(2, 3):
				var p := base + Vector2(_rng.randf_range(-30.0, 30.0), _rng.randf_range(4.0, 16.0))
				if _free_point(_p(p)):
					var kind := "chicken" if _rng.randf() < 0.5 else "hen_brown"
					fowl.append({"kind": kind, "pos": _p(p), "flip": _rng.randf() < 0.5, "phase": _rng.randf() * 10.0})
		if not flowers.is_empty():
			for c in FLOWER_CLUSTERS_PER_HOUSE:
				var kind: String = "flowers_" + flowers[_rng.randi_range(0, flowers.size() - 1)]
				var p0 := base + Vector2(_rng.randf_range(-34.0, 34.0), _rng.randf_range(-30.0, 2.0))
				for n in _rng.randi_range(1, 3):
					var p := p0 + Vector2(_rng.randf_range(-7.0, 7.0), _rng.randf_range(-4.0, 4.0))
					if _free_point(_p(p)):
						plants.append({"kind": kind, "pos": _p(p), "tint": 0, "flip": _rng.randf() < 0.5})


func _place_trees(wood_edge: float, wood_cols: int) -> void:
	var b: Dictionary = BIOMES[biome]
	var kinds: Array = b.trees
	var forest := Rect2(wood_edge - 20.0, 0.0, size.x - (wood_edge - 20.0), _usable.size.y)
	var count := int(forest.get_area() * TREES_PER_AREA * float(b.density))
	# Лес гуще дальше от деревни: точка ближе к деревне чаще отбрасывается.
	var deep_x := wood_edge + wood_cols * WOOD_COL
	for i in count * 3:
		if trees.size() >= count:
			break
		var p := Vector2(
			forest.position.x + _rng.randf() * forest.size.x, forest.position.y + _rng.randf() * forest.size.y
		)
		if p.x < deep_x and _rng.randf() < 0.6:
			continue
		_try_tree(kinds[_rng.randi_range(0, kinds.size() - 1)], p)
	# Отдельные деревья по краям деревни.
	var edge_n := int(EDGE_TREES * float(b.density))
	for i in edge_n * PLACE_TRIES:
		if trees.size() >= count + edge_n:
			break
		var p := Vector2(_rng.randf() * wood_edge, _rng.randf() * _usable.size.y)
		var near_edge := p.y < _cy - 2.6 * ROW_SPACING or p.y > _cy + 2.2 * ROW_SPACING
		if near_edge:
			_try_tree(kinds[_rng.randi_range(0, kinds.size() - 1)], p)


func _try_tree(kind: String, p: Vector2) -> void:
	var scale := _rng.randf_range(1.0, 1.45)
	var flip := _rng.randf() < 0.5
	var foot := Rect2(p - Vector2(TREE_FOOT.x * 0.5, TREE_FOOT.y - 2.0) * scale, TREE_FOOT * scale)
	if not _usable.encloses(foot) or not _fits(_r(foot)):
		return
	trees.append({"kind": kind, "pos": _p(p), "scale": scale, "flip": flip})


func _place_ground_cover() -> void:
	var area := _usable.get_area()
	var flowers: Array = BIOMES[biome].flowers
	for i in int(area * GRASS_PER_AREA):
		var p := _p(Vector2(_rng.randf() * size.x, _rng.randf() * _usable.size.y))
		var kind := "grass_tint_a" if _rng.randf() < 0.5 else "grass_tint_b"
		var tint := _rng.randi_range(0, 2)
		var flip := _rng.randf() < 0.5
		if _free_point(p):
			plants.append({"kind": kind, "pos": p, "tint": tint, "flip": flip})
	for i in int(area * SHRUBS_PER_AREA):
		var p := _p(Vector2(_rng.randf() * size.x, _rng.randf() * _usable.size.y))
		if _free_point(p) and _fits(Rect2(p - Vector2(12, 14), Vector2(24, 16))):
			plants.append({"kind": "shrub_tint", "pos": p, "tint": 0, "flip": _rng.randf() < 0.5})
	# Цветы куртинками по лугу.
	if flowers.is_empty():
		return
	for i in int(area * GRASS_PER_AREA * 0.15):
		var p0 := Vector2(_rng.randf() * size.x, _rng.randf() * _usable.size.y)
		var kind: String = "flowers_" + flowers[_rng.randi_range(0, flowers.size() - 1)]
		for n in _rng.randi_range(1, 3):
			var p := _p(p0 + Vector2(_rng.randf_range(-8.0, 8.0), _rng.randf_range(-5.0, 5.0)))
			if _free_point(p):
				plants.append({"kind": kind, "pos": p, "tint": 0, "flip": _rng.randf() < 0.5})


# --- Размещение без наложений ---


## Поставить предмет, если его место свободно (координаты — до отражения). reserve_only не нужен:
## предмет сразу занимает место.
func _try_object(kind: String, base: Vector2, flip: bool, allow_plaza := false) -> bool:
	var rect := _foot_rect(kind, base)
	var ok := _fits(rect) if not allow_plaza else _fits_except(rect, plaza.rect)
	if not ok or not _usable.encloses(rect):
		return false
	objects.append({"kind": kind, "pos": _p(base), "rect": rect, "flip": flip, "flip_v": false})
	_solids.append(rect)
	return true


## Прямоугольник спрайта (уже отражённый), если основание — base (до отражения).
func _foot_rect(kind: String, base: Vector2) -> Rect2:
	var foot: Array = FOOTPRINT[kind]
	return _r(Rect2(base - foot[1], foot[0]))


func _fits(rect: Rect2) -> bool:
	return _fits_solids(rect) and not _hits_paths(rect)


func _fits_except(rect: Rect2, skip: Rect2) -> bool:
	for s in _solids:
		if s != skip and s.intersects(rect):
			return false
	return not _hits_paths(rect)


func _fits_solids(rect: Rect2) -> bool:
	for s in _solids:
		if s.intersects(rect):
			return false
	return true


func _hits_paths(rect: Rect2) -> bool:
	for pr in _path_rects:
		if pr.intersects(rect):
			return true
	return false


func _free_point(p: Vector2) -> bool:
	if not _usable.has_point(p):
		return false
	var r := Rect2(p - Vector2(4, 4), Vector2(8, 6))
	if plaza.has("rect") and plaza.rect.intersects(r):
		return false
	return _fits(r)


func _add_path(points: Array, width: float, style := STYLE_TRAIL) -> void:
	var pts := PackedVector2Array()
	for p in points:
		pts.append(_p(p))
	paths.append({"points": pts, "width": width, "style": style})
	for i in pts.size() - 1:
		_segments.append([pts[i], pts[i + 1]])
		_path_rects.append(_seg_rect(pts[i], pts[i + 1], width + 2.0))


func _seg_rect(a: Vector2, b: Vector2, width: float) -> Rect2:
	var r := Rect2(a, Vector2.ZERO).expand(b)
	return r.grow(width * 0.5)


# --- Отражение: всё строится «поля слева», при mirrored — зеркально по x ---


func _p(v: Vector2) -> Vector2:
	var out := Vector2(roundf(v.x), roundf(v.y))
	if mirrored:
		out.x = size.x - out.x
	return out


## Обратно в «локальные» координаты (до отражения).
func _lp(v: Vector2) -> Vector2:
	return Vector2(size.x - v.x, v.y) if mirrored else v


func _r(r: Rect2) -> Rect2:
	if not mirrored:
		return r
	return Rect2(size.x - r.end.x, r.position.y, r.size.x, r.size.y)


# --- Граф дорожек ---


func _build_graph() -> void:
	# Точки, где отрезки соединяются: концы всех отрезков. Отрезок, через который проходит чужой конец,
	# режется на части — так примыкание тропинки к улице становится узлом.
	var ends: Array = []
	for s in _segments:
		ends.append(s[0])
		ends.append(s[1])
	for s in _segments:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var cut: Array = [a, b]
		for p in ends:
			if p == a or p == b:
				continue
			if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 0.5:
				cut.append(p)
		cut.sort_custom(func(p, q): return a.distance_squared_to(p) < a.distance_squared_to(q))
		for i in cut.size() - 1:
			_link(_node(cut[i]), _node(cut[i + 1]))


func _node(p: Vector2) -> int:
	var key := Vector2i(roundi(p.x), roundi(p.y))
	if _node_index.has(key):
		return _node_index[key]
	var id := nodes.size()
	nodes.append(Vector2(key))
	adjacency.append([])
	_node_index[key] = id
	return id


func _link(i: int, j: int) -> void:
	if i == j or j in adjacency[i]:
		return
	adjacency[i].append(j)
	adjacency[j].append(i)
	edges.append([i, j])


## Кратчайший путь по графу (Дейкстра; узлов немного — простой перебор без кучи).
func _shortest(s: int, t: int) -> Array:
	var n := nodes.size()
	var dist := PackedFloat32Array()
	dist.resize(n)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(n)
	prev.fill(-1)
	var done := PackedByteArray()
	done.resize(n)
	dist[s] = 0.0
	for step in n:
		var u := -1
		var best := INF
		for i in n:
			if done[i] == 0 and dist[i] < best:
				best = dist[i]
				u = i
		if u < 0 or u == t:
			break
		done[u] = 1
		for v in adjacency[u]:
			var d: float = dist[u] + nodes[u].distance_to(nodes[v])
			if d < dist[v]:
				dist[v] = d
				prev[v] = u
	if s != t and prev[t] < 0:
		return [s]  # не связаны (не должно случаться): идём к ближайшему узлу
	var out: Array = []
	var cur := t
	while cur >= 0:
		out.push_front(cur)
		cur = prev[cur]
	return out

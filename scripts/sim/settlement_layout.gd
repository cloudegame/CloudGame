extends RefCounted
## Планировка поселения (#13) — данные для близкого масштаба: избы вдоль улиц, тропинки, рабочие места
## по профессиям (поля фермеров, места лесорубов у леса), загоны с животными, колодец, огороды и детали.
## Только данные, без узлов Godot: отображение их рисует, жители ходят по графу дорожек (route()).
## Детерминирована: вся случайность — через переданный rng (в прототипе это world.rng).
## Режим early (params.early, #143) — поселение первых эпох на карте мира вблизи: жилища кругом костра,
## тропинки, рабочие места по занятиям общины (см. раздел «Поселение первых эпох» ниже).
## Точки рабочих мест раздаёт take_spot(): на одной точке — один работник, пока есть свободные.
## Столица (params.capital, #154): «state» — столица раннего государства: дом правителя в глубине за костром,
## знамя у крыльца, капище с идолом и огнями за кругом жилищ, частокол вокруг жилищ с воротами там, где его
## пересекают тропы; «chiefdom» — ставка вождя союза племён: шатёр вождя, тотем и знамя у входа, поодаль
## круг менгиров с огнём. Всё — в словаре capital (см. _early_capital_core).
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

# --- Поселение первых эпох на карте мира вблизи (#143): координаты от костра, пиксели местности ---
const EARLY_RING := Vector2(48.0, 68.0)  # жилища кругом от костра: от и до
const EARLY_RING_GROW := 4.0  # на каждое жилище сверх шести круг шире
const EARLY_SQUASH := 0.78  # круг сплюснут по высоте (вид сверху-сбоку)
const EARLY_JITTER := 0.25  # разброс угла жилища, радианы
const EARLY_TRIES := 10  # попыток поставить жилище или вещь
const EARLY_PUSH := 6.0  # жилище не встало — следующая попытка на столько дальше от костра
const EARLY_GAP := 3.0  # зазор между постройками
const EXIT_ROOM := 16.0  # между жилищами по кругу — место для тропы
const RING_ROUND := 0.85  # длина сплюснутого круга — примерно такая доля длины круга
const EARLY_DOOR := 0.72  # вход — на этой доле пути от костра до жилища
const TRAIL_WIDTH := 6.0  # тропинка у стоянки (README набора early)
const EXIT_ANGLES := 64  # из стольких направлений выбирается, где тропа выходит из круга жилищ
const EXIT_TRIES := 8  # тропа к цели пробует столько ближайших к ней выходов
const EXIT_OUT := 14.0  # тропа выходит за самое дальнее жилище на столько
## Тропы протоптаны, а не проведены по линейке: ломаная из кусков по TRAIL_STEP (не больше TRAIL_PIECES),
## прогиб — доля длины TRAIL_BEND (не больше TRAIL_BEND_MAX), мелкая неровность — TRAIL_JITTER.
const TRAIL_STEP := 24.0
const TRAIL_PIECES := 8
const TRAIL_BEND := 0.07
const TRAIL_BEND_MAX := 9.0
const TRAIL_JITTER := 1.2
## Новая тропа ответвляется от уже протоптанной, если путь от костра так не длиннее своего выхода
## больше чем в столько раз; ответвление не короче FORK_MIN.
const TRAIL_SHARE_DETOUR := 1.3
const FORK_MIN := 12.0
const RACK_RING := [0.8, 0.7, 0.9, 1.0]  # навес для сушки — на такой доле круга жилищ (попытки по кругу)…
const RACK_OUT := 18.0  # …или, если там тесно, за кругом жилищ на столько
const EARLY_PLOT_RING := 124.0  # ближний край блока делянок — на столько от костра
const EARLY_PLOT_GAP := 6.0  # зазор между плетнями соседних делянок
const EARLY_PLOTS_PER_ROW := 3
const EARLY_PLOT_DIRECTIONS := 8  # из стольких направлений выбирается, куда лечь делянкам
const EARLY_FENCE_SECTIONS := 2  # плетень делянки — 2×2 секции по FENCE_STEP
const PLOT_IN_FENCE := Vector2(24, 36)  # основание делянки от левого верхнего угла её плетня
const PLOT_SPOTS := [Vector2(14, 26), Vector2(34, 26)]  # где стоят работники (от угла плетня)
const HUB_OUT := 10.0  # развилка тропы у делянок — на столько от их плетней
const EARLY_PEN := Vector2i(3, 2)  # загон скотоводов — 3×2 секции плетня
const PEN_OUT := 34.0  # загон — за кругом жилищ на столько…
const PEN_FARTHER := [0.0, 40.0, 80.0]  # …или дальше, если ближе места нет
const PEN_KINDS := ["sheep", "sheep", "cow"]
const PEN_SPOTS := [Vector2(22, 30), Vector2(52, 26)]  # где стоят скотоводы (от угла загона)
const KILN_OUT := 22.0  # обжиговая яма гончаров — сразу за кругом жилищ
const KILN_RECT := Rect2(-14, -16, 38, 28)  # яма и корзина с горшками (от основания ямы)
const KILN_SPOTS := [Vector2(-10, 8), Vector2(10, 8)]
const KILN_FRONT := 4.0  # тропа подходит к яме спереди
const DRY_STEP := 10.0  # сушу проверяем по точкам не реже чем через столько пикселей
const FOREST_EDGE := 0.3  # лесистость, с которой место — «лес»
const FOREST_DIRECTIONS := 16
const GATHER_IN := 16.0  # собиратели работают у края поляны (на столько ближе её края)…
const HUNT_OUT := 36.0  # …охотники — в лесу за ним
const OPEN_REACH := Vector2(104.0, 156.0)  # леса рядом нет: собиратели и охотники ходят на столько
const REACH_TRIES := [1.0, 0.75, 1.25, 0.55]  # места у леса не нашлось — ищем ближе или дальше
const HUNT_APART := 1.0  # тропы собирателей и охотников расходятся хотя бы на столько радиан
const FOREST_SPOTS := [Vector2(-9, 3), Vector2(9, -2), Vector2(0, 9)]
const FOREST_RECT := Rect2(-14, -8, 28, 20)  # место работы у леса (от его середины)
# Размер на экране и точка привязки спрайтов первых эпох, пиксели местности (README набора early, /3).
## Столица (#154): размер на экране и привязка спрайтов набора state (README набора, /3), пиксели местности.
const CAPITAL_FOOT := {
	"chief_house": [Vector2(68, 54), Vector2(34, 50.7)],
	"chief_hut": [Vector2(50, 48), Vector2(25, 45.3)],
	"banner_pole": [Vector2(18, 52), Vector2(9, 50)],
	"totem": [Vector2(22, 52), Vector2(11, 50)],
	"shrine_ground": [Vector2(64, 43), Vector2(32, 21.3)],
	"menhir": [Vector2(12, 22), Vector2(6, 20)],
}
const CHIEF_HOUSE_SCALE := 1.15  # дом правителя чуть крупнее (главное здание, как в витрине)
const CAPITAL_HOUSE_R := 40.0  # дом правителя / шатёр вождя — на столько за костром (по сплюснутому кругу)…
const CAPITAL_HOUSE_RS := [CAPITAL_HOUSE_R, 56.0, 72.0, 90.0]  # …у воды тесно — дальше
const CAPITAL_HOUSE_TRIES := 16  # …направления: сначала прямо за костром, затем в стороны по PI/8
const CAPITAL_SIDE_GAP := 8.0  # знамя и тотем — на столько сбоку от дома…
const CAPITAL_SIDE_TRIES := 4  # …не встали — пробуем столько раз дальше вбок на CAPITAL_SIDE_STEP…
const CAPITAL_SIDE_STEP := 8.0
const CAPITAL_SIDE_DY := [4.0, -12.0, -26.0]  # …и выше вдоль стены дома (от его основания)
## Запасные места знамени и тотема перед домом (от его основания).
const CAPITAL_FRONT := [Vector2(26, 26), Vector2(40, 34), Vector2(14, 44)]
const SHRINE_OUT := 30.0  # капище — за кругом жилищ на столько (не вышло — ещё на столько же дальше)…
const SHRINE_RINGS := 3  # …и так до стольких кругов
const CHIEFDOM_SHRINE_SCALE := 0.9  # площадка круга менгиров
const SHRINE_IDOL := Vector2(0, 1.3)  # идол — от середины площадки
const SHRINE_FIRES := [Vector2(-11.3, 2.7), Vector2(11.3, 2.7)]  # огни в ямах капища — от середины
const MENHIRS := [Vector2(-17, -6), Vector2(-6, -11), Vector2(7, -11), Vector2(18, -5), Vector2(-15, 7), Vector2(16, 8)]
const MENHIR_FIRE := Vector2(0, 3)
const PALISADE_MARGIN := 12.0  # частокол — на столько за жилищами и вещами
const PALISADE_MIN := Vector2i(4, 3)  # частокол не меньше стольких секций
## Секция частокола на земле (от точки секции): горизонтальная — без концов (там углы с вертикальными).
const PALISADE_H_FOOT := Rect2(5, -10, 14, 12)
const PALISADE_V_FOOT := Rect2(-4, 0, 8, 24)
const EARLY_FOOT := {
	"hearth": [Vector2(16, 18), Vector2(8, 15)],
	"drying_rack": [Vector2(36, 28), Vector2(18, 26)],
	"basket_berries": [Vector2(12, 11), Vector2(6, 9)],
	"basket_empty": [Vector2(12, 11), Vector2(6, 9)],
	"hide_frame": [Vector2(22, 24), Vector2(11, 22)],
	"bones": [Vector2(16, 9), Vector2(8, 8)],
	"brushwood": [Vector2(20, 10), Vector2(10, 8)],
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
var early := false  # поселение первых эпох (карта мира вблизи, #143)
## Столица (#154): {} — не столица; иначе {kind: "state" | "chiefdom", house: {kind, base, rect, scale},
## banner: {pos, rect}, totem: {pos, rect} (у союза), shrine: {center, rect, scale, idol (у государства),
## fires: [точки огня], menhirs: [точки камней] (у союза)}, palisade (у государства): {rect, sections:
## [{kind: palisade_h | palisade_v | palisade_gate, pos, foot}]}}. Точки — от костра; shrine и palisade
## могут отсутствовать, если места не нашлось.
var capital := {}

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
# Поселение первых эпох (early):
var _dry := Callable()  # точка (от костра) на суше: стоять можно
var _forest := Callable()  # лесистость в точке (от костра), 0..1
var _shore := Callable()  # точка (от костра) не в реке и не на самой кромке (реки рисуются не по клеткам)
var _ring_out := 0.0  # куда выходят тропы из круга жилищ (от костра)
var _ring_in := EARLY_RING.x  # ближний к костру край круга жилищ (вещи — ближе)
var _exits := {}  # номер направления выхода → нарисована ли спица от костра
var _open_exits: Array = []  # направления, где спица от костра минует жилища
var _exits_ready := false  # _open_exits посчитаны
var _cell := 0.0  # клетка мира в пикселях (суша проверяется по клеткам); 0 — неизвестна
var _origin := Vector2.ZERO  # костёр в пикселях мира-сетки (клетки считаются от него)
var _trails: Array = []  # нарисованные тропы [a, b] — вещи на них не ставятся
var _outer: Array = []  # тропы от костра к рабочим местам {pts, base — путь от костра до их начала}
var _plots_ang := 0.0
var _pal := {}  # место частокола: {tl, nx, ny} (_plan_palisade)
var _walls: Array[Rect2] = []  # места секций частокола до их постройки (рабочие места их обходят)
## Кто стоит на точках рабочих мест: Vector2i(место, точка) → сколько работников (take_spot / free_spot).
var _spot_users := {}


func _init(rng: RandomNumberGenerator = null, params := {}) -> void:
	if rng == null:
		rng = RandomNumberGenerator.new()
	_rng = rng
	if params.get("early", false):
		early = true
		_generate_early(params)
		_build_graph()
		return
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


## Занять точку рабочего места профессии: место, где меньше всего работников (из равных — с меньшим
## номером), и на нём первая свободная точка. Если все точки заняты — точка, где меньше всего работников.
## Возвращает Vector2i(место, точка) или (-1, -1), если мест этой профессии нет. Освобождать — free_spot().
func take_spot(profession: String) -> Vector2i:
	var best := -1
	var best_load := 1 << 30
	for i in workplaces_for(profession):
		var load := spot_load(i)
		if load < best_load:
			best_load = load
			best = i
	if best < 0:
		return Vector2i(-1, -1)
	var spot := 0
	var spot_n := 1 << 30
	for k in workplaces[best].spots.size():
		var n: int = _spot_users.get(Vector2i(best, k), 0)
		if n < spot_n:
			spot_n = n
			spot = k
	var key := Vector2i(best, spot)
	_spot_users[key] = spot_n + 1
	return key


## Освободить точку, занятую take_spot (ws — то, что он вернул).
func free_spot(ws: Vector2i) -> void:
	if ws.x < 0 or not _spot_users.has(ws):
		return
	_spot_users[ws] -= 1
	if _spot_users[ws] <= 0:
		_spot_users.erase(ws)


## Сколько работников на рабочем месте i.
func spot_load(i: int) -> int:
	var n := 0
	for k in workplaces[i].spots.size():
		n += int(_spot_users.get(Vector2i(i, k), 0))
	return n


## Сколько работников стоит на точке k рабочего места i.
func spot_users(i: int, k: int) -> int:
	return int(_spot_users.get(Vector2i(i, k), 0))


## Все занятые прямоугольники: избы, рынок, площадь, поля, места работы, загоны, предметы.
func solid_rects() -> Array[Rect2]:
	return _solids.duplicate()


## Строка с планировкой: тесты сравнивают её у двух планировок с одним seed.
func signature() -> String:
	var parts: PackedStringArray = []
	for t in paths:
		parts.append("t%s" % t.points)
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


# --- Поселение первых эпох (карта мира вблизи, #143) ---
# Костёр в (0, 0); жилища кругом, входом к костру, от входов — тропинки к костру. Тропы к рабочим местам
# выходят от костра между жилищами («спицы»): к делянкам земледельцев (блок за кругом жилищ), к загону
# скотоводов, к обжиговой яме гончаров у жилищ, к краю леса (собиратели) и в лес (охотники). Вещи —
# между жилищами и костром, не на тропах. Ничего не ставится в воду (params.dry) и не перекрывается.
# params: dwellings, dwelling_size, plots (делянок; 0 — нет), professions (id занятий общины), dry, forest, clear,
# cell и origin (клетка мира в пикселях и где на её сетке костёр — суша проверяется по клеткам),
# shore (точка не в реке: русло идёт и через клетки суши — проверяется по точкам не реже DRY_STEP, #145)
# (радиус поляны: край леса), steppe (стоянка в степи — лишняя распорка со шкурой).


func _generate_early(params: Dictionary) -> void:
	_dry = params.get("dry", Callable())
	_forest = params.get("forest", Callable())
	_shore = params.get("shore", Callable())
	_cell = float(params.get("cell", 0.0))
	_origin = params.get("origin", Vector2.ZERO)
	var profs: Array = params.get("professions", [])
	var clear: float = params.get("clear", 210.0)
	center = Vector2.ZERO
	market_spot = center
	_solids.append(_early_foot("hearth", Vector2.ZERO))
	var cap_kind: String = params.get("capital", "")
	if cap_kind != "":
		_early_capital_core(cap_kind)
	_early_dwellings(maxi(int(params.get("dwellings", 1)), 0), params.get("dwelling_size", Vector2(36, 34)))
	if capital.has("house"):
		_early_trail(capital["house"]["door"], Vector2.ZERO)
	for h in houses:
		_early_trail(h.door, Vector2.ZERO)
	# Место частокола — сразу (делянки, загон, яма и капище его обходят), секции — в конце (_early_palisade).
	if cap_kind == "state":
		_plan_palisade()
	# Капище — сразу за кругом жилищ, пока рядом есть место (делянкам и загону хватит и дальше).
	if cap_kind != "":
		_early_shrine()
	var plots: int = maxi(int(params.get("plots", 0)), 0)
	if plots > 0:
		_early_plots(plots)
	if profs.has("herder"):
		_early_pen()
	if profs.has("potter"):
		_early_kiln()
	var gather := _early_forest_work("gatherer", clear - GATHER_IN, OPEN_REACH.x, INF)
	if profs.has("hunter"):
		_early_forest_work("hunter", clear + HUNT_OUT, OPEN_REACH.y, gather)
	if cap_kind != "" and not capital.has("shrine"):
		_early_shrine()  # не встало до рабочих мест — ищем место после них
	_early_things(houses.size(), params.get("steppe", false))
	if not _pal.is_empty():
		_early_palisade()


## Точка на сплюснутом круге: направление ang, радиус r.
static func ring_point(ang: float, r: float) -> Vector2:
	return Vector2(cos(ang), sin(ang) * EARLY_SQUASH) * r


func _early_dwellings(n: int, dsize: Vector2) -> void:
	var base_ang := _rng.randf() * TAU
	# Круг шире, если жилищ много: между ними остаётся место для троп.
	var r0 := maxf(EARLY_RING.x, n * (dsize.x + EXIT_ROOM) / (TAU * RING_ROUND))
	var grow := r0 - EARLY_RING.x + maxf(0.0, n - 6.0) * EARLY_RING_GROW
	_ring_in = EARLY_RING.x + grow
	var far := EARLY_RING.y
	for i in n:
		for t in EARLY_TRIES:
			var ang := base_ang + TAU * i / n + _rng.randf_range(-EARLY_JITTER, EARLY_JITTER)
			var r := _rng.randf_range(EARLY_RING.x, EARLY_RING.y) + grow + t * EARLY_PUSH
			var off := ring_point(ang, r).round()
			# Основание спрайта — середина нижнего края.
			var rect := Rect2(off - Vector2(dsize.x * 0.5, dsize.y - 2.0), dsize)
			var door := (off * EARLY_DOOR).round()
			if not _dry_rect(rect) or not _fits_solids(rect.grow(EARLY_GAP)) or not _door_trail_ok(rect, door):
				continue
			var k := _rng.randf_range(0.9, 1.0)
			houses.append({"base": off, "door": door, "rect": rect, "flip": off.x > 0.0, "scale": k, "lane": 0})
			_solids.append(rect)
			far = maxf(far, r)
			break
	_ring_out = far + EXIT_OUT


## Тропинка от входа door нового жилища rect к костру на суше и не задевает других жилищ, а тропинки от их входов
## не задевают нового.
func _door_trail_ok(rect: Rect2, door: Vector2) -> bool:
	if not _dry_seg(door, Vector2.ZERO):
		return false
	for h in houses:
		if seg_hits_rect(door, Vector2.ZERO, h.rect.grow(TRAIL_WIDTH * 0.5)):
			return false
		if seg_hits_rect(h.door, Vector2.ZERO, rect.grow(TRAIL_WIDTH * 0.5)):
			return false
	return true


## Направления выхода тропы из круга жилищ (номера из EXIT_ANGLES), от ближайшего к ang: только те, по
## которым от костра можно пройти, не задев построек.
func _exits_toward(ang: float) -> Array:
	if not _exits_ready:
		_exits_ready = true
		# Спицы от костра должны миновать жилища; остальное стоит за кругом жилищ — считаем один раз.
		for k in EXIT_ANGLES:
			var end := _exit_point(k)
			if _dry_seg(Vector2.ZERO, end) and not _seg_hits_solids(Vector2.ZERO, end, false):
				_open_exits.append(k)
	var out: Array = _open_exits.duplicate()
	var far := {}
	for k in out:
		far[k] = absf(angle_difference(TAU * k / EXIT_ANGLES, ang))
	out.sort_custom(func(a, b): return far[a] < far[b])
	return out


func _exit_point(k: int) -> Vector2:
	return ring_point(TAU * k / EXIT_ANGLES, _ring_out).round()


## Тропа от костра к точке to: ответвлением от уже протоптанной тропы, если так ненамного дальше
## (TRAIL_SHARE_DETOUR), иначе — через выход k (спица от костра рисуется один раз).
func _trail_via_exit(k: int, to: Vector2) -> void:
	var fresh := INF
	if k >= 0:
		var end := _exit_point(k)
		fresh = end.length() + end.distance_to(to)
	var fork := _fork_toward(to)
	if not fork.is_empty() and (k < 0 or fork["len"] <= fresh * TRAIL_SHARE_DETOUR):
		_outer_trail(fork["at"], to, fork["base"])
		return
	if k < 0:
		_outer_trail(Vector2.ZERO, to, 0.0)
		return
	var end := _exit_point(k)
	if not _exits.has(k):
		_exits[k] = true
		_outer_trail(Vector2.ZERO, end, 0.0)
	_outer_trail(end, to, end.length())


## Тропа от костра к рабочему месту (её можно продолжить развилкой): base — путь от костра до её начала.
func _outer_trail(a: Vector2, b: Vector2, base: float) -> void:
	var pts := _early_trail(a, b)
	if pts.size() >= 2:
		_outer.append({"pts": pts, "base": base})


## Развилка к точке to на уже протоптанной тропе: {at — где отходит, base — путь от костра до неё,
## len — весь путь от костра до to}; ближайшая по пути, от которой новая тропа минует постройки и воду.
## Пусто — развилки нет.
func _fork_toward(to: Vector2) -> Dictionary:
	var best := {}
	for t in _outer:
		var pts: PackedVector2Array = t["pts"]
		var walked: float = t["base"]
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var at := Geometry2D.get_closest_point_to_segment(to, a, b)
			var total := walked + a.distance_to(at) + at.distance_to(to)
			walked += a.distance_to(b)
			if at.distance_to(to) < FORK_MIN or (not best.is_empty() and total >= best["len"]):
				continue
			if _seg_hits_solids(at, to) or not _dry_seg(at, to):
				continue
			best = {"at": at, "base": total - at.distance_to(to), "len": total}
	return best


## Через какой выход провести тропу к точке to (ближайший к ней, от которого тропа не задевает построек):
## номер выхода, -2 — никак.
func _reachable(to: Vector2) -> int:
	var near := _exits_toward(atan2(to.y / EARLY_SQUASH, to.x))
	for k in near.slice(0, EXIT_TRIES):
		if not _seg_hits_solids(_exit_point(k), to) and _dry_seg(_exit_point(k), to):
			return k
	return -2


## Места делянок (основания) у костра center: блок по сетке за кругом жилищ в направлении ang0
## (до EARLY_PLOTS_PER_ROW в ряд), ближе к костру — первыми. Плетни (early_fence_rect) не пересекаются.
static func early_plot_spots(c: Vector2, n: int, ang0: float) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var cols := mini(n, EARLY_PLOTS_PER_ROW)
	var rows := ceili(n / float(cols))
	var cell := FENCE_STEP * EARLY_FENCE_SECTIONS + EARLY_PLOT_GAP
	var block := Vector2(cols, rows) * cell - Vector2.ONE * EARLY_PLOT_GAP
	var dir := Vector2(cos(ang0), sin(ang0))
	# Середина блока: от точки на сплюснутом круге EARLY_PLOT_RING — ещё на полблока вдоль направления.
	var reach := absf(dir.x) * block.x * 0.5 + absf(dir.y) * block.y * 0.5
	var mid := c + ring_point(ang0, EARLY_PLOT_RING) + dir * reach
	var tl := mid - block * 0.5
	var cells: Array = []
	for r in rows:
		for col in cols:
			cells.append(tl + Vector2(col, r) * cell + PLOT_IN_FENCE)
	cells.sort_custom(func(a, b): return a.distance_squared_to(c) < b.distance_squared_to(c))
	return cells.slice(0, n)


## Квадрат плетня делянки с основанием pos.
static func early_fence_rect(pos: Vector2) -> Rect2:
	return Rect2(pos - PLOT_IN_FENCE, Vector2.ONE * FENCE_STEP * EARLY_FENCE_SECTIONS)


## Плетни делянок, которые встанут в направлении ang (на суше, не задевая построек и троп).
func _plot_rects(n: int, ang: float) -> Array:
	var out: Array = []
	for pos in early_plot_spots(Vector2.ZERO, n, ang):
		var rect := early_fence_rect(pos)
		if _free_rect(rect):
			out.append(rect)
	return out


## Развилка тропы у делянок: точка у ближнего к костру края их блока.
func _plots_hub(rects: Array) -> Vector2:
	var block: Rect2 = rects[0]
	for r in rects:
		block = block.merge(r)
	var g := block.grow(HUB_OUT)
	return Vector2(clampf(0.0, g.position.x, g.end.x), clampf(0.0, g.position.y, g.end.y)).round()


## Место rect на суше, не задевает построек и троп.
func _free_rect(rect: Rect2) -> bool:
	return _dry_rect(rect) and _fits_solids(rect.grow(EARLY_GAP)) and not _hits_trails(rect) and not _hits_walls(rect)


## Задевает ли прямоугольник место будущего частокола столицы (_plan_palisade).
func _hits_walls(rect: Rect2) -> bool:
	for w in _walls:
		if rect.intersects(w):
			return true
	return false


## Делянки земледельцев: направление, где больше делянок встанет на сушу (из равных — ближе к востоку);
## тропа от костра к развилке у ближнего края блока, от неё по делянкам — к калиткам (без тропы).
func _early_plots(n: int) -> void:
	# Направление: где больше делянок на суше, из равных — где к ним можно провести тропу, потом — восточнее.
	var best := -1
	for d in EARLY_PLOT_DIRECTIONS:
		var ang := TAU * d / EARLY_PLOT_DIRECTIONS
		var rects := _plot_rects(n, ang)
		var score := rects.size() * 2
		if not rects.is_empty() and _reachable(_plots_hub(rects)) >= 0:
			score += 1
		if score > best or (score == best and cos(ang) > cos(_plots_ang)):
			best = score
			_plots_ang = ang
	var rects := _plot_rects(n, _plots_ang)
	if rects.is_empty():
		return
	for rect in rects:
		_solids.append(rect)
	var hub := _plots_hub(rects)
	# К развилке тропу не провести, не задев постройку или воду: делянки есть, но ходить к ним некому.
	var k := _reachable(hub)
	if k >= -1:
		_trail_via_exit(k, hub)
	for rect in rects:
		# Калитка — в стороне плетня к развилке, в секции ближе к ней.
		var top: bool = hub.y <= rect.position.y
		var left := absf(rect.position.x + FENCE_STEP * 0.5 - hub.x)
		var gate := 0 if left <= absf(rect.position.x + FENCE_STEP * 1.5 - hub.x) else 1
		var gate_p: Vector2 = rect.position + Vector2(FENCE_STEP * (gate + 0.5), 0.0 if top else rect.size.y)
		var spots: Array = PLOT_SPOTS.map(func(s): return rect.position + s)
		_segments.append([hub, gate_p])
		_segments.append([gate_p, spots[0]])
		_segments.append([spots[0], spots[1]])
		(
			workplaces
			. append(
				{
					"kind": "plot",
					"profession": "farmer" if k >= -1 else "",
					"pos": rect.position + PLOT_IN_FENCE,
					"rect": rect,
					"spots": spots,
					"prop": "",
					"gate": gate,
					"gate_top": top,
				}
			)
		)


## Загон скотоводов за кругом жилищ: напротив делянок (или где придётся), калиткой к костру.
func _early_pen() -> void:
	var pen_size := Vector2(EARLY_PEN) * FENCE_STEP
	var ang0 := _plots_ang + PI if not workplaces.is_empty() else _rng.randf() * TAU
	for t in 8 * PEN_FARTHER.size():
		var ang := ang0 + TAU / 8.0 * ceili((t % 8) / 2.0) * (1.0 if t % 2 == 1 else -1.0)
		var dir := Vector2.from_angle(ang)
		var reach := absf(dir.x) * pen_size.x * 0.5 + absf(dir.y) * pen_size.y * 0.5
		var mid := ring_point(ang, _ring_out + PEN_OUT + PEN_FARTHER[t / 8]) + dir * reach
		var rect := Rect2((mid - pen_size * 0.5).round(), pen_size)
		var top := rect.get_center().y > 0.0
		var gate := Vector2(rect.position.x + FENCE_STEP * 1.5, rect.position.y if top else rect.end.y)
		if not _free_rect(rect):
			continue
		var k := _reachable(gate)
		if k < -1:
			continue
		_solids.append(rect)
		_trail_via_exit(k, gate)
		var spots: Array = PEN_SPOTS.map(func(s): return rect.position + s)
		_segments.append([gate, spots[0]])
		_segments.append([spots[0], spots[1]])
		workplaces.append(
			{"kind": "pen", "profession": "herder", "pos": gate, "rect": rect, "spots": spots, "prop": ""}
		)
		var kind: String = PEN_KINDS[_rng.randi_range(0, PEN_KINDS.size() - 1)]
		var herd: Array = []
		var inner := Rect2(rect.position + PEN_INNER_MARGIN, rect.size - PEN_INNER_MARGIN * 2.0)
		for a in _rng.randi_range(PEN_ANIMALS.x, PEN_ANIMALS.y):
			var p := inner.position + Vector2(_rng.randf() * inner.size.x, _rng.randf() * inner.size.y)
			herd.append({"kind": kind, "pos": p.round(), "flip": _rng.randf() < 0.5, "phase": _rng.randf() * 10.0})
		pens.append({"rect": rect, "nx": EARLY_PEN.x, "ny": EARLY_PEN.y, "gate": 1, "gate_top": top, "animals": herd})
		return


## Обжиговая яма гончаров — у жилищ, сразу за их кругом.
func _early_kiln() -> void:
	var a0 := _rng.randf() * TAU
	for t in EXIT_ANGLES * 2:
		var out := KILN_OUT + (0.0 if t < EXIT_ANGLES else KILN_OUT)
		var pos := ring_point(a0 + TAU * t / EXIT_ANGLES, _ring_out + out).round()
		var rect := Rect2(pos + KILN_RECT.position, KILN_RECT.size)
		var front := pos + Vector2(0, KILN_FRONT)
		if not _free_rect(rect):
			continue
		var k := _reachable(front)
		if k < -1:
			continue
		_solids.append(rect)
		_trail_via_exit(k, front)
		var spots: Array = KILN_SPOTS.map(func(s): return pos + s)
		_segments.append([front, spots[0]])
		_segments.append([front, spots[1]])
		workplaces.append(
			{"kind": "kiln", "profession": "potter", "pos": pos, "rect": rect, "spots": spots, "prop": "hearth_cold"}
		)
		return


## Место у леса: собиратели — у края поляны, охотники — в лесу; направление — где лес гуще (тропа не
## задевает построек). Леса рядом нет — ходят недалеко (OPEN_REACH). avoid — направление, от которого
## держаться подальше (тропа собирателей). Возвращает направление (INF — места нет).
func _early_forest_work(profession: String, reach_forest: float, reach_open: float, avoid: float) -> float:
	for k in REACH_TRIES:
		var ang := _forest_work_at(profession, reach_forest * k, reach_open * k, avoid)
		if ang != INF:
			return ang
	return INF


func _forest_work_at(profession: String, reach_forest: float, reach_open: float, avoid: float) -> float:
	var best := -1.0
	var best_ang := INF
	var best_target := Vector2.ZERO
	var best_k := -1
	for k in FOREST_DIRECTIONS:
		var ang := TAU * k / FOREST_DIRECTIONS
		if avoid != INF and absf(angle_difference(ang, avoid)) < HUNT_APART:
			continue
		var dir := Vector2.from_angle(ang)
		var woods := _forest_at(dir * (reach_forest - 20.0)) + _forest_at(dir * reach_forest)
		woods = (woods + _forest_at(dir * (reach_forest + 30.0))) / 3.0
		var target := (dir * (reach_forest if woods >= FOREST_EDGE else reach_open)).round()
		var rect := Rect2(target + FOREST_RECT.position, FOREST_RECT.size)
		if woods <= best or not _free_rect(rect):
			continue
		var e := _reachable(target)
		if e < -1:
			continue
		best = woods
		best_ang = ang
		best_target = target
		best_k = e
	if best_ang == INF:
		return INF
	var rect := Rect2(best_target + FOREST_RECT.position, FOREST_RECT.size)
	_solids.append(rect)
	_trail_via_exit(best_k, best_target)
	var spots: Array = FOREST_SPOTS.map(func(s): return best_target + s)
	for sp in spots:
		_segments.append([best_target, sp])
	workplaces.append(
		{"kind": "forest", "profession": profession, "pos": best_target, "rect": rect, "spots": spots, "prop": ""}
	)
	return best_ang


## Навес для сушки и следы деятельности — между жилищами и костром, не на тропах.
func _early_things(nd: int, steppe: bool) -> void:
	var things := ["brushwood", "basket_berries", "bones"]
	if nd >= 2:
		things.push_front("drying_rack")
	things.append("hide_frame")
	if steppe:
		things.append("hide_frame")
	if nd >= 4:
		things.append("basket_empty")
	var base := _rng.randf() * TAU
	for j in things.size():
		var kind: String = things[j]
		var flip := _rng.randf() < 0.5
		for t in EARLY_TRIES * 2:
			var ang := base + TAU * (j + 0.5) / things.size() + t * 0.31
			var k: float = RACK_RING[t % RACK_RING.size()] if kind == "drying_rack" else _rng.randf_range(0.4, 0.62)
			var r := _ring_in * k
			if kind == "drying_rack" and t >= EARLY_TRIES:
				r = _ring_out + RACK_OUT  # между жилищами и костром места нет — за кругом жилищ
			var pos := ring_point(ang, r).round()
			var rect := _early_foot(kind, pos)
			if not _dry_rect(rect) or not _fits_solids(rect.grow(1.0)) or _hits_trails(rect):
				continue
			objects.append({"kind": kind, "pos": pos, "rect": rect, "flip": flip, "flip_v": false})
			_solids.append(rect)
			break


## --- Столица (#154) ---


## Прямоугольник спрайта набора state kind с основанием pos и масштабом k (от костра).
static func capital_foot(kind: String, pos: Vector2, k := 1.0) -> Rect2:
	var foot: Array = CAPITAL_FOOT[kind]
	return Rect2(pos - foot[1] * k, foot[0] * k)


## Дом правителя (или шатёр вождя) за костром, знамя у крыльца (и тотем у шатра) — до жилищ, чтобы им
## досталось место в глубине стоянки.
func _early_capital_core(kind: String) -> void:
	capital = {"kind": kind}
	var house := "chief_house" if kind == "state" else "chief_hut"
	var k0 := CHIEF_HOUSE_SCALE if kind == "state" else 1.0
	# У воды за костром тесно: дальше от костра, затем дом поменьше (масштаб 1).
	var scales: Array = [k0, 1.0] if k0 != 1.0 else [k0]
	for k in scales:
		for r in CAPITAL_HOUSE_RS:
			for t in CAPITAL_HOUSE_TRIES:
				if capital.has("house"):
					break
				var ang := -PI * 0.5 + PI / 8.0 * ceili(t / 2.0) * (1.0 if t % 2 == 1 else -1.0)
				var base := ring_point(ang, r).round()
				var rect := capital_foot(house, base, k)
				if not _dry_rect(rect) or not _fits_solids(rect.grow(EARLY_GAP)):
					continue
				var door := (base * EARLY_DOOR).round()
				capital["house"] = {"kind": house, "base": base, "rect": rect, "scale": k, "door": door}
				_solids.append(rect)
	if not capital.has("house"):
		return
	var h: Dictionary = capital["house"]
	var half: float = h["rect"].size.x * 0.5
	var b: Vector2 = h["base"]
	# Знамя у крыльца (у дома — справа, у шатра — слева), тотем — с другой стороны входа.
	var sides := [1.0, -1.0] if kind == "state" else [-1.0, 1.0]
	var banner := _side_thing("banner_pole", b, half, sides)
	if not banner.is_empty():
		capital["banner"] = banner
	if kind == "chiefdom":
		var totem := _side_thing("totem", b, half, [-sides[0], sides[0]])
		if not totem.is_empty():
			capital["totem"] = totem


## Вещь kind сбоку от дома с основанием b и полушириной half: пробует стороны sides (1 — справа, −1 — слева).
func _side_thing(kind: String, b: Vector2, half: float, sides: Array) -> Dictionary:
	var w: float = CAPITAL_FOOT[kind][0].x
	for dy in CAPITAL_SIDE_DY:
		for t in CAPITAL_SIDE_TRIES:
			for sd in sides:
				var off := Vector2(sd * (half + CAPITAL_SIDE_GAP + w * 0.5 + CAPITAL_SIDE_STEP * t), dy)
				var pos := (b + off).round()
				var rect := capital_foot(kind, pos)
				if _dry_rect(rect) and _fits_solids(rect.grow(1.0)):
					_solids.append(rect)
					return {"pos": pos, "rect": rect}
	# По бокам места нет (вода, знамя) — перед домом, у входа, по бокам от костра.
	for off in CAPITAL_FRONT:
		for sd in sides:
			var pos := (b + Vector2(sd * off.x, off.y)).round()
			var rect := capital_foot(kind, pos)
			if _dry_rect(rect) and _fits_solids(rect.grow(1.0)):
				_solids.append(rect)
				return {"pos": pos, "rect": rect}
	return {}


## Капище (у государства — идол и два огня, у союза — круг менгиров с огнём) за кругом жилищ, тропа к нему.
func _early_shrine() -> void:
	var state: bool = capital.get("kind", "") == "state"
	var k := 1.0 if state else CHIEFDOM_SHRINE_SCALE
	var a0 := _rng.randf() * TAU
	for t in EXIT_ANGLES * SHRINE_RINGS:
		var out := SHRINE_OUT * (1 + t / EXIT_ANGLES)
		var pos := ring_point(a0 + TAU * t / EXIT_ANGLES, _ring_out + out).round()
		var rect := capital_foot("shrine_ground", pos, k)
		var front := pos + Vector2(0, rect.size.y * 0.5 + 2.0)
		if not _free_rect(rect):
			continue
		var e := _reachable(front)
		if e < -1:
			continue
		_solids.append(rect)
		_trail_via_exit(e, front)
		var sh := {"center": pos, "rect": rect, "scale": k, "fires": [], "menhirs": []}
		if state:
			sh["idol"] = pos + SHRINE_IDOL
			for f in SHRINE_FIRES:
				sh["fires"].append(pos + f * k)
		else:
			for m in MENHIRS:
				sh["menhirs"].append(pos + m)
			sh["fires"].append(pos + MENHIR_FIRE)
		capital["shrine"] = sh
		return


## Где встанет частокол: прямоугольник по FENCE_STEP вокруг жилищ, дома правителя, знамени и круга вещей у
## костра; места секций (с зазором) — в _walls, их обходят рабочие места и капище.
func _plan_palisade() -> void:
	var box := _early_foot("hearth", Vector2.ZERO)
	box = box.merge(Rect2(ring_point(PI, _ring_in), Vector2.ZERO)).merge(Rect2(ring_point(0.0, _ring_in), Vector2.ZERO))
	box = box.merge(Rect2(ring_point(-PI * 0.5, _ring_in), Vector2.ZERO)).merge(
		Rect2(ring_point(PI * 0.5, _ring_in), Vector2.ZERO)
	)
	for hh in houses:
		box = box.merge(hh.rect)
	for key in ["house", "banner"]:
		if capital.has(key):
			box = box.merge(capital[key]["rect"])
	box = box.grow(PALISADE_MARGIN)
	var nx := maxi(ceili(box.size.x / FENCE_STEP), PALISADE_MIN.x)
	var ny := maxi(ceili(box.size.y / FENCE_STEP), PALISADE_MIN.y)
	var tl := (box.get_center() - Vector2(nx, ny) * FENCE_STEP * 0.5).round()
	_pal = {"tl": tl, "nx": nx, "ny": ny}
	for row in [0, ny]:
		for i in nx:
			var pos := tl + Vector2(i * FENCE_STEP, row * FENCE_STEP)
			_walls.append(Rect2(pos + PALISADE_H_FOOT.position, PALISADE_H_FOOT.size).grow(EARLY_GAP))
	for col in [0, nx]:
		for j in ny:
			var pos := tl + Vector2(col * FENCE_STEP, j * FENCE_STEP)
			_walls.append(Rect2(pos + PALISADE_V_FOOT.position, PALISADE_V_FOOT.size).grow(EARLY_GAP))


## Частокол столицы раннего государства: прямоугольник секций по FENCE_STEP вокруг жилищ, дома правителя и
## вещей у костра. Секция не ставится в воду, на постройки и рабочие места; где секцию пересекает тропа —
## ворота (на горизонтальной стене, одни на несколько секций подряд) или проход (на вертикальной).
func _early_palisade() -> void:
	var tl: Vector2 = _pal["tl"]
	var nx: int = _pal["nx"]
	var ny: int = _pal["ny"]
	_walls = []
	var sections: Array = []
	var gates := 0
	for row in [0, ny]:
		var prev_gate := false
		for i in nx:
			var pos := tl + Vector2(i * FENCE_STEP, row * FENCE_STEP)
			var foot := Rect2(pos + PALISADE_H_FOOT.position, PALISADE_H_FOOT.size)
			if not _dry_rect(foot) or not _fits_solids(foot):
				prev_gate = false
				continue
			if _hits_trails(foot):
				if not prev_gate:
					sections.append({"kind": "palisade_gate", "pos": pos, "foot": foot})
					gates += 1
				prev_gate = true
				continue
			prev_gate = false
			sections.append({"kind": "palisade_h", "pos": pos, "foot": foot})
	for col in [0, nx]:
		for j in ny:
			var pos := tl + Vector2(col * FENCE_STEP, j * FENCE_STEP)
			var foot := Rect2(pos + PALISADE_V_FOOT.position, PALISADE_V_FOOT.size)
			if _dry_rect(foot) and _fits_solids(foot) and not _hits_trails(foot):
				sections.append({"kind": "palisade_v", "pos": pos, "foot": foot})
	# Ни одна тропа не пересекла стену — ворота в нижней стене, ближе к середине.
	if gates == 0:
		var best := -1
		for k in sections.size():
			var sc: Dictionary = sections[k]
			if sc["kind"] == "palisade_h" and sc["pos"].y > 0.0:
				if best < 0 or absf(sc["pos"].x + FENCE_STEP * 0.5) < absf(sections[best]["pos"].x + FENCE_STEP * 0.5):
					best = k
		if best >= 0:
			sections[best]["kind"] = "palisade_gate"
	for sc in sections:
		_solids.append(sc["foot"])
	capital["palisade"] = {"rect": Rect2(tl, Vector2(nx, ny) * FENCE_STEP), "sections": sections}


func _early_foot(kind: String, pos: Vector2) -> Rect2:
	var foot: Array = EARLY_FOOT[kind]
	return Rect2(pos - foot[1], foot[0])


## Нарисованная тропа a → b (и рёбра графа): чуть изогнутая ломаная (протоптана, а не проведена
## по линейке); если изгиб задел бы постройку или воду — прямая. Возвращает точки тропы.
func _early_trail(a: Vector2, b: Vector2) -> PackedVector2Array:
	if a == b:
		return PackedVector2Array()
	var pts := _trail_curve(a, b)
	if not _curve_ok(pts):
		pts = PackedVector2Array([a, b])
	paths.append({"points": pts, "width": TRAIL_WIDTH, "style": STYLE_TRAIL})
	for i in pts.size() - 1:
		_segments.append([pts[i], pts[i + 1]])
		_trails.append([pts[i], pts[i + 1]])
	return pts


## Изогнутая ломаная a → b: дуга (прогиб — доля длины, не больше TRAIL_BEND_MAX) и мелкая неровность.
func _trail_curve(a: Vector2, b: Vector2) -> PackedVector2Array:
	var pts := PackedVector2Array([a])
	var n := clampi(ceili(a.distance_to(b) / TRAIL_STEP), 1, TRAIL_PIECES)
	var bend := _rng.randf_range(-1.0, 1.0) * minf(a.distance_to(b) * TRAIL_BEND, TRAIL_BEND_MAX)
	var side := (b - a).orthogonal().normalized()
	for i in range(1, n):
		var t := float(i) / n
		var off := bend * sin(PI * t) + _rng.randf_range(-TRAIL_JITTER, TRAIL_JITTER)
		pts.append((a.lerp(b, t) + side * off).snapped(Vector2(0.5, 0.5)))
	pts.append(b)
	return pts


## Изогнутая тропа на суше и не задевает построек (кроме тех, у которых начинается и кончается).
func _curve_ok(pts: PackedVector2Array) -> bool:
	if pts.size() <= 2:
		return true
	var a := pts[0]
	var b := pts[pts.size() - 1]
	for i in pts.size() - 1:
		if not _dry_seg(pts[i], pts[i + 1]):
			return false
		for s in _solids:
			if s.grow(2.0).has_point(a) or s.grow(2.0).has_point(b):
				continue
			if seg_hits_rect(pts[i], pts[i + 1], s.grow(TRAIL_WIDTH * 0.5)):
				return false
	return true


func _dry_point(p: Vector2) -> bool:
	return not _dry.is_valid() or _dry.call(p)


## Весь прямоугольник на суше: каждая клетка мира под ним (если известна клетка params.cell) или точки
## сеткой не реже DRY_STEP.
func _dry_rect(r: Rect2) -> bool:
	if not _dry.is_valid():
		return true
	if _cell > 0.0:
		var a := ((r.position + _origin) / _cell).floor()
		var b := ((r.end + _origin) / _cell).floor()
		for x in range(int(a.x), int(b.x) + 1):
			for y in range(int(a.y), int(b.y) + 1):
				if not _dry_point((Vector2(x, y) + Vector2(0.5, 0.5)) * _cell - _origin):
					return false
		return _shore_rect(r)
	var nx := ceili(r.size.x / DRY_STEP)
	var ny := ceili(r.size.y / DRY_STEP)
	for i in nx + 1:
		for j in ny + 1:
			if not _dry_point(r.position + Vector2(r.size.x * i / nx, r.size.y * j / ny)):
				return false
	return true


## Прямоугольник не задевает реку (params.shore): точки сеткой не реже DRY_STEP, с краями.
func _shore_rect(r: Rect2) -> bool:
	if not _shore.is_valid():
		return true
	var nx := maxi(ceili(r.size.x / DRY_STEP), 1)
	var ny := maxi(ceili(r.size.y / DRY_STEP), 1)
	for i in nx + 1:
		for j in ny + 1:
			if not _shore.call(r.position + Vector2(r.size.x * i / nx, r.size.y * j / ny)):
				return false
	return true


## Тропа a → b (середина и оба края) не задевает реку (params.shore): точки не реже DRY_STEP.
func _shore_seg(a: Vector2, b: Vector2) -> bool:
	if not _shore.is_valid():
		return true
	var side := (b - a).orthogonal().normalized() * TRAIL_WIDTH * 0.5
	var n := maxi(ceili(a.distance_to(b) / DRY_STEP), 1)
	for i in n + 1:
		var p := a.lerp(b, float(i) / n)
		if not _shore.call(p) or not _shore.call(p + side) or not _shore.call(p - side):
			return false
	return true


## Вся тропа a → b (с её шириной) на суше: каждая клетка мира, через которую она идёт.
func _dry_seg(a: Vector2, b: Vector2) -> bool:
	if not _dry.is_valid():
		return true
	if _cell > 0.0:
		return _dry_cells_on(a, b) and _shore_seg(a, b)
	var n := maxi(ceili(a.distance_to(b) / DRY_STEP), 1)
	for i in n + 1:
		if not _dry_point(a.lerp(b, float(i) / n)):
			return false
	return true


## Все клетки мира, через которые идёт тропа a → b: её середина и оба края (полширины тропы поперёк).
## Клетка костра считается сушей: костёр стоит там, где стоит община.
func _dry_cells_on(a: Vector2, b: Vector2) -> bool:
	var home := (_origin / _cell).floor()
	var side := (b - a).orthogonal().normalized() * TRAIL_WIDTH * 0.5
	for off in [Vector2.ZERO, side, -side]:
		for cell in _cells_on_line((a + off + _origin) / _cell, (b + off + _origin) / _cell):
			if cell != home and not _dry_point((cell + Vector2(0.5, 0.5)) * _cell - _origin):
				return false
	return true


## Клетки сетки (единица — клетка), через которые проходит отрезок p → q (обход по клеткам, Amanatides–Woo).
static func _cells_on_line(p: Vector2, q: Vector2) -> Array:
	var cell := p.floor()
	var last := q.floor()
	var out: Array = [cell]
	var d := q - p
	var step := Vector2(signf(d.x), signf(d.y))
	var t_max := Vector2(INF, INF)
	var t_delta := Vector2(INF, INF)
	if d.x != 0.0:
		t_max.x = ((cell.x + (1.0 if d.x > 0.0 else 0.0)) - p.x) / d.x
		t_delta.x = absf(1.0 / d.x)
	if d.y != 0.0:
		t_max.y = ((cell.y + (1.0 if d.y > 0.0 else 0.0)) - p.y) / d.y
		t_delta.y = absf(1.0 / d.y)
	var guard := int(absf(last.x - cell.x) + absf(last.y - cell.y)) + 2
	while cell != last and guard > 0:
		guard -= 1
		if t_max.x < t_max.y:
			cell.x += step.x
			t_max.x += t_delta.x
		else:
			cell.y += step.y
			t_max.y += t_delta.y
		out.append(cell)
	return out


func _forest_at(p: Vector2) -> float:
	return float(_forest.call(p)) if _forest.is_valid() else 0.0


## Задевает ли тропа a → b постройки (кроме той, у которой она начинается, и — если own_end — той,
## у которой кончается).
func _seg_hits_solids(a: Vector2, b: Vector2, own_end := true) -> bool:
	for s in _solids:
		if s.grow(2.0).has_point(a) or (own_end and s.grow(2.0).has_point(b)):
			continue
		if seg_hits_rect(a, b, s.grow(TRAIL_WIDTH * 0.5)):
			return true
	return false


func _hits_trails(rect: Rect2) -> bool:
	var g := rect.grow(TRAIL_WIDTH * 0.5)
	for t in _trails:
		if seg_hits_rect(t[0], t[1], g):
			return true
	return false


## Пересекает ли отрезок a → b прямоугольник r.
static func seg_hits_rect(a: Vector2, b: Vector2, r: Rect2) -> bool:
	if r.has_point(a) or r.has_point(b):
		return true
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false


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

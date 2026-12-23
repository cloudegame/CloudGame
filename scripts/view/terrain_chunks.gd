extends Node2D
## Детальная местность вблизи на настоящей карте мира (#34).
##
## Когда камера приближается, из-под гладкой карты проступает местность из лаборатории природы:
## земля с реалистичными переходами биомов (terrain.gdshader по полю параметров клеток, формулы — ecotone.gd),
## море с волнами (sea.gdshader), озёра (lake.gdshader), реки (river.gdshader на Line2D),
## деревья, кусты, камни и трава со спрайтами художника, которые качаются от ветра (wind_sway.gdshader).
##
## Мир делится на участки местности по CHUNK_CELLS клеток. Строятся только участки в кадре
## (и запас вокруг), ушедшие далеко с экрана — выгружаются. Построение идёт по частям с бюджетом
## времени на кадр, ближние к центру экрана — первыми; пока участок не готов, под ним видна карта.
##
## Узел масштабирован: внутри — «пиксели местности», клетка мира = LAB_CELL_PX (как в лаборатории природы),
## поэтому деревья, трава и узоры земли того же размера относительно клетки, что и в лаборатории.
## Только отображение: мир (scripts/sim) только читается.

const TerrainField = preload("res://scripts/view/terrain_field.gd")
const Ecotone = preload("res://scripts/view/ecotone.gd")
const NatureNoise = preload("res://scripts/view/nature_noise.gd")

const SHADER_TERRAIN := preload("res://assets/shaders/terrain.gdshader")
const SHADER_SEA := preload("res://assets/shaders/sea.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")
const SHADER_RIVER := preload("res://assets/shaders/river.gdshader")
const SHADER_WIND := preload("res://assets/shaders/wind_sway.gdshader")

const LAB_CELL_PX := 32.0  # клетка мира в пикселях местности (как клетка поля в лаборатории природы)
const CHUNK_CELLS := 8  # сторона участка местности в клетках
const FIELD_MARGIN := 2  # клеток поля вокруг участка: B-сплайн читает соседей, стыки участков без швов
const LOAD_MARGIN := 1  # участков вокруг кадра, которые строятся заранее
const KEEP_MARGIN := 2  # участки дальше стольких от кадра выгружаются (запас, чтобы не строить заново у края)
const GRID_PX := 8.0  # шаг сетки участка: поле для растений, карты глубины моря и формы озёр, маска воды

# Растения — как в лаборатории переходов (ecotone_lab.gd).
const TREE_STEP := 13.0  # шаг сетки кандидатов для деревьев, пиксели местности
const GRASS_STEP := 8.0  # шаг для травы, кустов и камней
const TREE_JITTER := 5.0
const GRASS_JITTER := 3.5
const SINGLE_TREE := 0.05  # одиночные деревья среди степи (доля от лесистости)
const SPRITE_SCALE := 1.0 / 3.0
const CLEAR_GRASS := 0.55  # трава на поляне стоянки не растёт ближе этой доли радиуса (вытоптана)
const GRASS_ZOOM := 0.75  # трава-спрайты строятся и видны с этого масштаба местности (вдали меньше пикселя)
const SEA_DEPTH := 0.22  # перепад высоты поля до «глубокого» моря

# Перевод данных клетки мира в параметры поля (ecotone.gd: все параметры 0..1).
# Температура генератора (°C) → климатическая температура поля: точки ломаной [°C, 0..1].
# Ледник генератора (−14 °C) — снег, граница тундры и тайги (−7 °C) — середина лесотундры,
# тайга до 2 °C — густой хвойный лес, дальше смешанный и широколиственный.
# Тропики (#77): граница тропиков генератора (20 °C, biomes.gd) — середина Ecotone.TROPIC_TE (0,8),
# поэтому джунгли и саванна начинаются там же, где на карте, а широколиственный лес остаётся лесом.
const TEMP_POINTS := [
	[-20.0, -0.1], [-14.0, 0.04], [-7.0, 0.2], [2.0, 0.38], [9.0, 0.55], [16.0, 0.72], [20.0, 0.8], [30.0, 1.0]
]
const DESERT_M_K := 0.25  # влажность поля в пустыне генератора = влажность × это (пески)
const STEPPE_M := Vector2(0.22, 0.4)  # влажность поля в степи: от сухой степи до лесостепи
const STEPPE_WORLD_M := 0.45  # самая влажная степь генератора
const FOREST_MIN := 0.05  # лесистость, с которой влажность поля подгоняется под лес генератора
const DRY_LAND_MAX_M := 0.4  # без леса влажность поля не выше этой (иначе на степи вырастут рощи)
const SWAMP_FIELD_M := 0.86  # влажность поля в болоте генератора
# Влажность поля в джунглях генератора: сплошной тропический лес, но ещё не болото (Ecotone.SWAMP_M от 0,72).
const JUNGLE_FIELD_M := 0.74
# Температура поля в жаркой пустыне генератора (она бывает и от 16 °C): «жаркая» для поля — пустыня с кактусами,
# колючими кустами и рыжими камнями, как в лаборатории (верх Ecotone.TROPIC_TE).
const HOT_DESERT_FIELD_TE := 0.86
# Плодородие поля 0 — метка солончака (Ecotone.SALT_FERT, котловины солёных озёр, #55). У остальной суши
# плодородие не ниже этого: иначе бедные почвы пустынь генератора (0–0,01) рисовались бы солончаком.
const MIN_LAND_FERT := 0.015
const RIVER_MIN_PX := 7.0  # самая тонкая река, пиксели местности
const RIVER_BANK_PX := 4.0  # растения не ближе стольких пикселей к воде реки
const RIVER_CURVE_POINTS := 8  # точек в кривой ширины реки
# До какого расстояния от воды рек river_gap отвечает точно (дальше — «далеко», INF), пиксели местности.
const RIVER_GAP_REACH := 64.0
const LAKE_EDGE := -0.35  # форма озера ниже этого — суша, где растут растения
const LAKE_WOBBLE := 1.6  # изрезанность берега озера шумом (иначе у озёр из ровных рядов клеток прямые берега)
const LAKE_WOBBLE_PX := 40.0  # размер изгибов берега, пиксели местности
const LAKE_STEP_MS := 3.0  # один шаг построения озера: считать ряды формы, пока не прошло столько мс

const SPRITES := {
	"fir": ["res://assets/sprites/nature/tree_fir.svg", Vector2(48, 108)],
	"pine": ["res://assets/sprites/nature/tree_pine.svg", Vector2(48, 108)],
	"birch": ["res://assets/sprites/nature/tree_birch.svg", Vector2(48, 108)],
	"oak": ["res://assets/sprites/nature/tree_oak.svg", Vector2(60, 112)],
	"bush": ["res://assets/sprites/nature/bush.svg", Vector2(36, 48)],
	"shrub": ["res://assets/sprites/settlement/shrub_tint.svg", Vector2(36, 47)],
	"grass_a": ["res://assets/sprites/settlement/grass_tint_a.svg", Vector2(20, 32)],
	"grass_b": ["res://assets/sprites/settlement/grass_tint_b.svg", Vector2(12, 20)],
	"feather": ["res://assets/sprites/nature/grass_dry.svg", Vector2(20, 30)],
	"reeds": ["res://assets/sprites/nature/reeds.svg", Vector2(20, 52)],
	"rock": ["res://assets/sprites/nature/rock.svg", Vector2(24, 30)],
	"daisy": ["res://assets/sprites/settlement/flowers_daisy.svg", Vector2(21, 36)],
	"buttercup": ["res://assets/sprites/settlement/flowers_buttercup.svg", Vector2(21, 36)],
	"cornflower": ["res://assets/sprites/settlement/flowers_cornflower.svg", Vector2(21, 36)],
	"fireweed": ["res://assets/sprites/settlement/flowers_fireweed.svg", Vector2(21, 36)],
	# Тропики (#57, #77): точки основания — как в лаборатории переходов (ecotone_lab.gd).
	"jungle": ["res://assets/sprites/nature/tree_jungle.svg", Vector2(72, 146)],
	"jungle_low": ["res://assets/sprites/nature/tree_jungle_low.svg", Vector2(48, 88)],
	"palm": ["res://assets/sprites/nature/palm.svg", Vector2(50, 124)],
	"acacia": ["res://assets/sprites/nature/tree_acacia.svg", Vector2(66, 100)],
	"fern": ["res://assets/sprites/nature/fern.svg", Vector2(30, 38)],
	"thorn": ["res://assets/sprites/nature/shrub_thorn.svg", Vector2(30, 40)],
	"cactus": ["res://assets/sprites/nature/cactus.svg", Vector2(27, 78)],
}
const GRASS_LUSH := Color("8fb558")
const GRASS_STEPPE := Color("d2b86c")
const GRASS_DESERT := Color("c9b27a")
const GRASS_TUNDRA := Color("a09a72")
const SHRUB_GREEN := Color("8fb558")
const SHRUB_DRY := Color("b8b878")
# Тропики — числа и цвета из лаборатории переходов художника (ecotone_lab.gd, #57).
const GRASS_SAVANNA := Color("e6c46a")  # трава саванны золотистая
const ROCK_DESERT := Color("e0b48c")  # камни жаркой пустыни
const JUNGLE_TINTS := [Color(1, 1, 1), Color(0.82, 0.94, 0.86), Color(0.94, 1.0, 0.8), Color(0.76, 0.86, 0.8)]
const ACACIA_P := 0.03  # вероятность акации в клетке сетки деревьев при полной густоте
const PALM_BEACH_P := 0.05  # пальмы на тропическом пляже
const FERN_P := 0.09  # папоротники в просветах джунглей
const THORN_P := 0.012  # колючие кусты саванны и пустыни
const CACTUS_P := 0.006  # кактусы жаркой пустыни
const HAMADA_ROCK_P := 0.02  # камни каменистой пустыни
# Солёное озеро (#55): молочно-бирюзовая вода и белая соляная кайма — параметры lake.gdshader
# из лаборатории переходов художника (ecotone_lab.gd, SALT_LAKE).
const SALT_LAKE := {
	"color_shallow": Color("a9d6cc"),
	"color_deep": Color("5fa3a6"),
	"color_sky": Color("e4f2f0"),
	"color_shore": Color("f4f1e6"),
	"lily_amount": 0.0,
	"salt": 1.0,
}


## Кусок земли или воды участка: рисует прямоугольник в общих координатах местности,
## поэтому шум шейдеров (рощи, трава, волны) не рвётся на границах участков.
class Piece:
	extends Node2D
	var rect := Rect2()
	var tex: Texture2D
	var src := Rect2()  # часть картинки (в текселях); пусто — вся картинка

	func _draw() -> void:
		if tex != null and src.has_area():
			draw_texture_rect_region(tex, rect, src, Color.WHITE, false, false)  # без сжатия UV: кромки соседей совпадают
		elif tex != null:
			draw_texture_rect(tex, rect, false)
		else:
			draw_rect(rect, Color.WHITE)


var world
var map_data
var chunks_x := 0
var chunks_y := 0
var chunk_px := 0.0  # сторона участка в пикселях местности
## Построенные участки: Vector2i → {ground, water, plants, grass, trees_done, grass_done, sprites, ms}.
var loaded := {}
var wanted: Array = []  # участки, которые нужны сейчас (ближние к центру — первыми)
var in_view := {}  # участки прямо в кадре (без запаса): только для них строится трава
var detail_zoom := 0.0  # масштаб камеры в пикселях экрана на пиксель местности
var build_ms_total := 0.0  # сколько миллисекунд ушло на построение (для замеров)
var sprite_count := 0  # спрайтов растений во всех построенных участках

var _seed := 0
var _f_m := PackedFloat32Array()  # параметры поля по клеткам всей карты
var _f_t := PackedFloat32Array()
var _f_h := PackedFloat32Array()
var _f_fert := PackedFloat32Array()
var _lake_s := PackedFloat32Array()  # +1 — клетка озера, -1 — нет (сглаживается B-сплайном)
var _lake_id := PackedInt32Array()  # номер озера в клетке (-1 — не озеро)
var _lake_rects: Array = []  # Rect2i клеток каждого озера
## Группы озёр: соседние озёра, чьи прямоугольники (с запасом FIELD_MARGIN) пересекаются, рисуются одним
## куском воды — иначе в пересечении вода легла бы дважды и вышел бы светлый прямоугольник (#78).
var _lake_group := PackedInt32Array()  # номер озера → номер группы
var _group_rects: Array = []  # Rect2i клеток куска воды группы (с запасом; группы не пересекаются)
var _lake_salt: Array = []  # номер озера → солёное ли (#55)
var _group_salt: Array = []  # номер группы → есть ли в ней солёное озеро (кусок воды рисуется солёным)
var _lake_pieces := {}  # номер группы → построенный кусок воды (рисуется целиком, без швов по участкам)
var _lake_builds := {}  # номер группы → недостроенный кусок (форма считается по рядам за несколько шагов)
var _river_pts := {}  # участок → Array[[точка, радиус]] (пиксели местности)
var _river_segs := {}  # участок → Array[[a, b, полуширина в a, в b]] отрезков русел рядом (пиксели местности)
var _ground_layer: Node2D
var _water_layer: Node2D
var _river_layer: Node2D
var _decal_layer: Node2D  # следы на земле (площадки стоянок): над землёй и водой, под растениями
var _plant_layer: Node2D
## Поляны (пиксели местности): Vector3(x, y, радиус). Деревья, кусты и камни внутри радиуса не видны,
## трава — внутри CLEAR_GRASS радиуса (стоянки общин, #116). Поляна поселения по его планировке — словарь (cleared).
var _clearings: Array = []
var _wind: ShaderMaterial
var _textures := {}
var _white: ImageTexture
var _view_center := Vector2.ZERO
var _placed := 0  # спрайтов поставлено (счётчик для участка)


## Подготовить местность для мира w (map — MapData с реками). scale — пикселей мира на пиксель местности.
func setup(w, data, world_cell_px: float) -> void:
	world = w
	map_data = data
	var m = w.map
	_seed = int(w.params.seed_value)
	scale = Vector2.ONE * (world_cell_px / LAB_CELL_PX)
	chunks_x = (m.width + CHUNK_CELLS - 1) / CHUNK_CELLS
	chunks_y = (m.height + CHUNK_CELLS - 1) / CHUNK_CELLS
	chunk_px = CHUNK_CELLS * LAB_CELL_PX
	_ground_layer = Node2D.new()
	_water_layer = Node2D.new()
	_river_layer = Node2D.new()
	_decal_layer = Node2D.new()
	_plant_layer = Node2D.new()
	_plant_layer.y_sort_enabled = true
	for layer in [_ground_layer, _water_layer, _river_layer, _decal_layer, _plant_layer]:
		add_child(layer)
	_wind = ShaderMaterial.new()
	_wind.shader = SHADER_WIND
	_build_field_cells()
	_build_lake_ids()
	_build_lake_groups()
	_build_rivers()


## Добавить узел в слой растений (сортировка по y вместе с деревьями): так звери прячутся за стволами.
## Координаты узла — пиксели местности.
func add_sorted(node: Node2D) -> void:
	_plant_layer.add_child(node)


## Добавить узел в слой следов на земле (над землёй, водой и реками, под растениями). Координаты — пиксели местности.
func add_decal(node: Node2D) -> void:
	_decal_layer.add_child(node)


## Поляны: list — Vector3(x, y, радиус) в пикселях местности. Растения на полянах скрываются
## (и в построенных участках, и в тех, что построятся потом); с ушедших полян — снова видны.
func set_clearings(list: Array) -> void:
	var touched: Array = _clearings + list
	_clearings = list.duplicate()
	for key in loaded:
		var c: Dictionary = loaded[key]
		var rect: Rect2 = c["rect"]
		var hit := false
		for v in touched:
			if v is Vector3 and rect.grow(v.z).has_point(Vector2(v.x, v.y)):
				hit = true
				break
			if v is Dictionary and rect.intersects(v["bounds"]):
				hit = true
				break
		if not hit:
			continue
		var plants: Node2D = c["plants"]
		var grass: Node2D = c["grass"]
		for s in plants.get_children():
			if s != grass:
				s.visible = not cleared(s.position, false)
		for s in grass.get_children():
			s.visible = not cleared(s.position, true)


## Попадает ли точка p (пиксели местности) на поляну; трава (is_grass) — только у самой середины круга.
## Поляна — круг Vector3(x, y, радиус) или поляна по планировке поселения (словарь: bounds — где она,
## rects и grass — прямоугольники без деревьев и кустов / без травы, segs — тропы [a, b], вдоль которых
## деревьев и кустов нет на r, травы — на grass_r).
func cleared(p: Vector2, is_grass: bool) -> bool:
	for v in _clearings:
		if v is Vector3:
			var r: float = v.z * (CLEAR_GRASS if is_grass else 1.0)
			if p.distance_squared_to(Vector2(v.x, v.y)) <= r * r:
				return true
		elif v["bounds"].has_point(p) and _in_layout_clearing(v, p, is_grass):
			return true
	return false


static func _in_layout_clearing(v: Dictionary, p: Vector2, is_grass: bool) -> bool:
	for r in v["grass"] if is_grass else v["rects"]:
		if r.has_point(p):
			return true
	var rr: float = v["grass_r"] if is_grass else v["r"]
	for s in v["segs"]:
		if Geometry2D.get_closest_point_to_segment(p, s[0], s[1]).distance_squared_to(p) <= rr * rr:
			return true
	return false


## Поле параметров каждой клетки мира (то, что ест terrain.gdshader и Ecotone.describe).
func _build_field_cells() -> void:
	var m = world.map
	var n: int = m.cell_count()
	_f_m.resize(n)
	_f_t.resize(n)
	_f_h.resize(n)
	_f_fert.resize(n)
	_lake_s.resize(n)
	var sea: float = world.params.sea_level
	for i in n:
		var v := cell_field(m, i, sea)
		_f_m[i] = v.x
		_f_t[i] = v.y
		_f_h[i] = v.z
		_f_fert[i] = v.w
		_lake_s[i] = 1.0 if (m.water[i] & m.WATER_LAKE) != 0 else -1.0


## Озёра генератора по отдельности (связные области клеток озера).
func _build_lake_ids() -> void:
	var m = world.map
	var w: int = m.width
	_lake_id.resize(m.cell_count())
	_lake_id.fill(-1)
	for start in m.cell_count():
		if _lake_s[start] <= 0.0 or _lake_id[start] >= 0:
			continue
		var id := _lake_rects.size()
		_lake_salt.append(m.is_salt_lake(start))
		var r := Rect2i(start % w, start / w, 1, 1)
		var stack := [start]
		_lake_id[start] = id
		while not stack.is_empty():
			var i: int = stack.pop_back()
			var x := i % w
			var y := i / w
			r = r.expand(Vector2i(x, y)).expand(Vector2i(x + 1, y + 1))
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= m.height:
					continue
				var j: int = ny * w + nx
				if _lake_s[j] > 0.0 and _lake_id[j] < 0:
					_lake_id[j] = id
					stack.append(j)
		_lake_rects.append(r)


## Соседние озёра — в группы: прямоугольники кусков воды разных групп не пересекаются.
## Прямоугольник группы — общий охватывающий, поэтому сливаем, пока есть пересечения.
func _build_lake_groups() -> void:
	var groups: Array = []  # [Rect2i, [номера озёр]]
	for id in _lake_rects.size():
		groups.append([_lake_rects[id].grow(FIELD_MARGIN), [id]])
	var merged := true
	while merged:
		merged = false
		for a in groups.size():
			for b in range(groups.size() - 1, a, -1):
				if groups[a][0].intersects(groups[b][0]):
					groups[a][0] = groups[a][0].merge(groups[b][0])
					groups[a][1].append_array(groups[b][1])
					groups.remove_at(b)
					merged = true
	_lake_group.resize(_lake_rects.size())
	_group_rects = []
	_group_salt = []
	for g in groups.size():
		_group_rects.append(groups[g][0])
		var salt := false
		for id in groups[g][1]:
			_lake_group[id] = g
			salt = salt or _lake_salt[id]
		_group_salt.append(salt)


## Параметры поля клетки i: x влажность, y температура, z высота, w плодородие (0..1, как в ecotone.gd).
## Подобраны так, чтобы местность совпадала с биомами генератора: лес там, где у генератора лес,
## пустыня — где пустыня, снег — где снега и ледники. Высота: уровень моря мира → Ecotone.SEA_LEVEL.
static func cell_field(m, i: int, sea_level: float) -> Vector4:
	var h: float = m.heights[i]
	var alt := clampf((h - sea_level) / (1.0 - sea_level), 0.0, 1.0)
	var fh: float
	if h >= sea_level:
		fh = Ecotone.SEA_LEVEL + alt * (1.0 - Ecotone.SEA_LEVEL)
	else:
		fh = Ecotone.SEA_LEVEL * clampf(1.0 + (h - sea_level) / (1.0 + sea_level), 0.0, 1.0)
	# Температура генератора уже с поправкой на высоту; ecotone.gd сам охлаждает с высотой, поэтому добавляем её.
	var te := temperature_to_field(m.temperature[i])
	if m.biome[i] == m.BIOME_HOT_DESERT:
		te = maxf(te, HOT_DESERT_FIELD_TE)
	var ft := te + alt * Ecotone.LAPSE
	var wm: float = m.moisture[i]
	var fm := minf(wm, DRY_LAND_MAX_M)
	var forest: float = m.forest[i]
	if forest >= FOREST_MIN:
		# Лесистость генератора → влажность, при которой ecotone.gd даёт столько же леса.
		fm = Ecotone.FOREST_M.x + (Ecotone.FOREST_M.y - Ecotone.FOREST_M.x) * forest
	match m.biome[i]:
		m.BIOME_SWAMP:
			fm = maxf(wm, SWAMP_FIELD_M)
		m.BIOME_DESERT, m.BIOME_HOT_DESERT:
			fm = wm * DESERT_M_K
		m.BIOME_JUNGLE:
			fm = maxf(fm, JUNGLE_FIELD_M)
		m.BIOME_STEPPE:
			fm = minf(fm, lerpf(STEPPE_M.x, STEPPE_M.y, clampf(wm / STEPPE_WORLD_M, 0.0, 1.0)))
			fm = maxf(fm, STEPPE_M.x)
	if (m.water[i] & (m.WATER_SEA | m.WATER_LAKE)) != 0:
		fm = wm
	# Плодородие 0 — солончак (Ecotone.SALT_FERT): сухое дно бессточной котловины и берег солёного озера (#55);
	# у остальной суши — не ниже MIN_LAND_FERT (#77).
	var salt: bool = m.salt_flat[i] == 1 or m.is_salt_lake(i)
	var fert: float = 0.0 if salt else maxf(m.fertility[i], MIN_LAND_FERT)
	return Vector4(clampf(fm, 0.0, 1.0), clampf(ft, 0.0, 1.0), clampf(fh, 0.0, 1.0), fert)


## Климатическая температура поля (0 — полюс, 1 — жаркая пустыня) по температуре генератора, °C.
static func temperature_to_field(t: float) -> float:
	var pts: Array = TEMP_POINTS
	if t <= pts[0][0]:
		return pts[0][1]
	for k in range(1, pts.size()):
		if t <= pts[k][0]:
			return lerpf(pts[k - 1][1], pts[k][1], (t - pts[k - 1][0]) / (pts[k][0] - pts[k - 1][0]))
	return pts[pts.size() - 1][1]


## Реки — линии с river.gdshader по сглаженным руслам карты; точки рек раскладываются по участкам
## (по ним растения обходят воду).
func _build_rivers() -> void:
	for r in map_data.rivers.size():
		var path: PackedVector2Array = map_data.rivers[r]
		var widths: PackedFloat32Array = map_data.river_widths[r]
		if path.size() < 2:
			continue
		var pts := PackedVector2Array()
		var max_w := 0.0
		for k in path.size():
			pts.append(path[k] * LAB_CELL_PX)
			max_w = maxf(max_w, widths[k] * LAB_CELL_PX)
		var line_w := maxf(max_w, RIVER_MIN_PX)
		var curve := Curve.new()
		for q in RIVER_CURVE_POINTS:
			var t := float(q) / float(RIVER_CURVE_POINTS - 1)
			var k := int(t * (path.size() - 1))
			curve.add_point(Vector2(t, clampf(maxf(widths[k] * LAB_CELL_PX, RIVER_MIN_PX) / line_w, 0.0, 1.0)))
		var line := Line2D.new()
		line.points = pts
		line.width = line_w
		line.width_curve = curve
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture = _white_texture()
		var length := 0.0
		for k in range(1, pts.size()):
			length += pts[k - 1].distance_to(pts[k])
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_RIVER
		mat.set_shader_parameter("width_px", line_w)
		var ending: String = map_data.river_ends[r]
		mat.set_shader_parameter("length_uv", length / line_w if ending == "sea" or ending == "lake" else 0.0)
		line.material = mat
		_river_layer.add_child(line)
		_add_river_segs(pts, widths, curve, line_w, length)
		for k in pts.size():
			var rad := maxf(widths[k] * LAB_CELL_PX, RIVER_MIN_PX) * 0.5 + RIVER_BANK_PX
			var p := pts[k]
			var c0 := Vector2i(floori((p.x - rad) / chunk_px), floori((p.y - rad) / chunk_px))
			var c1 := Vector2i(floori((p.x + rad) / chunk_px), floori((p.y + rad) / chunk_px))
			for cy in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					var key := Vector2i(cx, cy)
					if not _river_pts.has(key):
						_river_pts[key] = []
					_river_pts[key].append([p, rad])


## Отрезки русла pts по участкам (для river_gap): полуширина воды в точке — как у линии реки (кривая ширины
## по доле длины и по номеру точки — что шире) и не меньше половины расхода.
func _add_river_segs(pts: PackedVector2Array, widths: PackedFloat32Array, curve: Curve, line_w: float, length: float):
	var half := PackedFloat32Array()
	var walked := 0.0
	var last := maxi(pts.size() - 1, 1)
	for k in pts.size():
		if k > 0:
			walked += pts[k - 1].distance_to(pts[k])
		var by_len := curve.sample(walked / maxf(length, 0.001))
		var by_idx := curve.sample(float(k) / last)
		half.append(maxf(maxf(by_len, by_idx) * line_w, widths[k] * LAB_CELL_PX) * 0.5)
	for k in range(1, pts.size()):
		var a := pts[k - 1]
		var b := pts[k]
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(maxf(half[k - 1], half[k]) + RIVER_GAP_REACH)
		var c0 := Vector2i(floori(box.position.x / chunk_px), floori(box.position.y / chunk_px))
		var c1 := Vector2i(floori(box.end.x / chunk_px), floori(box.end.y / chunk_px))
		for cy in range(c0.y, c1.y + 1):
			for cx in range(c0.x, c1.x + 1):
				var key := Vector2i(cx, cy)
				if not _river_segs.has(key):
					_river_segs[key] = []
				_river_segs[key].append([a, b, half[k - 1], half[k]])


## Расстояние от точки p (пиксели местности) до воды рек, как они нарисованы: 0 и меньше — в воде.
## Точно до RIVER_GAP_REACH; дальше от рек — INF. Озёра и море — по клеткам карты (map.water), здесь их нет.
func river_gap(p: Vector2) -> float:
	var best := INF
	for s in _river_segs.get(Vector2i(floori(p.x / chunk_px), floori(p.y / chunk_px)), []):
		var a: Vector2 = s[0]
		var ab: Vector2 = s[1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t) - lerpf(s[2], s[3], t)
		best = minf(best, d)
	return best if best <= RIVER_GAP_REACH else INF


# ---------- Какие участки нужны ----------


## Участки, которые пересекает прямоугольник rect (пиксели местности), с запасом margin участков вокруг,
## в пределах карты. Ближние к центру прямоугольника — первыми.
static func chunks_in_rect(rect: Rect2, margin: int, size_px: float, count_x: int, count_y: int) -> Array:
	var x0 := maxi(0, floori(rect.position.x / size_px) - margin)
	var y0 := maxi(0, floori(rect.position.y / size_px) - margin)
	var x1 := mini(count_x - 1, floori(rect.end.x / size_px) + margin)
	var y1 := mini(count_y - 1, floori(rect.end.y / size_px) + margin)
	var center := rect.get_center() / size_px - Vector2(0.5, 0.5)
	var out: Array = []
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			out.append(Vector2i(cx, cy))
	out.sort_custom(func(a, b): return Vector2(a).distance_squared_to(center) < Vector2(b).distance_squared_to(center))
	return out


## Новое положение камеры: view — видимая часть мира (пиксели мира), z — масштаб камеры.
## active = false — местность не нужна (камера далеко): всё выгружается.
func update_view(view: Rect2, z: float, active: bool) -> void:
	detail_zoom = z * scale.x
	if not active:
		wanted = []
		in_view = {}
		for key in loaded.keys():
			_unload(key)
		for id in _lake_pieces:
			_water_layer.remove_child(_lake_pieces[id])
			_lake_pieces[id].free()
		_lake_pieces.clear()
		_lake_builds.clear()
		return
	var rect := Rect2(view.position / scale.x, view.size / scale.x)
	_view_center = rect.get_center()
	wanted = chunks_in_rect(rect, LOAD_MARGIN, chunk_px, chunks_x, chunks_y)
	in_view = {}
	for key in chunks_in_rect(rect, 0, chunk_px, chunks_x, chunks_y):
		in_view[key] = true
	var keep := {}
	for key in chunks_in_rect(rect, KEEP_MARGIN, chunk_px, chunks_x, chunks_y):
		keep[key] = true
	var unloaded := false
	for key in loaded.keys():
		if not keep.has(key):
			_unload(key)
			unloaded = true
	if unloaded:
		_unload_far_lakes()
	var show_grass := detail_zoom >= GRASS_ZOOM
	for key in loaded:
		var g: Node2D = loaded[key]["grass"]
		if g.visible != show_grass:
			g.visible = show_grass


## Земля всех участков в кадре построена (карту под местностью можно не рисовать).
func ground_ready() -> bool:
	for key in in_view:
		if not loaded.has(key):
			return false
	return not in_view.is_empty() and _lake_builds.is_empty()


## Строить нужные участки, пока не кончится бюджет budget_ms (хотя бы один шаг за вызов).
## Возвращает true, если всё нужное уже построено.
func process_jobs(budget_ms: float) -> bool:
	var start := Time.get_ticks_usec()
	var need_grass := detail_zoom >= GRASS_ZOOM
	while true:
		var job := _next_job(need_grass)
		if job.is_empty():
			return true
		var t0 := Time.get_ticks_usec()
		match job[1]:
			"ground":
				_build_ground(job[0])
			"trees":
				_plant_trees(job[0])
			"grass":
				_plant_ground_cover(job[0])
			"lake":
				_continue_lake(job[0])
		build_ms_total += (Time.get_ticks_usec() - t0) / 1000.0
		if (Time.get_ticks_usec() - start) / 1000.0 >= budget_ms:
			return _next_job(need_grass).is_empty()
	return true


## Следующий шаг: сначала земля всех нужных участков (чтобы под камерой не было дыр), потом озёра,
## потом деревья, потом трава.
func _next_job(need_grass: bool) -> Array:
	for key in wanted:
		if not loaded.has(key):
			return [key, "ground"]
	for g in _lake_builds:
		return [g, "lake"]
	for key in wanted:
		if not loaded[key]["trees_done"]:
			return [key, "trees"]
	if need_grass:
		for key in wanted:
			if in_view.has(key) and not loaded[key]["grass_done"]:
				return [key, "grass"]
	return []


func _unload(key: Vector2i) -> void:
	var c: Dictionary = loaded[key]
	sprite_count -= int(c["sprites"])
	for k in ["ground", "water", "plants"]:
		var node: Node = c[k]
		if node != null:
			node.get_parent().remove_child(node)
			node.free()  # участок уже вне дерева сцены: освобождаем сразу
	loaded.erase(key)


# ---------- Построение участка ----------


## Прямоугольник участка в пикселях местности (последний участок у края карты может быть неполным).
func chunk_rect(key: Vector2i) -> Rect2:
	var m = world.map
	var x0 := key.x * CHUNK_CELLS
	var y0 := key.y * CHUNK_CELLS
	var w := mini(CHUNK_CELLS, m.width - x0)
	var h := mini(CHUNK_CELLS, m.height - y0)
	return Rect2(Vector2(x0, y0) * LAB_CELL_PX, Vector2(w, h) * LAB_CELL_PX)


## Поле участка с запасом FIELD_MARGIN клеток (у края карты — повтор крайних клеток).
func chunk_field(key: Vector2i) -> TerrainField:
	var m = world.map
	var size := CHUNK_CELLS + FIELD_MARGIN * 2
	var f := TerrainField.new(size, size, LAB_CELL_PX)
	var x0 := key.x * CHUNK_CELLS - FIELD_MARGIN
	var y0 := key.y * CHUNK_CELLS - FIELD_MARGIN
	for y in size:
		var wy := clampi(y0 + y, 0, m.height - 1)
		for x in size:
			var i: int = wy * m.width + clampi(x0 + x, 0, m.width - 1)
			f.set_cell(x, y, _f_m[i], _f_t[i], _f_h[i], _f_fert[i])
	return f


## Начало поля участка (пиксели местности).
func _field_origin(key: Vector2i) -> Vector2:
	return Vector2(key * CHUNK_CELLS - Vector2i(FIELD_MARGIN, FIELD_MARGIN)) * LAB_CELL_PX


## Земля, море и озёра участка. Растения — отдельными шагами (по рядам).
func _build_ground(key: Vector2i) -> void:
	var rect := chunk_rect(key)
	var field := chunk_field(key)
	var origin := _field_origin(key)
	var ground := Piece.new()
	ground.rect = rect
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TERRAIN
	var params := Ecotone.shader_params()
	for k in params:
		mat.set_shader_parameter(k, params[k])
	mat.set_shader_parameter("field", field.to_texture())
	mat.set_shader_parameter("field_cells", Vector2(field.cols, field.rows))
	mat.set_shader_parameter("cell_px", LAB_CELL_PX)
	mat.set_shader_parameter("field_origin", origin)
	ground.material = mat
	_ground_layer.add_child(ground)

	# Поле участка на мелкой сетке (шаг GRID_PX): растения и вода читают его вместо B-сплайна в каждой точке.
	var gw := int(ceilf(rect.size.x / GRID_PX)) + 2
	var gh := int(ceilf(rect.size.y / GRID_PX)) + 2
	var c := {
		"rect": rect,
		"grid": fine_grid(field, rect.position - origin, GRID_PX, gw, gh),
		"grid_w": gw,
		"grid_h": gh,
	}
	var water := Node2D.new()
	_water_layer.add_child(water)
	var tw := int(ceilf(rect.size.x / GRID_PX))
	var th := int(ceilf(rect.size.y / GRID_PX))
	var mask := PackedByteArray()
	mask.resize(tw * th)
	if _has_sea(key):
		# Тексели глубины — ровно в точках сетки, включая обе кромки участка; рисуется часть картинки
		# от центра первого текселя до центра последнего. Так на общей кромке соседи берут одно и то же число.
		var dw := tw + 1
		var dh := th + 1
		var depth := PackedFloat32Array()
		depth.resize(dw * dh)
		var grid: PackedFloat32Array = c["grid"]
		for y in dh:
			for x in dw:
				var hgt := grid[(y * gw + x) * 4 + 2]
				depth[y * dw + x] = clampf((Ecotone.SEA_LEVEL - hgt) / SEA_DEPTH, 0.0, 1.0)
		var sea := Piece.new()
		sea.rect = rect
		sea.tex = _float_texture(dw, dh, depth)
		sea.src = Rect2(0.5, 0.5, dw - 1, dh - 1)
		var sm := ShaderMaterial.new()
		sm.shader = SHADER_SEA
		sm.set_shader_parameter("depth_map", sea.tex)
		sea.material = sm
		water.add_child(sea)
	if _has_lake(key):
		# Шум берега считается только там, где он может что-то решить: он сдвигает форму не больше чем на
		# LAKE_WOBBLE / 2, поэтому точки, далёкие от воды, — суша без расчёта шума (результат тот же).
		var cols := _lake_cols(rect.position.x, tw)
		var cache := {}
		var near := LAKE_EDGE - LAKE_WOBBLE * 0.5
		for y in th:
			var py := rect.position.y + (y + 0.5) * GRID_PX
			var row := _lake_row(py, cols, cache)
			for x in tw:
				var v := row[x]
				if v > near and v + _lake_wobble(Vector2(rect.position.x + (x + 0.5) * GRID_PX, py)) > LAKE_EDGE:
					mask[y * tw + x] = 1
		_build_lakes_near(key)
	# Реки в маске: растения не встают в воду и на самую кромку.
	for item in _river_pts.get(key, []):
		var p: Vector2 = (item[0] - rect.position) / GRID_PX
		var rad: float = item[1] / GRID_PX
		var gx0 := maxi(0, floori(p.x - rad))
		var gx1 := mini(tw - 1, floori(p.x + rad))
		var gy0 := maxi(0, floori(p.y - rad))
		var gy1 := mini(th - 1, floori(p.y + rad))
		for gy in range(gy0, gy1 + 1):
			for gx in range(gx0, gx1 + 1):
				if (Vector2(gx, gy) + Vector2(0.5, 0.5)).distance_squared_to(p) <= rad * rad:
					mask[gy * tw + gx] = 1

	# Растения участка: свой узел, сортируются по высоте вместе с соседними участками.
	var plants := Node2D.new()
	plants.y_sort_enabled = true
	_plant_layer.add_child(plants)
	var grass := Node2D.new()
	grass.y_sort_enabled = true
	grass.visible = detail_zoom >= GRASS_ZOOM
	grass.set_meta("grass", true)
	plants.add_child(grass)
	(
		c
		. merge(
			{
				"ground": ground,
				"water": water,
				"plants": plants,
				"grass": grass,
				"mask": mask,
				"mask_w": tw,
				"mask_h": th,
				"trees_done": false,
				"grass_done": false,
				"tree_y": _grid_start(rect.position.y, TREE_STEP),
				"grass_y": _grid_start(rect.position.y, GRASS_STEP),
				"tree_rng": _chunk_rng(key, 1),
				"grass_rng": _chunk_rng(key, 2),
				# Свой генератор для тропиков: в умеренных краях он не тратится, и там всё растёт, как раньше.
				"tropic_rng": _chunk_rng(key, 3),
				"sprites": 0,
			}
		)
	)
	loaded[key] = c


## Поле на сетке nx × ny точек с шагом step, начиная с точки start (пиксели поля): по 4 числа на точку
## (влажность, температура, высота, плодородие), тот же кубический B-сплайн, что в шейдере и TerrainField.sample.
## Считается по строкам и столбцам отдельно — в разы быстрее, чем B-сплайн в каждой точке.
static func fine_grid(field: TerrainField, start: Vector2, step: float, nx: int, ny: int) -> PackedFloat32Array:
	var cols := field.cols
	var rows := field.rows
	var data := field.data
	# Проход по x: каждая строка клеток поля → nx точек.
	var tmp := PackedFloat32Array()
	tmp.resize(rows * nx * 4)
	for i in nx:
		var st := (start.x + i * step) / field.cell_px - 0.5
		var ix := floori(st)
		var w := TerrainField._bspline(st - ix)
		for y in rows:
			var a := 0.0
			var b := 0.0
			var cc := 0.0
			var d := 0.0
			for k in 4:
				var src := (y * cols + clampi(ix - 1 + k, 0, cols - 1)) * 4
				var wk: float = w[k]
				a += data[src] * wk
				b += data[src + 1] * wk
				cc += data[src + 2] * wk
				d += data[src + 3] * wk
			var dst := (y * nx + i) * 4
			tmp[dst] = a
			tmp[dst + 1] = b
			tmp[dst + 2] = cc
			tmp[dst + 3] = d
	# Проход по y.
	var out := PackedFloat32Array()
	out.resize(nx * ny * 4)
	for j in ny:
		var st := (start.y + j * step) / field.cell_px - 0.5
		var iy := floori(st)
		var w := TerrainField._bspline(st - iy)
		for i in nx:
			var a := 0.0
			var b := 0.0
			var cc := 0.0
			var d := 0.0
			for k in 4:
				var src := (clampi(iy - 1 + k, 0, rows - 1) * nx + i) * 4
				var wk: float = w[k]
				a += tmp[src] * wk
				b += tmp[src + 1] * wk
				cc += tmp[src + 2] * wk
				d += tmp[src + 3] * wk
			var dst := (j * nx + i) * 4
			out[dst] = a
			out[dst + 1] = b
			out[dst + 2] = cc
			out[dst + 3] = d
	return out


## Параметры поля в точке p (пиксели местности) по сетке участка (билинейно между точками сетки).
func _sample(c: Dictionary, p: Vector2) -> Vector4:
	var g: Vector2 = (p - c["rect"].position) / GRID_PX
	var gw: int = c["grid_w"]
	var i0 := clampi(floori(g.x), 0, gw - 2)
	var j0 := clampi(floori(g.y), 0, int(c["grid_h"]) - 2)
	var fx := clampf(g.x - i0, 0.0, 1.0)
	var fy := clampf(g.y - j0, 0.0, 1.0)
	var grid: PackedFloat32Array = c["grid"]
	var a := (j0 * gw + i0) * 4
	var b := a + gw * 4
	var w00 := (1.0 - fx) * (1.0 - fy)
	var w10 := fx * (1.0 - fy)
	var w01 := (1.0 - fx) * fy
	var w11 := fx * fy
	return Vector4(
		grid[a] * w00 + grid[a + 4] * w10 + grid[b] * w01 + grid[b + 4] * w11,
		grid[a + 1] * w00 + grid[a + 5] * w10 + grid[b + 1] * w01 + grid[b + 5] * w11,
		grid[a + 2] * w00 + grid[a + 6] * w10 + grid[b + 2] * w01 + grid[b + 6] * w11,
		grid[a + 3] * w00 + grid[a + 7] * w10 + grid[b + 3] * w01 + grid[b + 7] * w11
	)


## Крутизна склона в точке p — как в шейдере: разность высот на шаг GRID_PX (= slope_step_px).
func _slope(c: Dictionary, p: Vector2, h: float) -> float:
	var gx := _sample(c, p + Vector2(GRID_PX, 0.0)).z - h
	var gy := _sample(c, p + Vector2(0.0, GRID_PX)).z - h
	return Vector2(gx, gy).length() / GRID_PX * LAB_CELL_PX * TerrainField.SLOPE_K


## Есть ли море в участке или рядом (B-сплайн дотягивается на FIELD_MARGIN клеток).
func _has_sea(key: Vector2i) -> bool:
	return _any_cell(key, func(i): return _f_h[i] < Ecotone.SEA_LEVEL + 0.01)


func _has_lake(key: Vector2i) -> bool:
	return _any_cell(key, func(i): return _lake_s[i] > 0.0)


func _any_cell(key: Vector2i, pred: Callable) -> bool:
	var m = world.map
	var y0 := maxi(0, key.y * CHUNK_CELLS - FIELD_MARGIN)
	var y1 := mini(m.height - 1, key.y * CHUNK_CELLS + CHUNK_CELLS - 1 + FIELD_MARGIN)
	var x0 := maxi(0, key.x * CHUNK_CELLS - FIELD_MARGIN)
	var x1 := mini(m.width - 1, key.x * CHUNK_CELLS + CHUNK_CELLS - 1 + FIELD_MARGIN)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			if pred.call(y * m.width + x):
				return true
	return false


## Гладкая форма озёр в точке c (координаты клеток): > 0 — вода, < 0 — суша (кубический B-сплайн).
func _lake_at(c: Vector2) -> float:
	var m = world.map
	var st := c - Vector2(0.5, 0.5)
	var ix := floori(st.x)
	var iy := floori(st.y)
	var wx := TerrainField._bspline(st.x - ix)
	var wy := TerrainField._bspline(st.y - iy)
	var s := 0.0
	for j in 4:
		var y := clampi(iy - 1 + j, 0, m.height - 1)
		for k in 4:
			s += _lake_s[y * m.width + clampi(ix - 1 + k, 0, m.width - 1)] * wx[k] * wy[j]
	return s


## Изрезанность берега в точке p (пиксели местности): от -LAKE_WOBBLE / 2 до +LAKE_WOBBLE / 2.
static func _lake_wobble(p: Vector2) -> float:
	return (NatureNoise.fbm3(p.x / LAKE_WOBBLE_PX, p.y / LAKE_WOBBLE_PX) - 0.5) * LAKE_WOBBLE


## Форма озёр в точке p (пиксели местности): гладкая по клеткам и чуть изрезанная шумом. > 0 — вода.
func _lake_shape(p: Vector2) -> float:
	return _lake_at(p / LAB_CELL_PX) + _lake_wobble(p)


## Ряд точек сетки по x (x0 + (i + 0.5) × GRID_PX, i < n): для каждой — столбец клетки и 4 веса B-сплайна.
## С ним форма озёр на сетке считается по строкам и столбцам отдельно (как fine_grid) — в разы быстрее
## _lake_at в каждой точке, а числа те же.
func _lake_cols(x0: float, n: int) -> Array:
	var w: int = world.map.width
	var ix := PackedInt32Array()
	var wt := PackedFloat32Array()
	ix.resize(n * 4)
	wt.resize(n * 4)
	for i in n:
		var st := (x0 + (i + 0.5) * GRID_PX) / LAB_CELL_PX - 0.5
		var c := floori(st)
		var b := TerrainField._bspline(st - c)
		for k in 4:
			ix[i * 4 + k] = clampi(c - 1 + k, 0, w - 1)
			wt[i * 4 + k] = b[k]
	return [ix, wt]


## Гладкая форма озёр (как _lake_at) в ряду точек с высотой py (пиксели местности) и столбцами cols.
## cache — проходы по x для строк клеток (общий для рядов одной сетки).
func _lake_row(py: float, cols: Array, cache: Dictionary) -> PackedFloat32Array:
	var m = world.map
	var ix: PackedInt32Array = cols[0]
	var wt: PackedFloat32Array = cols[1]
	var n := ix.size() / 4
	var st := py / LAB_CELL_PX - 0.5
	var iy := floori(st)
	var wy := TerrainField._bspline(st - iy)
	var out := PackedFloat32Array()
	out.resize(n)
	for j in 4:
		var cy := clampi(iy - 1 + j, 0, m.height - 1)
		if not cache.has(cy):
			var xr := PackedFloat32Array()
			xr.resize(n)
			var base: int = cy * m.width
			for i in n:
				var a := i * 4
				xr[i] = (
					_lake_s[base + ix[a]] * wt[a]
					+ _lake_s[base + ix[a + 1]] * wt[a + 1]
					+ _lake_s[base + ix[a + 2]] * wt[a + 2]
					+ _lake_s[base + ix[a + 3]] * wt[a + 3]
				)
			cache[cy] = xr
		var row: PackedFloat32Array = cache[cy]
		var k: float = wy[j]
		for i in n:
			out[i] += row[i] * k
	return out


## Озёра рядом с участком: кусок воды каждой группы строится один раз целиком (блики и кувшинки без швов
## по участкам), но по частям — за несколько шагов (#79).
func _build_lakes_near(key: Vector2i) -> void:
	var m = world.map
	var y0 := maxi(0, key.y * CHUNK_CELLS - FIELD_MARGIN)
	var y1 := mini(m.height - 1, key.y * CHUNK_CELLS + CHUNK_CELLS - 1 + FIELD_MARGIN)
	var x0 := maxi(0, key.x * CHUNK_CELLS - FIELD_MARGIN)
	var x1 := mini(m.width - 1, key.x * CHUNK_CELLS + CHUNK_CELLS - 1 + FIELD_MARGIN)
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var id: int = _lake_id[y * m.width + x]
			if id < 0:
				continue
			var g: int = _lake_group[id]
			if not _lake_pieces.has(g) and not _lake_builds.has(g):
				_lake_builds[g] = _start_lake(g)


## Выгрузить озёра, которых не касается ни один построенный участок (камера ушла от них).
func _unload_far_lakes() -> void:
	for g in _lake_pieces.keys() + _lake_builds.keys():
		if _group_used(g):
			continue
		if _lake_pieces.has(g):
			_water_layer.remove_child(_lake_pieces[g])
			_lake_pieces[g].free()
			_lake_pieces.erase(g)
		_lake_builds.erase(g)


## Касается ли кусок воды группы g хоть одного построенного участка.
func _group_used(g: int) -> bool:
	var cells: Rect2i = _group_rects[g]
	var c0 := Vector2i(floori(float(cells.position.x) / CHUNK_CELLS), floori(float(cells.position.y) / CHUNK_CELLS))
	var c1 := Vector2i(floori(float(cells.end.x - 1) / CHUNK_CELLS), floori(float(cells.end.y - 1) / CHUNK_CELLS))
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			if loaded.has(Vector2i(cx, cy)):
				return true
	return false


## Начать кусок воды группы g: карта формы с шагом GRID_PX считается по рядам в _continue_lake.
func _start_lake(g: int) -> Dictionary:
	var cells: Rect2i = _group_rects[g]
	var rect := Rect2(Vector2(cells.position) * LAB_CELL_PX, Vector2(cells.size) * LAB_CELL_PX)
	var tw := int(rect.size.x / GRID_PX)
	var th := int(rect.size.y / GRID_PX)
	var shape := PackedFloat32Array()
	shape.resize(tw * th)
	return {
		"rect": rect,
		"tw": tw,
		"th": th,
		"shape": shape,
		"row": 0,
		"cols": _lake_cols(rect.position.x, tw),
		"cache": {},
	}


## Шаг построения куска воды группы g: ряды формы, пока не прошло LAKE_STEP_MS (хотя бы один ряд).
## Готовая форма — кусок воды в слое воды.
func _continue_lake(g: int) -> void:
	var b: Dictionary = _lake_builds[g]
	var start := Time.get_ticks_usec()
	var rect: Rect2 = b["rect"]
	var tw: int = b["tw"]
	var th: int = b["th"]
	var shape: PackedFloat32Array = b["shape"]
	var y: int = b["row"]
	while y < th:
		var py := rect.position.y + (y + 0.5) * GRID_PX
		var row := _lake_row(py, b["cols"], b["cache"])
		for x in tw:
			shape[y * tw + x] = row[x] + _lake_wobble(Vector2(rect.position.x + (x + 0.5) * GRID_PX, py))
		y += 1
		if (Time.get_ticks_usec() - start) / 1000.0 >= LAKE_STEP_MS:
			break
	b["row"] = y
	b["shape"] = shape  # PackedFloat32Array копируется при записи: вернуть изменённый в словарь
	if y < th:
		return
	_lake_builds.erase(g)
	var lake := Piece.new()
	lake.rect = rect
	lake.tex = _float_texture(tw, th, shape)
	var lm := ShaderMaterial.new()
	lm.shader = SHADER_LAKE
	lm.set_shader_parameter("use_shape_map", true)
	lm.set_shader_parameter("shape_map", lake.tex)
	if _group_salt[g]:
		for k in SALT_LAKE:
			lm.set_shader_parameter(k, SALT_LAKE[k])
	lake.material = lm
	_water_layer.add_child(lake)
	_lake_pieces[g] = lake


## Можно ли ставить растение в точке p (пиксели местности): не в реке и не в озере.
func _dry(c: Dictionary, p: Vector2) -> bool:
	var rp: Vector2 = (p - c["rect"].position) / GRID_PX
	var w: int = c["mask_w"]
	var gx := clampi(int(rp.x), 0, w - 1)
	var gy := clampi(int(rp.y), 0, int(c["mask_h"]) - 1)
	return c["mask"][gy * w + gx] == 0


## Генератор случайных чисел участка: одинаковый при каждой подгрузке (деревья встают на те же места).
func _chunk_rng(key: Vector2i, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, key.x, key.y, salt])
	return rng


## Один ряд деревьев: сетка кандидатов в общих координатах (шаг TREE_STEP), как в лаборатории переходов.
## Ряд за вызов — чтобы построение не занимало кадр целиком.
func _plant_trees(key: Vector2i) -> void:
	var c: Dictionary = loaded[key]
	var rng: RandomNumberGenerator = c["tree_rng"]
	var trng: RandomNumberGenerator = c["tropic_rng"]
	var rect: Rect2 = c["rect"]
	var plants: Node2D = c["plants"]
	var y: float = c["tree_y"]
	_placed = 0
	var x := _grid_start(rect.position.x, TREE_STEP)
	while x < rect.end.x:
		var p := (
			Vector2(x, y)
			+ Vector2(rng.randf_range(-TREE_JITTER, TREE_JITTER), rng.randf_range(-TREE_JITTER, TREE_JITTER))
		)
		var r := rng.randf()
		var kind_r := rng.randf()
		var kind_r2 := rng.randf()
		var size_r := rng.randf_range(0.85, 1.1)
		x += TREE_STEP
		if not rect.has_point(p) or not _dry(c, p):
			continue
		var v := _sample(c, p)
		if v.z < Ecotone.SEA_LEVEL:
			continue
		var d := Ecotone.describe(v, _slope(c, p, v.z), p)
		# Тропики: редкие акации саванны, пальмы на пляже (как в лаборатории переходов).
		if r < d.acacia * ACACIA_P and d.canopy < 0.3:
			_put(plants, "acacia", p, trng.randf_range(0.8, 1.1), rng)
		elif r < d.beach * d.tropic * PALM_BEACH_P:
			_put(plants, "palm", p, trng.randf_range(0.8, 1.05), rng)
		elif r < d.canopy * 0.92 or r < d.forest * SINGLE_TREE:
			if d.tropic > 0.0 and trng.randf() < d.tropic:
				_put_jungle_tree(plants, p, trng, rng)
				continue
			var kind: String
			if kind_r < d.conifer and d.tropic <= 0.0:
				kind = "pine" if kind_r2 < 0.6 else "fir"
			elif d.tropic > 0.0:
				kind = "oak"  # на краю тропиков — только широколиственные: ни берёз, ни хвойных
			else:
				# Дуб — в тёплом и сухом, берёза — во влажном и прохладном.
				kind = "oak" if kind_r2 < 0.25 + smoothstep(0.35, 0.65, d.te) * 0.5 else "birch"
			_put(plants, kind, p, d.tree_size * size_r, rng)
	c["tree_y"] = y + TREE_STEP
	c["trees_done"] = y + TREE_STEP >= rect.end.y
	c["sprites"] += _placed
	sprite_count += _placed


## Дерево джунглей: высокие деревья, подлесок из бананов, кое-где пальмы; оттенки зелени — JUNGLE_TINTS.
func _put_jungle_tree(plants: Node2D, p: Vector2, trng: RandomNumberGenerator, rng: RandomNumberGenerator) -> void:
	var jr := trng.randf()
	var kind := "jungle" if jr < 0.5 else ("jungle_low" if jr < 0.88 else "palm")
	var tint: Color = JUNGLE_TINTS[trng.randi() % JUNGLE_TINTS.size()]
	var k := trng.randf_range(1.05, 1.35) if kind == "jungle" else trng.randf_range(0.85, 1.1)
	_put(plants, kind, p, k, rng, tint)


## Первая точка сетки с шагом step, не левее a (сетка общая для всех участков).
static func _grid_start(a: float, step: float) -> float:
	return (ceilf(a / step - 0.5) + 0.5) * step


## Один ряд травы, цветов, кустов, камней и камыша — как в лаборатории переходов (ecotone_lab.gd).
func _plant_ground_cover(key: Vector2i) -> void:
	var c: Dictionary = loaded[key]
	var rng: RandomNumberGenerator = c["grass_rng"]
	var trng: RandomNumberGenerator = c["tropic_rng"]
	var rect: Rect2 = c["rect"]
	var layer: Node2D = c["plants"]
	var grass: Node2D = c["grass"]
	var y: float = c["grass_y"]
	_placed = 0
	var x := _grid_start(rect.position.x, GRASS_STEP)
	while x < rect.end.x:
		var p := (
			Vector2(x, y)
			+ Vector2(rng.randf_range(-GRASS_JITTER, GRASS_JITTER), rng.randf_range(-GRASS_JITTER, GRASS_JITTER))
		)
		var r := rng.randf()
		x += GRASS_STEP
		if not rect.has_point(p) or not _dry(c, p):
			continue
		var v := _sample(c, p)
		if v.z < Ecotone.SEA_LEVEL - 0.005:
			continue
		var d := Ecotone.describe(v, _slope(c, p, v.z), p)
		var open: float = (1.0 - d.canopy) * (1.0 - d.snow) * (1.0 - d.beach * 0.9)
		# Тропики: папоротники в джунглях, колючие кусты саванны и пустыни, кактусы в жаркой пустыне.
		var fern_p: float = FERN_P * d.jungle * (1.0 - d.canopy * 0.6)
		if r < fern_p:
			_put(grass, "fern", p, trng.randf_range(0.8, 1.15), rng)
			continue
		r -= fern_p
		var dry_hot: float = d.tropic * (d.sand * 0.3 + d.hamada + d.earth) * (1.0 - d.salt)
		var thorn_p: float = THORN_P * open * (d.savanna * d.grass * 0.6 + dry_hot)
		if r < thorn_p:
			_put(layer, "thorn", p, trng.randf_range(0.8, 1.1), rng)
			continue
		r -= thorn_p
		var cactus_p: float = CACTUS_P * dry_hot
		if r < cactus_p:
			_put(layer, "cactus", p, trng.randf_range(0.75, 1.05), rng)
			continue
		r -= cactus_p
		# Кусты: опушки и перелески, горный и тундровый кустарник.
		var edge: float = smoothstep(0.05, 0.35, d.forest) * (1.0 - smoothstep(0.6, 0.95, d.forest))
		var shrub_w: float = 0.022 * edge + 0.008 * d.tundra * (1.0 - d.rock) + 0.003 * d.grass * (1.0 - d.dryness)
		var shrub_p: float = open * shrub_w
		if r < shrub_p:
			if d.dryness < 0.3 and d.tundra < 0.3 and rng.randf() < 0.5:
				_put(layer, "bush", p, 0.8, rng)
			else:
				var shrub_tint := SHRUB_GREEN.lerp(SHRUB_DRY, d.dryness).lerp(GRASS_TUNDRA, d.tundra * 0.6)
				_put(layer, "shrub", p, lerpf(1.0, 0.55, d.tundra), rng, shrub_tint)
			continue
		r -= shrub_p
		# Камни: кручи, высокогорье, тундра, сухая земля.
		var rock_p: float = 0.05 * d.rock * (1.0 - d.snow * 0.7) + 0.012 * d.tundra * open + 0.004 * d.earth
		rock_p += HAMADA_ROCK_P * d.hamada
		if r < rock_p:
			var rock_tint := Color.WHITE.lerp(ROCK_DESERT, d.tropic)  # в жаркой пустыне камни рыжие
			_put(layer, "rock", p, rng.randf_range(0.45, 0.9), rng, rock_tint, false)
			continue
		r -= rock_p
		# Камыш и кочки на болоте.
		var reed_p: float = 0.2 * d.swamp * (1.0 - d.canopy * 0.7)
		if r < reed_p:
			_put(grass, "reeds", p, rng.randf_range(0.75, 1.05), rng)
			continue
		r -= reed_p
		# Цветы на сочных лугах.
		var lush: float = d.grass * (1.0 - d.dryness) * (1.0 - d.tundra)
		var flower_p: float = 0.012 * lush * open * (0.5 + d.fertility)
		if r < flower_p:
			var kinds := ["daisy", "buttercup", "cornflower"] if d.tundra < 0.2 else ["fireweed"]
			_put(grass, kinds[rng.randi() % kinds.size()], p, 0.8, rng)
			continue
		r -= flower_p
		# Трава: чем суше — тем реже, ниже и желтее; в степи — ковыль.
		var grass_w: float = d.grass * lerpf(0.3, 0.12, d.dryness) + d.earth * 0.08 + d.tundra * 0.07
		var grass_p: float = open * grass_w * (0.6 + 0.4 * d.fertility)
		if r < grass_p:
			var tint := GRASS_LUSH.lerp(GRASS_STEPPE, smoothstep(0.0, 0.7, d.dryness))
			tint = tint.lerp(GRASS_DESERT, smoothstep(0.7, 1.0, d.dryness) * (1.0 - smoothstep(0.1, 0.25, d.grass)))
			tint = tint.lerp(GRASS_TUNDRA, d.tundra * 0.8)
			# Саванна: трава золотистая и выше, чем в степи.
			var sav: float = d.savanna * smoothstep(0.0, 0.35, d.dryness)
			tint = tint.lerp(GRASS_SAVANNA, sav)
			var k := lerpf(1.0, 0.65, d.dryness) * lerpf(1.0, 0.7, d.tundra) * lerpf(1.0, 1.4, sav)
			if d.dryness > 0.55 and d.tundra < 0.3 and sav < 0.5 and rng.randf() < 0.45:
				_put(grass, "feather", p, k * 0.9, rng)
			else:
				_put(grass, "grass_a" if rng.randf() < 0.55 - d.dryness * 0.3 else "grass_b", p, k, rng, tint)
	c["grass_y"] = y + GRASS_STEP
	c["grass_done"] = y + GRASS_STEP >= rect.end.y
	c["sprites"] += _placed
	sprite_count += _placed


func _put(
	layer: Node2D, kind: String, pos: Vector2, k: float, rng: RandomNumberGenerator, tint := Color.WHITE, sway := true
) -> void:
	if not _textures.has(kind):
		_textures[kind] = load(SPRITES[kind][0])
	var s := Sprite2D.new()
	s.texture = _textures[kind]
	s.centered = false
	s.offset = -SPRITES[kind][1]
	s.position = pos
	var flip := -1.0 if rng.randf() < 0.5 and kind != "rock" else 1.0
	s.scale = Vector2(SPRITE_SCALE * k * flip, SPRITE_SCALE * k)
	s.modulate = tint
	if sway:
		s.material = _wind
	if not _clearings.is_empty() and cleared(pos, layer.has_meta("grass")):
		s.visible = false  # на поляне стоянки
	layer.add_child(s)
	_placed += 1


## Картинка из чисел (FORMAT_RF): глубина моря или форма озера.
static func _float_texture(w: int, h: int, values: PackedFloat32Array) -> ImageTexture:
	return ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_RF, values.to_byte_array()))


func _white_texture() -> ImageTexture:
	if _white == null:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_white = ImageTexture.create_from_image(img)
	return _white

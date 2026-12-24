extends Node2D
## Стоянки родовых общин вблизи, на местности (#116). Только отображение: читает world.people.
##
## Издалека общины — значки (people_layer.gd); когда проступает местность, на клетке стоянки видна
## сама стоянка из графики первых эпох (assets/sprites/early/, правила — README набора):
## вытоптанная площадка, костёр с мерцающим огнём, жилища кругом (число — по численности общины,
## с потолком), навес для сушки и следы деятельности, люди. Днём собирательницы и охотники ходят
## от стоянки и обратно, один-два человека сидят у огня; ночью все у огня или спят у жилищ, костёр светится.
## Жилища — по эпохе общины (#135, правила — README набора): родовая община живёт в шалашах (в степи,
## где лесу на шалаши взяться неоткуда, — в чумах), племя — в хижинах из шкур, дальше — в полуземлянках.
## Осевшая община (поселение, G3) — мазанки, вокруг делянки за низким плетнём: одна делянка на
## FIELDS_PER_PLOT обработанных полей (как в модели: взрослые × People.FARM_WORKERS, не больше пашни),
## летом и осенью своего полушария — колосья, в другое время — всходы. Ночью в окнах мазанок свет.
## Поселение вблизи — по генератору планировки (#143, SettlementLayout в режиме early): от входов жилищ
## к костру ведут тропинки, от костра между жилищами — тропы к рабочим местам по занятиям общины
## (земледельцы — делянки, собиратели — край леса, охотники — лес, гончары — обжиговая яма у жилищ,
## скотоводы — загон); днём люди ходят по тропам от своих жилищ к своим местам, на точке — один человек.
## Община перекочевала — на старом месте остаётся остывшее кострище (пока виден пунктир кочевья).
## Деревья и кусты местности на месте стоянки не растут (TerrainChunks.set_clearings); у поселения —
## ещё и под постройками планировки и вдоль троп (_layout_clearing). Тропы изогнуты и ветвятся (генератор),
## колей на них нет, ширина чуть гуляет. Кольцо выбранного поселения — под постройками (_update_ring).
## Спрайты живут в слое растений местности (сортировка по y вместе с деревьями), площадки — в слое
## следов на земле; координаты — пиксели местности (клетка мира = LAB_CELL_PX).
## Столица государства (#154, графика художника — assets/sprites/state/, README набора): у столицы раннего
## государства — частокол с воротами на тропах, дом правителя (ночью свет в окнах), знамя у крыльца, капище
## с идолом и огнями; у столицы союза племён — шатёр вождя, тотем и знамя, круг менгиров с огнём. Полотнище
## знамени и ленты тотема — цвета государства на политической карте; знамя колышется (кадры 0 → 1 → 2 → 1).
## Места построек считает генератор планировки (Layout, params.capital); у стоянки-столицы — _camp_capital.

const DIR := "res://assets/sprites/early/"
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Layout = preload("res://scripts/sim/settlement_layout.gd")
const Society = preload("res://scripts/sim/people/society.gd")
const SHADER_PATH := preload("res://assets/shaders/path.gdshader")
const ANIMAL_DIR := "res://assets/sprites/settlement/"
const STATE_DIR := "res://assets/sprites/state/"
const State = preload("res://scripts/sim/people/state.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
## Привязки спрайтов набора state (пиксели SVG, README набора).
const STATE_ANCHORS := {
	"palisade_h": Vector2(4, 78),
	"palisade_v": Vector2(18, 54),
	"palisade_gate": Vector2(4, 98),
	"chief_house": Vector2(102, 152),
	"chief_hut": Vector2(75, 136),
	"idol": Vector2(21, 126),
	"menhir": Vector2(18, 60),
	"banner_pole": Vector2(27, 150),
	"totem": Vector2(33, 150),
}
const CHIEF_WINDOWS := [Vector2(44, 117), Vector2(160, 117)]  # окна дома правителя (точки SVG)
const CHIEF_WINDOW_GLOW_PX := 18.0
const BANNER_CYCLE := [0, 1, 2, 1]  # кадры знамени: туда и обратно, без рывка
const BANNER_FRAME_TIME := 0.4
const SHRINE_FIRE_SCALE := 0.75  # огонь в яме капища — костёр помельче
const CAPITAL_STATE := "state"  # вид столицы для планировки: раннее государство
const CAPITAL_CHIEFDOM := "chiefdom"  # союз племён
## Стоянка-столица (не поселение): круг менгиров — за кругом жилищ на столько, пробуя столько направлений.
const CAMP_SHRINE_OUT := 70.0
const CAMP_SHRINE_TRIES := 16
const THING_SIZE := Vector2(36, 28)  # место вещи у костра (не больше навеса для сушки) — не в шатре вождя

const SPRITE_SCALE := 1.0 / 3.0
## Точка основания спрайта в пикселях SVG (README набора).
const ANCHORS := {
	"shelter_branch": Vector2(45, 77),
	"hut_hide": Vector2(54, 99),
	"pit_house": Vector2(66, 86),
	"hearth": Vector2(24, 46),
	"hearth_cold": Vector2(24, 46),
	"drying_rack": Vector2(54, 77),
	"basket_berries": Vector2(18, 27),
	"basket_empty": Vector2(18, 27),
	"hide_frame": Vector2(33, 67),
	"bones": Vector2(24, 23),
	"brushwood": Vector2(30, 25),
	"gatherer": Vector2(24, 55),
	"hunter": Vector2(24, 55),
	"sitter": Vector2(24, 55),
	"sleeper": Vector2(35, 33),
	"mazanka": Vector2(54, 94),
	"plot_sown": Vector2(66, 86),
	"plot_ripe": Vector2(66, 86),
	"wattle_low_h": Vector2(4, 31),
	"wattle_low_v": Vector2(12, 22),
	"cow": Vector2(33, 46),
	"sheep": Vector2(22, 33),
}
## Размер жилища на экране, пиксели местности (README набора: место под ним в планировке поселения).
const DWELLING_SIZE := {
	"shelter_branch": Vector2(30, 28),
	"hut_hide": Vector2(36, 36),
	"pit_house": Vector2(44, 32),
	"mazanka": Vector2(36, 34),
}
## Кого изображает человек занятия: спрайт собирательницы или охотника.
const WORKER_SPRITE := {"gatherer": "gatherer", "farmer": "gatherer", "potter": "gatherer", "hunter": "hunter"}
const DEFAULT_WORKER_SPRITE := "hunter"

## Сколько людей живёт в одном жилище и сколько людей показывает один спрайт человека; потолки.
const PEOPLE_PER_DWELLING := 6.0
const MAX_DWELLINGS := 8
const PEOPLE_PER_SPRITE := 4.0
const MAX_PEOPLE := 9
const DAY_SITTERS := 2  # днём у огня сидят не больше стольких, остальные ходят
const NIGHT_SITTERS := 3  # ночью у огня сидят столько, остальные спят

## Раскладка стоянки, пиксели местности (как в витрине --early).
const RING_RADIUS := Vector2(48.0, 68.0)  # жилища кругом от костра: от и до
const RING_GROW := 4.0  # на каждое жилище сверх шести круг шире
const RING_SQUASH := 0.78  # круг чуть сплюснут по высоте (вид сверху-сбоку)
const PATCH_SCALE := Vector2(2.4, 2.0)  # площадка camp_patch при одном жилище (масштаб SVG/3)
const PATCH_GROW := Vector2(0.12, 0.08)  # и прибавка на каждое жилище
const PATCH_EDGE := 0.55  # мягкий край площадки прозрачный: до воды проверяем эту долю её размера
const PATCH_EDGE_POINTS := 12
const PATCH_SHRINK := 0.85  # у воды площадка уменьшается шагами…
const PATCH_MIN := 1.7  # …но не меньше этого масштаба
const PATCH_RIVER_PX := 12.0  # видимый край площадки не ближе стольких пикселей к воде реки (мягкий край шире)
const SITTER_SPOTS := [Vector2(-16, 2), Vector2(15, -1), Vector2(2, -13)]
const WALK_FROM := 22.0  # ходоки идут от края площадки…
const WALK_RANGE := Vector2(1.6, 3.2)  # …в угодья за столько клеток
const WALK_TRIES := 8
const WALK_DRY_STEP := 4.0  # путь ходока проверяется на сушу по точкам не реже, пиксели местности
const FIRE_FRAME_TIME := 0.12  # смена кадра огня, секунды
const WALK_FPS := 6.0
const WALK_SPEED := 9.0  # пикселей местности в секунду
const FIRE_LIGHT := Vector2(24, 30)  # центр огня в hearth_*.svg
const FIRE_GLOW_PX := 90.0  # пятно света костра ночью, пиксели местности
const COLOR_FIRE := Color("ff9a3c")
const FIRE_GLOW_ALPHA := 0.7

## Стоянки чуть за краем кадра тоже строятся (чтобы не появлялись на виду), клетки.
const VIEW_MARGIN_CELLS := 8
## Где не растут деревья и кусты (пиксели местности): стоянка и старое кострище.
const CLEAR_CAMP := 96.0
const CLEAR_RUIN := 30.0
## Вид стоянки по месту: вода (река, озеро, море) не дальше стольких клеток — «у реки»,
## лесистость клетки не ниже FOREST_CAMP — «в лесу», иначе — «в степи».
const WATER_NEAR := 2
## Реки рисуются по сглаженному руслу и заходят в клетки суши (#145): стоять можно не ближе RIVER_KEEP_PX
## к воде реки (TerrainChunks.river_gap). Костёр — там, где до реки не меньше HEARTH_KEEP_PX (площадка
## у костра не заходит в воду); если у середины клетки ближе — ищется ближайшая такая точка не дальше
## HEARTH_SEARCH_CELLS клетки, шагом HEARTH_STEP_PX (пиксели местности).
const RIVER_KEEP_PX := 4.0
const HEARTH_KEEP_PX := 40.0
const HEARTH_SEARCH_CELLS := 1.5
const HEARTH_STEP_PX := 4.0
const FOREST_CAMP := 0.3
const STYLE_RIVER := 0
const STYLE_FOREST := 1
const STYLE_STEPPE := 2
## Жилища по эпохе общины (People.era_title, data/tech/techs.json): эпоха → жилище; эпохи дальше
## списка — полуземлянки; родовая община в степи — чумы; осевшая — мазанки.
const ERA_DWELLINGS := {"clan": "shelter_branch", "tribe": "hut_hide"}
const LATE_DWELLING := "pit_house"
const STEPPE_DWELLING := "hut_hide"
const SETTLED_DWELLING := "mazanka"
## Делянки поселения: одна на столько обработанных полей, не больше MAX_PLOTS. Каждая — за плетнём
## FENCE_SECTIONS × FENCE_SECTIONS секций по FENCE_STEP пикселей (README: делянка 44×32 помещается в 2×2).
const FIELDS_PER_PLOT := 4.0
const MAX_PLOTS := 6
const FENCE_STEP := Layout.FENCE_STEP
const FENCE_SECTIONS := Layout.EARLY_FENCE_SECTIONS
## Основание делянки относительно левого верхнего угла её плетня (как в витрине --early).
const PLOT_IN_FENCE := Layout.PLOT_IN_FENCE
## Делянки — за кругом жилищ, блоком по сетке (#138): клетка — квадрат плетня и зазор PLOT_GAP,
## поэтому плетни соседних делянок не пересекаются. Ближний край блока — в PLOT_RING от костра.
## Раскладка — в генераторе планировки (Layout.early_plot_spots).
const PLOT_RING := Layout.EARLY_PLOT_RING
const PLOT_GAP := Layout.EARLY_PLOT_GAP
const PLOTS_PER_ROW := Layout.EARLY_PLOTS_PER_ROW
const PLOT_DIRECTIONS := Layout.EARLY_PLOT_DIRECTIONS
const RIPE_MONTHS := [7, 8, 9, 10]  # месяцы своего полушария, когда на делянках колосья
## Окно мазанки (точка в SVG) и свет в нём ночью.
const MAZANKA_WINDOW := Vector2(81, 70)
const COLOR_WINDOW := Color("ffcf73")
const WINDOW_GLOW_PX := 16.0
const WINDOW_GLOW_ALPHA := 0.6
## Поляна поселения шире стоянки: жилища и делянки.
const CLEAR_SETTLED := 210.0
## Поляна по планировке поселения (_layout_clearing), пиксели местности: деревья и кусты отодвинуты от
## построек на столько по бокам, выше и ниже (крона дерева снизу закрыла бы постройку), от троп — на CLEAR_TRAIL;
## трава не растёт на самих постройках и ближе CLEAR_TRAIL_GRASS к середине тропы.
const CLEAR_SIDE := 14.0
const CLEAR_ABOVE := 6.0
const CLEAR_BELOW := 36.0
const CLEAR_TRAIL := 12.0
const CLEAR_TRAIL_GRASS := 4.0
## Кольцо выбранного поселения — дальше оснований жилищ на столько (пиксели местности).
const RING_MARGIN := 10.0
## Тропы поселения: колей нет (телег ещё нет), ширина чуть гуляет вдоль тропы — от и до (доля ширины).
const TRAIL_WIDTH_VARY := Vector2(0.75, 1.15)
const TRAIL_WIDTH_POINTS := 5

var world
var terrain  # TerrainChunks: слои растений и следов на земле
var cell_px := 8.0  # клетка мира в пикселях мира
var lab_cell_px := 32.0  # клетка мира в пикселях местности
var animate := true  # в кадре скриншота огонь не мерцает и люди стоят (кадр не зависит от времени)
var night := false  # ночь: люди у огня и спят, костёр светится
var glow_gain := 1.0  # сила света костров 0..1 (разгорается в сумерках по циклу дня и ночи, #105)
var sprite_count := 0  # спрайтов стоянок сейчас (жилища, огонь, люди, вещи)
var selected = null  # выбранная община (кольцо поселения рисуется здесь, под постройками)

var _close: Node2D  # спрайты стоянок (в слое растений местности)
var _decals: Node2D  # площадки (в слое следов на земле)
var _glow_layer: CanvasLayer  # свет костров: поверх ночного затемнения
var _glow_root: Node2D  # все огни костров; прозрачность — сколько видно местности (гаснут вместе с ней)
## id общины → {cell, counts: Vector2i(жилищ, людей), look, night, node, patch, glows, fires, windows, walkers,
## people, dwellings, dwelling, plots, plot_kind, layout (у поселения — планировка), trails (узел троп)}
var _camps := {}
## клетка старой стоянки → {node, patch}
var _ruins := {}
var _textures := {}
var _clearings: Array = []  # последний список полян, отданный местности
var _clearings_stamp := Vector4i(-1, -1, -1, -1)  # (день, год, общин, планировок), для которых посчитаны поляны
var _layout_rev := 0  # растёт, когда строится или убирается стоянка с планировкой (поляна по ней)
var _ring: Node2D  # кольцо выбранного поселения (в слое следов на земле)
var _ring_id := -1
var _ring_key := Vector4(-1, -1, -1, -1)
var _ring_radius := 0.0
var _ring_width := 1.0
var _time := 0.0
var _anim_rng := RandomNumberGenerator.new()  # разброс мерцания огня (только отображение)
var _hearths := {}  # клетка → где на ней костёр (hearth_point), пиксели местности


func setup(w, terrain_chunks, world_cell_px: float, terrain_cell_px: float) -> void:
	world = w
	terrain = terrain_chunks
	cell_px = world_cell_px
	lab_cell_px = terrain_cell_px
	_close = Node2D.new()
	_close.y_sort_enabled = true
	terrain.add_sorted(_close)
	_decals = Node2D.new()
	terrain.add_decal(_decals)
	_glow_layer = CanvasLayer.new()
	_glow_layer.follow_viewport_enabled = true
	_glow_layer.visible = false
	add_child(_glow_layer)
	_glow_root = Node2D.new()
	_glow_layer.add_child(_glow_root)


## Сколько жилищ стоит у общины из n человек (хотя бы одно, не больше MAX_DWELLINGS).
static func dwellings_for(n: int) -> int:
	return clampi(int(ceil(n / PEOPLE_PER_DWELLING)), 1, MAX_DWELLINGS)


## Сколько людей видно у стоянки общины из n человек (хотя бы один, не больше MAX_PEOPLE).
static func people_for(n: int) -> int:
	return clampi(int(ceil(n / PEOPLE_PER_SPRITE)), 1, MAX_PEOPLE)


## Жилище общины эпохи era (id эпохи): осевшая — мазанка, родовая община в степи — чум, дальше — по эпохе.
static func dwelling_kind(era: String, settled: bool, style: int) -> String:
	if settled:
		return SETTLED_DWELLING
	if era == "clan" and style == STYLE_STEPPE:
		return STEPPE_DWELLING
	return ERA_DWELLINGS.get(era, LATE_DWELLING)


## Обработанных полей у общины c (как урожай в People._farm_food): работники, но не больше пашни.
static func fields_of(c) -> float:
	if c.settlement == null or not c.farms:
		return 0.0
	return minf(c.adults * People.FARM_WORKERS, float(c.settlement.arable))


## Сколько делянок видно у поселения с fields обработанными полями (0 — полей нет).
static func plots_for(fields: float) -> int:
	if fields <= 0.0:
		return 0
	return clampi(ceili(fields / FIELDS_PER_PLOT), 1, MAX_PLOTS)


## Делянка в месяц m своего полушария: летом и осенью колосья, в другое время всходы.
static func plot_kind(m: int) -> String:
	return "plot_ripe" if RIPE_MONTHS.has(m) else "plot_sown"


## Какой стоянка общины c должна быть сейчас: жилище, делянок, вид делянки, занятия (у поселения).
func look_of(c) -> Array:
	var plots := plots_for(fields_of(c))
	var plot := ""
	if plots > 0:
		plot = plot_kind(world.people.foraging.season_month(c.cell, world.calendar.month()))
	var profs: Array = professions_of(c) if c.settlement != null else []
	var cap := capital_of(c)
	return [dwelling_kind(c.era, c.settlement != null, camp_style(c.cell)), plots, plot, profs, cap[0], cap[1]]


## Столица ли община c: [вид для планировки ("" — не столица, CAPITAL_STATE, CAPITAL_CHIEFDOM), цвет государства].
func capital_of(c) -> Array:
	var st = world.get("states") if world != null else null
	if st == null:
		return ["", Color.WHITE]
	var s = st.state_of(c)
	if s == null or s.capital_id != c.id:
		return ["", Color.WHITE]
	var kind := CAPITAL_STATE if s.kind == State.KIND_EARLY else CAPITAL_CHIEFDOM
	return [kind, StateLayer.color_of(s)]


## Включить или выключить ночь: стоянки пересобираются (люди у огня), свет костров.
func set_night(on: bool) -> void:
	night = on
	_glow_layer.visible = on


## Сила света костров 0..1: меняет яркость уже горящих огней.
func set_glow(gain: float) -> void:
	gain = clampf(gain, 0.0, 1.0)
	if is_equal_approx(gain, glow_gain):
		return
	glow_gain = gain
	for camp in _camps.values():
		for f in camp["fires"]:
			if f["glow"] != null:
				(f["glow"] as Sprite2D).modulate.a = FIRE_GLOW_ALPHA * glow_gain
		for g in camp["windows"]:
			(g as Sprite2D).modulate.a = WINDOW_GLOW_ALPHA * glow_gain


## Камера сдвинулась или прошёл день: какие стоянки держать вблизи.
## blend — сколько видно местности (0 — только карта, 1 — только местность).
func update_view(view: Rect2, z: float, blend: float) -> void:
	# Свет костров (свой CanvasLayer, поверх затемнения) гаснет вместе с местностью.
	_glow_root.modulate.a = clampf(blend, 0.0, 1.0)
	if blend <= 0.0:
		_clear_all()
		return
	var area := view.grow(VIEW_MARGIN_CELLS * cell_px)
	var keep := {}
	var ruins := {}
	var lived := _lived_cells()
	for c in world.people.alive_communities():
		if area.has_point((Vector2(c.cell) + Vector2(0.5, 0.5)) * cell_px):
			keep[c.id] = true
			_sync_camp(c)
		if _has_ruin(c, lived) and area.has_point((Vector2(c.prev_cell) + Vector2(0.5, 0.5)) * cell_px):
			ruins[c.prev_cell] = true
	for id in _camps.keys():
		if not keep.has(id):
			_drop_camp(id)
	for cell in ruins:
		if not _ruins.has(cell):
			_ruins[cell] = _build_ruin(cell)
	for cell in _ruins.keys():
		if not ruins.has(cell):
			_drop_ruin(cell)
	# Поляны — после стоянок: у построенного поселения поляна по его планировке.
	_sync_clearings()
	_update_ring(z)


## Остаётся ли на старом месте общины кострище: перекочевала недавно (пока виден пунктир кочевья)
## и на этом месте сейчас не стоит живая община (lived — клетки живых стоянок, _lived_cells).
func _has_ruin(c, lived: Dictionary) -> bool:
	if c.prev_cell.x < 0 or c.prev_cell == c.cell or lived.has(c.prev_cell):
		return false
	return world.people.year - c.moved_year <= PeopleLayer.TRAIL_YEARS


## Клетки, где сейчас стоят живые общины.
func _lived_cells() -> Dictionary:
	var lived := {}
	for c in world.people.alive_communities():
		lived[c.cell] = true
	return lived


## Стоянка общины c (id) сейчас: {cell, counts, …} или пусто.
func camp_of(c) -> Dictionary:
	return _camps.get(c.id, {})


## Есть ли кострище на клетке cell.
func has_ruin(cell: Vector2i) -> bool:
	return _ruins.has(cell)


func _process(delta: float) -> void:
	if not animate or _camps.is_empty():
		return
	_time += delta
	for camp in _camps.values():
		for f in camp["fires"]:
			f["timer"] -= delta
			if f["timer"] <= 0.0:
				f["frame"] = (f["frame"] + 1) % 3
				f["sprite"].texture = _tex("hearth_%d" % f["frame"])
				f["timer"] = FIRE_FRAME_TIME * _anim_rng.randf_range(0.8, 1.25)  # костры не мигают хором
			if f["glow"] != null:
				var g: Sprite2D = f["glow"]
				g.modulate.a = FIRE_GLOW_ALPHA * glow_gain * (0.88 + 0.12 * sin(_time * 8.0 + f["phase"]))
		for w in camp["walkers"]:
			_walk_step(w, delta)
		for b in camp["banners"]:
			_banner_step(b, delta)


## --------------------------------------------------------------- поляны в лесу


## Отдать местности поляны всех стоянок и свежих кострищ (меняются только при кочевании и угасании общин,
## то есть с ходом дней: в один и тот же день список не пересчитывается).
## У построенного поселения к кругу добавляется поляна по планировке (_layout_clearing): постройки
## далеко за кругом (делянки, загон, место у леса) и тропы тоже без деревьев и кустов.
func _sync_clearings() -> void:
	var alive: Array = world.people.alive_communities()
	var stamp := Vector4i(world.calendar.total_days, world.people.year, alive.size(), _layout_rev)
	if stamp == _clearings_stamp:
		return
	_clearings_stamp = stamp
	var lived := _lived_cells()
	var list: Array = []
	for c in alive:
		var p := hearth_point(c.cell)
		list.append(Vector3(p.x, p.y, CLEAR_SETTLED if c.settlement != null else CLEAR_CAMP))
		var camp: Dictionary = _camps.get(c.id, {})
		if not camp.is_empty() and camp["layout"] != null:
			list.append(_layout_clearing(camp["layout"], p))
		if _has_ruin(c, lived):
			var q := hearth_point(c.prev_cell)
			list.append(Vector3(q.x, q.y, CLEAR_RUIN))
	if list != _clearings:
		_clearings = list
		terrain.set_clearings(list)


## Поляна по планировке поселения lay с костром в center (для TerrainChunks.set_clearings): под каждой
## постройкой — прямоугольник без травы, а деревья и кусты отодвинуты ещё на CLEAR_SIDE по бокам,
## CLEAR_ABOVE выше и CLEAR_BELOW ниже (крона дерева, растущего ниже, закрыла бы постройку);
## вдоль троп деревьев и кустов нет на CLEAR_TRAIL, травы — на CLEAR_TRAIL_GRASS от середины тропы.
func _layout_clearing(lay, center: Vector2) -> Dictionary:
	var rects: Array = []
	for h in lay.houses:
		rects.append(h.rect)
	for w in lay.workplaces:
		rects.append(w.rect)
	for pen in lay.pens:
		rects.append(pen.rect)
	for o in lay.objects:
		rects.append(o.rect)
	rects.append_array(capital_rects(lay.capital))
	var plants: Array = []
	var grass: Array = []
	var bounds := Rect2(center, Vector2.ZERO)
	for r in rects:
		var q := Rect2(r.position + center, r.size)
		var g := q.grow_individual(CLEAR_SIDE, CLEAR_ABOVE, CLEAR_SIDE, CLEAR_BELOW)
		grass.append(q)
		plants.append(g)
		bounds = bounds.merge(g)
	var segs: Array = []
	for path in lay.paths:
		var pts: PackedVector2Array = path.points
		for i in pts.size() - 1:
			var a := pts[i] + center
			var b := pts[i + 1] + center
			segs.append([a, b])
			bounds = bounds.merge(Rect2(a, Vector2.ZERO).expand(b).grow(CLEAR_TRAIL))
	return {
		"bounds": bounds,
		"rects": plants,
		"grass": grass,
		"segs": segs,
		"r": CLEAR_TRAIL,
		"grass_r": CLEAR_TRAIL_GRASS,
	}


## Сколько места на земле занимает поселение c (пиксели мира): жилища, вещи и постройки у них —
## делянки, загон, яма (места у леса — нет: они в лесу, за краем кадра им быть можно). Пусто — не поселение.
## Планировка — та же, что у стоянки (построена она или нет).
func layout_bounds(c) -> Rect2:
	if c == null or c.settlement == null:
		return Rect2()
	var camp: Dictionary = _camps.get(c.id, {})
	var lay = camp.get("layout", null)
	if lay == null:
		lay = _make_layout(
			c, Vector2i(dwellings_for(c.headcount()), people_for(c.headcount())), look_of(c), _camp_rng(c)
		)
	var box := Rect2()
	for r in _core_rects(lay):
		box = r if not box.has_area() else box.merge(r)
	var k := cell_px / lab_cell_px
	var center := hearth_point(c.cell)
	return Rect2((box.position + center) * k, box.size * k)


## Постройки планировки у жилищ (без мест у леса), от костра.
static func _core_rects(lay) -> Array:
	var out: Array = [Rect2(-8, -15, 16, 18)]  # костёр
	for h in lay.houses:
		out.append(h.rect)
	for o in lay.objects:
		out.append(o.rect)
	for w in lay.workplaces:
		if w.kind != "forest":
			out.append(w.rect)
	out.append_array(capital_rects(lay.capital))
	return out


## Прямоугольники построек столицы cap (от костра): дом, знамя, тотем, капище, секции частокола.
static func capital_rects(cap: Dictionary) -> Array:
	var out: Array = []
	for key in ["house", "banner", "totem", "shrine"]:
		if cap.has(key):
			out.append(cap[key]["rect"])
	if cap.has("palisade"):
		for sc in cap["palisade"]["sections"]:
			out.append(sc["foot"])
	return out


## --------------------------------------------------------------- кольцо выбранного поселения


## Нарисовано ли кольцо выбранной общины c здесь, под постройками (тогда people_layer его не рисует).
func ring_drawn(c) -> bool:
	return c != null and _ring != null and _ring_id == c.id and _ring.visible


## Кольцо выбранного поселения: пунктирный сплюснутый круг по основаниям жилищ (на RING_MARGIN дальше),
## в слое следов на земле — под постройками, а не по их крышам. Только у построенного поселения;
## z — масштаб (толщина на экране).
func _update_ring(z: float) -> void:
	var c = selected
	var camp: Dictionary = _camps.get(c.id, {}) if c != null and c.alive else {}
	var lay = camp.get("layout", null)
	if lay == null:
		if _ring != null:
			_ring.visible = false
		return
	if _ring == null:
		_ring = Node2D.new()
		_ring.draw.connect(_draw_ring)
		_decals.add_child(_ring)
	var r := 0.0
	# По основаниям жилищ: у дальних (выше костра) кольцо уходит под стену, у ближних — проходит перед входом.
	for h in lay.houses:
		r = maxf(r, Vector2(h.base.x, h.base.y / PeopleLayer.CAMP_SQUASH).length())
	r = maxf(r, PeopleLayer.CAMP_RADIUS_CELLS * lab_cell_px * 0.5) + RING_MARGIN
	var w := PeopleLayer.CAMP_RING_PX / maxf(z * terrain.scale.x, 0.001)
	var at := hearth_point(c.cell)
	var key := Vector4(c.id, r, w, at.x + at.y)
	_ring.visible = true
	if key != _ring_key:
		_ring_key = key
		_ring_id = c.id
		_ring_radius = r
		_ring_width = w
		_ring.position = at
		_ring.queue_redraw()


func _draw_ring() -> void:
	var points := PackedVector2Array()
	var seg := PeopleLayer.CAMP_RING_SEG
	var total := float(PeopleLayer.CAMP_RING_DASHES * seg * 2)
	for d in PeopleLayer.CAMP_RING_DASHES:
		for q in seg:
			var a0 := TAU * (d * seg * 2 + q) / total
			var a1 := TAU * (d * seg * 2 + q + 1) / total
			points.append(Vector2(cos(a0), sin(a0) * PeopleLayer.CAMP_SQUASH) * _ring_radius)
			points.append(Vector2(cos(a1), sin(a1) * PeopleLayer.CAMP_SQUASH) * _ring_radius)
	_ring.draw_multiline(
		points, Color(PeopleLayer.RIM, 0.6), _ring_width * (PeopleLayer.CAMP_RING_PX + 2.0) / PeopleLayer.CAMP_RING_PX
	)
	_ring.draw_multiline(points, PeopleLayer.SELECT_RING, _ring_width)


## --------------------------------------------------------------- стоянка


func _sync_camp(c) -> void:
	var counts := Vector2i(dwellings_for(c.headcount()), people_for(c.headcount()))
	var look := look_of(c)
	if _camps.has(c.id):
		var camp: Dictionary = _camps[c.id]
		if camp["cell"] == c.cell and camp["counts"] == counts and camp["night"] == night and camp["look"] == look:
			return
		_drop_camp(c.id)
	_camps[c.id] = _build_camp(c, counts, look)


## Середина клетки мира в пикселях местности.
func _cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * lab_cell_px


## Где на клетке cell костёр стоянки (пиксели местности): середина клетки, а если вода реки к ней ближе
## HEARTH_KEEP_PX или места сидящих у огня в воде — ближайшая к середине точка на суше с сухими местами
## у огня, от которой до реки не меньше (или самая далёкая от реки из найденных).
## Не зависит от случайностей: та же клетка — то же место.
func hearth_point(cell: Vector2i) -> Vector2:
	if _hearths.has(cell):
		return _hearths[cell]
	var mid := _cell_center(cell)
	var best := mid
	if terrain.river_gap(mid) < HEARTH_KEEP_PX or not _sitters_dry(mid):
		var best_gap: float = terrain.river_gap(mid) if _sitters_dry(mid) else -INF
		var best_d := INF
		var n := ceili(HEARTH_SEARCH_CELLS * lab_cell_px / HEARTH_STEP_PX)
		for j in range(-n, n + 1):
			for i in range(-n, n + 1):
				var p := mid + Vector2(i, j) * HEARTH_STEP_PX
				var d := p.distance_squared_to(mid)
				if not _land(p) or not _sitters_dry(p):
					continue
				var gap: float = minf(terrain.river_gap(p), HEARTH_KEEP_PX)
				if gap > best_gap or (gap == best_gap and d < best_d):
					best = p
					best_gap = gap
					best_d = d
	_hearths[cell] = best
	return best


## У костра в точке p места сидящих (SITTER_SPOTS) — не в море и не в озере: у устья реки костёр,
## отодвинутый от реки, мог оказаться у самого моря, и сидящий у огня — в воде.
func _sitters_dry(p: Vector2) -> bool:
	var m = world.map
	for off in SITTER_SPOTS:
		var q: Vector2 = p + off
		var x := floori(q.x / lab_cell_px)
		var y := floori(q.y / lab_cell_px)
		if not m.in_bounds(x, y) or (m.water[m.index(x, y)] & (m.WATER_SEA | m.WATER_LAKE)) != 0:
			return false
	return true


## Вид стоянки на клетке: у воды, в лесу или в степи.
func camp_style(cell: Vector2i) -> int:
	var m = world.map
	for dy in range(-WATER_NEAR, WATER_NEAR + 1):
		for dx in range(-WATER_NEAR, WATER_NEAR + 1):
			var x := cell.x + dx
			var y := cell.y + dy
			if m.in_bounds(x, y) and m.water[m.index(x, y)] != m.WATER_NONE:
				return STYLE_RIVER
	if m.forest[m.index(cell.x, cell.y)] >= FOREST_CAMP:
		return STYLE_FOREST
	return STYLE_STEPPE


func _new_camp(c, counts: Vector2i, look: Array, node: Node2D) -> Dictionary:
	return {
		"cell": c.cell,
		"counts": counts,
		"look": look,
		"night": night,
		"node": node,
		"patch": null,
		"glows": [],
		"fires": [],
		"windows": [],
		"walkers": [],
		"banners": [],
		"decals": [],
		"capital": look[4] if look.size() > 4 else "",
		"people": 0,
		"dwellings": 0,
		"dwelling": look[0],
		"plots": 0,
		"plot_kind": look[2],
		"layout": null,
		"trails": null,
		"shares": c.professions.duplicate(),
	}


## Поселение по планировке (Layout в режиме early): жилища, тропинки, рабочие места по занятиям, люди.
func _build_settled(camp: Dictionary, c, center: Vector2, rng: RandomNumberGenerator) -> void:
	var look: Array = camp["look"]
	var kind: String = look[0]
	var counts: Vector2i = camp["counts"]
	var node: Node2D = camp["node"]
	var lay = _make_layout(c, counts, look, rng)
	camp["layout"] = lay
	_layout_rev += 1
	camp["patch"] = _patch(center, _patch_scale(center, PATCH_SCALE + PATCH_GROW * counts.x))
	camp["trails"] = _trails(center, lay.paths, rng)
	_hearth(camp, center, rng)
	_draw_capital(camp, center, lay.capital, look[5], rng)
	var doors: Array = []
	for h in lay.houses:
		_put(node, kind, center + h.base, h.scale, h.flip)
		if kind == SETTLED_DWELLING:
			_window(camp, center + h.base, h.scale, h.flip)
		camp["dwellings"] += 1
		doors.append(center + h.door)
	for o in lay.objects:
		_put(node, o.kind, center + o.pos, 1.0, o.flip)
	for w in lay.workplaces:
		var tl: Vector2 = center + w.rect.position
		match w.kind:
			"plot":
				_put(node, look[2], center + w.pos, 1.0, rng.randf() < 0.5)
				_fence(node, tl, w.gate, Vector2i.ONE * FENCE_SECTIONS, w.gate_top)
				camp["plots"] += 1
			"kiln":
				_put(node, "hearth_cold", center + w.pos)
				_put(node, "basket_empty", center + w.pos + Vector2(15, -1))
	for pen in lay.pens:
		_fence(node, center + pen.rect.position, pen.gate, Vector2i(pen.nx, pen.ny), pen.gate_top)
		for a in pen.animals:
			_put(node, a.kind + "_0", center + a.pos, 1.0, a.flip, ANCHORS[a.kind])
	if night:
		_place_people(camp, center, counts.y, doors, rng)
		return
	_place_workers(camp, center, counts.y, lay, rng)


## Планировка поселения c (Layout в режиме early) при counts (жилищ, людей) и виде look. Первое, что
## берёт rng стоянки (_camp_rng): та же община — та же планировка, построена стоянка или нет.
func _make_layout(c, counts: Vector2i, look: Array, rng: RandomNumberGenerator):
	var center := hearth_point(c.cell)
	return Layout.new(
		rng,
		{
			"early": true,
			"dwellings": counts.x,
			"dwelling_size": DWELLING_SIZE.get(look[0], DWELLING_SIZE[SETTLED_DWELLING]),
			"plots": look[1],
			"professions": professions_of(c),
			"dry": func(p: Vector2) -> bool: return _land(center + p),
			"shore": func(p: Vector2) -> bool: return _off_river(center + p),
			"forest": func(p: Vector2) -> float: return _forest_at(center + p),
			"clear": CLEAR_SETTLED,
			"cell": lab_cell_px,
			"origin": center,
			"steppe": camp_style(c.cell) == STYLE_STEPPE,
			"capital": look[4],
		}
	)


## Генератор случайностей стоянки общины c (только отображение): от seed мира, общины и её клетки.
func _camp_rng(c) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.params.seed_value, c.id, c.cell.x, c.cell.y])
	return rng


## Занятия общины c, у которых есть люди (id профессий; у кочевников земледельцев нет).
static func professions_of(c) -> Array:
	var out: Array = []
	for id in c.professions:
		if float(c.professions[id]) > 0.0 and (id != "farmer" or c.settlement != null):
			out.append(id)
	return out


## Занятия n работающих людей по долям shares (id → доля): каждое заметное занятие (из allowed)
## получает хотя бы одного (от большей доли к меньшей), остальные — по долям (наибольшие остатки).
static func worker_professions(shares: Dictionary, n: int, allowed: Array) -> Array:
	var ids: Array = []
	for id in shares:
		if allowed.has(id) and float(shares[id]) > 0.0:
			ids.append(id)
	ids.sort_custom(func(a, b): return shares[a] > shares[b] or (shares[a] == shares[b] and a < b))
	var out: Array = []
	if ids.is_empty():
		for i in n:
			out.append(Society.DEFAULT_PROFESSION if allowed.is_empty() else allowed[0])
		return out
	for id in ids:
		if out.size() < n:
			out.append(id)
	var total := 0.0
	for id in ids:
		total += float(shares[id])
	var left := n - out.size()
	var rem: Array = []
	var given := 0
	for id in ids:
		var want := float(shares[id]) / total * left
		var whole := floori(want)
		for k in whole:
			out.append(id)
		given += whole
		rem.append([want - whole, id])
	rem.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	for i in left - given:
		out.append(rem[i % rem.size()][1])
	return out


## Люди поселения днём: у огня сидят DAY_SITTERS, остальные ходят по тропам от своих жилищ к своим
## рабочим местам (каждый — на свою точку места, Layout.take_spot) и обратно.
func _place_workers(camp: Dictionary, center: Vector2, n: int, lay, rng: RandomNumberGenerator) -> void:
	var node: Node2D = camp["node"]
	var sitters := clampi(n - 1, 1, DAY_SITTERS)
	for i in sitters:
		var off: Vector2 = SITTER_SPOTS[i]
		_put(node, "sitter", center + off, 1.0, off.x > 0.0)
	camp["people"] += sitters
	var allowed: Array = []
	for w in lay.workplaces:
		if w.profession != "" and not allowed.has(w.profession):
			allowed.append(w.profession)
	var profs := worker_professions(camp["shares"], n - sitters, allowed)
	for i in profs.size():
		var prof: String = profs[i]
		var home: Vector2 = lay.houses[i % lay.houses.size()].door if not lay.houses.is_empty() else Vector2.ZERO
		var ws: Vector2i = lay.take_spot(prof)
		if ws.x < 0:
			# Работать негде (вокруг вода): сидит у своего жилища.
			_put(node, "sitter", center + home + Vector2(rng.randf_range(-6, 6), 4), 1.0, rng.randf() < 0.5)
			camp["people"] += 1
			continue
		var pts: PackedVector2Array = lay.route(home, lay.workplaces[ws.x].spots[ws.y])
		pts.insert(0, home)
		for k in pts.size():
			pts[k] += center
		var w := _walker(WORKER_SPRITE.get(prof, DEFAULT_WORKER_SPRITE), pts, rng)
		w["profession"] = prof
		w["spot"] = ws
		_add_walker(camp, w)


## Тропинки поселения (Line2D с шейдером дорожек) в слое следов на земле.
func _trails(center: Vector2, paths: Array, rng: RandomNumberGenerator) -> Node2D:
	var root := Node2D.new()
	root.position = center
	_decals.add_child(root)
	for p in paths:
		var line := Line2D.new()
		line.points = p.points
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		line.texture_mode = Line2D.LINE_TEXTURE_TILE
		line.texture = _white_tex()
		var curve := Curve.new()
		for i in TRAIL_WIDTH_POINTS:
			var t := float(i) / (TRAIL_WIDTH_POINTS - 1)
			curve.add_point(Vector2(t, rng.randf_range(TRAIL_WIDTH_VARY.x, TRAIL_WIDTH_VARY.y) / TRAIL_WIDTH_VARY.y))
		line.width_curve = curve
		line.width = p.width * TRAIL_WIDTH_VARY.y
		var m := ShaderMaterial.new()
		m.shader = SHADER_PATH
		m.set_shader_parameter("style", p.style)
		m.set_shader_parameter("ruts", 0.0)
		line.material = m
		root.add_child(line)
	return root


func _white_tex() -> Texture2D:
	if not _textures.has("_white"):
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_textures["_white"] = ImageTexture.create_from_image(img)
	return _textures["_white"]


## Лесистость клетки мира под точкой p (пиксели местности); вода и край карты — 0.
func _forest_at(p: Vector2) -> float:
	var m = world.map
	var x := floori(p.x / lab_cell_px)
	var y := floori(p.y / lab_cell_px)
	if not m.in_bounds(x, y) or m.water[m.index(x, y)] != m.WATER_NONE:
		return 0.0
	return m.forest[m.index(x, y)]


func _build_camp(c, counts: Vector2i, look: Array) -> Dictionary:
	var rng := _camp_rng(c)
	var center := hearth_point(c.cell)
	var node := Node2D.new()
	node.y_sort_enabled = true
	_close.add_child(node)
	var camp := _new_camp(c, counts, look, node)
	if c.settlement != null:
		_build_settled(camp, c, center, rng)
		return camp
	var nd := counts.x
	camp["patch"] = _patch(center, _patch_scale(center, PATCH_SCALE + PATCH_GROW * nd))
	_hearth(camp, center, rng)
	# Жилища кругом, входом к костру (спрайты смотрят вправо: справа от костра — отражены).
	var style := camp_style(c.cell)
	var kind: String = look[0]
	var base := rng.randf() * TAU
	var grow := maxf(0.0, nd - 6.0) * RING_GROW
	var doors: Array = []
	# Стоянка-столица: шатёр вождя, тотем и знамя за костром; жилища на их месте не ставятся.
	var cap: Dictionary = _camp_capital(center, look[4]) if look[4] != "" else {}
	var taken: Array = []
	for key in ["house", "banner", "totem"]:
		if cap.has(key):
			taken.append(Rect2(cap[key]["rect"].position + center, cap[key]["rect"].size).grow(4.0))
	for i in nd:
		var ang := base + TAU * i / nd + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(RING_RADIUS.x, RING_RADIUS.y) + grow
		var off := Vector2(cos(ang), sin(ang) * RING_SQUASH) * r
		var p := center + off
		if not _walkable(p):
			p = center + off * 0.7
			if not _walkable(p):
				continue
		if _hits_any(p, DWELLING_SIZE.get(kind, DWELLING_SIZE[SETTLED_DWELLING]), taken):
			continue
		var k := rng.randf_range(0.9, 1.0)
		_put(node, kind, p, k, off.x > 0.0)
		if kind == SETTLED_DWELLING:
			_window(camp, p, k, off.x > 0.0)
		camp["dwellings"] += 1
		doors.append(center + off * 0.72)
	# Навес для сушки и следы деятельности — между жилищами и костром.
	var things := ["brushwood", "basket_berries", "bones"]
	if nd >= 2:
		things.push_front("drying_rack")
	things.append("hide_frame")
	if style == STYLE_STEPPE:
		things.append("hide_frame")
	if nd >= 4:
		things.append("basket_empty")
	for j in things.size():
		var ang := base + TAU * (j + 0.5) / things.size()
		var r := RING_RADIUS.x * (0.8 if things[j] == "drying_rack" else rng.randf_range(0.4, 0.62))
		var p := center + Vector2(cos(ang), sin(ang) * RING_SQUASH) * r
		if _walkable(p) and not _hits_any(p, THING_SIZE, taken):
			_put(node, things[j], p, rng.randf_range(0.85, 1.0), rng.randf() < 0.5)
	if not cap.is_empty():
		_draw_capital(camp, center, cap, look[5], rng)
	var fields: Array = _plots(camp, center, look[1], look[2], _plots_angle(center, look[1]), rng)
	_place_people(camp, center, counts.y, doors, rng, fields)
	return camp


## Жилище размера size с основанием p задевает один из прямоугольников rects.
static func _hits_any(p: Vector2, size: Vector2, rects: Array) -> bool:
	var r := Rect2(p - Vector2(size.x * 0.5, size.y - 2.0), size)
	for q in rects:
		if r.intersects(q):
			return true
	return false


## Столица-стоянка (не поселение, планировки нет): шатёр вождя за костром, тотем и знамя у входа, поодаль круг
## менгиров с огнём — в том же виде, что Layout.capital (точки от костра center), только на суше.
func _camp_capital(center: Vector2, kind: String) -> Dictionary:
	var cap := {"kind": kind}
	for t in Layout.CAPITAL_HOUSE_TRIES:
		var ang := -PI * 0.5 + PI / 8.0 * ceili(t / 2.0) * (1.0 if t % 2 == 1 else -1.0)
		var b := Layout.ring_point(ang, Layout.CAPITAL_HOUSE_R).round()
		var rect := Layout.capital_foot("chief_hut", b)
		if _rect_on_land(rect, center):
			cap["house"] = {"kind": "chief_hut", "base": b, "rect": rect, "scale": 1.0}
			break
	if not cap.has("house"):
		return {}
	var hb: Vector2 = cap["house"]["base"]
	var half: float = cap["house"]["rect"].size.x * 0.5
	for pair in [["banner", "banner_pole", -1.0], ["totem", "totem", 1.0]]:
		var w: float = Layout.CAPITAL_FOOT[pair[1]][0].x
		var pos: Vector2 = (hb + Vector2(pair[2] * (half + Layout.CAPITAL_SIDE_GAP + w * 0.5), 4.0)).round()
		var rect := Layout.capital_foot(pair[1], pos)
		if _rect_on_land(rect, center):
			cap[pair[0]] = {"pos": pos, "rect": rect}
	var a0 := atan2(hb.y, hb.x) + PI * 0.75
	for t in CAMP_SHRINE_TRIES:
		var pos := Layout.ring_point(a0 + TAU * t / CAMP_SHRINE_TRIES, RING_RADIUS.y + CAMP_SHRINE_OUT).round()
		var rect := Layout.capital_foot("shrine_ground", pos, Layout.CHIEFDOM_SHRINE_SCALE)
		if not _rect_on_land(rect, center):
			continue
		var sh := {"center": pos, "rect": rect, "scale": Layout.CHIEFDOM_SHRINE_SCALE, "fires": [], "menhirs": []}
		for m in Layout.MENHIRS:
			sh["menhirs"].append(pos + m)
		sh["fires"].append(pos + Layout.MENHIR_FIRE)
		cap["shrine"] = sh
		break
	return cap


## Прямоугольник rect (от костра center) на суше и не у самой реки: углы и середина.
func _rect_on_land(rect: Rect2, center: Vector2) -> bool:
	var r := Rect2(rect.position + center, rect.size)
	for p in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.get_center()]:
		if not _walkable(p):
			return false
	return true


## Постройки столицы cap (Layout.capital или _camp_capital; точки от костра center) цвета color.
func _draw_capital(camp: Dictionary, center: Vector2, cap: Dictionary, color: Color, rng) -> void:
	if cap.is_empty():
		return
	var node: Node2D = camp["node"]
	if cap.has("house"):
		var h: Dictionary = cap["house"]
		var hp: Vector2 = center + h["base"]
		_sput(node, h["kind"], hp, h["scale"])
		if h["kind"] == "chief_house":
			for wpt in CHIEF_WINDOWS:
				var gp: Vector2 = hp + (wpt - STATE_ANCHORS["chief_house"]) * SPRITE_SCALE * h["scale"]
				var g := _glow(gp, CHIEF_WINDOW_GLOW_PX, Color(COLOR_WINDOW, WINDOW_GLOW_ALPHA * glow_gain))
				camp["glows"].append(g)
				camp["windows"].append(g)
	if cap.has("banner"):
		var pole := _sput(node, "banner_pole", center + cap["banner"]["pos"])
		var step: int = rng.randi() % BANNER_CYCLE.size()
		var cloth := _overlay(pole, "banner_cloth_%d" % BANNER_CYCLE[step], color)
		camp["banners"].append({"sprite": cloth, "step": step, "timer": rng.randf() * BANNER_FRAME_TIME})
	if cap.has("totem"):
		_overlay(_sput(node, "totem", center + cap["totem"]["pos"]), "totem_ribbons", color)
	if cap.has("shrine"):
		var sh: Dictionary = cap["shrine"]
		var g := Sprite2D.new()
		g.texture = _tex("shrine_ground")
		g.position = center + sh["center"]
		g.scale = Vector2.ONE * SPRITE_SCALE * sh["scale"]
		_decals.add_child(g)
		camp["decals"].append(g)
		if sh.has("idol"):
			_sput(node, "idol", center + sh["idol"])
		for m in sh["menhirs"]:
			_sput(node, "menhir", center + m, rng.randf_range(0.85, 1.0), rng.randf() < 0.5)
		for f in sh["fires"]:
			_hearth(camp, center + f, rng)
			var fire: Dictionary = camp["fires"][-1]
			fire["sprite"].scale = Vector2.ONE * SPRITE_SCALE * SHRINE_FIRE_SCALE
	if cap.has("palisade"):
		for sc in cap["palisade"]["sections"]:
			_sput(node, sc["kind"], center + sc["pos"])


## Спрайт набора state (привязка — STATE_ANCHORS).
func _sput(parent: Node2D, kind: String, pos: Vector2, k := 1.0, flip := false) -> Sprite2D:
	return _put(parent, kind, pos, k, flip, STATE_ANCHORS[kind])


## Серый слой (полотнище, ленты) поверх спрайта base, окрашенный цветом государства: дочерний спрайт с той же
## привязкой — лежит ровно поверх и сортируется вместе с основой.
func _overlay(base: Sprite2D, kind: String, color: Color) -> Sprite2D:
	var o := Sprite2D.new()
	o.texture = _tex(kind)
	o.centered = false
	o.offset = base.offset
	o.modulate = color
	base.add_child(o)
	return o


## Кадр знамени: 0 → 1 → 2 → 1 → 0; у каждого знамени свой разбег, чтобы не колыхались хором.
func _banner_step(b: Dictionary, delta: float) -> void:
	b["timer"] -= delta
	if b["timer"] > 0.0:
		return
	b["step"] = (b["step"] + 1) % BANNER_CYCLE.size()
	b["timer"] = BANNER_FRAME_TIME * _anim_rng.randf_range(0.8, 1.2)
	(b["sprite"] as Sprite2D).texture = _tex("banner_cloth_%d" % BANNER_CYCLE[b["step"]])


## Делянки поселения за плетнём (места — _plot_spots); делянка, плетень которой заходит в воду, не ставится.
## Возвращает точки делянок (туда ходят люди).
func _plots(camp: Dictionary, center: Vector2, n: int, kind: String, ang0: float, rng) -> Array:
	var out: Array = []
	for pos in _plot_spots(center, n, ang0):
		if not _plot_fits(pos):
			continue
		_put(camp["node"], kind, pos, 1.0, rng.randf() < 0.5)
		_fence(camp["node"], pos - PLOT_IN_FENCE, rng.randi() % FENCE_SECTIONS)
		camp["plots"] += 1
		out.append(pos + Vector2(0, -8))
	return out


## Куда от костра лечь делянкам: из PLOT_DIRECTIONS направлений — где больше делянок встанет на сушу;
## из равных — ближе к востоку (вправо на экране).
func _plots_angle(center: Vector2, n: int) -> float:
	var best := 0.0
	var best_n := -1
	for d in PLOT_DIRECTIONS:
		var ang := TAU * d / PLOT_DIRECTIONS
		var ok := 0
		for pos in _plot_spots(center, n, ang):
			if _plot_fits(pos):
				ok += 1
		if ok > best_n or (ok == best_n and cos(ang) > cos(best)):
			best_n = ok
			best = ang
	return best


## Места делянок (основания): блок по сетке за кругом жилищ в направлении ang0 (до PLOTS_PER_ROW
## в ряд), ближе к костру — первыми. Плетни (квадраты plot_fence_rect) не пересекаются.
static func _plot_spots(center: Vector2, n: int, ang0: float) -> Array:
	return Layout.early_plot_spots(center, n, ang0)


## Квадрат плетня делянки с основанием pos.
static func plot_fence_rect(pos: Vector2) -> Rect2:
	return Layout.early_fence_rect(pos)


## Плетень делянки с основанием pos целиком на суше.
func _plot_fits(pos: Vector2) -> bool:
	var tl: Vector2 = pos - PLOT_IN_FENCE
	var f := Vector2.ONE * FENCE_STEP * FENCE_SECTIONS
	return _walkable(tl) and _walkable(tl + f) and _walkable(tl + Vector2(f.x, 0)) and _walkable(tl + Vector2(0, f.y))


## Низкий плетень (README набора): n.x × n.y секций по FENCE_STEP, калитка — пропущенная секция gate
## нижнего ряда (gate_top — верхнего).
func _fence(node: Node2D, top_left: Vector2, gate: int, n := Vector2i.ONE * FENCE_SECTIONS, gate_top := false) -> void:
	for i in n.x:
		if i != gate or not gate_top:
			_put(node, "wattle_low_h", top_left + Vector2(i * FENCE_STEP, 0))
		if i != gate or gate_top:
			_put(node, "wattle_low_h", top_left + Vector2(i * FENCE_STEP, n.y * FENCE_STEP))
	for j in n.y:
		_put(node, "wattle_low_v", top_left + Vector2(0, j * FENCE_STEP))
		_put(node, "wattle_low_v", top_left + Vector2(n.x * FENCE_STEP, j * FENCE_STEP))


## Свет в окне мазанки (виден ночью, как свет костров). pos — основание мазанки, k — её масштаб.
func _window(camp: Dictionary, pos: Vector2, k: float, flip: bool) -> void:
	var off := (MAZANKA_WINDOW - ANCHORS["mazanka"]) * SPRITE_SCALE * k
	if flip:
		off.x = -off.x
	var g := _glow(pos + off, WINDOW_GLOW_PX, Color(COLOR_WINDOW, WINDOW_GLOW_ALPHA * glow_gain))
	camp["glows"].append(g)
	camp["windows"].append(g)


## Люди стоянки: днём сидят у огня и ходят в угодья, ночью сидят у огня и спят у жилищ.
## fields — точки делянок поселения: собирательницы ходят туда (если делянки есть).
func _place_people(
	camp: Dictionary, center: Vector2, n: int, doors: Array, rng: RandomNumberGenerator, fields: Array = []
) -> void:
	var node: Node2D = camp["node"]
	# Ночью у огня NIGHT_SITTERS, днём DAY_SITTERS, но хоть один человек ходит (если людей больше одного).
	var sitters := mini(n, NIGHT_SITTERS) if night else clampi(n - 1, 1, DAY_SITTERS)
	for i in sitters:
		var off: Vector2 = SITTER_SPOTS[i]
		_put(node, "sitter", center + off, 1.0, off.x > 0.0)
	camp["people"] += sitters
	for i in range(sitters, n):
		if night:
			var at: Vector2 = doors[i % doors.size()] if not doors.is_empty() else center + Vector2(0, 24)
			at += Vector2(rng.randf_range(-6, 6), rng.randf_range(-3, 3))
			_put(node, "sleeper", at, rng.randf_range(0.9, 1.0), rng.randf() < 0.5)
			camp["people"] += 1
			continue
		var kind := "gatherer" if i % 2 == 0 else "hunter"
		var ang := rng.randf() * TAU
		var a := center + Vector2(cos(ang), sin(ang) * RING_SQUASH) * WALK_FROM
		if not _walkable(a):
			a = center  # край площадки у воды — идёт от костра
		var b := a
		if kind == "gatherer" and not fields.is_empty() and _dry_line(a, fields[(i / 2) % fields.size()]):
			b = fields[(i / 2) % fields.size()]
		# Путь в угодья — по суше, реку не переходит (#145).
		for t in WALK_TRIES if b == a else 0:
			var q := (
				center
				+ Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(WALK_RANGE.x, WALK_RANGE.y) * lab_cell_px
			)
			if _dry_line(a, q):
				b = q
				break
		_add_walker(camp, _walker(kind, PackedVector2Array([a, b]), rng))


## Ходок по ломаной pts (туда и обратно): спрайт kind, место на пути и направление — случайные.
func _walker(kind: String, pts: PackedVector2Array, rng: RandomNumberGenerator) -> Dictionary:
	var total := 0.0
	for k in range(1, pts.size()):
		total += pts[k - 1].distance_to(pts[k])
	var w := {
		"kind": kind,
		"pts": pts,
		"len": total,
		"d": rng.randf() * total,
		"dir": 1.0 if rng.randf() < 0.5 else -1.0,
		"frame": rng.randi() % 3,
		"frame_timer": rng.randf() / WALK_FPS,
		"heading": Vector2.RIGHT,
	}
	return w


func _add_walker(camp: Dictionary, w: Dictionary) -> void:
	w["sprite"] = _put(camp["node"], w["kind"] + "_walk_%d" % w["frame"], Vector2.ZERO, 1.0, false, ANCHORS[w["kind"]])
	_walk_place(w)
	camp["walkers"].append(w)
	camp["people"] += 1


## Костёр с огнём из трёх кадров и светом (виден ночью).
func _hearth(camp: Dictionary, pos: Vector2, rng: RandomNumberGenerator) -> void:
	var frame := rng.randi() % 3
	var s := _put(camp["node"], "hearth_%d" % frame, pos, 1.0, false, ANCHORS["hearth"])
	var g := _glow(
		pos + (FIRE_LIGHT - ANCHORS["hearth"]) * SPRITE_SCALE,
		FIRE_GLOW_PX,
		Color(COLOR_FIRE, FIRE_GLOW_ALPHA * glow_gain)
	)
	camp["glows"].append(g)
	(
		camp["fires"]
		. append(
			{
				"sprite": s,
				"frame": frame,
				"glow": g,
				"timer": rng.randf() * FIRE_FRAME_TIME,
				"phase": rng.randf() * TAU,
			}
		)
	)


## Остывшее кострище на старом месте стоянки.
func _build_ruin(cell: Vector2i) -> Dictionary:
	var p := hearth_point(cell)
	var node := Node2D.new()
	_close.add_child(node)
	_put(node, "hearth_cold", p, 1.0, false)
	return {"node": node, "patch": _patch(p, PATCH_SCALE * 0.6)}


func _drop_camp(id) -> void:
	var camp: Dictionary = _camps[id]
	sprite_count -= camp["node"].get_child_count()
	_free_node(camp["node"])
	_free_node(camp["patch"])
	if camp["trails"] != null:
		_free_node(camp["trails"])
	if camp["layout"] != null:
		_layout_rev += 1
	for g in camp["glows"]:
		_free_node(g)
	for d in camp["decals"]:
		_free_node(d)
	_camps.erase(id)


func _drop_ruin(cell: Vector2i) -> void:
	var r: Dictionary = _ruins[cell]
	sprite_count -= r["node"].get_child_count()
	_free_node(r["node"])
	_free_node(r["patch"])
	_ruins.erase(cell)


func _clear_all() -> void:
	if _ring != null:
		_ring.visible = false
	for id in _camps.keys():
		_drop_camp(id)
	for cell in _ruins.keys():
		_drop_ruin(cell)


func _free_node(n: Node) -> void:
	n.get_parent().remove_child(n)
	n.free()  # стоянка ушла из кадра: освобождаем сразу (как участки местности)


## --------------------------------------------------------------- спрайты


## Поставить спрайт так, чтобы точка привязки попала в pos (пиксели местности).
func _put(parent: Node2D, kind: String, pos: Vector2, k := 1.0, flip := false, anchor := Vector2(-1, -1)) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex(kind)
	s.centered = false
	s.offset = -(anchor if anchor.x >= 0.0 else ANCHORS[kind])
	s.position = pos
	s.scale = Vector2(SPRITE_SCALE * k * (-1.0 if flip else 1.0), SPRITE_SCALE * k)
	parent.add_child(s)
	sprite_count += 1
	return s


## Вытоптанная площадка: в слое следов на земле, под всеми спрайтами.
func _patch(center: Vector2, k: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex("camp_patch")
	s.position = center
	s.scale = k * SPRITE_SCALE
	_decals.add_child(s)
	return s


## Площадка не заходит в воду: у берега она меньше (край проверяется по PATCH_EDGE_POINTS точкам).
func _patch_scale(center: Vector2, k: Vector2) -> Vector2:
	var half := _tex("camp_patch").get_size() * SPRITE_SCALE * 0.5 * PATCH_EDGE
	while k.x > PATCH_MIN:
		var dry := true
		for i in PATCH_EDGE_POINTS:
			var ang := TAU * i / PATCH_EDGE_POINTS
			var q := center + Vector2(cos(ang) * half.x * k.x, sin(ang) * half.y * k.y)
			if not _land(q) or terrain.river_gap(q) < PATCH_RIVER_PX:
				dry = false
				break
		if dry:
			break
		k *= PATCH_SHRINK
	return k


## Свет (костра, окна; сложение цветов) в слое света над ночным затемнением, в координатах мира.
## size — пятно света в пикселях местности.
func _glow(pos: Vector2, size: float, color: Color) -> Sprite2D:
	var g := Sprite2D.new()
	g.texture = TEX_GLOW
	var k: float = terrain.scale.x
	g.position = pos * k
	g.scale = Vector2.ONE * size * k / TEX_GLOW.get_size().x
	g.modulate = color
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = m
	_glow_root.add_child(g)
	return g


## Шаг ходока: по своей ломаной туда и обратно, смотрит по ходу, кадры шага по кругу.
func _walk_step(w: Dictionary, delta: float) -> void:
	w["d"] += w["dir"] * WALK_SPEED * delta
	if w["d"] >= w["len"] or w["d"] <= 0.0:
		w["d"] = clampf(w["d"], 0.0, w["len"])
		w["dir"] = -w["dir"]
	_walk_place(w)
	var s: Sprite2D = w["sprite"]
	w["frame_timer"] -= delta
	if w["frame_timer"] <= 0.0:
		w["frame"] = (w["frame"] + 1) % 3
		w["frame_timer"] = 1.0 / WALK_FPS
		s.texture = _tex("%s_walk_%d" % [w["kind"], w["frame"]])


## Точка ходока на его ломаной (пройдено d от начала) и куда он смотрит (по ходу на этом отрезке).
static func walker_point(w: Dictionary) -> Vector2:
	var pts: PackedVector2Array = w["pts"]
	var d: float = w["d"]
	for k in range(1, pts.size()):
		var seg := pts[k - 1].distance_to(pts[k])
		if d <= seg or k == pts.size() - 1:
			w["heading"] = pts[k] - pts[k - 1]
			return pts[k - 1].lerp(pts[k], clampf(d / maxf(seg, 0.001), 0.0, 1.0))
		d -= seg
	return pts[0]


func _walk_place(w: Dictionary) -> void:
	var s: Sprite2D = w["sprite"]
	s.position = walker_point(w)
	var h: Vector2 = w["heading"]
	if absf(h.x) > 0.01:
		var right: bool = h.x * w["dir"] >= 0.0
		s.scale.x = absf(s.scale.x) * (1.0 if right else -1.0)


## Можно ли стоять в точке p (пиксели местности): суша без рек и озёр.
func _walkable(p: Vector2) -> bool:
	return _land(p) and _off_river(p)


## Весь отрезок a → b (пиксели местности) по суше: точки не реже WALK_DRY_STEP.
func _dry_line(a: Vector2, b: Vector2) -> bool:
	var n := maxi(ceili(a.distance_to(b) / WALK_DRY_STEP), 1)
	for i in n + 1:
		if not _walkable(a.lerp(b, float(i) / n)):
			return false
	return true


## Клетка мира под точкой p (пиксели местности) — суша (без воды по карте).
func _land(p: Vector2) -> bool:
	var m = world.map
	var x := floori(p.x / lab_cell_px)
	var y := floori(p.y / lab_cell_px)
	return m.in_bounds(x, y) and m.water[m.index(x, y)] == m.WATER_NONE


## Точка p (пиксели местности) не в реке, как она нарисована, и не на самой кромке (#145).
func _off_river(p: Vector2) -> bool:
	return terrain.river_gap(p) >= RIVER_KEEP_PX


func _tex(kind: String) -> Texture2D:
	if not _textures.has(kind):
		var path := DIR + kind + ".svg"
		if not ResourceLoader.exists(path):
			path = ANIMAL_DIR + kind + ".svg"  # животные загона — из набора деревни
		if not ResourceLoader.exists(path):
			path = STATE_DIR + kind + ".svg"  # столица государства (#154)
		_textures[kind] = load(path)
	return _textures[kind]

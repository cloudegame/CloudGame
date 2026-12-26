extends Node3D
## Поселение вблизи (#219, 3D-4): сцена в метрах, построенная из данных общины — численность, эпоха, занятия,
## делянки, столица — по той же планировке, что 2D-стоянка вблизи (SettlementLayout в режиме early, #143):
## жилища кругом костра входом к нему, тропинки, делянки за плетнём, загон скотоводов, обжиговая яма гончаров,
## места у леса, вещи у костра; у столицы — дом правителя или шатёр вождя, знамя, тотем, капище, частокол.
## Земля и вода — из рельефа 3D-карты (relief.gd) под поселением: одна единица рельефа — UNIT_M метров,
## берег моря, озеро и река там же, где на карте; лес — по лесистости клеток. Постройки — модели props3d.gd
## (жилища и амбары — постройки пробы buildings3d.gd по эпохе общины, #250; шатры кочевников, дом правителя
## и мелочи — props3d.gd), люди и звери — простые фигуры-заглушки с движением:
## днём люди ходят по тропам от жилищ к рабочим местам и обратно, двое-трое сидят у огня; ночью все у огня
## или спят у входов; олени пасутся у опушки, волки ходят цепочкой поодаль (по численности зверей участка).
## Звук в пространстве (#222): костёр и гул поселения — из своих точек (стерео по камере), стадо — у загона
## или у оленей, река — у русла; эхо в лесу и горах.
## Свет — свой (камера берёт окружение сцены): день, сумерки и ночь по часу (set_darkness) — луна, огонь костра,
## свет в дверях. Только отображение: мир (scripts/sim) только читается.

const Relief = preload("res://scripts/view/world3d/relief.gd")
const Props3D = preload("res://scripts/view/world3d/props3d.gd")
const Buildings3D = preload("res://scripts/view/world3d/buildings3d.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")
const Photo = preload("res://scripts/view/world3d/photo.gd")
const Tex3D = preload("res://scripts/view/world3d/tex3d.gd")
const Lighting3D = preload("res://scripts/view/world3d/lighting3d.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const Layout = preload("res://scripts/sim/settlement_layout.gd")
const People = preload("res://scripts/sim/people/people.gd")
const State = preload("res://scripts/sim/people/state.gd")
const Animals = preload("res://scripts/sim/animals.gd")
const CampLayer = preload("res://scripts/view/camp_layer.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const SpatialSound = preload("res://scripts/view/audio/spatial_sound.gd")
const SHADER_GROUND := preload("res://assets/shaders/world3d/settle_ground.gdshader")
const SHADER_WATER := preload("res://assets/shaders/world3d/close_water.gdshader")
const SHADER_PROPS := preload("res://assets/shaders/world3d/props.gdshader")
const SHADER_SMOKE := preload("res://assets/shaders/world3d/smoke.gdshader")

## Масштаб: пиксель планировки (как у 2D-стоянки) — M_PER_PX метров; единица рельефа — UNIT_M метров по земле,
## высоты рельефа — VERT_M метров на единицу (рельеф карты сильно преувеличен по высоте).
const M_PER_PX := 0.16
const UNIT_M := 7.5
const VERT_M := 1.6
const CLEAR_PX := 210.0  # поляна поселения для планировки (как CampLayer.CLEAR_SETTLED)
## Земля: квадрат GROUND_M метров с шагом GROUND_STEP; середина ровнее (FLAT_R — от и до, метры).
const GROUND_M := 260.0
const GROUND_STEP := 2.0
const FLAT_R := Vector2(22.0, 60.0)
const BUMP_M := Vector2(0.12, 0.5)  # бугры земли: у середины и вдали
const FAR_M := 2400.0  # дальняя земля за краем (скрыта дымкой)
## Маска земли (утоптанная земля, тропы, делянки): MASK_RES пикселей на MASK_M метров.
const MASK_M := 180.0
const MASK_RES := 512
const FIRE_YARD_M := 5.5  # утоптанная площадка у костра
const DOOR_YARD_M := 2.6  # и у входа в жилище
const TRAIL_WIDEN := 1.5  # тропы на земле шире, чем в планировке
## Вода: суша — выше уровня воды на DRY_ABOVE; река: ширина — ширина на карте × UNIT_M, не меньше RIVER_MIN_M,
## русло глубже воды на RIVER_BED_M, вода ниже берега на RIVER_SINK_M.
const DRY_ABOVE := 0.4
const RIVER_MIN_M := 3.5
const RIVER_BED_M := 1.1
const RIVER_SINK_M := 0.45
const RIVER_REACH := 1.6  # русло с берегами — на столько ширин от оси
const RIVER_KEEP := 1.3  # постройки — не ближе стольких ширин к оси
## Постройки: метров на единицу модели props3d (у модели высота ≈ 1).
const PROP_M := {
	Props3D.SHELTER: 3.4,
	Props3D.HIDE_TENT: 3.3,
	Props3D.PIT_HOUSE: 3.6,
	Props3D.MAZANKA: 3.5,
	Props3D.CHIEF_HOUSE: 3.8,
	Props3D.BIG_TENT: 3.2,
	Props3D.BANNER: 2.2,
	Props3D.TOTEM: 2.0,
	Props3D.POST: 2.6,
}
## Постройки пробы (buildings3d.gd, #250): дом пробы ≈ 5 м в поперечнике, место жилища в планировке — меньше,
## поэтому × HOUSE_M; длинный сруб ещё × LONG_HOUSE_K, амбар × GRANARY_K. Шатров (кочевники степи) в наборе
## пробы нет — они остаются моделями props3d.
const HOUSE_M := 0.78
const LONG_HOUSE_K := 0.85
const GRANARY_K := 0.9
## Куда смотрит вход модели (props3d): у дома — вдоль +x, у шатров, шалаша и полуземлянки — вдоль +z.
const DOOR_ALONG_X := [Props3D.MAZANKA, Props3D.CHIEF_HOUSE]
## Вид жилища планировки (размер места, CampLayer.DWELLING_SIZE) по модели props3d.
const LAYOUT_DWELLING := {
	Props3D.SHELTER: "shelter_branch",
	Props3D.HIDE_TENT: "hut_hide",
	Props3D.PIT_HOUSE: "pit_house",
	Props3D.MAZANKA: "mazanka",
}
## Цвета моделей props3d подобраны для макетов издалека; вблизи они слишком светлые — × PROP_SHADE.
const PROP_SHADE := 0.45
const FENCE_POST_M := 1.1  # высота кола плетня
const FENCE_STEP_M := 1.3  # шаг кольев плетня
## Лес: сетка посадки TREE_STEP метров, высота дерева — TREE_M × высота модели; на поляне (CLEAR_M от середины
## и TREE_KEEP_M от построек и троп) деревьев нет; одиночные деревья на лугу — LONE_TREE.
const TREE_STEP := 4.2
const TREE_M := 8.5
const TREE_CLEAR_M := 26.0
const TREE_KEEP_M := 3.5
const LONE_TREE := 0.03
const MAX_TREES := 2200
const TREE_SQUARE_M := 65.0  # квадраты леса (у каждого своя ближняя и дальняя детализация)
const TREE_HI_M := 70.0  # ближе — подробные деревья с тенью
const TREE_FAR_M := 700.0
## Люди: фигура на PEOPLE_PER_FIGURE человек, не больше MAX_FIGURES; днём у огня сидят DAY_SITTERS,
## ночью NIGHT_SITTERS, остальные спят у входов. Скорость шага — WALK_SPEED м/с, у места работы — WORK_STAY с.
const PEOPLE_PER_FIGURE := 3.0
const MAX_FIGURES := 30
const DAY_SITTERS := 3
const NIGHT_SITTERS := 4
const WALK_SPEED := 1.25
const WORK_STAY := Vector2(6.0, 14.0)
const SIT_RING_M := 2.4  # сидят кругом у огня
const FIGURE_H := Vector2(1.55, 1.8)
const SKIN := [Color(0.62, 0.45, 0.33), Color(0.48, 0.33, 0.23), Color(0.72, 0.55, 0.42), Color(0.38, 0.26, 0.18)]
const CLOTHES := [Color(0.45, 0.34, 0.22), Color(0.36, 0.28, 0.2), Color(0.52, 0.44, 0.3), Color(0.3, 0.25, 0.2)]
## Звери участка: оленей — один на DEER_PER_FIGURE зверей участка, не больше MAX_DEER; волков — MAX_WOLVES.
const DEER_PER_FIGURE := 40.0
const MAX_DEER := 9
const WOLF_PER_FIGURE := 6.0
const MAX_WOLVES := 5
const HERD_R := Vector2(45.0, 75.0)  # олени — у опушки на таком расстоянии от середины
const WOLF_R := 95.0  # волки — кругом поодаль
const DEER_SPEED := 0.6
const WOLF_SPEED := 1.6
const PEN_ANIMAL_M := 0.9  # овца/корова загона — во столько раз меньше оленя
## Огонь: свет костра днём и ночью; дым — столб smoke.gdshader в метрах.
const FIRE_ENERGY := Vector2(0.6, 4.5)
const FIRE_RANGE := 16.0
const FIRE_COLOR := Color(1.0, 0.58, 0.25)
const SMOKE := {"height": 9.0, "width": 0.9, "spread": 2.6, "wind": Vector2(2.4, 0.9)}
const DOOR_GLOW := Color(1.0, 0.5, 0.2)
## Свет (как Lighting3D: настрой «день»; ночью — луна).
const SUN_DAY := {"elev": 34.0, "azim": 140.0, "color": Color(1.0, 0.92, 0.8), "energy": 2.1}
const SUN_NIGHT := {"elev": 40.0, "azim": 200.0, "color": Color(0.55, 0.65, 0.95), "energy": 0.18}
const AMBIENT := Vector2(0.9, 0.08)  # энергия окружения днём и ночью
const SKY_ENERGY := Vector2(0.55, 0.04)
const FOG_DAY := Color(0.72, 0.78, 0.86)
const FOG_NIGHT := Color(0.05, 0.07, 0.12)
const FOG_DENSITY := 0.003
const SHADOW_M := 140.0
## Звук: эхо-зона над лесом и горами — такого размера; события поселения — раз в EVENT_EVERY секунд.
const ECHO_SIZE := Vector3(400.0, 200.0, 400.0)

var world
var relief: Relief
var community
var state  # государство общины или null
var view_mul := 1.0
var center_u := Vector2.ZERO  # середина поселения в единицах рельефа
var base0 := 0.0  # высота рельефа в середине (единицы): от неё отсчитываются метры
var water_y := -1000.0  # уровень моря и озёр в сцене (м) или очень низко — воды нет
var layout
var kind := Props3D.SHELTER  # вид жилищ
var settled := false
var darkness := 0.0
var stats := {}
var figures: Array = []  # {"node", "path": PackedVector3Array, "seg", "t", "mode", "home", "work", "wait"}
var beasts: Array = []  # {"node", "center": Vector3, "r", "ang", "speed", "kind"}
var sounds := {}  # вид → AudioStreamPlayer3D
var hearth := Vector3.ZERO
var sun: DirectionalLight3D
var env: Environment
var fire_light: OmniLight3D
var animate := true  # в кадре скриншота люди и звери стоят
var houses: Array = []  # постройки пробы: {"kind", "pos": Vector3, "yaw", "scale", "seed"}
var _rng := RandomNumberGenerator.new()
var _noise := FastNoiseLite.new()
var _noise_tex: Texture2D
var _rivers: Array = []  # отрезки рек в сцене: [Vector2 a, Vector2 b, ширина м, уровень воды a, уровень b]
var _heights := PackedFloat32Array()  # сетка земли
var _grid_n := 0
var _mask: Image
var _door_glows: Array = []  # MeshInstance3D дверей (светятся ночью)
var _houses_node: Node3D  # их меши (по одному на материал); ночью перестраиваются — проёмы светятся
var _glow_mat: StandardMaterial3D
var _props_mat: ShaderMaterial
var _flames: Array = []
var _time := 0.0
var _solid_m: Array = []  # места построек (Rect2, метры) — для деревьев
var _arrays := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]  # постройки: один меш


## Построить сцену общины c. noise — общая текстура шума 3D-карты.
func build(w, r: Relief, c, noise: Texture2D, view_distance := 1.0) -> void:
	var t0 := Time.get_ticks_msec()
	world = w
	relief = r
	community = c
	view_mul = view_distance
	name = "SettlementClose"
	_noise_tex = noise
	_rng.seed = hash([r.seed_value, c.id, c.cell.x, c.cell.y, 219])
	_noise.seed = r.seed_value + 219
	_noise.frequency = 0.035
	_noise.fractal_octaves = 3
	state = world.states.state_of(c)
	settled = c.settlement != null
	center_u = Settlements3D.center_of(c)
	base0 = maxf(relief.base_height(center_u.x, center_u.y), 0.2)
	var m = world.map
	var biome: int = m.biome[m.index(c.cell.x, c.cell.y)]
	kind = Settlements3D.dwelling_kind(c.era, settled, Settlements3D.is_open_land(biome))
	_props_mat = ShaderMaterial.new()
	_props_mat.shader = SHADER_PROPS
	_props_mat.set_shader_parameter("noise_tex", noise)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.albedo_color = Color(0.05, 0.03, 0.02)
	_glow_mat.emission_enabled = true
	_glow_mat.emission = DOOR_GLOW
	_glow_mat.emission_energy_multiplier = 0.0
	_collect_water()
	_build_heights()
	var t1 := Time.get_ticks_msec()
	layout = make_layout()
	stats["layout_ms"] = Time.get_ticks_msec() - t1
	hearth = at(Vector2.ZERO)
	_build_mask()
	_build_ground()
	_build_water()
	_build_buildings()
	_build_workplaces()
	_build_capital()
	_build_fire()
	t1 = Time.get_ticks_msec()
	_build_trees()
	stats["trees_ms"] = Time.get_ticks_msec() - t1
	_build_people()
	_build_beasts()
	_build_light()
	_build_sounds(biome)
	stats["build_ms"] = Time.get_ticks_msec() - t0


## Сколько фигур людей у общины из n человек.
static func figures_for(n: int) -> int:
	return clampi(ceili(n / PEOPLE_PER_FIGURE), 1 if n > 0 else 0, MAX_FIGURES)


## Сколько фигур зверей вида s при численности count в участке.
static func beasts_for(s: int, count: int) -> int:
	if s == Animals.DEER:
		return clampi(floori(count / DEER_PER_FIGURE), 0, MAX_DEER)
	if s == Animals.WOLF:
		return clampi(floori(count / WOLF_PER_FIGURE), 0, MAX_WOLVES)
	return 0


## Точка планировки (пиксели; круг сплюснут по высоте, как в 2D) — метры сцены по земле.
static func px_to_m(p: Vector2) -> Vector2:
	return Vector2(p.x, p.y / Layout.EARLY_SQUASH) * M_PER_PX


## Метры сцены — единицы рельефа карты.
func m_to_units(q: Vector2) -> Vector2:
	return center_u + q / UNIT_M


## Точка планировки на земле (метры, с высотой).
func at(p_px: Vector2) -> Vector3:
	var q := px_to_m(p_px)
	return Vector3(q.x, ground_h(q.x, q.y), q.y)


## Высота земли (м) в точке сцены: по рельефу карты под поселением (середина ровнее), бугры, русла рек.
func ground_h(x: float, z: float) -> float:
	var u := m_to_units(Vector2(x, z))
	var r := Vector2(x, z).length()
	var flat := smoothstep(FLAT_R.x, FLAT_R.y, r)
	var h := (relief.base_height(u.x, u.y) - base0) * VERT_M * flat
	h += _noise.get_noise_2d(x, z) * lerpf(BUMP_M.x, BUMP_M.y, flat)
	var rv := river_at(Vector2(x, z))
	if rv.x < RIVER_REACH:
		var bed := rv.y - RIVER_BED_M
		h = lerpf(bed, h, smoothstep(0.45, RIVER_REACH, rv.x))
	return h


## Ближняя река: [расстояние до оси в её ширинах, уровень воды у ближней точки (м)]; рек нет — [1e6, 0].
func river_at(p: Vector2) -> Vector2:
	var best := Vector2(1.0e6, 0.0)
	for s in _rivers:
		var a: Vector2 = s[0]
		var ab: Vector2 = (s[1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := p.distance_to(a + ab * t) / float(s[2])
		if d < best.x:
			best = Vector2(d, lerpf(s[3], s[4], t))
	return best


## Можно ли ставить постройку (метры): суша выше воды и не у реки.
func dry_m(q: Vector2) -> bool:
	if absf(q.x) > GROUND_M * 0.5 - 4.0 or absf(q.y) > GROUND_M * 0.5 - 4.0:
		return false
	if river_at(q).x < RIVER_KEEP:
		return false
	return ground_h(q.x, q.y) > water_y + DRY_ABOVE


## Лесистость точки (метры) 0…1: по клеткам карты.
func forest_m(q: Vector2) -> float:
	var u := m_to_units(q)
	return relief.cell_value(0, u.x, u.y)


## Планировка общины (как у 2D-стоянки вблизи: та же генерация, свои проверки воды).
func make_layout():
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.params.seed_value, community.id, community.cell.x, community.cell.y])
	var m = world.map
	var cap := ""
	for s in world.states.alive_states():
		if s.capital_id == community.id:
			cap = "state" if s.kind == State.KIND_EARLY else "chiefdom"
	var counts_people: int = community.headcount()
	var dw := Settlements3D.houses_for(counts_people, settled)
	var plots := 0
	if settled:
		plots = mini(
			ceili(Settlements3D.fields_of(community) * Settlements3D.FIELDS_PER_CELL / CampLayer.FIELDS_PER_PLOT),
			CampLayer.MAX_PLOTS
		)
	var dsize: Vector2 = CampLayer.DWELLING_SIZE.get(LAYOUT_DWELLING.get(kind, "mazanka"), Vector2(36, 34))
	var biome: int = m.biome[m.index(community.cell.x, community.cell.y)]
	return Layout.new(
		rng,
		{
			"early": true,
			"dwellings": dw,
			"dwelling_size": dsize,
			"plots": plots,
			"professions": CampLayer.professions_of(community),
			"dry": func(p: Vector2) -> bool: return dry_m(px_to_m(p)),
			"forest": func(p: Vector2) -> float: return forest_m(px_to_m(p)),
			"clear": CLEAR_PX,
			"steppe": Settlements3D.is_open_land(biome),
			"capital": cap,
		}
	)


# --- вода -----------------------------------------------------------------


## Реки рельефа, проходящие через сцену (в метрах), уровень моря и озера.
func _collect_water() -> void:
	var half := GROUND_M * 0.5 + 20.0
	var found: Array = []
	for r in relief.rivers:
		var pts: PackedVector3Array = r.points
		var ws: PackedFloat32Array = r.widths
		# уровень воды — ниже берега у оси (рельеф без русел, _rivers ещё пуст), по течению не выше прежнего
		var prev := INF
		for k in pts.size() - 1:
			var a := (Vector2(pts[k].x, pts[k].z) - center_u) * UNIT_M
			var b := (Vector2(pts[k + 1].x, pts[k + 1].z) - center_u) * UNIT_M
			if maxf(minf(absf(a.x), absf(b.x)), minf(absf(a.y), absf(b.y))) > half + a.distance_to(b):
				prev = INF
				continue
			var w := maxf(maxf(ws[k], ws[k + 1]) * UNIT_M, RIVER_MIN_M)
			var ya := minf(ground_h(a.x, a.y) - RIVER_SINK_M, prev)
			var yb := minf(ground_h(b.x, b.y) - RIVER_SINK_M, ya)
			prev = yb
			found.append([a, b, w, ya, yb])
	_rivers = found
	stats["river_segments"] = _rivers.size()
	# море: уровень 0 рельефа; озеро — его уровень, если оно рядом
	var sea_y := (0.0 - base0) * VERT_M
	var lake_lvl := Relief.NO_LAKE
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var u := center_u + Vector2(dx, dz) * Relief.CELL * 0.5
			var lv: float = relief._lake_level_at(u.x, u.y)
			if lv > Relief.NO_LAKE and relief.lake_at(u.x, u.y) > 0.2:
				lake_lvl = maxf(lake_lvl, lv)
	water_y = sea_y
	if lake_lvl > Relief.NO_LAKE:
		water_y = maxf(water_y, (lake_lvl - base0) * VERT_M)
	# середина ровная (flat → 0): вода не выше середины
	water_y = minf(water_y, -0.6)


func _build_heights() -> void:
	_grid_n = int(GROUND_M / GROUND_STEP) + 1
	_heights.resize(_grid_n * _grid_n)
	var h0 := -GROUND_M * 0.5
	for j in _grid_n:
		for i in _grid_n:
			_heights[j * _grid_n + i] = ground_h(h0 + i * GROUND_STEP, h0 + j * GROUND_STEP)


func _build_ground() -> void:
	var n := _grid_n
	var h0 := -GROUND_M * 0.5
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(n * n)
	norms.resize(n * n)
	for j in n:
		for i in n:
			var y := _heights[j * n + i]
			verts[j * n + i] = Vector3(h0 + i * GROUND_STEP, y, h0 + j * GROUND_STEP)
			var hx := _heights[j * n + mini(i + 1, n - 1)] - _heights[j * n + maxi(i - 1, 0)]
			var hz := _heights[mini(j + 1, n - 1) * n + i] - _heights[maxi(j - 1, 0) * n + i]
			norms[j * n + i] = Vector3(-hx, 2.0 * GROUND_STEP, -hz).normalized()
	var ind := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			ind.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_GROUND
	mat.set_shader_parameter("mask_tex", ImageTexture.create_from_image(_mask))
	mat.set_shader_parameter("noise_tex", _noise_tex)
	mat.set_shader_parameter("mask_size", MASK_M)
	mat.set_shader_parameter("dry", relief.cell_value(2, center_u.x, center_u.y))
	mat.set_shader_parameter("cold", relief.cell_value(3, center_u.x, center_u.y))
	mat.set_shader_parameter("water_y", water_y if water_y > -999.0 else -1000.0)
	Photo.apply_close(mat)
	add_child(_mesh_node("Ground", verts, norms, ind, mat))
	# дальняя земля за краем — плоскость цвета травы чуть ниже края (её закрывает дымка)
	var far := MeshInstance3D.new()
	far.name = "FarGround"
	var pm := PlaneMesh.new()
	pm.size = Vector2(FAR_M, FAR_M)
	far.mesh = pm
	var edge_h := minf(_heights[0], _heights[n * n - 1])
	far.position = Vector3(0, minf(edge_h, water_y + 0.3) - 0.6, 0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.13, 0.17, 0.08).lerp(Color(0.3, 0.27, 0.17), relief.cell_value(2, center_u.x, center_u.y))
	fm.roughness = 1.0
	far.material_override = fm
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)


func _build_water() -> void:
	var wave := Tex3D.noise_normal(relief.seed_value + 219, 256, 0.03, 3, 3.0)
	if water_y > -999.0 and _has_low_ground():
		var mat := ShaderMaterial.new()
		mat.shader = SHADER_WATER
		mat.set_shader_parameter("wave_normal", wave)
		var mi := MeshInstance3D.new()
		mi.name = "Water"
		var pm := PlaneMesh.new()
		pm.size = Vector2(FAR_M, FAR_M)
		mi.mesh = pm
		mi.position.y = water_y
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		stats["water"] = true
	if _rivers.is_empty():
		return
	# река — лента вдоль оси на уровне воды
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var ind := PackedInt32Array()
	var along := 0.0
	for s in _rivers:
		var a: Vector2 = s[0]
		var b: Vector2 = s[1]
		var side := (b - a).orthogonal().normalized() * float(s[2]) * 0.62
		var base := verts.size()
		var len := a.distance_to(b)
		for v in [
			[a - side, s[3], Vector2(along, 0)],
			[a + side, s[3], Vector2(along, 1)],
			[b - side, s[4], Vector2(along + len / float(s[2]), 0)],
			[b + side, s[4], Vector2(along + len / float(s[2]), 1)]
		]:
			verts.append(Vector3(v[0].x, v[1], v[0].y))
			norms.append(Vector3.UP)
			uvs.append(v[2])
		along += len / float(s[2])
		ind.append_array([base, base + 1, base + 2, base + 1, base + 3, base + 2])
	var rmat := ShaderMaterial.new()
	rmat.shader = SHADER_WATER
	rmat.set_shader_parameter("wave_normal", wave)
	rmat.set_shader_parameter("flow", 1.0)
	var node := _mesh_node("River", verts, norms, ind, rmat, uvs)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _has_low_ground() -> bool:
	for y in _heights:
		if y < water_y + 0.05:
			return true
	return false


# --- маска земли ----------------------------------------------------------


func _mask_px(q: Vector2) -> Vector2:
	return (q / MASK_M + Vector2(0.5, 0.5)) * MASK_RES


## Утоптанная земля (R), делянки (G, B), тропы (A) — по планировке.
func _build_mask() -> void:
	_mask = Image.create(MASK_RES, MASK_RES, false, Image.FORMAT_RGBA8)
	_mask.fill(Color(0, 0, 0, 0))
	_disk(Vector2.ZERO, FIRE_YARD_M, 0, 1.0)
	for h in layout.houses:
		_disk(px_to_m(h.door), DOOR_YARD_M * h.scale, 0, 0.85)
		_disk(px_to_m(h.base), DOOR_YARD_M * 1.2 * h.scale, 0, 0.6)
	for p in layout.paths:
		var pts: PackedVector2Array = p.points
		var w: float = p.width * M_PER_PX * TRAIL_WIDEN * 0.5  # полуширина
		for i in pts.size() - 1:
			_capsule(px_to_m(pts[i]), px_to_m(pts[i + 1]), w)
	var crop := 0.0
	var month: int = world.people.foraging.season_month(community.cell, world.calendar.month())
	if Settlements3D.RIPE_MONTHS.has(month):
		crop = 1.0
	elif Settlements3D.SOWN_MONTHS.has(month):
		crop = 0.5
	stats["crop"] = crop
	for wp in layout.workplaces:
		if wp.kind == "plot":
			_rect(_rect_m(wp.rect).grow(-0.5), crop)
		elif wp.kind == "kiln":
			_disk(px_to_m(wp.pos), 2.4, 0, 0.9)
	for pen in layout.pens:
		var r := _rect_m(pen.rect)
		_disk(r.get_center(), r.size.length() * 0.4, 0, 0.55)


## Прямоугольник планировки (пиксели) — метры.
static func _rect_m(r: Rect2) -> Rect2:
	var a := px_to_m(r.position)
	var b := px_to_m(r.end)
	return Rect2(a, Vector2.ZERO).expand(b)


## Круг на маске: канал ch (0 — R), сила v (мягкий край).
func _disk(c: Vector2, r: float, ch: int, v: float) -> void:
	var a := _mask_px(c - Vector2(r, r)).floor()
	var b := _mask_px(c + Vector2(r, r)).ceil()
	for y in range(maxi(int(a.y), 0), mini(int(b.y), MASK_RES)):
		for x in range(maxi(int(a.x), 0), mini(int(b.x), MASK_RES)):
			var q := (Vector2(x + 0.5, y + 0.5) / MASK_RES - Vector2(0.5, 0.5)) * MASK_M
			var k := smoothstep(r, r * 0.55, q.distance_to(c)) * v
			if k > 0.0:
				var col := _mask.get_pixel(x, y)
				col[ch] = maxf(col[ch], k)
				_mask.set_pixel(x, y, col)


## Тропа a → b полушириной w: утоптанная земля (R) и колея (A).
func _capsule(a: Vector2, b: Vector2, w: float) -> void:
	var lo := _mask_px(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(w, w)).floor()
	var hi := _mask_px(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(w, w)).ceil()
	var ab := b - a
	for y in range(maxi(int(lo.y), 0), mini(int(hi.y), MASK_RES)):
		for x in range(maxi(int(lo.x), 0), mini(int(hi.x), MASK_RES)):
			var q := (Vector2(x + 0.5, y + 0.5) / MASK_RES - Vector2(0.5, 0.5)) * MASK_M
			var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
			var d := q.distance_to(a + ab * t)
			var k := smoothstep(w, w * 0.4, d)
			if k > 0.0:
				var col := _mask.get_pixel(x, y)
				col.r = maxf(col.r, k * 0.9)
				col.a = maxf(col.a, smoothstep(w * 0.6, w * 0.15, d))
				_mask.set_pixel(x, y, col)


## Делянка: пашня (G) и что на ней (B).
func _rect(r: Rect2, crop: float) -> void:
	var a := _mask_px(r.position).floor()
	var b := _mask_px(r.end).ceil()
	for y in range(maxi(int(a.y), 0), mini(int(b.y), MASK_RES)):
		for x in range(maxi(int(a.x), 0), mini(int(b.x), MASK_RES)):
			var col := _mask.get_pixel(x, y)
			col.g = 1.0
			col.b = crop
			_mask.set_pixel(x, y, col)


# --- постройки ------------------------------------------------------------


func _put(model_kind: String, q: Vector2, yaw: float, s: float, shade := 1.0) -> void:
	var mdl: Array = Props3D.model(model_kind)
	var basis := Basis(Vector3.UP, yaw)
	var size: float = PROP_M.get(model_kind, 3.0) * s
	var y := ground_h(q.x, q.y) - 0.12 * size
	var t := Transform3D(basis.scaled(Vector3(size, size, size)), Vector3(q.x, y, q.y))
	var col := StateLayer.color_of(state) if state != null else Settlements3D.NO_STATE_COLOR
	var tint := Color(col.r, col.g, col.b, 0.0)
	var vs: PackedVector3Array = mdl[0]
	var ns: PackedVector3Array = mdl[1]
	var cs: PackedColorArray = mdl[2]
	for i in vs.size():
		_arrays[0].append(t * vs[i])
		_arrays[1].append(basis * ns[i])
		var c: Color = cs[i]
		var k := shade * PROP_SHADE
		_arrays[2].append(tint if c.a > 0.5 else Color(c.r * k, c.g * k, c.b * k, 0.0))


## Поворот модели kind в точке q входом к точке to.
static func face_yaw(model_kind: String, q: Vector2, to: Vector2) -> float:
	var a := atan2(to.x - q.x, to.y - q.y)
	return a - PI * 0.5 if DOOR_ALONG_X.has(model_kind) else a


func _build_buildings() -> void:
	var proto := kind != Props3D.HIDE_TENT  # постройки пробы (#250); шатры — модели props3d
	var kinds := Buildings3D.kinds_for(community.era, settled)
	for i in layout.houses.size():
		var h = layout.houses[i]
		var q := px_to_m(h.base)
		var door := px_to_m(h.door)
		var to := door if door.distance_to(q) > 0.3 else Vector2.ZERO
		_solid_m.append(Rect2(q - Vector2(3, 3) * h.scale, Vector2(6, 6) * h.scale))
		if not proto:
			var yaw := face_yaw(kind, q, to)
			_put(kind, q, yaw, h.scale, _rng.randf_range(0.88, 1.08))
			_add_door_glow(q, yaw, h.scale)
			continue
		# тот же дом — тот же вид и та же геометрия: всё от seed мира, общины и номера дома
		var seed_i := house_seed(relief.seed_value, community.id, i)
		var bkind: String = kinds[seed_i % kinds.size()]
		(
			houses
			. append(
				{
					"kind": bkind,
					"pos": Vector3(q.x, ground_h(q.x, q.y) - 0.05, q.y),
					"yaw": door_yaw(q, to),
					"scale": h.scale * HOUSE_M * house_k(bkind),
					"seed": seed_i,
				}
			)
		)
	_build_houses()
	for o in layout.objects:
		_put_object(o.kind, px_to_m(o.pos))
	stats["houses"] = layout.houses.size()


## Неровности и вид дома: постоянны для одного дома одной общины одного мира.
static func house_seed(world_seed: int, community_id: int, index: int) -> int:
	return absi(hash([world_seed, community_id, index, 250]))


## Множитель размера постройки пробы по виду (длинный сруб и амбар крупнее места жилища).
static func house_k(bkind: String) -> float:
	match bkind:
		Buildings3D.LONG:
			return LONG_HOUSE_K
		Buildings3D.GRANARY:
			return GRANARY_K
	return 1.0


## Поворот постройки пробы в точке q входом к точке to (у всех построек пробы вход смотрит в +x).
static func door_yaw(q: Vector2, to: Vector2) -> float:
	return atan2(to.x - q.x, to.y - q.y) - PI * 0.5


## Постройки пробы в узлы: одна часть на материал на всё поселение. Ночью проёмы светятся очагом изнутри —
## это другая геометрия дверей, поэтому при смене дня и ночи части строятся заново (set_darkness).
func _build_houses() -> void:
	if _houses_node != null:
		_houses_node.queue_free()
		_houses_node = null
	if houses.is_empty():
		return
	var b := Buildings3D.new(relief.seed_value + community.id)
	b.night = darkness > 0.5
	for rec in houses:
		var s: float = rec.scale
		b.add(rec.kind, Transform3D(Basis(Vector3.UP, rec.yaw).scaled(Vector3(s, s, s)), rec.pos), rec.seed)
	_houses_node = Node3D.new()
	_houses_node.name = "Houses"
	var tris := 0
	for part in b.meshes():
		var mi := MeshInstance3D.new()
		mi.mesh = part.mesh
		mi.material_override = Buildings3D.material(part.kind, part.tint, _noise_tex)
		_houses_node.add_child(mi)
		tris += (part.mesh as ArrayMesh).surface_get_array_len(0) / 3
	add_child(_houses_node)
	stats["house_parts"] = _houses_node.get_child_count()
	stats["house_triangles"] = tris


## Свет в проёме двери (ночью — очаг внутри): маленькая светящаяся плашка у входа модели.
func _add_door_glow(q: Vector2, yaw: float, s: float) -> void:
	var size: float = PROP_M.get(kind, 3.0) * s
	var local := Vector3(0, 0, 0.52)
	var w := 0.2
	var h := 0.35
	match kind:
		Props3D.MAZANKA:
			local = Vector3(0.52, 0, 0)
			w = 0.17
			h = 0.33
		Props3D.PIT_HOUSE:
			local = Vector3(0, 0, 0.96)
			w = 0.15
			h = 0.25
		Props3D.SHELTER:
			local = Vector3(0, 0, 0.62)
			w = 0.3
			h = 0.45
	var basis := Basis(Vector3.UP, yaw)
	var p := Vector3(q.x, ground_h(q.x, q.y) - 0.12 * size, q.y) + basis * (local * size)
	var mi := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(w * size, h * size)
	qm.center_offset = Vector3(0, h * size * 0.5, 0)
	mi.mesh = qm
	mi.material_override = _glow_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# плашка смотрит наружу (нормаль квада — +z)
	var out := basis * (Vector3(1, 0, 0) if DOOR_ALONG_X.has(kind) else Vector3(0, 0, 1))
	mi.transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), p + out * 0.03)
	add_child(mi)
	_door_glows.append(mi)


## Вещи у костра: навес для сушки, хворост, корзины, кости, рама со шкурой — простые коробки и конусы.
func _put_object(okind: String, q: Vector2) -> void:
	var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	match okind:
		"drying_rack":
			Props3D._box(b, Vector3(-0.9, 0, -0.05), Vector3(-0.8, 1.5, 0.05), Props3D.POLE)
			Props3D._box(b, Vector3(0.8, 0, -0.05), Vector3(0.9, 1.5, 0.05), Props3D.POLE)
			Props3D._box(b, Vector3(-0.95, 1.4, -0.04), Vector3(0.95, 1.48, 0.04), Props3D.POLE)
			Props3D._box(b, Vector3(-0.6, 0.7, -0.02), Vector3(0.6, 1.4, 0.02), Props3D.HIDE)
		"hide_frame":
			Props3D._box(b, Vector3(-0.6, 0, -0.04), Vector3(-0.52, 1.3, 0.04), Props3D.POLE)
			Props3D._box(b, Vector3(0.52, 0, -0.04), Vector3(0.6, 1.3, 0.04), Props3D.POLE)
			Props3D._box(b, Vector3(-0.5, 0.25, -0.02), Vector3(0.5, 1.2, 0.02), Props3D.HIDE_DARK.lightened(0.2))
		"brushwood":
			Props3D._cone(b, Vector3.ZERO, 0.6, 0.55, 6, Props3D.BRANCH, Props3D.BRANCH_DARK)
		"basket_berries", "basket_empty":
			Props3D._frustum(b, 0.22, 0.28, 0.32, 7, Props3D.THATCH, Props3D.THATCH.lightened(0.1))
		"bones":
			Props3D._box(b, Vector3(-0.25, 0, -0.06), Vector3(0.25, 0.08, 0.06), Color(0.8, 0.77, 0.68, 0))
		_:
			return
	_add_model(b, q, _rng.randf() * TAU)


func _add_model(b: Array, q: Vector2, yaw: float, s := 1.0) -> void:
	var basis := Basis(Vector3.UP, yaw)
	var t := Transform3D(basis.scaled(Vector3(s, s, s)), Vector3(q.x, ground_h(q.x, q.y) - 0.03, q.y))
	for i in (b[0] as PackedVector3Array).size():
		_arrays[0].append(t * b[0][i])
		_arrays[1].append(basis * b[1][i])
		var c: Color = b[2][i]
		_arrays[2].append(Color(c.r * PROP_SHADE, c.g * PROP_SHADE, c.b * PROP_SHADE, 0.0))


## Делянки за плетнём, загон с жердями и животными, обжиговая яма, места у леса (пни, поленья).
func _build_workplaces() -> void:
	for wp in layout.workplaces:
		match wp.kind:
			"plot":
				_fence(_rect_m(wp.rect), FENCE_POST_M * 0.8)
			"kiln":
				var q := px_to_m(wp.pos)
				var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
				for k in 8:
					var a := TAU * k / 8.0
					Props3D._box(
						b,
						Vector3(cos(a) * 1.1 - 0.18, 0, sin(a) * 1.1 - 0.15),
						Vector3(cos(a) * 1.1 + 0.18, 0.3, sin(a) * 1.1 + 0.15),
						Color(0.42, 0.4, 0.37, 0)
					)
				Props3D._frustum(b, 0.8, 0.6, 0.12, 8, Props3D.CLAY.darkened(0.3), Color(0.08, 0.06, 0.05, 0))
				_add_model(b, q, 0.0)
				_solid_m.append(Rect2(q - Vector2(2, 2), Vector2(4, 4)))
			"forest":
				var q := px_to_m(wp.pos)
				var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
				Props3D._frustum(b, 0.32, 0.28, 0.45, 7, Props3D.LOG, Props3D.LOG.lightened(0.25))
				_add_model(b, q + Vector2(1.2, 0.4), 0.0)
				var logs := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
				Props3D._box(logs, Vector3(-1.1, 0, -0.5), Vector3(1.1, 0.5, 0.5), Props3D.LOG)
				_add_model(logs, q - Vector2(1.0, 0.8), _rng.randf() * TAU)
	for pen in layout.pens:
		var r := _rect_m(pen.rect)
		_fence(r, FENCE_POST_M * 1.15, true)
		_solid_m.append(r.grow(1.0))


## Плетень или жерди вокруг прямоугольника r (метры): колья с шагом FENCE_STEP_M и перекладина.
func _fence(r: Rect2, h: float, rails := false) -> void:
	var corners := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var n := maxi(int(a.distance_to(b) / FENCE_STEP_M), 1)
		for i in n:
			var p := a.lerp(b, float(i) / n)
			var m := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
			Props3D._box(m, Vector3(-0.05, 0, -0.05), Vector3(0.05, h, 0.05), Props3D.POLE)
			_add_model(m, p, 0.0)
		# перекладина (у плетня — сплетённая полоса ниже)
		var mid := (a + b) * 0.5
		var len := a.distance_to(b)
		var bar := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		var y0 := h * (0.55 if rails else 0.2)
		var y1 := h * (0.65 if rails else 0.8)
		Props3D._box(bar, Vector3(-len * 0.5, y0, -0.03), Vector3(len * 0.5, y1, 0.03), Props3D.BRANCH)
		var yaw := -atan2(b.y - a.y, b.x - a.x)
		_add_model(bar, mid, yaw)


## Столица: дом правителя или шатёр вождя, знамя, тотем, капище (идол, огни, менгиры), частокол.
func _build_capital() -> void:
	var cap: Dictionary = layout.capital
	if cap.is_empty():
		_commit_buildings()
		return
	if cap.has("house"):
		var h: Dictionary = cap["house"]
		var big := Props3D.CHIEF_HOUSE if cap.get("kind", "") == "state" else Props3D.BIG_TENT
		var q := px_to_m(h.base)
		_put(big, q, face_yaw(big, q, Vector2.ZERO), float(h.get("scale", 1.0)))
		_solid_m.append(Rect2(q - Vector2(5, 5), Vector2(10, 10)))
	if cap.has("banner"):
		_put(Props3D.BANNER, px_to_m(cap["banner"].pos), 0.4, 1.0)
	if cap.has("totem"):
		_put(Props3D.TOTEM, px_to_m(cap["totem"].pos), 0.0, 1.0)
	if cap.has("shrine"):
		var sh: Dictionary = cap["shrine"]
		if sh.has("idol"):
			var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
			Props3D._box(b, Vector3(-0.22, 0, -0.22), Vector3(0.22, 2.1, 0.22), Props3D.LOG_DARK)
			Props3D._cone(b, Vector3(0, 2.1, 0), 0.32, 0.4, 4, Props3D.LOG, Props3D.LOG)
			_add_model(b, px_to_m(sh["idol"]), _rng.randf() * TAU)
		for mpos in sh.get("menhirs", []):
			var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
			Props3D._box(b, Vector3(-0.3, 0, -0.22), Vector3(0.3, 1.9, 0.22), Color(0.45, 0.44, 0.41, 0))
			_add_model(b, px_to_m(mpos), _rng.randf() * TAU)
		for f in sh.get("fires", []):
			_small_fire(at(f), 0.5)
	if cap.has("palisade"):
		for sec in cap["palisade"].sections:
			if sec.kind == "palisade_gate":
				continue
			var q := px_to_m(sec.pos)
			for k in 3:
				_put(Props3D.POST, q + Vector2(k - 1, 0) * 0.45, _rng.randf() * TAU, _rng.randf_range(0.9, 1.1))
	_commit_buildings()


func _commit_buildings() -> void:
	if (_arrays[0] as PackedVector3Array).is_empty():
		return
	var mesh := ArrayMesh.new()
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _arrays[0]
	a[Mesh.ARRAY_NORMAL] = _arrays[1]
	a[Mesh.ARRAY_COLOR] = _arrays[2]
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.name = "Buildings"
	mi.mesh = mesh
	mi.material_override = _props_mat
	add_child(mi)
	stats["triangles"] = (_arrays[0] as PackedVector3Array).size() / 3


# --- огонь ----------------------------------------------------------------


func _build_fire() -> void:
	var b := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	for k in 9:
		var a := TAU * k / 9.0
		Props3D._box(
			b,
			Vector3(cos(a) * 0.75 - 0.14, 0, sin(a) * 0.75 - 0.12),
			Vector3(cos(a) * 0.75 + 0.14, 0.22, sin(a) * 0.75 + 0.12),
			Color(0.38, 0.36, 0.33, 0)
		)
	_add_model(b, Vector2.ZERO, 0.0)
	for k in 4:  # поленья крест-накрест
		var logs := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
		Props3D._box(logs, Vector3(-0.5, 0.05, -0.05), Vector3(0.5, 0.14, 0.05), Props3D.LOG_DARK)
		_add_model(logs, Vector2.ZERO, TAU * k / 8.0 + 0.3)
	_small_fire(hearth, 1.0)
	fire_light = OmniLight3D.new()
	fire_light.name = "FireLight"
	fire_light.light_color = FIRE_COLOR
	fire_light.omni_range = FIRE_RANGE
	fire_light.light_energy = FIRE_ENERGY.x
	fire_light.shadow_enabled = true
	fire_light.position = hearth + Vector3(0, 0.9, 0)
	add_child(fire_light)
	# дым над костром и над частью жилищ (у мазанок — из-под крыши)
	var pts := PackedVector3Array([hearth + Vector3(0, 0.6, 0)])
	if settled:
		for i in range(0, layout.houses.size(), 4):
			var q := px_to_m(layout.houses[i].base)
			pts.append(Vector3(q.x, ground_h(q.x, q.y) + 3.0, q.y))
	add_child(_smoke(pts))


## Язычки огня: светящиеся конусы, мерцают в update().
func _small_fire(p: Vector3, s: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.55, 0.15)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.15)
	mat.emission_energy_multiplier = 3.0
	for k in 3:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 0.28 * s * (1.0 - k * 0.2)
		cm.height = 0.9 * s * (1.0 - k * 0.15)
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var off := Vector3(cos(k * 2.1), 0, sin(k * 2.1)) * 0.18 * s * float(k > 0)
		mi.position = p + off + Vector3(0, cm.height * 0.5 + 0.05, 0)
		add_child(mi)
		_flames.append([mi, mi.position, cm.height, k * 1.7])


func _smoke(points: PackedVector3Array) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for p in points:
		var seed_v := _rng.randf()
		for corner in [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 1), Vector2(1, 0), Vector2(0, 0)]:
			verts.append(p)
			uvs.append(corner)
			uv2.append(Vector2(seed_v, 0.0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = verts
	a[Mesh.ARRAY_TEX_UV] = uvs
	a[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.custom_aabb = AABB(Vector3(-60, -10, -60), Vector3(120, 40, 120))
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_SMOKE
	mat.set_shader_parameter("noise_tex", _noise_tex)
	for k in SMOKE:
		mat.set_shader_parameter(k, SMOKE[k])
	var mi := MeshInstance3D.new()
	mi.name = "Smoke"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# --- лес ------------------------------------------------------------------


func _build_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([relief.seed_value, community.id, 7919])
	var half := GROUND_M * 0.5
	var steps := int(GROUND_M / TREE_STEP)
	var squares := {}  # Vector2i → {"conifer": [Transform3D, Color], "broadleaf": …}
	var count := 0
	var clear_r := TREE_CLEAR_M
	for wp in layout.workplaces:
		clear_r = maxf(clear_r, px_to_m(wp.pos).length() * (0.6 if wp.kind == "forest" else 1.0) + 6.0)
	for j in steps:
		for i in steps:
			if count >= MAX_TREES:
				break
			var q := Vector2(-half + (i + 0.5 + rng.randf_range(-0.45, 0.45)) * TREE_STEP, 0.0)
			q.y = -half + (j + 0.5 + rng.randf_range(-0.45, 0.45)) * TREE_STEP
			var roll := rng.randf()
			var u := m_to_units(q)
			var chance := relief.forest_mask(u.x, u.y, maxf(relief.base_height(u.x, u.y), 0.1), 0.0)
			chance = maxf(chance, LONE_TREE * (1.0 - relief.cell_value(2, u.x, u.y)))
			if roll > chance * smoothstep(clear_r * 0.8, clear_r * 1.25, q.length()):
				continue
			var h := ground_h(q.x, q.y)
			if h < water_y + DRY_ABOVE + 0.2 or river_at(q).x < RIVER_KEEP + 0.4:
				continue
			if _near_solid(q) or _near_trail(q):
				continue
			var cold := relief.cell_value(3, u.x, u.y)
			var conifer := rng.randf() < Forest3D.CONIFER_BASE + cold * Forest3D.CONIFER_COLD
			var th := rng.randf_range(Forest3D.HEIGHT_MIN, Forest3D.HEIGHT_MAX) * TREE_M * (1.1 if conifer else 1.0)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(
				Vector3(th * rng.randf_range(0.9, 1.15), th, th * rng.randf_range(0.9, 1.15))
			)
			var tint := Color(
				0.5 + rng.randf_range(-0.07, 0.07),
				0.5 + rng.randf_range(-0.06, 0.06),
				0.5 + rng.randf_range(-0.05, 0.04)
			)
			var sq := Vector2i(floori((q.x + half) / TREE_SQUARE_M), floori((q.y + half) / TREE_SQUARE_M))
			if not squares.has(sq):
				squares[sq] = {"conifer": [], "broadleaf": []}
			squares[sq]["conifer" if conifer else "broadleaf"].append(
				[Transform3D(b, Vector3(q.x, h - 0.1, q.y)), tint]
			)
			count += 1
	for sq in squares:
		var c := Vector3((sq.x + 0.5) * TREE_SQUARE_M - half, 0.0, (sq.y + 0.5) * TREE_SQUARE_M - half)
		for tk in ["conifer", "broadleaf"]:
			var list: Array = squares[sq][tk]
			if list.is_empty():
				continue
			for hi in [true, false]:
				add_child(_tree_node(tk, hi, list, c))
	stats["trees"] = count


func _tree_node(tk: String, hi: bool, list: Array, c: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Forest3D.mesh(tk, hi)
	mm.instance_count = list.size()
	for k in list.size():
		var t: Transform3D = list[k][0]
		t.origin -= c
		mm.set_instance_transform(k, t)
		mm.set_instance_custom_data(k, list[k][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = c
	if hi:
		mmi.visibility_range_end = TREE_HI_M * view_mul
	else:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # вдали тень дерева не видна
		mmi.visibility_range_begin = TREE_HI_M * view_mul
		mmi.visibility_range_end = TREE_FAR_M * view_mul
	return mmi


func _near_solid(q: Vector2) -> bool:
	for r in _solid_m:
		if (r as Rect2).grow(TREE_KEEP_M).has_point(q):
			return true
	for wp in layout.workplaces:
		if _rect_m(wp.rect).grow(TREE_KEEP_M).has_point(q):
			return true
	return false


func _near_trail(q: Vector2) -> bool:
	if q.length() > MASK_M * 0.5:
		return false
	var p := _mask_px(q)
	var col := _mask.get_pixel(clampi(int(p.x), 0, MASK_RES - 1), clampi(int(p.y), 0, MASK_RES - 1))
	return col.r > 0.05 or col.g > 0.05


# --- люди и звери ---------------------------------------------------------


## Фигура-заглушка: тело (капсула), голова (шар), цвет кожи и одежды.
func _figure(height: float, skin: Color, cloth: Color) -> Node3D:
	var node := Node3D.new()
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.2 * height / 1.7
	cap.height = height * 0.78
	cap.radial_segments = 8
	cap.rings = 2
	body.mesh = cap
	body.position.y = height * 0.39
	var bm := StandardMaterial3D.new()
	bm.albedo_color = cloth
	bm.roughness = 0.95
	body.material_override = bm
	node.add_child(body)
	var head := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.12 * height / 1.7
	sp.height = sp.radius * 2.1
	sp.radial_segments = 8
	sp.rings = 4
	head.mesh = sp
	head.position.y = height * 0.9
	var hm := StandardMaterial3D.new()
	hm.albedo_color = skin
	hm.roughness = 0.8
	head.material_override = hm
	node.add_child(head)
	return node


## Люди: по численности; занятия — по долям общины (как 2D); днём — работники ходят по тропам к местам
## работы, у огня сидят несколько; ночью — у огня и спят у входов.
func _build_people() -> void:
	var n := figures_for(community.headcount())
	var night := darkness > 0.5
	var sitters := mini(n, NIGHT_SITTERS if night else DAY_SITTERS)
	var profs := CampLayer.worker_professions(community.professions, n - sitters, CampLayer.professions_of(community))
	var doors: Array = []
	for h in layout.houses:
		doors.append(h.door)
	if doors.is_empty():
		doors.append(Vector2(0, 30))
	for i in n:
		var fig := _figure(
			_rng.randf_range(FIGURE_H.x, FIGURE_H.y),
			SKIN[_rng.randi() % SKIN.size()],
			CLOTHES[_rng.randi() % CLOTHES.size()]
		)
		add_child(fig)
		var rec := {"node": fig, "mode": "sit", "path": PackedVector3Array(), "seg": 0, "t": 0.0, "wait": 0.0}
		if i < sitters:
			var a := TAU * i / maxf(sitters, 1) + _rng.randf_range(-0.2, 0.2)
			var p := hearth + Vector3(cos(a), 0, sin(a)) * SIT_RING_M
			p.y = ground_h(p.x, p.z)
			fig.position = p
			fig.rotation.y = atan2(hearth.x - p.x, hearth.z - p.z)  # лицом к огню
			fig.scale = Vector3(1, 0.62, 1)  # сидит
		elif night:
			var d: Vector2 = doors[i % doors.size()]
			var q := px_to_m(d) + Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1))
			fig.position = Vector3(q.x, ground_h(q.x, q.y) + 0.15, q.y)
			fig.rotation = Vector3(PI * 0.5, _rng.randf() * TAU, 0)  # спит лёжа
			rec.mode = "sleep"
		else:
			var prof: String = profs[(i - sitters) % maxi(profs.size(), 1)] if not profs.is_empty() else ""
			var ws: Vector2i = layout.take_spot(prof)
			var home: Vector2 = doors[i % doors.size()]
			var work: Vector2 = home + Vector2(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20))
			if ws.x >= 0:
				work = layout.workplaces[ws.x].spots[ws.y]
			rec.mode = "walk"
			rec.home = home
			rec.work = work
			rec.path = _route(home, work)
			# место на пути — разное у каждого (не идут строем)
			rec.seg = _rng.randi_range(0, maxi(rec.path.size() - 2, 0))
			rec.t = _rng.randf()
			rec.speed = WALK_SPEED * _rng.randf_range(0.85, 1.15)
			_place_walker(rec)
		figures.append(rec)
	stats["figures"] = n


func _route(from: Vector2, to: Vector2) -> PackedVector3Array:
	var out := PackedVector3Array([at(from)])
	for p in layout.route(from, to):
		out.append(at(p))
	return out


func _place_walker(rec: Dictionary) -> void:
	var path: PackedVector3Array = rec.path
	if path.size() < 2:
		if path.size() == 1:
			rec.node.position = path[0]
		return
	var k: int = clampi(rec.seg, 0, path.size() - 2)
	var a: Vector3 = path[k]
	var b: Vector3 = path[k + 1]
	var p := a.lerp(b, rec.t)
	p.y = ground_h(p.x, p.z)
	rec.node.position = p
	var dir := b - a
	if Vector2(dir.x, dir.z).length() > 0.01:
		rec.node.rotation.y = atan2(dir.x, dir.z)


## Звери участка: олени пасутся стадом у опушки, волки идут цепочкой поодаль; в загоне — овцы или коровы.
func _build_beasts() -> void:
	var m = world.map
	var ch: Vector2i = m.chunk_of(community.cell.x, community.cell.y)
	var deer := beasts_for(Animals.DEER, world.animals.count(Animals.DEER, ch.x, ch.y))
	var wolves := beasts_for(Animals.WOLF, world.animals.count(Animals.WOLF, ch.x, ch.y))
	var herd_c := Vector2.ZERO
	if deer > 0:
		var best := -1.0
		for k in 12:
			var a := TAU * k / 12.0 + 0.2
			var q := Vector2(cos(a), sin(a)) * _rng.randf_range(HERD_R.x, HERD_R.y)
			if not dry_m(q):
				continue
			var f := forest_m(q) + _rng.randf() * 0.1
			if f > best:
				best = f
				herd_c = q
		if best >= 0.0:
			for i in deer:
				var c := Vector3(herd_c.x, 0, herd_c.y)
				_beast("deer", c, _rng.randf_range(2.0, 9.0), DEER_SPEED, Color(0.45, 0.32, 0.2), 1.0)
	var wa := _rng.randf() * TAU
	for i in wolves:
		var b := _beast(
			"wolf", Vector3.ZERO, WOLF_R + _rng.randf_range(-4, 4), WOLF_SPEED, Color(0.36, 0.34, 0.31), 0.75
		)
		b.ang = wa - i * 0.05  # цепочкой
	for pen in layout.pens:
		var r := _rect_m(pen.rect)
		for a in pen.animals:
			var q := r.get_center() + (px_to_m(a.pos) - r.get_center()) * 0.6
			var col := Color(0.78, 0.74, 0.66) if a.kind == "sheep" else Color(0.42, 0.3, 0.22)
			var pk := _beast(
				a.kind, Vector3(q.x, 0, q.y), 0.6, 0.15, col, PEN_ANIMAL_M * (0.65 if a.kind == "sheep" else 1.1)
			)
			pk.pen = r
	stats["deer"] = deer
	stats["wolves"] = wolves
	stats["herd"] = Vector3(herd_c.x, ground_h(herd_c.x, herd_c.y), herd_c.y) if deer > 0 else null


## Зверь-заглушка: туловище (коробка), голова, четыре ноги; ходит по кругу радиуса r около center.
func _beast(bkind: String, center: Vector3, r: float, speed: float, col: Color, s: float) -> Dictionary:
	var node := Node3D.new()
	node.name = "Beast_" + bkind
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.95
	var parts := [
		[Vector3(0.36, 0.42, 1.05), Vector3(0, 0.95, 0)],
		[Vector3(0.22, 0.3, 0.4), Vector3(0, 1.25, 0.65)],
		[Vector3(0.09, 0.75, 0.09), Vector3(0.12, 0.38, 0.38)],
		[Vector3(0.09, 0.75, 0.09), Vector3(-0.12, 0.38, 0.38)],
		[Vector3(0.09, 0.75, 0.09), Vector3(0.12, 0.38, -0.38)],
		[Vector3(0.09, 0.75, 0.09), Vector3(-0.12, 0.38, -0.38)],
	]
	for p in parts:
		var mi := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = p[0] * s
		mi.mesh = bx
		mi.position = p[1] * s
		mi.material_override = mat
		node.add_child(mi)
	add_child(node)
	var rec := {"node": node, "center": center, "r": r, "ang": _rng.randf() * TAU, "speed": speed, "kind": bkind}
	rec["pen"] = null
	beasts.append(rec)
	_place_beast(rec)
	return rec


func _place_beast(rec: Dictionary) -> void:
	var c: Vector3 = rec.center
	var a: float = rec.ang
	var p := Vector3(c.x + cos(a) * rec.r, 0, c.z + sin(a) * rec.r)
	if rec.pen != null:
		var pr: Rect2 = rec.pen
		p.x = clampf(p.x, pr.position.x + 0.6, pr.end.x - 0.6)
		p.z = clampf(p.z, pr.position.y + 0.6, pr.end.y - 0.6)
	p.y = ground_h(p.x, p.z)
	rec.node.position = p
	rec.node.rotation.y = -a  # по ходу движения (против часовой стрелки)


# --- свет и звук ----------------------------------------------------------


func _build_light() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = SHADOW_M * view_mul
	sun.shadow_bias = 0.03
	add_child(sun)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.3, 0.48, 0.74)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sky_mat.ground_horizon_color = Color(0.5, 0.52, 0.48)
	sky_mat.ground_bottom_color = Color(0.25, 0.26, 0.22)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var tex = load(Lighting3D.HDRI_DAY) if ResourceLoader.exists(Lighting3D.HDRI_DAY) else null
	if tex is Texture2D:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = tex
		sky.sky_material = pano
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.0
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_density = FOG_DENSITY / view_mul
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.05
	env.adjustment_contrast = 1.04
	set_darkness(darkness)


## Темнота 0 (день) … 1 (ночь): солнце → луна, окружение, дымка, огонь костра, свет в дверях; ночью люди у огня.
func set_darkness(d: float) -> void:
	var was_night := darkness > 0.5
	darkness = clampf(d, 0.0, 1.0)
	if sun == null:
		return
	var k := smoothstep(0.0, 1.0, darkness)
	var from: Dictionary = SUN_DAY
	var to: Dictionary = SUN_NIGHT
	sun.rotation_degrees = Vector3(-lerpf(from.elev, to.elev, k), lerpf(from.azim, to.azim, k), 0.0)
	sun.light_color = (from.color as Color).lerp(to.color, k)
	sun.light_energy = lerpf(from.energy, to.energy, k)
	env.ambient_light_energy = lerpf(AMBIENT.x, AMBIENT.y, k)
	env.background_energy_multiplier = lerpf(1.0, 0.06, k)
	if env.sky.sky_material is PanoramaSkyMaterial:
		(env.sky.sky_material as PanoramaSkyMaterial).energy_multiplier = lerpf(SKY_ENERGY.x, SKY_ENERGY.y, k)
	env.fog_light_color = FOG_DAY.lerp(FOG_NIGHT, k)
	fire_light.light_energy = lerpf(FIRE_ENERGY.x, FIRE_ENERGY.y, k)
	_glow_mat.emission_energy_multiplier = lerpf(0.0, 2.5, smoothstep(0.3, 0.9, darkness))
	if (darkness > 0.5) != was_night:
		if figures.size() > 0:
			_rebuild_people()
		if not houses.is_empty():
			_build_houses()


func _rebuild_people() -> void:
	for f in figures:
		f.node.queue_free()
	figures.clear()
	for i in layout.workplaces.size():
		for k in layout.workplaces[i].spots.size():
			while layout.spot_users(i, k) > 0:
				layout.free_spot(Vector2i(i, k))
	_build_people()


## Звуки: костёр, поселение, стадо, река — из своих точек; эхо в лесу и горах.
func _build_sounds(biome: int) -> void:
	_sound("fire", hearth + Vector3(0, 0.6, 0))
	_sound("settlement", Vector3(0, 2.0, 0))
	if not layout.pens.is_empty():
		var r := _rect_m(layout.pens[0].rect).get_center()
		_sound("herd", Vector3(r.x, ground_h(r.x, r.y) + 1.0, r.y))
	elif stats.get("herd") != null:
		_sound("herd", stats["herd"] + Vector3(0, 1, 0))
	if not _rivers.is_empty():
		var best := Vector2.ZERO
		var bd := INF
		for s in _rivers:
			for p in [s[0], s[1]]:
				if (p as Vector2).length() < bd:
					bd = (p as Vector2).length()
					best = p
		_sound("river", Vector3(best.x, ground_h(best.x, best.y) + 0.5, best.y))
	var echo := ""
	if biome == 8:
		echo = "mountain"
	elif forest_m(Vector2.ZERO) > 0.3:
		echo = "taiga" if biome == 2 else ("jungle" if biome == 11 else "forest")
	if echo != "":
		var zone := SpatialSound.make_echo_zone(echo, ECHO_SIZE)
		if zone != null:
			add_child(zone)


func _sound(skind: String, p: Vector3) -> void:
	var player := SpatialSound.make_loop(skind)
	player.position = p
	add_child(player)
	sounds[skind] = player
	if is_inside_tree():
		player.play()
	else:
		player.autoplay = true


## Высота камеры над землёй (м) — для слоёв звука по высоте (HeightMix).
func height_above(p: Vector3) -> float:
	return maxf(p.y - ground_h(p.x, p.z), 0.0)


# --- кадр -----------------------------------------------------------------


func update(delta: float) -> void:
	if not animate:
		return
	_time += delta
	for f in _flames:
		var mi: MeshInstance3D = f[0]
		var s := 0.85 + 0.25 * sin(_time * 9.0 + f[3]) + 0.1 * sin(_time * 23.0 + f[3] * 2.0)
		mi.scale = Vector3(1.0, s, 1.0)
		mi.position = f[1] + Vector3(0, (s - 1.0) * f[2] * 0.5, 0)
	if fire_light != null:
		var base := lerpf(FIRE_ENERGY.x, FIRE_ENERGY.y, smoothstep(0.0, 1.0, darkness))
		fire_light.light_energy = base * (0.9 + 0.1 * sin(_time * 13.0) + 0.05 * sin(_time * 31.0))
	for rec in figures:
		if rec.mode != "walk":
			continue
		if rec.wait > 0.0:
			rec.wait -= delta
			continue
		var path: PackedVector3Array = rec.path
		if path.size() < 2:
			continue
		var a: Vector3 = path[rec.seg]
		var b: Vector3 = path[rec.seg + 1]
		var len := maxf(Vector2(b.x - a.x, b.z - a.z).length(), 0.01)
		rec.t += rec.speed * delta / len
		while rec.t >= 1.0:
			rec.t -= 1.0
			rec.seg += 1
			if rec.seg >= path.size() - 1:
				# дошёл: постоять у места (работа или дом) и пойти обратно
				path.reverse()
				rec.path = path
				rec.seg = 0
				rec.t = 0.0
				rec.wait = _rng.randf_range(WORK_STAY.x, WORK_STAY.y)
				break
		_place_walker(rec)
	for rec in beasts:
		rec.ang += rec.speed * delta / maxf(rec.r, 0.5)
		_place_beast(rec)


func _mesh_node(
	node_name: String,
	verts: PackedVector3Array,
	norms: PackedVector3Array,
	ind: PackedInt32Array,
	mat: Material,
	uvs := PackedVector2Array()
) -> MeshInstance3D:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	if not uvs.is_empty():
		arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = ind
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.material_override = mat
	return mi

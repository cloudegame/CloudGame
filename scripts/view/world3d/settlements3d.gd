extends Node3D
## Поселения и стоянки на 3D-карте мира (#218): домики-макеты по эпохе (props3d.gd), частокол, дом правителя
## и знамя у столицы раннего государства, шатёр вождя и тотем у ставки союза племён, дымки над крышами;
## поля вокруг земледельцев и утоптанная земля у жилищ — картинка «клетка → поле/двор» (settle_image) для
## шейдера рельефа и для расстановки деревьев (на дворах и полях леса нет).
## Только отображение: читает world.people и world.states (scripts/sim не меняется).
##
## Каждая община — один узел: все её постройки сложены в один меш (общие модели props3d, цвет в вершинах),
## дымки — второй меш (props: smoke.gdshader разворачивает их к камере). Перестраивается только община,
## у которой поменялся вид (эпоха, число домиков, клетка, столица, цвет государства) — раз в месяц мира.
## Издалека (дальше HOUSES_FAR) домиков не видно — остаются плашки (plates3d.gd).
##
## Вблизи (ближе KIT_FAR) дома осевших общин — модульные постройки (#246, kit3d.gd): у каждого поселения свои по
## природе клетки, культуре общины (две культуры — смесь почерков), занятиям (мастерские), вере (святилище),
## богатству двора и возрасту дома; недавно покинутые поселения — пустые дома (руины). Модульные дома строятся
## лениво, только у поселений рядом с камерой (update_kits, не больше KIT_BUDGET_MS за кадр), и склеиваются
## в один меш на материал на поселение; макеты остаются издалека.

const Relief = preload("res://scripts/view/world3d/relief.gd")
const Props3D = preload("res://scripts/view/world3d/props3d.gd")
const Kit3D = preload("res://scripts/view/world3d/kit3d.gd")
const DistrictPlan = preload("res://scripts/view/world3d/district_plan.gd")
const Climate = preload("res://scripts/sim/climate.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Tex3D = preload("res://scripts/view/world3d/tex3d.gd")
const People = preload("res://scripts/sim/people/people.gd")
const State = preload("res://scripts/sim/people/state.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const SHADER_PROPS := preload("res://assets/shaders/world3d/props.gdshader")
const SHADER_SMOKE := preload("res://assets/shaders/world3d/smoke.gdshader")

## Домики: один на PEOPLE_PER_HOUSE человек (у стоянки — PEOPLE_PER_CAMP_HOUSE: жилища теснее), в пределах.
const PEOPLE_PER_HOUSE := 5.0
const PEOPLE_PER_CAMP_HOUSE := 6.0
const MIN_HOUSES := 1
const MAX_HOUSES := 40
const MAX_CAMP_HOUSES := 10
## Место поселения: круг радиусом VILLAGE_R0 + VILLAGE_R1 × √домиков (единицы; клетка — 8).
const VILLAGE_R0 := 1.6
const VILLAGE_R1 := 0.75
const HOUSE_GAP := 1.55  # домики не ближе (× масштаб домика)
const HOUSE_SCALE := Vector2(1.05, 1.4)
const CAMP_SCALE := Vector2(0.85, 1.1)
const CAPITAL_CORE := 2.4  # у столицы середина свободна: дом правителя или шатёр вождя
const PLACE_TRIES := 30  # попыток на домик
const DRY_MIN := 0.7  # домики — на суше выше этой высоты
const RIVER_KEEP := 3.0  # и не ближе стольких ширин реки к её оси (берега русла)
const LAKE_KEEP := 0.05
const SINK := 0.12  # домик чуть утоплен (на склоне не висит)
const PALISADE_STEP := 0.5  # шаг кольев частокола
const PALISADE_OUT := 0.9  # частокол — за крайними домиками
## Дымки: один на SMOKE_PER_HOUSES домиков (хотя бы один у костра), не больше MAX_SMOKES.
const SMOKE_PER_HOUSES := 6
const MAX_SMOKES := 5
const HOUSES_FAR := 700.0  # дальше домиков не видно (× дальность из настроек)
const SMOKE_FAR := 420.0
## Поля: обработанных клеток — как урожай в модели (People: взрослые × FARM_WORKERS, не больше пашни),
## на клетках вокруг поселения в FIELD_RADIUS (ближние — первыми), кроме воды и биомов без полей.
const FIELD_RADIUS := 4
const FIELDS_PER_CELL := 2.0  # обработанных полей модели на клетку полей карты (у клетки 8×8 единиц — много лоскутов)
const RIPE_MONTHS := [7, 8, 9, 10]  # месяцы своего полушария, когда на полях колосья (как camp_layer.gd)
const SOWN_MONTHS := [4, 5, 6]  # всходы; в остальные месяцы — пашня и жнивьё
## Двор (утоптанная земля) — по расстоянию от середины поселения: до радиуса места + YARD_EDGE единиц.
const YARD_EDGE := 5.0
## Плашка — на столько единиц выше земли и ещё на такую долю радиуса места (вблизи не закрывает середину).
const PLATE_LIFT := 3.5
const PLATE_LIFT_RADIUS := 0.9
## Ничейные плашки (без государства).
const NO_STATE_COLOR := Color(0.30, 0.24, 0.17)
## Модульные постройки (#246). Размеры набора — в метрах: KIT_SCALE единиц карты на метр (дом ≈ 1 единица, как
## макет). Ближе KIT_FAR (× дальность из настроек) — модульные дома, дальше — макеты; строятся у поселений ближе
## KIT_FAR × KIT_BUILD_K к камере, забываются дальше KIT_FAR × KIT_DROP_K.
const KIT_SCALE := 0.24
const KIT_SINK := 0.3  # дом чуть утоплен (метры): на склоне не висит
const KIT_FAR := 230.0
const KIT_BUILD_K := 1.15
const KIT_DROP_K := 1.7
const KIT_WEAR_STEP := 0.2  # износ материалов крупными ступенями: дом ≈ 1 единица, мелкая разница не видна
const KIT_BUDGET_MS := 6.0  # сколько за кадр можно строить модульные дома (хотя бы одно поселение)
## Мастерская — на каждые WORKERS_PER_SHOP взрослых занятия, не больше MAX_SHOPS на занятие.
const WORKERS_PER_SHOP := 6.5
const MAX_SHOPS := 3
const TRADES := {"hunter": "hunter", "potter": "potter", "farmer": "farmer", "herder": "herder"}  # занятие → мастерская
const SMITH_TECH := "copper"  # знают медь — кузня
const SHRINE_MIN_HOUSES := 4  # святилище — у поселения хотя бы из стольких домов
const SHOP_GAP := 2.0  # мастерская не ближе к дому (единицы)
const SHOP_RING := Vector2(0.85, 1.8)  # мастерские — у края места и за ним (доли радиуса)
## Вторая культура общины заметна в домах, если её доля не меньше CULTURE_MIX_MIN (доля — с шагом CULTURE_STEP).
const CULTURE_MIX_MIN := 0.15
const CULTURE_STEP := 0.1
## Богатство двора: верхние RICH_SHARE домов — богатые (2), нижние POOR_SHARE — бедные (0), дом правителя — 3.
const RICH_SHARE := 0.2
const POOR_SHARE := 0.2
## Возраст дома (лет с постройки): меньше AGE_NEW — новый, меньше AGE_LIVED — обжитой, иначе старый. Дома у середины
## старше: построены при основании, дальние — по мере роста.
const AGE_NEW := 5
const AGE_LIVED := 30
const REBUILD_YEARS := 70  # дом старше — его перестраивают (у каждого дома свой срок, от 1 до 1,5 этого)
## Покинутое поселение — пустые дома ещё RUIN_YEARS лет (если на его клетке никто не живёт).
const RUIN_YEARS := 60
const RUIN_HOUSES := 4
# Районы поселения (#237, district_plan.gd)
const LOST_YEARS := 30  # голод за столько лет оставляет пустыри у края
const MAX_LOST_SHARE := 0.34  # пустырей — не больше такой доли домов
const NEIGHBOUR_CELLS := 8  # соседние поселения ближе стольких клеток — к ним ведут тропы
const FIELD_HOME_KEEP := 0.5  # поля — за краем жилья (единицы)
const ROAD_LIFT := 0.25  # дорога над землёй (метры набора): не тонет в рельефе
const ROAD_STEP_M := 1.6  # шаг ленты дороги (метры набора)
const ROAD_TINT := Color(1.15, 1.05, 0.9)  # утоптанная земля светлее травы
const GRAVE_MOUNDS := Vector2i(5, 9)
## Природа клетки для набора построек (Kit3D.NATURE) по биому; у моря — "coast".
const NATURE_OF_BIOME := {
	1: "taiga",
	2: "taiga",
	3: "forest",
	4: "forest",
	5: "steppe",
	6: "desert",
	7: "jungle",
	8: "mountains",
	9: "mountains",
	10: "coast",
	11: "jungle",
	12: "steppe",
	13: "desert",
}

var world
var relief: Relief
var view_mul := 1.0
var settle_image: Image  # RGBA8, клетка мира: R — поле, G — двор, B — время года поля (season_byte)
var settle_tex: ImageTexture
var settle_bytes := PackedByteArray()
var records := {}  # id общины → {"key", "node", "center": Vector3, "radius", "community", "state", "capital"}
var props_mat: ShaderMaterial
var smoke_mat: ShaderMaterial
var stats := {"rebuilt": 0}  # сколько раз перестроены узлы общин
var kit: Kit3D  # набор построек (материалы общие на все поселения)
var ruins := {}  # id поселения → {"key", "node", "center", "radius", "settlement", "kit", "kit_key"}
var kit_stats := {"built": 0, "ms": 0.0, "max_ms": 0.0, "dropped": 0}
var _months := -1
var _settle_sig: Array = []  # от чего собрана картинка поселений (_update_settle)
var _clear := {}  # клетка → доля расчистки 0…255 (поле или двор): от неё зависят деревья кусков


func setup(w, r: Relief, noise: Texture2D, view_distance := 1.0) -> void:
	world = w
	relief = r
	view_mul = view_distance
	name = "Settlements"
	settle_image = Image.create(r.width, r.height, false, Image.FORMAT_RGBA8)
	settle_tex = ImageTexture.create_from_image(settle_image)
	settle_bytes = settle_image.get_data()
	props_mat = ShaderMaterial.new()
	props_mat.shader = SHADER_PROPS
	props_mat.set_shader_parameter("noise_tex", noise)
	smoke_mat = ShaderMaterial.new()
	smoke_mat.shader = SHADER_SMOKE
	smoke_mat.set_shader_parameter("noise_tex", noise)
	kit = Kit3D.new(r.seed_value, noise, Tex3D.noise_normal(r.seed_value + 5, 512, 0.03, 4, 5.0))
	kit.wpos_scale = 1.0 / KIT_SCALE
	kit.wear_step = KIT_WEAR_STEP


## Сколько домиков у общины из n человек: осевшая — мазанки (больше), стоянка — теснее и не больше MAX_CAMP_HOUSES.
static func houses_for(n: int, settled: bool) -> int:
	if settled:
		return clampi(ceili(n / PEOPLE_PER_HOUSE), MIN_HOUSES, MAX_HOUSES)
	return clampi(ceili(n / PEOPLE_PER_CAMP_HOUSE), MIN_HOUSES, MAX_CAMP_HOUSES)


## Вид жилища (props3d) по эпохе, как в 2D (camp_layer.gd): осевшая община — мазанки; родовая община — шалаши
## (в степи и пустыне — чумы из шкур), племя — хижины из шкур, дальше — полуземлянки.
static func dwelling_kind(era: String, settled: bool, open_land: bool) -> String:
	if settled:
		return Props3D.MAZANKA
	if era == "clan":
		return Props3D.HIDE_TENT if open_land else Props3D.SHELTER
	if era == "tribe":
		return Props3D.HIDE_TENT
	return Props3D.PIT_HOUSE


## Степь, пустыни и саванна — открытая земля (шалаш делать не из чего).
static func is_open_land(biome: int) -> bool:
	return biome in [5, 6, 12, 13]


## Радиус места поселения из houses домиков (единицы).
static func village_radius(houses: int) -> float:
	return VILLAGE_R0 + VILLAGE_R1 * sqrt(float(houses))


## Клеток полей у общины c: обработанные поля, как урожай в People._farm_food, по FIELDS_PER_CELL на клетку.
static func fields_of(c) -> int:
	if c.settlement == null or not c.farms:
		return 0
	return ceili(minf(c.adults * People.FARM_WORKERS, float(c.settlement.arable)) / FIELDS_PER_CELL)


## Какое место выбрано точкой p (единицы, x/z): из мест (середины points, радиусы radii), в чей круг с допуском
## tol попала точка, — ближайшее по середине; -1 — ни в один.
static func pick_index(points: Array, radii: Array, p: Vector2, tol: float) -> int:
	var best := -1
	var best_d := INF
	for k in points.size():
		var d: float = (points[k] as Vector2).distance_to(p)
		if d <= float(radii[k]) + tol and d < best_d:
			best_d = d
			best = k
	return best


## Середина поселения общины (единицы, x/z).
static func center_of(c) -> Vector2:
	return (Vector2(c.cell) + Vector2(0.5, 0.5)) * Relief.CELL


## Пересчитать поселения (раз в месяц мира или force). Возвращает ключи кусков рельефа, где сменилась
## расчистка (их деревья надо перестроить).
func refresh(force := false) -> Array:
	if not force and world.people.months == _months:
		return []
	_months = world.people.months
	var capitals := {}
	for s in world.states.alive_states():
		capitals[s.capital_id] = s
	var seen := {}
	for c in world.people.alive_communities():
		seen[c.id] = true
		var st = world.states.state_of(c)
		var cap = capitals.get(c.id)
		var settled: bool = c.settlement != null
		var kind := dwelling_kind(c.era, settled, is_open_land(world.map.biome[world.map.index(c.cell.x, c.cell.y)]))
		var houses := houses_for(c.headcount(), settled)
		var col := StateLayer.color_of(st) if st != null else NO_STATE_COLOR
		var cap_kind := "" if cap == null else str(cap.kind)
		var key := [c.cell, kind, houses, cap_kind, col]
		if settled:
			key.append_array([shops_of(c, houses), lost_houses(c, houses)])
		var rec = records.get(c.id)
		if rec != null and rec.key == key:
			rec.state = st
			rec.capital = cap
			_refresh_kit(rec)
			continue
		if rec != null:
			_drop(rec.node)
		rec = _build(c, kind, houses, cap, col)
		rec.key = key
		rec.state = st
		records[c.id] = rec
		_refresh_kit(rec)
		stats.rebuilt += 1
	var occupied := {}
	for id in records.keys():
		if not seen.has(id):
			_drop(records[id].node)
			records.erase(id)
		else:
			occupied[records[id].community.cell] = true
	_refresh_ruins(occupied)
	return _update_settle()


## Узел общины: постройки и дымки.
func _build(c, kind: String, houses: int, cap, col: Color) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([relief.seed_value, c.id, 218])
	var settled: bool = c.settlement != null
	var center := center_of(c)
	var radius := village_radius(houses)
	var core := CAPITAL_CORE if cap != null else 0.0
	var scale := HOUSE_SCALE if settled else CAMP_SCALE
	var arrays := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]  # жилища и дом правителя
	var extra := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]  # знамя, тотем, частокол
	var spots: Array = []  # [Vector2, масштаб]
	var homes: Array = []  # жилища: [Vector2, поворот, масштаб] (по ним — модульные дома, #246)
	var chief = null  # место дома правителя или шатра вождя (Vector2)
	var smoke := PackedVector3Array()
	var ground := maxf(relief.base_height(center.x, center.y), 0.0)
	# осевшая община — планировка по районам (#237); стоянка — жилища кругом у костра
	var plan := plan_of(c, houses, cap) if settled else {}
	var empty: Array = []  # пустыри и пепелища плана: [Vector2, поворот, состояние]
	# середина: дом правителя (раннее государство) или шатёр вождя с тотемом (союз племён), знамя рядом
	if cap != null:
		var early: bool = cap.kind == State.KIND_EARLY
		var big := Props3D.CHIEF_HOUSE if early else Props3D.BIG_TENT
		var p = plan.get("chief") if settled else _dry_spot(center, 0.0, 1.2, rng)
		if p != null:
			_put(arrays, big, p, rng.randf() * TAU, 1.0, col, 1.0)
			spots.append([p, 1.8])
			chief = p
			_put(extra, Props3D.BANNER, p + Vector2(1.6, 0.6), 0.0, 1.0, col, 1.0)
			if not early:
				_put(extra, Props3D.TOTEM, p + Vector2(-1.5, 0.9), rng.randf() * TAU, 1.0, col, 1.0)
	for h in plan.get("homes", []):
		var s := rng.randf_range(scale.x, scale.y)
		var yaw := -float(h.yaw)  # дверь (+x макета) — в сторону h.yaw
		if h.state != "":
			empty.append([h.p, yaw, h.state])
			continue
		spots.append([h.p, s])
		_put(arrays, kind, h.p, yaw, s, col, rng.randf_range(0.88, 1.1))
		homes.append([h.p, yaw, s])
	var tries := 0
	while not settled and spots.size() < houses + (1 if cap != null else 0) and tries < houses * PLACE_TRIES:
		tries += 1
		var a := rng.randf() * TAU
		var r := lerpf(core, radius, sqrt(rng.randf()))
		var p := center + Vector2(cos(a), sin(a)) * r
		var s := rng.randf_range(scale.x, scale.y)
		if not _dry(p):
			continue
		var ok := true
		for t in spots:
			if (t[0] as Vector2).distance_to(p) < HOUSE_GAP * maxf(s, t[1]):
				ok = false
				break
		if not ok:
			continue
		spots.append([p, s])
		# дверью к середине (как у стоянки 2D: жилища кругом от костра)
		var yaw := atan2(center.x - p.x, center.y - p.y) - PI * 0.5 + rng.randf_range(-0.35, 0.35)
		_put(arrays, kind, p, yaw, s, col, rng.randf_range(0.88, 1.1))
		homes.append([p, yaw, s])
	# частокол столицы раннего государства — кольцо кольев за крайними домиками, с проходом
	if cap != null and cap.kind == State.KIND_EARLY:
		var far := core
		for t in spots:
			far = maxf(far, (t[0] as Vector2).distance_to(center))
		var pr := far + PALISADE_OUT
		var n := int(TAU * pr / PALISADE_STEP)
		var gate := rng.randf() * TAU
		for k in n:
			var a := TAU * k / n
			if absf(angle_difference(a, gate)) < 0.18:
				continue  # ворота
			var p := center + Vector2(cos(a), sin(a)) * pr
			if _dry(p):
				_put(extra, Props3D.POST, p, a, rng.randf_range(0.9, 1.1), col, rng.randf_range(0.9, 1.05))
		radius = maxf(radius, pr)
	if settled:
		radius = maxf(radius, float(plan.radius))
	# дымки — над частью домиков (у стоянки — над кострищем в середине)
	var smokes := clampi(spots.size() / SMOKE_PER_HOUSES, 1, MAX_SMOKES)
	for k in smokes:
		var p: Vector2 = center if not settled or spots.is_empty() else spots[(k * 7) % spots.size()][0]
		smoke.append(Vector3(p.x, maxf(relief.base_height(p.x, p.y), 0.0) + 0.6, p.y))
	var node := Node3D.new()
	node.name = "Community_%d" % c.id
	for part in [[arrays, "Houses"], [extra, "Marks"]]:
		var arr: Array = part[0]
		if arr[0].is_empty():
			continue
		var mesh := ArrayMesh.new()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = arr[0]
		a[Mesh.ARRAY_NORMAL] = arr[1]
		a[Mesh.ARRAY_COLOR] = arr[2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.name = part[1]
		mi.mesh = mesh
		mi.material_override = props_mat
		mi.visibility_range_end = HOUSES_FAR * view_mul
		node.add_child(mi)
	if not smoke.is_empty():
		node.add_child(_smoke_node(smoke, rng))
	add_child(node)
	return {
		"node": node,
		"center": Vector3(center.x, ground, center.y),
		"radius": radius,
		"community": c,
		"capital": cap,
		"houses": spots.size(),
		"triangles": (arrays[0].size() + extra[0].size()) / 3,
		"smokes": smoke.size(),
		"homes": homes,
		"chief": chief,
		"plan": plan,
		"empty": empty,
		"fields": [],
		"fields_n": -1,
		"kit": null,
		"kit_key": [],
	}


## Сухое место рядом с p (до max_r единиц) или null.
func _dry_spot(p: Vector2, min_r: float, max_r: float, rng: RandomNumberGenerator):
	if _dry(p):
		return p
	for k in PLACE_TRIES:
		var a := rng.randf() * TAU
		var q := p + Vector2(cos(a), sin(a)) * rng.randf_range(min_r, max_r * 2.0)
		if _dry(q):
			return q
	return null


## Можно ли строить в точке: суша, не озеро, не русло.
func _dry(p: Vector2) -> bool:
	if relief.base_height(p.x, p.y) < DRY_MIN or relief.lake_at(p.x, p.y) > LAKE_KEEP:
		return false
	return relief.river_dist_at(p.x, p.y) > RIVER_KEEP


## Модель kind в точке p (x/z) с поворотом yaw и масштабом s: части цвета государства — col, остальное × shade.
func _put(arrays: Array, kind: String, p: Vector2, yaw: float, s: float, col: Color, shade: float) -> void:
	var m: Array = Props3D.model(kind)
	var basis := Basis(Vector3.UP, yaw)
	var y := relief.base_height(p.x, p.y) - SINK * s
	var t := Transform3D(basis.scaled(Vector3(s, s, s)), Vector3(p.x, y, p.y))
	var vs: PackedVector3Array = m[0]
	var ns: PackedVector3Array = m[1]
	var cs: PackedColorArray = m[2]
	var base: int = arrays[0].size()
	arrays[0].resize(base + vs.size())
	arrays[1].resize(base + vs.size())
	arrays[2].resize(base + vs.size())
	var tint := Color(col.r, col.g, col.b, 0.0)
	for i in vs.size():
		arrays[0][base + i] = t * vs[i]
		arrays[1][base + i] = basis * ns[i]
		var c: Color = cs[i]
		arrays[2][base + i] = tint if c.a > 0.5 else Color(c.r * shade, c.g * shade, c.b * shade, 0.0)


## Дымки: у каждой точки — вертикальная полоса (4 вершины в основании, разворачивает smoke.gdshader).
func _smoke_node(points: PackedVector3Array, rng: RandomNumberGenerator) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for p in points:
		var seed_v := rng.randf()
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
	var box := AABB(points[0], Vector3.ZERO)
	for p in points:
		box = box.expand(p)
	mesh.custom_aabb = box.grow(1.0).expand(box.end + Vector3(2.0, 9.0, 2.0))
	var mi := MeshInstance3D.new()
	mi.name = "Smoke"
	mi.mesh = mesh
	mi.material_override = smoke_mat
	mi.extra_cull_margin = 8.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = SMOKE_FAR * view_mul
	return mi


## Поле в месяц m своего полушария (канал B картинки поселений): 255 — колосья, 128 — всходы, 0 — пашня, жнивьё.
static func season_byte(m: int) -> int:
	if RIPE_MONTHS.has(m):
		return 255
	return 128 if SOWN_MONTHS.has(m) else 0


## Картинка «клетка → поле, двор, спелость» и ключи кусков, где сменилась расчистка.
func _update_settle() -> Array:
	var m = world.map
	var w: int = m.width
	var month: int = world.calendar.month()
	# от чего зависит картинка: места, их размер, поля и время года (не поменялось — картинку не пересобираем)
	var sig: Array = []
	for id in records:
		var rec: Dictionary = records[id]
		var c = rec.community
		var n := fields_of(c)
		sig.append(
			[
				id,
				rec.center,
				rec.radius,
				n,
				season_byte(world.people.foraging.season_month(c.cell, month)) if n > 0 else 0
			]
		)
	if sig == _settle_sig:
		return []
	_settle_sig = sig
	var data := PackedByteArray()
	data.resize(w * m.height * 4)
	var touched := {}
	for id in records:
		var rec: Dictionary = records[id]
		var c = rec.community
		var center := Vector2(rec.center.x, rec.center.z)
		var yard_r: float = rec.radius + YARD_EDGE
		var reach := ceili(yard_r / Relief.CELL)
		for y in range(maxi(c.cell.y - reach, 0), mini(c.cell.y + reach + 1, m.height)):
			for x in range(maxi(c.cell.x - reach, 0), mini(c.cell.x + reach + 1, w)):
				var d := center.distance_to((Vector2(x, y) + Vector2(0.5, 0.5)) * Relief.CELL)
				var g := int(255.0 * clampf((yard_r - d) / YARD_EDGE, 0.0, 1.0))
				if g <= 0:
					continue
				var i := (y * w + x) * 4 + 1
				data[i] = maxi(data[i], g)
				touched[y * w + x] = true
		var n := fields_of(c)
		if n <= 0:
			continue
		var ripe := season_byte(world.people.foraging.season_month(c.cell, month))
		for cell in fields_of_rec(rec, n):
			var i: int = (cell.y * w + cell.x) * 4
			data[i] = 255
			data[i + 2] = ripe
			touched[cell.y * w + cell.x] = true
	if data != settle_bytes:
		settle_bytes = data
		settle_image.set_data(w, m.height, false, Image.FORMAT_RGBA8, data)
		settle_tex.update(settle_image)
	# расчистка (поле или двор) поменялась — куски с этими клетками (и соседние: деревья смотрят на 2 клетки)
	var clear := {}
	for i in touched:
		clear[i] = maxi(data[i * 4], data[i * 4 + 1])
	var dirty := {}
	for i in clear:
		if _clear.get(i, -1) != clear[i]:
			_mark_dirty(dirty, i, w)
	for i in _clear:
		if not clear.has(i):
			_mark_dirty(dirty, i, w)
	_clear = clear
	return dirty.keys()


func _mark_dirty(dirty: Dictionary, i: int, w: int) -> void:
	var x := i % w
	var y := i / w
	for dy in [-2, 2]:
		for dx in [-2, 2]:
			var cx: int = clampi(x + dx, 0, relief.width - 1) / Relief.CHUNK_CELLS
			var cy: int = clampi(y + dy, 0, relief.height - 1) / Relief.CHUNK_CELLS
			dirty[Vector2i(cx, cy)] = true


## Клетки полей поселения в клетке home: n ближних пахотных клеток в FIELD_RADIUS (не сама клетка поселения,
## не вода, не горы, снега, пустыни и болота — как пашня в модели). Районы (#237): поля — снаружи, клетка не ближе
## keep к середине center (единицы) и не ближе avoid[k][1] к точкам avoid[k][0] (жильё, мастерские с огнём).
static func field_cells(m, home: Vector2i, n: int, center := Vector2.ZERO, keep := 0.0, avoid: Array = []) -> Array:
	var cand: Array = []
	for y in range(maxi(home.y - FIELD_RADIUS, 0), mini(home.y + FIELD_RADIUS + 1, m.height)):
		for x in range(maxi(home.x - FIELD_RADIUS, 0), mini(home.x + FIELD_RADIUS + 1, m.width)):
			if x == home.x and y == home.y:
				continue
			var i: int = m.index(x, y)
			if m.water[i] != m.WATER_NONE or int(m.biome[i]) in People.NO_FIELDS or m.biome[i] == m.BIOME_NONE:
				continue
			if keep > 0.0 or not avoid.is_empty():
				var r := cell_rect(Vector2i(x, y))
				if keep > 0.0 and DistrictPlan.rect_dist(center, r) < keep:
					continue
				var near := false
				for a in avoid:
					near = near or DistrictPlan.rect_dist(a[0], r) < float(a[1])
				if near:
					continue
			cand.append([Vector2(x - home.x, y - home.y).length_squared(), y * m.width + x, Vector2i(x, y)])
	cand.sort()
	var out: Array = []
	for k in mini(n, cand.size()):
		out.append(cand[k][2])
	return out


## Клетка мира — прямоугольник в единицах рельефа (x/z).
static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell) * Relief.CELL, Vector2(Relief.CELL, Relief.CELL))


## Клетки полей записи поселения (n штук): поля снаружи жилья и не у мастерских с огнём; запоминаются до смены n.
func fields_of_rec(rec: Dictionary, n: int) -> Array:
	var plan: Dictionary = rec.get("plan", {})
	if plan.is_empty():
		return field_cells(world.map, rec.community.cell, n)
	if int(rec.fields_n) != n:
		rec.fields_n = n
		rec.fields = field_cells(world.map, rec.community.cell, n, plan.center, plan.field_keep, plan_avoid(plan))
	return rec.fields


## Точки плана, у которых не бывает полей: [точка, не ближе] — дома, мастерские с огнём, загон, кладбище.
static func plan_avoid(plan: Dictionary) -> Array:
	var out: Array = []
	for h in plan.homes:
		out.append([h.p, DistrictPlan.FIELD_KEEP])
	for w in plan.shops:
		if w.trade in DistrictPlan.NOISY:
			out.append([w.p, DistrictPlan.CRAFT_FIELD_MIN])
		elif w.trade != DistrictPlan.STORE:
			out.append([w.p, DistrictPlan.FIELD_KEEP])
	if plan.cemetery != null:
		out.append([plan.cemetery, DistrictPlan.FIELD_KEEP])
	return out


## Планировка осевшей общины c из houses домов (#237): поля, ветер, вода, почерк культуры, соседи, пустыри.
func plan_of(c, houses: int, cap) -> Dictionary:
	var center := center_of(c)
	var trades := shops_of(c, houses)
	var lost := lost_houses(c, houses)
	var core := DistrictPlan.PLAZA_R_CORE if cap != null or trades.has("priest") else DistrictPlan.PLAZA_R
	var keep := DistrictPlan.home_radius(houses + lost, core) + FIELD_HOME_KEEP
	var fields: Array = []
	for cell in field_cells(world.map, c.cell, fields_of(c), center, keep):
		fields.append(cell_rect(cell))
	var site := {
		"seed": absi(hash([relief.seed_value, c.id, 237])),
		"center": center,
		"houses": houses,
		"chief": cap != null,
		"trades": trades,
		"fields": fields,
		"wind": Climate.wind(Climate.latitude(c.cell.y, world.map.height)),
		"layout": kit_culture(culture_pick(c.culture)).get("layout", "cluster"),
		"dry": _dry,
		"height": func(p: Vector2) -> float: return relief.base_height(p.x, p.y),
		"water": _water,
		"neighbours": _neighbours(c),
		"lost": lost,
	}
	var plan := DistrictPlan.plan(site)
	plan["field_keep"] = keep
	return plan


## Пустыри после голода (мор): умершие за LOST_YEARS лет — их дворы у края пустуют (не больше MAX_LOST_SHARE).
func lost_houses(c, houses: int) -> int:
	if world.chronicle == null:
		return 0
	var year: int = world.calendar.year()
	var deaths := 0
	for e in world.chronicle.of_community(c.id):
		if e.kind == Chronicle.FAMINE and year - int(e.year) <= LOST_YEARS:
			deaths += int(e.get("deaths", 0))
	return mini(int(deaths / PEOPLE_PER_HOUSE), int(houses * MAX_LOST_SHARE))


## Вода в точке (для причала и ремёсел у воды): море, озеро или русло реки.
func _water(p: Vector2) -> bool:
	if relief.base_height(p.x, p.y) < 0.0 or relief.lake_at(p.x, p.y) > LAKE_KEEP:
		return true
	return relief.river_dist_at(p.x, p.y) < 1.0


## Середины соседних поселений (ближе NEIGHBOUR_CELLS клеток): к ним ведут тропы.
func _neighbours(c) -> Array:
	var out: Array = []
	for o in world.people.alive_communities():
		if o != c and o.settlement != null and Vector2(o.cell).distance_to(Vector2(c.cell)) <= NEIGHBOUR_CELLS:
			out.append(center_of(o))
	return out


## Расчистка 0…1 под точкой (x, z единиц) по байтам settle (RGBA на клетку): поле или двор, билинейно по
## серединам клеток — как texture() с линейным фильтром в terrain.gdshader. Для деревьев (forest3d.gd).
static func clear_at(bytes: PackedByteArray, w: int, h: int, x: float, z: float) -> float:
	var sx := x / Relief.CELL - 0.5
	var sz := z / Relief.CELL - 0.5
	var ix := floori(sx)
	var iz := floori(sz)
	var fx := sx - ix
	var fz := sz - iz
	var v := 0.0
	for j in 2:
		var cz := clampi(iz + j, 0, h - 1)
		for i in 2:
			var cx := clampi(ix + i, 0, w - 1)
			var k := (cz * w + cx) * 4
			var wgt := (fx if i == 1 else 1.0 - fx) * (fz if j == 1 else 1.0 - fz)
			v += maxi(bytes[k], bytes[k + 1]) * wgt
	return v / 255.0


## Есть ли расчистка в куске (cx, cz) или в 2 клетках вокруг (иначе деревья её не проверяют).
static func chunk_has_clear(bytes: PackedByteArray, w: int, h: int, cx: int, cz: int) -> bool:
	if bytes.is_empty():
		return false
	for y in range(maxi(cz * Relief.CHUNK_CELLS - 2, 0), mini((cz + 1) * Relief.CHUNK_CELLS + 2, h)):
		for x in range(maxi(cx * Relief.CHUNK_CELLS - 2, 0), mini((cx + 1) * Relief.CHUNK_CELLS + 2, w)):
			var k := (y * w + x) * 4
			if bytes[k] != 0 or bytes[k + 1] != 0:
				return true
	return false


## Община, чьё место под точкой p (единицы, x/z) с допуском tol (pick_index), или null.
func community_near(p: Vector2, tol: float):
	var points: Array = []
	var radii: Array = []
	var recs: Array = []
	for id in records:
		var rec: Dictionary = records[id]
		points.append(Vector2(rec.center.x, rec.center.z))
		radii.append(rec.radius)
		recs.append(rec)
	var k := pick_index(points, radii, p, tol)
	return recs[k].community if k >= 0 else null


## Сколько всего: [треугольников построек, дымков].
func totals() -> Array:
	var tri := 0
	var sm := 0
	for id in records:
		tri += int(records[id].triangles)
		sm += int(records[id].smokes)
	return [tri, sm]


## Точка плашки общины (над серединой поселения), высота — при сплющивании рельефа relief_k.
func plate_point(rec: Dictionary, relief_k: float) -> Vector3:
	var lift: float = (PLATE_LIFT + float(rec.radius) * PLATE_LIFT_RADIUS) * lerpf(0.3, 1.0, relief_k)
	return Vector3(rec.center.x, rec.center.y * relief_k + lift, rec.center.z)


# =========================================================================
# Модульные постройки (#246)
# =========================================================================


## Природа клетки для набора построек: по биому (NATURE_OF_BIOME), клетка у моря — "coast".
static func nature_of(m, cell: Vector2i) -> String:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = cell + d
		if q.x >= 0 and q.y >= 0 and q.x < m.width and q.y < m.height and m.is_sea(q.x, q.y):
			return "coast"
	return str(NATURE_OF_BIOME.get(int(m.biome[m.index(cell.x, cell.y)]), "forest"))


## Самое большое поселение другой природы и другой культуры, чем у поселения first (для кадра модульных домов, #246;
## нет такого — другой природы или другой культуры, иначе — first).
static func other_settled(world, first):
	if first == null:
		return null
	var nature := nature_of(world.map, first.cell)
	var culture: int = culture_pick(first.culture)[0]
	var best = null
	var best_score := -1
	for s in world.people.alive_settlements():
		var c = world.people.community_by_id(s.community_id)
		var score := int(nature_of(world.map, c.cell) != nature)
		score += int(culture_pick(c.culture)[0] != culture)
		if score > best_score or (score == best_score and c.size() > best.size()):
			best = c
			best_score = score
	return best if best_score > 0 else first


## Культура домов общины: [главная культура, вторая (-1 — нет), доля второй с шагом CULTURE_STEP].
static func culture_pick(shares: Dictionary) -> Array:
	var ids: Array = shares.keys()
	ids.sort_custom(func(a, b): return float(shares[a]) > float(shares[b]) or (shares[a] == shares[b] and a < b))
	if ids.is_empty():
		return [0, -1, 0.0]
	if ids.size() < 2 or float(shares[ids[1]]) < CULTURE_MIX_MIN:
		return [int(ids[0]), -1, 0.0]
	var total := float(shares[ids[0]]) + float(shares[ids[1]])
	return [int(ids[0]), int(ids[1]), snappedf(float(shares[ids[1]]) / total, CULTURE_STEP)]


## Главная вера общины (id) или -1.
static func faith_pick(shares: Dictionary) -> int:
	var best := -1
	for id in shares:
		if best < 0 or float(shares[id]) > float(shares[best]) or (shares[id] == shares[best] and id < best):
			best = id
	return int(best)


## Мастерские общины c из houses домов (по важности: места у края может не хватить последним): святилище — если
## есть вера и домов не меньше SHRINE_MIN_HOUSES, кузня — если знают медь, по занятиям — одна на WORKERS_PER_SHOP
## занятых, не больше MAX_SHOPS.
static func shops_of(c, houses: int) -> Array:
	var out: Array = []
	if houses >= SHRINE_MIN_HOUSES and not c.faith.is_empty():
		out.append("priest")
	if c.techs.has(SMITH_TECH):
		out.append("smith")
	for prof in TRADES:
		var workers: float = c.adults * float(c.professions.get(prof, 0.0))
		if workers >= 2.0:
			for k in mini(ceili(workers / WORKERS_PER_SHOP), MAX_SHOPS):
				out.append(TRADES[prof])
	return out


## Возраст дома по годам с постройки (Kit3D.AGES).
static func age_class(years: int) -> String:
	if years < AGE_NEW:
		return "new"
	return "lived" if years < AGE_LIVED else "old"


## Возраст домов: дом у середины построен при основании (years лет назад), самый дальний — недавно. С seeds
## (районы, #237) старые дома перестраивают: у дома k срок REBUILD_YEARS…×1,5 (по seeds[k]), потом он снова новый.
static func ages_for(homes: Array, center: Vector2, years: int, seeds: Array = []) -> Array:
	var order: Array = range(homes.size())
	order.sort_custom(
		func(a, b): return (homes[a][0] as Vector2).distance_to(center) < (homes[b][0] as Vector2).distance_to(center)
	)
	var out: Array = []
	out.resize(homes.size())
	for r in order.size():
		var built := int(years * (1.0 - float(r) / order.size()))
		if not seeds.is_empty():
			built = built % int(REBUILD_YEARS * (1.0 + float(int(seeds[order[r]]) % 100) / 200.0))
		out[order[r]] = age_class(built)
	return out


## Богатство домов по постоянным номерам seeds: верхние RICH_SHARE — 2, нижние POOR_SHARE — 0, прочие — 1.
static func wealth_for(seeds: Array) -> Array:
	var order: Array = range(seeds.size())
	order.sort_custom(func(a, b): return (seeds[a] & 0xFFFF) < (seeds[b] & 0xFFFF))
	var n := seeds.size()
	var rich := int(round(n * RICH_SHARE))
	var poor := int(round(n * POOR_SHARE))
	var out: Array = []
	out.resize(n)
	for r in n:
		out[order[r]] = 0 if r < poor else (2 if r >= n - rich else 1)
	return out


## Постоянный номер дома k общины (или поселения) id.
func house_seed(id: int, k: int) -> int:
	return absi(hash([relief.seed_value, id, k, 246]))


## От чего зависят модульные дома общины (сменилось — перестроить); [] — у стоянок их нет.
func kit_key(rec: Dictionary) -> Array:
	var c = rec.community
	if c.settlement == null:
		return []
	var years := maxi(world.calendar.year() - int(c.settlement.founded_year), 0)
	var center := Vector2(rec.center.x, rec.center.z)
	var all: Array = rec.homes + rec.get("empty", [])
	var seeds: Array = []
	if not (rec.get("plan", {}) as Dictionary).is_empty():
		for k in all.size():
			seeds.append(house_seed(c.id, k))
	return [
		nature_of(world.map, c.cell),
		culture_pick(c.culture),
		faith_pick(c.faith),
		shops_of(c, rec.homes.size()),
		ages_for(all, center, years, seeds),
		age_class(years),
	]


## Почерк строителей по выбору culture_pick (номер культуры — со seed мира: у разных миров разные почерки).
func kit_culture(pick: Array) -> Dictionary:
	var a := Kit3D.culture(_culture_no(int(pick[0])))
	if int(pick[1]) < 0:
		return a
	return Kit3D.mix(a, Kit3D.culture(_culture_no(int(pick[1]))), float(pick[2]), relief.seed_value)


func _culture_no(id: int) -> int:
	return absi(hash([relief.seed_value, id])) % 100000


## Что строить (по kit_key записи): {"nature", "culture", "houses": [{recipe, p, yaw}], "shops": [{trade, cult,
## age, p, yaw, seed}]}. Детерминированно: тот же мир — те же дома.
func kit_plan(rec: Dictionary) -> Dictionary:
	if not (rec.get("plan", {}) as Dictionary).is_empty():
		return _kit_plan_districts(rec)
	var key: Array = rec.kit_key
	var nature: String = key[0]
	var cult := kit_culture(key[1])
	var center := Vector2(rec.center.x, rec.center.z)
	var id: int = rec.get("id", rec.community.id if rec.get("community") != null else 0)
	var homes: Array = rec.homes
	var seeds: Array = []
	for k in homes.size():
		seeds.append(house_seed(id, k))
	var ruin: bool = rec.get("ruin", false)
	var wealth := wealth_for(seeds)
	var ages: Array = key[4]
	var houses: Array = []
	for k in homes.size():
		var r := Kit3D.recipe(nature, cult, wealth[k], "abandoned" if ruin else ages[k], seeds[k])
		houses.append({"recipe": r, "p": homes[k][0], "yaw": _kit_yaw(center, homes[k][0], seeds[k])})
	if rec.get("chief") != null:
		var r := Kit3D.recipe(nature, cult, 3, key[5], house_seed(id, -1))
		r["addons"].erase("banner")  # знамя — цвета государства (макет, Marks)
		houses.append({"recipe": r, "p": rec.chief, "yaw": _kit_yaw(center, rec.chief, house_seed(id, -1))})
	var shops: Array = []
	if not ruin:
		var rng := RandomNumberGenerator.new()
		rng.seed = house_seed(id, -2)
		var taken: Array = []
		for h in homes:
			taken.append(h[0])
		if rec.get("chief") != null:
			taken.append(rec.chief)
		var placed: Array = []
		for trade in key[3]:
			var p = _shop_spot(center, float(rec.radius), taken, placed, rng)
			if p == null:
				continue
			placed.append(p)
			var c2 := cult
			if trade == "priest":
				c2 = cult.duplicate(true)
				c2["faith"] = Kit3D.FAITHS[posmod(int(key[2]), Kit3D.FAITHS.size())]
			var sd := house_seed(id, 1000 + shops.size())
			shops.append({"trade": trade, "cult": c2, "age": key[5], "p": p, "yaw": rng.randf() * TAU, "seed": sd})
	return {"nature": nature, "culture": cult, "houses": houses, "shops": shops}


## Что строить по планировке районов (#237): дома, пустыри и пепелища плана (богатые — ближе к площади), дом
## правителя, постройки занятий плана (причал — лодками к воде), дороги и кладбище.
func _kit_plan_districts(rec: Dictionary) -> Dictionary:
	var key: Array = rec.kit_key
	var nature: String = key[0]
	var cult := kit_culture(key[1])
	var center := Vector2(rec.center.x, rec.center.z)
	var id: int = rec.community.id
	var plan: Dictionary = rec.plan
	var all: Array = rec.homes + rec.empty
	var order: Array = range(all.size())
	order.sort_custom(func(a, b): return center.distance_to(all[a][0]) < center.distance_to(all[b][0]))
	var wealth: Array = []
	wealth.resize(all.size())
	var rich := int(round(all.size() * RICH_SHARE))
	var poor := int(round(all.size() * POOR_SHARE))
	for r in order.size():
		wealth[order[r]] = 2 if r < rich else (0 if r >= all.size() - poor else 1)
	var ages: Array = key[4]
	var houses: Array = []
	for k in all.size():
		var age: String = ages[k] if k < rec.homes.size() else str(all[k][2])
		var r := Kit3D.recipe(nature, cult, wealth[k], age, house_seed(id, k))
		houses.append({"recipe": r, "p": all[k][0], "yaw": all[k][1]})
	if rec.get("chief") != null:
		var r := Kit3D.recipe(nature, cult, 3, key[5], house_seed(id, -1))
		r["addons"].erase("banner")  # знамя — цвета государства (макет, Marks)
		houses.append({"recipe": r, "p": rec.chief, "yaw": _kit_yaw(center, rec.chief, house_seed(id, -1))})
	var shops: Array = []
	for w in plan.shops:
		var c2 := cult
		if w.trade == "priest":
			c2 = cult.duplicate(true)
			c2["faith"] = Kit3D.FAITHS[posmod(int(key[2]), Kit3D.FAITHS.size())]
		# лодки причала — по +z постройки, двери и печи мастерских — по +x
		var yaw: float = PI * 0.5 - float(w.yaw) if w.trade == DistrictPlan.FISHER else -float(w.yaw)
		var sd := house_seed(id, 1000 + shops.size())
		shops.append({"trade": w.trade, "cult": c2, "age": key[5], "p": w.p, "yaw": yaw, "seed": sd})
	return {
		"nature": nature,
		"culture": cult,
		"houses": houses,
		"shops": shops,
		"roads": plan.roads,
		"cemetery": plan.cemetery,
	}


## Поворот модульного дома: дверью (+x дома) к середине поселения, с небольшим разбросом.
static func _kit_yaw(center: Vector2, p: Vector2, seed_value: int) -> float:
	var to_c := (center - p).normalized() if center.distance_to(p) > 0.1 else Vector2(0, 1)
	return atan2(-to_c.y, to_c.x) + (float(seed_value % 1000) / 1000.0 - 0.5) * 0.4


## Место мастерской у края места поселения: суша, не ближе SHOP_GAP к домам и мастерским; null — не нашлось.
func _shop_spot(center: Vector2, radius: float, taken: Array, placed: Array, rng: RandomNumberGenerator):
	for t in PLACE_TRIES * 2:
		var a := rng.randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * radius * rng.randf_range(SHOP_RING.x, SHOP_RING.y)
		if not _dry(p):
			continue
		var ok := true
		for q in taken:
			ok = ok and (q as Vector2).distance_to(p) >= SHOP_GAP
		for q in placed:
			ok = ok and (q as Vector2).distance_to(p) >= SHOP_GAP * 1.3
		if ok:
			return p
	return null


## Ключ модульных домов записи сменился — забыть старые дома (построятся заново, когда камера будет рядом).
func _refresh_kit(rec: Dictionary) -> void:
	var k := kit_key(rec)
	if k == rec.kit_key:
		return
	rec.kit_key = k
	_drop_kit(rec)


func _drop_kit(rec: Dictionary) -> void:
	if rec.kit == null:
		return
	_drop(rec.kit)
	rec.kit = null
	kit_stats.dropped += 1
	var houses = rec.node.get_node_or_null("Houses")
	if houses != null:
		houses.visibility_range_begin = 0.0


## Недавно покинутые поселения (не дольше RUIN_YEARS, на клетке никто не живёт) — пустые дома без макетов.
func _refresh_ruins(occupied: Dictionary) -> void:
	var year: int = world.calendar.year()
	var seen := {}
	for st in world.people.settlements:
		if st.alive or year - int(st.abandoned_year) > RUIN_YEARS or occupied.has(st.cell):
			continue
		seen[st.id] = true
		if not ruins.has(st.id):
			ruins[st.id] = _ruin(st)
	for id in ruins.keys():
		if not seen.has(id):
			_drop(ruins[id].node)
			ruins.erase(id)


func _ruin(st) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([relief.seed_value, st.id, 2460])
	var center := (Vector2(st.cell) + Vector2(0.5, 0.5)) * Relief.CELL
	var radius := village_radius(RUIN_HOUSES)
	var homes: Array = []
	for t in RUIN_HOUSES * PLACE_TRIES:
		if homes.size() >= RUIN_HOUSES:
			break
		var a := rng.randf() * TAU
		var p := center + Vector2(cos(a), sin(a)) * radius * sqrt(rng.randf())
		var ok := _dry(p)
		for h in homes:
			ok = ok and (h[0] as Vector2).distance_to(p) >= HOUSE_GAP * HOUSE_SCALE.y
		if ok:
			homes.append([p, 0.0, 1.0])
	var c = world.people.community_by_id(st.community_id)
	var node := Node3D.new()
	node.name = "Ruin_%d" % st.id
	add_child(node)
	var pick := culture_pick(c.culture) if c != null else [0, -1, 0.0]
	return {
		"id": 100000 + int(st.id),
		"ruin": true,
		"settlement": st,
		"node": node,
		"center": Vector3(center.x, maxf(relief.base_height(center.x, center.y), 0.0), center.y),
		"radius": radius,
		"homes": homes,
		"chief": null,
		"kit": null,
		"kit_key": [nature_of(world.map, st.cell), pick, -1, [], [], "old"],
	}


## Модульные дома у поселений рядом с камере cam: строить ближние (ближайшие — первыми, пока не кончится
## budget_ms за кадр; хотя бы одно поселение), забывать дальние. Возвращает, сколько поселений построено.
func update_kits(cam: Vector3, budget_ms := KIT_BUDGET_MS) -> int:
	var near := KIT_FAR * KIT_BUILD_K * view_mul
	var far := KIT_FAR * KIT_DROP_K * view_mul
	var todo: Array = []
	for rec in _kit_records():
		var d := cam.distance_to(rec.center)
		if rec.kit != null and d > far:
			_drop_kit(rec)
		elif rec.kit == null and d < near and not rec.kit_key.is_empty():
			todo.append([d, rec])
	if todo.is_empty():
		return 0
	todo.sort_custom(func(a, b): return a[0] < b[0])
	var t0 := Time.get_ticks_usec()
	var n := 0
	for item in todo:
		if n > 0 and (Time.get_ticks_usec() - t0) / 1000.0 > budget_ms:
			break
		_build_kit(item[1])
		n += 1
	return n


## Есть ли поселения рядом с камерой без модульных домов (для снимка: ждать, пока false).
func kits_pending(cam: Vector3) -> bool:
	var near := KIT_FAR * KIT_BUILD_K * view_mul
	for rec in _kit_records():
		if rec.kit == null and not rec.kit_key.is_empty() and cam.distance_to(rec.center) < near:
			return true
	return false


func _kit_records() -> Array:
	return records.values() + ruins.values()


## Собрать модульные дома записи: дома и мастерские по плану, склейка по материалам, дальность видимости.
func _build_kit(rec: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var plan := kit_plan(rec)
	var center := Vector2(rec.center.x, rec.center.z)
	var village := Node3D.new()
	village.name = "Kit"
	village.position = Vector3(center.x, 0.0, center.y)
	village.scale = Vector3.ONE * KIT_SCALE
	for h in plan.houses:
		kit.build(village, h.recipe, _kit_pos(center, h.p), h.yaw)
	for w in plan.shops:
		kit.workshop(village, w.trade, w.cult, plan.nature, w.age, _kit_pos(center, w.p), w.yaw, w.seed)
	for road in plan.get("roads", []):
		_road_mesh(village, center, road.points, road.width)
	if plan.get("cemetery") != null:
		_cemetery(village, center, plan.cemetery, house_seed(int(rec.get("id", rec.community.id)), -3))
	var parts := Kit3D.merge(village)
	var tri := 0
	for ch in village.get_children():
		if ch is MeshInstance3D:
			ch.visibility_range_end = KIT_FAR * view_mul
			tri += (ch as MeshInstance3D).mesh.surface_get_array_len(0) / 3
		else:
			village.remove_child(ch)
			ch.free()  # пустые узлы домов (детали уже склеены)
	rec.node.add_child(village)
	rec.kit = village
	rec["kit_parts"] = parts
	rec["kit_triangles"] = tri
	var houses = rec.node.get_node_or_null("Houses")
	if houses != null:
		houses.visibility_range_begin = KIT_FAR * view_mul
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	kit_stats.built += 1
	kit_stats.ms += ms
	kit_stats.max_ms = maxf(kit_stats.max_ms, ms)


## Дорога (#237): лента утоптанной земли по рельефу вдоль ломаной pts (единицы), ширина width метров набора.
func _road_mesh(parent: Node3D, center: Vector2, pts: PackedVector2Array, width: float) -> void:
	var line: Array = []  # точки в метрах набора с шагом ROAD_STEP_M
	for k in pts.size() - 1:
		var a := (pts[k] - center) / KIT_SCALE
		var b := (pts[k + 1] - center) / KIT_SCALE
		var n := maxi(ceili(a.distance_to(b) / ROAD_STEP_M), 1)
		for j in n + (1 if k == pts.size() - 2 else 0):
			line.append(a.lerp(b, float(j) / n))
	if line.size() < 2:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for k in line.size():
		var q: Vector2 = line[k]
		var d: Vector2 = (line[mini(k + 1, line.size() - 1)] - line[maxi(k - 1, 0)]).normalized()
		var side := Vector2(-d.y, d.x) * width * 0.5
		var l := _road_point(center, q + side)
		var r := _road_point(center, q - side)
		if k > 0:
			Kit3D.quad(st, prev_l, prev_r, r, l)
		prev_l = l
		prev_r = r
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = kit.mat(Kit3D.M_EARTH, ROAD_TINT, 0.6)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## Точка дороги q (метры набора от середины поселения) на земле.
func _road_point(center: Vector2, q: Vector2) -> Vector3:
	var u := center + q * KIT_SCALE
	return Vector3(q.x, maxf(relief.base_height(u.x, u.y), 0.0) / KIT_SCALE + ROAD_LIFT, q.y)


## Кладбище за поселением (#237): холмики и камни-надгробия у точки p (единицы).
func _cemetery(parent: Node3D, center: Vector2, p: Vector2, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var earth := SurfaceTool.new()
	earth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone := SurfaceTool.new()
	stone.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in rng.randi_range(GRAVE_MOUNDS.x, GRAVE_MOUNDS.y):
		var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0.0, 1.1)
		var base := _kit_pos(center, q) + Vector3(0, KIT_SINK - 0.15, 0)
		var r := rng.randf_range(0.7, 1.1)
		Kit3D.cyl(earth, base, base + Vector3(0, 0.45, 0), r, r * 0.35, 7, true)
		var s := base + Vector3(r * 0.9, 0, 0).rotated(Vector3.UP, rng.randf() * TAU)
		Kit3D.cyl(stone, s, s + Vector3(0, rng.randf_range(0.6, 1.0), 0), 0.22, 0.16, 5, true)
	for part in [[earth, Kit3D.M_TURF], [stone, Kit3D.M_STONE]]:
		var st: SurfaceTool = part[0]
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = kit.mat(part[1], Color(1, 1, 1), 0.5)
		parent.add_child(mi)


## Место дома в метрах набора относительно середины поселения (земля под домом, чуть утоплен).
func _kit_pos(center: Vector2, p: Vector2) -> Vector3:
	var y := relief.base_height(p.x, p.y) / KIT_SCALE - KIT_SINK
	return Vector3((p.x - center.x) / KIT_SCALE, y, (p.y - center.y) / KIT_SCALE)


## Сколько модульных домов сейчас: [поселений, частей (вызовов отрисовки), треугольников].
func kit_totals() -> Array:
	var n := 0
	var parts := 0
	var tri := 0
	for rec in _kit_records():
		if rec.kit != null:
			n += 1
			parts += int(rec.get("kit_parts", 0))
			tri += int(rec.get("kit_triangles", 0))
	return [n, parts, tri]


static func _drop(node: Node) -> void:
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()

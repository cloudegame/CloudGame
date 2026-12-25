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

const Relief = preload("res://scripts/view/world3d/relief.gd")
const Props3D = preload("res://scripts/view/world3d/props3d.gd")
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
		var rec = records.get(c.id)
		if rec != null and rec.key == key:
			rec.state = st
			rec.capital = cap
			continue
		if rec != null:
			_drop(rec.node)
		rec = _build(c, kind, houses, cap, col)
		rec.key = key
		rec.state = st
		records[c.id] = rec
		stats.rebuilt += 1
	for id in records.keys():
		if not seen.has(id):
			_drop(records[id].node)
			records.erase(id)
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
	var arrays := [PackedVector3Array(), PackedVector3Array(), PackedColorArray()]
	var spots: Array = []  # [Vector2, масштаб]
	var smoke := PackedVector3Array()
	var ground := maxf(relief.base_height(center.x, center.y), 0.0)
	# середина: дом правителя (раннее государство) или шатёр вождя с тотемом (союз племён), знамя рядом
	if cap != null:
		var early: bool = cap.kind == State.KIND_EARLY
		var big := Props3D.CHIEF_HOUSE if early else Props3D.BIG_TENT
		var p = _dry_spot(center, 0.0, 1.2, rng)
		if p != null:
			_put(arrays, big, p, rng.randf() * TAU, 1.0, col, 1.0)
			spots.append([p, 1.8])
			_put(arrays, Props3D.BANNER, p + Vector2(1.6, 0.6), 0.0, 1.0, col, 1.0)
			if not early:
				_put(arrays, Props3D.TOTEM, p + Vector2(-1.5, 0.9), rng.randf() * TAU, 1.0, col, 1.0)
	var tries := 0
	while spots.size() < houses + (1 if cap != null else 0) and tries < houses * PLACE_TRIES:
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
				_put(arrays, Props3D.POST, p, a, rng.randf_range(0.9, 1.1), col, rng.randf_range(0.9, 1.05))
		radius = maxf(radius, pr)
	# дымки — над частью домиков (у стоянки — над кострищем в середине)
	var smokes := clampi(spots.size() / SMOKE_PER_HOUSES, 1, MAX_SMOKES)
	for k in smokes:
		var p: Vector2 = center if not settled or spots.is_empty() else spots[(k * 7) % spots.size()][0]
		smoke.append(Vector3(p.x, maxf(relief.base_height(p.x, p.y), 0.0) + 0.6, p.y))
	var node := Node3D.new()
	node.name = "Community_%d" % c.id
	if not arrays[0].is_empty():
		var mesh := ArrayMesh.new()
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = arrays[0]
		a[Mesh.ARRAY_NORMAL] = arrays[1]
		a[Mesh.ARRAY_COLOR] = arrays[2]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		var mi := MeshInstance3D.new()
		mi.name = "Houses"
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
		"triangles": arrays[0].size() / 3,
		"smokes": smoke.size(),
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
		for cell in field_cells(m, c.cell, n):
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
## не вода, не горы, снега, пустыни и болота — как пашня в модели).
static func field_cells(m, home: Vector2i, n: int) -> Array:
	var cand: Array = []
	for y in range(maxi(home.y - FIELD_RADIUS, 0), mini(home.y + FIELD_RADIUS + 1, m.height)):
		for x in range(maxi(home.x - FIELD_RADIUS, 0), mini(home.x + FIELD_RADIUS + 1, m.width)):
			if x == home.x and y == home.y:
				continue
			var i: int = m.index(x, y)
			if m.water[i] != m.WATER_NONE or int(m.biome[i]) in People.NO_FIELDS or m.biome[i] == m.BIOME_NONE:
				continue
			cand.append([Vector2(x - home.x, y - home.y).length_squared(), y * m.width + x, Vector2i(x, y)])
	cand.sort()
	var out: Array = []
	for k in mini(n, cand.size()):
		out.append(cand[k][2])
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


static func _drop(node: Node) -> void:
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()

extends RefCounted
## Планировка поселения по районам (#237, docs/vision.md §25): дома стоят не рядами и не кольцом, а по логике.
##   центр — площадь у очага (у столицы — дом правителя, со святилищем — святилище);
##   жилые районы — у центра, по родам (дома одного рода рядом, у своего двора или своей улицы); богатые — ближе
##     к центру; первые роды — у площади, новые — дальше (поселение растёт районами);
##   ремёсла с огнём и шумом (горн, печь гончара, коптильня и дубильня) — с подветренной стороны, за краем жилья,
##     ближе к воде; не ближе CRAFT_HOME_MIN к жилью и CRAFT_FIELD_MIN к полям;
##   амбар — у дороги к полям; загон — за жильём, в стороне от ремёсел и полей; кладбище — за поселением;
##   причал с лодками и сетями — у воды; поля — снаружи (клетки полей выбирает settlements3d.gd);
##   дороги — от площади к полям, ремёслам, воде, кладбищу и соседям, по рельефу (обходят крутые склоны).
## После голода (мор) часть дворов у края пустеет — пустыри (lost), сгоревшие дома (burnt) — пепелища.
## Только данные (единицы рельефа, x/z), без узлов Godot; детерминирована: тот же site — тот же план.
## Строит по плану settlements3d.gd (_build, kit_plan, _build_kit).

const PLAZA_R := 1.3  # площадь у очага (единицы рельефа)
const PLAZA_R_CORE := 2.3  # площадь с домом правителя или святилищем
const HOUSE_GAP := 1.9  # дома не ближе друг к другу
const HOUSE_AREA := 4.8  # места на дом в районе рода (двор, проходы), кв. единиц
const CLAN_HOUSES := 5  # домов в районе одного рода
const MAX_CLANS := 8
const ROAD_KEEP := 0.8  # дом не ближе к оси дороги
const FIELD_KEEP := 0.6  # дом, амбар, загон не ближе к краю поля
const CRAFT_HOME_MIN := 2.6  # мастерская с огнём и шумом не ближе к жилью
const CRAFT_FIELD_MIN := 3.0  # и к полю
const CRAFT_GAP := 1.8  # ремесленный район — на столько за краем жилья
const CRAFT_SPREAD := 1.5  # мастерские района — вокруг его середины
const SHOP_GAP := 2.0  # постройки занятий не ближе друг к другу
const STORE_OUT := 1.0  # амбар — на столько за краем жилья, к полям
const PEN_OUT := 1.6  # загон — за краем жилья
const CEMETERY_GAP := 2.0  # кладбище — за самой дальней постройкой
const WATER_REACH := 8.0  # вода дальше края жилья больше чем на столько — не «у воды»
const PIER_BACK := 0.5  # причал — на суше, на столько от воды (или первая суша шагами по столько)
const PIER_SEARCH := 4.0  # суша для причала — не дальше от воды
const PIER_TURNS := [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9]  # повороты луча к воде, если место занято
const CLAN_SPACING := 2.0  # середины районов родов не ближе (× радиус района)
const HOUSE_PICK := 6  # из стольких подходящих мест дом встаёт ближе всего к своему двору
const NOISY := ["smith", "potter", "hunter"]  # огонь и шум: горн, печь для обжига, коптильня и дубильня
const STORE := "farmer"  # амбар и ток
const PEN := "herder"  # загон
const FISHER := "fisher"  # причал, лодки и сети
const DIRS := 24  # направлений перебора
const PLACE_TRIES := 70
const CRAFT_SECTOR := 0.9  # жилые районы не заходят в сектор ремёсел (радиан от его оси)
const PEN_SECTOR := 0.5
const NEIGHBOUR_ROADS := 2
const FIELD_ROADS := 3
const FIELD_ROAD_SPLIT := 0.9  # дороги к полям расходятся хотя бы на столько (радиан)
const ROAD_STEP := 0.7
const ROAD_TURN := 0.55  # дорога за шаг поворачивает не больше (радиан)
const ROAD_SLOPE := 5.0  # цена подъёма за шаг (против отклонения от цели): дороги идут вдоль склона
const ROAD_HOUSE := 1.2  # цена прохода у чужой постройки
const ROAD_WOBBLE := 0.18  # своя кривизна дороги (шум)
const ROAD_MAX_STEPS := 60
const ROAD_W := 3.0  # ширина главной дороги (метры набора построек)
const PATH_W := 1.6  # тропа (к кладбищу, к роду, к соседу)


## План поселения по site (словарь):
##   seed: int; center: Vector2; houses: int; chief: bool (дом правителя в центре); shrine: bool;
##   trades: Array (занятия мастерских: smith, potter, hunter, farmer, herder; priest — святилище в центре);
##   (поворот yaw везде — угол направления на плоскости x/z, куда смотрит дверь или причал);
##   fields: Array[Rect2] (клетки полей, единицы); wind: Vector2 (куда дует ветер); layout: "ring" | "cluster" |
##   "street" (почерк культуры: дома рода вокруг своего двора, кучкой или вдоль своей улицы);
##   dry: Callable(Vector2) -> bool (можно строить); height: Callable(Vector2) -> float; water: Callable(Vector2) ->
##   bool (вода); neighbours: Array[Vector2] (середины соседних поселений); lost: int (пустыри после мора);
##   burnt: int (пепелища).
## Результат: {"center", "plaza_r", "home_r", "radius", "chief": Vector2 | null, "homes": [{p, yaw, clan, rank,
##   state}], "shops": [{trade, p, yaw, district}], "districts": [{kind, c, r}], "roads": [{points, width}],
##   "cemetery": Vector2 | null, "water": Vector2 | null}. rank — 0 у площади … 1 у края (богатство),
##   state — "" (живут), "abandoned" (пустырь), "burnt" (пепелище).
static func plan(site: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(site.get("seed", 1))
	var c: Vector2 = site.center
	var houses: int = site.get("houses", 1)
	var lost: int = site.get("lost", 0) + site.get("burnt", 0)
	var trades: Array = site.get("trades", [])
	var core := PLAZA_R_CORE if site.get("chief", false) or trades.has("priest") else PLAZA_R
	var home_r := home_radius(houses + lost, core)
	var down: Vector2 = site.get("wind", Vector2.RIGHT)
	down = down.normalized() if down.length() > 0.01 else Vector2.RIGHT
	var fields: Array = site.get("fields", [])
	var field_dir := Vector2.ZERO
	for r in fields:
		field_dir += ((r as Rect2).get_center() - c).normalized()
	field_dir = field_dir.normalized() if field_dir.length() > 0.01 else Vector2.ZERO
	var p := {
		"center": c,
		"plaza_r": core,
		"home_r": home_r,
		"radius": home_r,
		"chief": null,
		"homes": [],
		"shops": [],
		"districts": [{"kind": "center", "c": c, "r": core}],
		"roads": [],
		"cemetery": null,
		"water": _find_water(site, c, home_r + WATER_REACH),
	}
	if site.get("chief", false):
		p.chief = c + Vector2(core * 0.35, 0.0).rotated(rng.randf() * TAU)
	var solids: Array = []  # [Vector2, радиус] — занятые места (для дорог и домов)
	# 1. центр: святилище — у площади (или дом правителя)
	if trades.has("priest"):
		var sp := c + Vector2(core * 0.5, 0.0).rotated(rng.randf() * TAU)
		if p.chief != null and sp.distance_to(p.chief) < SHOP_GAP:
			sp = c - (p.chief - c)
		_shop(p, "priest", sp, rng.randf() * TAU, "center")
	# 2. ремёсла с огнём — с подветренной стороны, за краем жилья, ближе к воде, подальше от полей
	var noisy: Array = trades.filter(func(t): return t in NOISY)
	var craft_a := NAN
	if not noisy.is_empty():
		craft_a = _craft_angle(site, c, home_r, down, field_dir, p.water)
		if not is_nan(craft_a):
			var cc := c + Vector2.from_angle(craft_a) * (home_r + CRAFT_GAP)
			p.districts.append({"kind": "craft", "c": cc, "r": CRAFT_SPREAD})
			for t in noisy:
				_place_craft(site, p, t, cc, home_r, rng)
	# 3. амбар — у дороги к полям
	if trades.has(STORE):
		var sdir := field_dir if field_dir != Vector2.ZERO else -down
		var sp = _free_spot(site, p, c + sdir * (home_r + STORE_OUT), 1.2, rng, true)
		if sp != null:
			_shop(p, STORE, sp, (c - sp).angle(), "store")
			p.districts.append({"kind": "store", "c": sp, "r": 1.0})
	# 4. загон — за жильём, в стороне от ремёсел, полей и воды
	var pen_a := NAN
	if trades.has(PEN):
		var avoid: Array = [down if not is_nan(craft_a) else Vector2.ZERO, field_dir]
		if p.water != null:
			avoid.append((p.water - c).normalized())
		pen_a = _free_angle(avoid, rng)
		var pp = _free_spot(site, p, c + Vector2.from_angle(pen_a) * (home_r + PEN_OUT), 1.4, rng, true)
		if pp != null:
			_shop(p, PEN, pp, rng.randf() * TAU, "pen")
			p.districts.append({"kind": "pen", "c": pp, "r": 1.4})
	# 5. причал — у воды (первая суша от воды; занято мастерскими — чуть в сторону по берегу)
	if p.water != null and (p.water as Vector2).distance_to(c) < home_r + WATER_REACH:
		var wa: float = (p.water - c).angle()
		for off in PIER_TURNS:
			var pier = _pier_spot(site, p, c, wa + off, home_r + WATER_REACH)
			if pier != null:
				# лодки — перед причалом: поворот — направление к воде
				_shop(p, FISHER, pier, wa + off, "pier")
				p.districts.append({"kind": "pier", "c": pier, "r": 1.0})
				break
	for t in p.shops:
		solids.append([t.p, 1.0])
	# 6. дороги от площади: к полям, ремёслам, амбару, загону, причалу, соседям
	var targets: Array = []  # [точка, ширина]
	var used_dirs: Array = []
	var fsorted := fields.duplicate()
	fsorted.sort_custom(func(a, b): return c.distance_to(a.get_center()) < c.distance_to(b.get_center()))
	for r in fsorted:
		var fc: Vector2 = (r as Rect2).get_center()
		var fd := (fc - c).normalized()
		var near := false
		for d in used_dirs:
			near = near or absf((d as Vector2).angle_to(fd)) < FIELD_ROAD_SPLIT
		if near:
			continue
		used_dirs.append(fd)
		targets.append([fc - fd * _half_cell(r), ROAD_W])
		if used_dirs.size() >= FIELD_ROADS:
			break
	for t in p.shops:
		if t.district != "center":
			targets.append([t.p, ROAD_W if t.district in ["craft", "store", "pier"] else PATH_W])
	var nb: Array = site.get("neighbours", []).duplicate()
	nb.sort_custom(func(a, b): return c.distance_to(a) < c.distance_to(b))
	for k in mini(nb.size(), NEIGHBOUR_ROADS):
		var nd := ((nb[k] as Vector2) - c).normalized()
		targets.append([c + nd * (home_r + CRAFT_GAP + 3.0), PATH_W])
	for t in targets:
		_road(site, p, c, t[0], t[1], solids, rng)
	# 7. жилые районы по родам
	_homes(site, p, houses + lost, core, home_r, craft_a, pen_a, fields, rng)
	# 8. кладбище — за поселением, подальше от воды, ремёсел и полей
	var far := home_r
	for t in p.shops:
		far = maxf(far, (t.p as Vector2).distance_to(c))
	var avoid2: Array = [field_dir, down if not is_nan(craft_a) else Vector2.ZERO]
	if p.water != null:
		avoid2.append((p.water - c).normalized())
	if not is_nan(pen_a):
		avoid2.append(Vector2.from_angle(pen_a))
	if houses >= CLAN_HOUSES:
		var ga := _free_angle(avoid2, rng)
		var gp = _free_spot(site, p, c + Vector2.from_angle(ga) * (far + CEMETERY_GAP), 1.5, rng, true)
		if gp != null:
			p.cemetery = gp
			p.districts.append({"kind": "cemetery", "c": gp, "r": 1.0})
			_road(site, p, c, gp, PATH_W, solids, rng)
	# 9. пустыри и пепелища — у края (там жили те, кого не стало)
	_mark_lost(p, int(site.get("lost", 0)), int(site.get("burnt", 0)))
	var rad := 0.0
	for h in p.homes:
		rad = maxf(rad, (h.p as Vector2).distance_to(c))
	for t in p.shops:
		rad = maxf(rad, (t.p as Vector2).distance_to(c))
	if p.cemetery != null:
		rad = maxf(rad, (p.cemetery as Vector2).distance_to(c))
	p.radius = rad + 1.0
	return p


## Внешний радиус жилья из houses домов вокруг площади радиуса core.
static func home_radius(houses: int, core: float) -> float:
	return sqrt(core * core + houses * HOUSE_AREA / PI) + 0.6


## Полуширина клетки поля по направлению к центру (дорога подходит к краю поля, а не в середину).
static func _half_cell(r: Rect2) -> float:
	return minf(r.size.x, r.size.y) * 0.5


## Расстояние от p до прямоугольника r (0 — внутри).
static func rect_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dy := maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)
	return sqrt(dx * dx + dy * dy)


## Ближе всего от p до полей.
static func field_dist(p: Vector2, fields: Array) -> float:
	var d := INF
	for r in fields:
		d = minf(d, rect_dist(p, r))
	return d


## Расстояние от p до ломаной pts.
static func polyline_dist(p: Vector2, pts: PackedVector2Array) -> float:
	var d := INF
	for k in pts.size() - 1:
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, pts[k], pts[k + 1])))
	return d


static func _dry(site: Dictionary, p: Vector2) -> bool:
	var f = site.get("dry")
	return true if f == null else bool((f as Callable).call(p))


static func _h(site: Dictionary, p: Vector2) -> float:
	var f = site.get("height")
	return 0.0 if f == null else float((f as Callable).call(p))


## Ближайшая вода в радиусе reach (лучи по DIRS направлениям) или null.
static func _find_water(site: Dictionary, c: Vector2, reach: float):
	var f = site.get("water")
	if f == null:
		return null
	var best = null
	var best_d := INF
	for k in DIRS:
		var d := Vector2.from_angle(TAU * k / DIRS)
		var t := 0.5
		while t < minf(reach, best_d):
			if bool((f as Callable).call(c + d * t)):
				best_d = t
				best = c + d * t
				break
			t += 0.5
	return best


## Причал на луче из c под углом a: вода в пределах reach, первая суша от неё, не у площади и других построек.
static func _pier_spot(site: Dictionary, p: Dictionary, c: Vector2, a: float, reach: float):
	var f = site.get("water")
	var d := Vector2.from_angle(a)
	var t := 0.5
	while t < reach and not bool((f as Callable).call(c + d * t)):
		t += 0.5
	if t >= reach:
		return null
	var w := c + d * t
	var q := w - d * PIER_BACK
	while not _dry(site, q) and q.distance_to(w) < PIER_SEARCH:
		q -= d * PIER_BACK
	if not _dry(site, q) or q.distance_to(c) < float(p.plaza_r) + 1.0:
		return null
	for s in p.shops:
		if (s.p as Vector2).distance_to(q) < SHOP_GAP:
			return null
	return q


static func _shop(p: Dictionary, trade: String, at: Vector2, yaw: float, district: String) -> void:
	p.shops.append({"trade": trade, "p": at, "yaw": yaw, "district": district})


## Направление ремесленного района: по ветру (дым и шум уносит от жилья), к воде, подальше от полей; NAN — нет места.
static func _craft_angle(
	site: Dictionary, c: Vector2, home_r: float, down: Vector2, field_dir: Vector2, water
) -> float:
	var fields: Array = site.get("fields", [])
	var best := NAN
	var best_s := -INF
	for k in DIRS:
		var a := TAU * k / DIRS
		var d := Vector2.from_angle(a)
		var q := c + d * (home_r + CRAFT_GAP)
		if not _dry(site, q) or field_dist(q, fields) < CRAFT_FIELD_MIN:
			continue
		var s := d.dot(down) * 2.0 - maxf(d.dot(field_dir), 0.0) * 1.5
		if water != null:
			s += 1.2 * (1.0 - clampf(q.distance_to(water) / WATER_REACH, 0.0, 1.0))
		if s > best_s:
			best_s = s
			best = a
	return best


## Мастерская с огнём у середины ремесленного района cc: суша, далеко от жилья (за краем home_r) и полей.
## Дубильня и коптильня (hunter) — ближе к воде (ниже по течению, у края).
static func _place_craft(
	site: Dictionary, p: Dictionary, trade: String, cc: Vector2, home_r: float, rng: RandomNumberGenerator
) -> void:
	var fields: Array = site.get("fields", [])
	var c: Vector2 = p.center
	var best = null
	var best_s := INF
	for t in PLACE_TRIES:
		var q := cc + Vector2.from_angle(rng.randf() * TAU) * CRAFT_SPREAD * sqrt(rng.randf()) * (1.0 + t / 30.0)
		if not _dry(site, q) or field_dist(q, fields) < CRAFT_FIELD_MIN:
			continue
		if q.distance_to(c) < home_r + CRAFT_HOME_MIN * 0.5:
			continue
		var ok := true
		for s in p.shops:
			ok = ok and (s.p as Vector2).distance_to(q) >= SHOP_GAP
		if not ok:
			continue
		var score := q.distance_to(cc)
		if trade == "hunter" and p.water != null:
			score = q.distance_to(p.water)
		if score < best_s:
			best_s = score
			best = q
		if trade != "hunter":
			break
	if best != null:
		_shop(p, trade, best, (c - best).angle() + rng.randf_range(-0.4, 0.4), "craft")


## Свободное место у q (в радиусе spread): суша, не на поле, не у других построек; null — нет.
static func _free_spot(
	site: Dictionary, p: Dictionary, q: Vector2, spread: float, rng: RandomNumberGenerator, off_fields: bool
):
	var fields: Array = site.get("fields", [])
	for t in PLACE_TRIES:
		var s := q + Vector2.from_angle(rng.randf() * TAU) * spread * sqrt(rng.randf()) * (t / 20.0)
		if not _dry(site, s) or (off_fields and field_dist(s, fields) < FIELD_KEEP):
			continue
		var ok := true
		for w in p.shops:
			var gap := SHOP_GAP if not w.trade in NOISY else CRAFT_HOME_MIN
			ok = ok and (w.p as Vector2).distance_to(s) >= gap
		if ok:
			return s
	return null


## Направление, дальше всего (по углу) от направлений avoid (нулевые не считаются).
static func _free_angle(avoid: Array, rng: RandomNumberGenerator) -> float:
	var best := 0.0
	var best_s := -INF
	var a0 := rng.randf() * TAU
	for k in DIRS:
		var a := a0 + TAU * k / DIRS
		var d := Vector2.from_angle(a)
		var s := INF
		for v in avoid:
			if (v as Vector2).length() > 0.01:
				s = minf(s, absf(d.angle_to(v)))
		if s > best_s:
			best_s = s
			best = a
	return best


## Дорога от площади к цели to: шагами ROAD_STEP, на каждом — направление (не круче ROAD_TURN) с наименьшей ценой:
## подъём, отклонение от цели, близость к постройкам; своя кривизна — шум. Остановка у воды.
static func _road(
	site: Dictionary, p: Dictionary, c: Vector2, to: Vector2, width: float, solids: Array, rng: RandomNumberGenerator
) -> void:
	var dir := (to - c).normalized()
	if dir == Vector2.ZERO:
		return
	var pos := c + dir * float(p.plaza_r) * 0.7
	var pts := PackedVector2Array([pos])
	var phase := rng.randf() * TAU
	for step in ROAD_MAX_STEPS:
		if pos.distance_to(to) <= ROAD_STEP:
			if _dry(site, to):
				pts.append(to)
			break
		var want := (to - pos).normalized()
		var best := Vector2.ZERO
		var best_s := INF
		var h0 := _h(site, pos)
		for k in 7:
			var a := (k - 3) / 3.0 * ROAD_TURN
			var d := dir.rotated(a)
			var q := pos + d * ROAD_STEP
			if not _dry(site, q):
				continue
			var s := absf(_h(site, q) - h0) * ROAD_SLOPE + (1.0 - d.dot(want)) * 2.0
			s += absf(d.angle_to(want.rotated(sin(phase + step * 0.45) * ROAD_WOBBLE * 3.0))) * 0.4
			for o in solids:
				if q.distance_to(o[0]) < float(o[1]) and (o[0] as Vector2).distance_to(to) > 0.5:
					s += ROAD_HOUSE
			if s < best_s:
				best_s = s
				best = d
		if best == Vector2.ZERO:
			break
		dir = best
		pos += dir * ROAD_STEP
		pts.append(pos)
	if pts.size() >= 2:
		p.roads.append({"points": pts, "width": width})


## Дома по родам: n_clans районов в свободных от ремёсел и загона направлениях; первые роды — у площади, новые —
## дальше. Почерк культуры: ring — дома рода дверью к своему двору, street — вдоль своей улицы, cluster — кучкой
## дверью к ближней дороге. rank — порядок от площади (богатые ближе).
static func _homes(
	site: Dictionary,
	p: Dictionary,
	n: int,
	core: float,
	_home_r: float,
	craft_a: float,
	pen_a: float,
	fields: Array,
	rng: RandomNumberGenerator
) -> void:
	var c: Vector2 = p.center
	var clans := clampi(ceili(float(n) / CLAN_HOUSES), 1, MAX_CLANS)
	var layout: String = site.get("layout", "cluster")
	# свободные направления (не в секторах ремёсел и загона)
	var free: Array = []
	var a0 := rng.randf() * TAU
	for k in DIRS:
		var a := a0 + TAU * k / DIRS
		if not is_nan(craft_a) and absf(angle_difference(a, craft_a)) < CRAFT_SECTOR:
			continue
		if not is_nan(pen_a) and absf(angle_difference(a, pen_a)) < PEN_SECTOR:
			continue
		free.append(a)
	if free.is_empty():
		free = [a0]
	var shops_noisy: Array = p.shops.filter(func(s): return s.trade in NOISY)
	var others: Array = p.shops.filter(func(s): return not s.trade in NOISY)
	var placed: Array = []
	var centers: Array = []  # [середина района рода, радиус]
	for k in clans:
		var count := n / clans + (1 if k < n % clans else 0)
		var rr := sqrt(count * HOUSE_AREA / PI)
		# род k: ближайшее к площади свободное место, не ближе CLAN_SPACING к другим родам (первые — у площади)
		var cc := _clan_center(site, c, core, rr, free, centers, fields)
		centers.append([cc, rr])
		p.districts.append({"kind": "home", "c": cc, "r": rr, "clan": k})
		if layout == "street" and count >= 3:
			var out := (cc - c).normalized() if cc != c else Vector2.RIGHT
			var lane_to := cc + out.rotated(rng.randf_range(-0.4, 0.4)) * rr * 1.2
			_road(site, p, c, lane_to, PATH_W, placed.map(func(o): return [o, 1.0]), rng)
		var got := 0
		var t := 0
		while got < count and t < PLACE_TRIES * count:
			# из HOUSE_PICK подходящих мест — ближайшее к двору рода (дома рода кучно)
			var best = null
			var found := 0
			while found < HOUSE_PICK and t < PLACE_TRIES * count:
				t += 1
				var q := (
					cc + Vector2.from_angle(rng.randf() * TAU) * rr * sqrt(rng.randf()) * (1.0 + t / (25.0 * count))
				)
				if not _home_ok(site, p, q, core, fields, shops_noisy, others, placed):
					continue
				found += 1
				if best == null or q.distance_to(cc) < (best as Vector2).distance_to(cc):
					best = q
			if best == null:
				break
			var q: Vector2 = best
			placed.append(q)
			got += 1
			var face := cc if layout == "ring" else _nearest_road(p, q, c)
			var yaw := (face - q).angle() + rng.randf_range(-0.25, 0.25)
			p.homes.append({"p": q, "yaw": yaw, "clan": k, "rank": 0.0, "state": ""})
	# богатство: ближе к площади — богаче
	var order: Array = range(p.homes.size())
	order.sort_custom(func(i, j): return c.distance_to(p.homes[i].p) < c.distance_to(p.homes[j].p))
	for r in order.size():
		p.homes[order[r]].rank = float(r) / maxf(order.size() - 1, 1)


## Середина района рода радиуса rr: по свободным направлениям free и расстояниям от площади — ближайшая к
## площади суша не на полях, не ближе CLAN_SPACING × радиус к другим родам; места нет — самая просторная.
static func _clan_center(
	site: Dictionary, c: Vector2, core: float, rr: float, free: Array, centers: Array, fields: Array
) -> Vector2:
	var best := c + Vector2.from_angle(free[0]) * (core + rr)
	var best_room := -INF
	for step in 12:
		var dist := core + rr * 0.8 + step * 0.6
		for a in free:
			var q := c + Vector2.from_angle(a) * dist
			if not _dry(site, q) or field_dist(q, fields) < rr * 0.5:
				continue
			var room := INF
			for o in centers:
				room = minf(room, q.distance_to(o[0]) / ((float(o[1]) + rr) * 0.5 * CLAN_SPACING))
			if room >= 1.0:
				return q
			if room > best_room:
				best_room = room
				best = q
	return best


static func _home_ok(
	site: Dictionary, p: Dictionary, q: Vector2, core: float, fields: Array, noisy: Array, others: Array, placed: Array
) -> bool:
	if q.distance_to(p.center) < core + 0.6 or not _dry(site, q) or field_dist(q, fields) < FIELD_KEEP:
		return false
	if p.chief != null and q.distance_to(p.chief) < HOUSE_GAP * 1.3:
		return false
	for o in placed:
		if (o as Vector2).distance_to(q) < HOUSE_GAP:
			return false
	for s in noisy:
		if (s.p as Vector2).distance_to(q) < CRAFT_HOME_MIN:
			return false
	for s in others:
		if (s.p as Vector2).distance_to(q) < SHOP_GAP:
			return false
	if p.cemetery != null and (p.cemetery as Vector2).distance_to(q) < CEMETERY_GAP:
		return false
	for r in p.roads:
		if polyline_dist(q, r.points) < ROAD_KEEP:
			return false
	return true


## Ближайшая к q точка дорог (дверью к дороге); дорог рядом нет — середина поселения c.
static func _nearest_road(p: Dictionary, q: Vector2, c: Vector2) -> Vector2:
	var best := c
	var best_d := 3.0
	for r in p.roads:
		var pts: PackedVector2Array = r.points
		for k in pts.size() - 1:
			var s := Geometry2D.get_closest_point_to_segment(q, pts[k], pts[k + 1])
			if s.distance_to(q) < best_d:
				best_d = s.distance_to(q)
				best = s
	return best


## Пустыри (lost) и пепелища (burnt) — самые дальние от площади дворы.
static func _mark_lost(p: Dictionary, lost: int, burnt: int) -> void:
	var order: Array = range(p.homes.size())
	order.sort_custom(func(i, j): return p.homes[i].rank > p.homes[j].rank)
	var k := 0
	for i in order:
		if k < burnt:
			p.homes[i].state = "burnt"
		elif k < burnt + lost:
			p.homes[i].state = "abandoned"
		else:
			break
		k += 1

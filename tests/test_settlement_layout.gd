extends RefCounted
## Тесты генератора планировки поселения (#13): scripts/sim/settlement_layout.gd и жители прототипа на ней.
## Планировка детерминирована по seed; дорожки связывают все избы, рабочие места и рынок; предметы
## не пересекаются, дорожки не идут через избы; у каждого жителя — рабочее место своей профессии,
## и ходит он по дорожкам; на точке рабочего места — один работник (и после смены профессии).
## Поселения первых эпох на карте мира (#143, режим early): тропинки связывают жилища и рабочие места,
## ничего не пересекается и не стоит в воде. Подключены в run_tests.gd (test_settlement_layout). Без окна.

const SettlementLayout = preload("res://scripts/sim/settlement_layout.gd")
const World = preload("res://scripts/sim/world.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const SimClock = preload("res://scripts/sim/sim_clock.gd")

const SIZE := Vector2(1280, 720)
const CASES := [
	# seed, избы, фермеры, лесорубы, биом, вода
	[1, 24, 14, 14, "meadow", ""],
	[2, 24, 14, 14, "steppe", ""],
	[3, 6, 4, 4, "taiga", ""],
	[4, 30, 16, 16, "forest", ""],
	[5, 24, 14, 14, "meadow", "south"],
	[6, 0, 0, 0, "meadow", ""],
	[7, 12, 8, 2, "steppe", "south"],
]

## Поселения первых эпох: seed, жилищ, делянок, занятия, вода (x > этого — вода; 0 — воды нет), лес.
const EARLY_CASES := [
	[1, 8, 6, ["gatherer", "hunter", "farmer", "potter", "herder"], 0.0, true],
	[2, 3, 2, ["gatherer", "farmer"], 0.0, false],
	[3, 6, 4, ["gatherer", "hunter", "farmer", "herder"], 110.0, true],
	[4, 1, 1, ["farmer"], 0.0, false],
	[5, 8, 6, ["gatherer", "hunter", "farmer", "potter", "herder"], 150.0, false],
	[6, 5, 0, ["gatherer", "hunter"], -90.0, true],
	[7, 7, 3, ["gatherer", "hunter", "farmer", "potter"], 0.0, true],
]
## Хэши Layout.signature() случаев EARLY_CASES до столиц (#154): обычные поселения не должны сдвинуться.
const EARLY_SIGNATURES := [4010571484, 3211735554, 997289359, 331916020, 1045193309, 496460093, 507618405]
const EARLY_KINDS := {"farmer": "plot", "herder": "pen", "potter": "kiln", "gatherer": "forest", "hunter": "forest"}

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_deterministic()
	for c in CASES:
		var lay = _make(c)
		var name := "seed %d, %d изб, %s%s" % [c[0], c[1], c[4], ", у воды" if c[5] != "" else ""]
		test_counts(lay, c, name)
		test_connected(lay, name)
		test_no_overlaps(lay, name)
		test_paths_avoid_buildings(lay, name)
		test_inside(lay, name)
	test_mirrored_both_ways()
	test_villagers_work_and_walk_paths()
	test_change_profession_moves_work()
	test_one_worker_per_spot()
	test_spot_after_profession_change()
	test_early_deterministic()
	for c in EARLY_CASES:
		test_early(c)
	test_early_trails_branch()
	for c in EARLY_CASES:
		for kind in ["state", "chiefdom"]:
			test_early_capital(c, kind)
	test_early_capital_deterministic()


func _make(c: Array):
	var rng := RandomNumberGenerator.new()
	rng.seed = c[0]
	return SettlementLayout.new(
		rng, {"size": SIZE, "houses": c[1], "farmers": c[2], "woodcutters": c[3], "biome": c[4], "water": c[5]}
	)


func test_deterministic() -> void:
	var a = _make(CASES[0])
	var b = _make(CASES[0])
	var other = _make([99, 24, 14, 14, "meadow", ""])
	runner._check(a.signature() == b.signature(), "одинаковый seed — одинаковая планировка")
	runner._check(a.signature() != other.signature(), "другой seed — другая планировка")


func test_counts(lay, c: Array, name: String) -> void:
	runner._check(lay.houses.size() == c[1], "%s: изб столько, сколько просили (%d)" % [name, lay.houses.size()])
	var fields: int = lay.workplaces_for("farmer").size()
	var lots: int = lay.workplaces_for("woodcutter").size()
	runner._check(fields * SettlementLayout.FARMERS_PER_FIELD >= c[2], "%s: полей хватает фермерам" % name)
	runner._check(lots * SettlementLayout.WOODCUTTERS_PER_SPOT >= c[3], "%s: мест хватает лесорубам" % name)
	if c[1] > 0:
		runner._check(not lay.pens.is_empty(), "%s: есть загон с животными" % name)
		runner._check(not lay.trees.is_empty(), "%s: есть лес" % name)
		runner._check(not lay.plants.is_empty(), "%s: трава и цветы" % name)
	if c[5] == "south" and c[1] > 0:
		var piers: Array = lay.objects.filter(func(o): return o.kind == "pier")
		runner._check(piers.size() == 1, "%s: у воды есть мостки" % name)


## Все избы, рабочие места и рынок связаны дорожками с рынком.
func test_connected(lay, name: String) -> void:
	if lay.nodes.is_empty():
		runner._check(lay.houses.is_empty(), "%s: без дорожек нет и изб" % name)
		return
	var start: int = lay.nearest_node(lay.market_spot)
	runner._check(lay.nodes[start] == lay.market_spot, "%s: у рынка есть узел дорожек" % name)
	var seen := {start: true}
	var queue: Array = [start]
	while not queue.is_empty():
		var u: int = queue.pop_back()
		for v in lay.adjacency[u]:
			if not seen.has(v):
				seen[v] = true
				queue.append(v)
	var targets: Array = []
	for h in lay.houses:
		targets.append(["изба", h.door])
	for w in lay.workplaces:
		for s in w.spots:
			targets.append([w.kind, s])
	var bad := 0
	for t in targets:
		var i: int = lay.nearest_node(t[1])
		if lay.nodes[i] != t[1] or not seen.has(i):
			bad += 1
			if bad <= 3:
				runner._check(false, "%s: %s %s не на дорожках или не связана с рынком" % [name, t[0], t[1]])
	runner._check(bad == 0, "%s: всё связано с рынком (не связано: %d)" % [name, bad])
	# Путь от каждой избы до её рабочего места идёт по рёбрам графа.
	if not lay.houses.is_empty() and not lay.workplaces.is_empty():
		var pts: PackedVector2Array = lay.route(lay.houses[0].door, lay.workplaces[-1].spots[0])
		runner._check(pts[pts.size() - 1] == lay.workplaces[-1].spots[0], "%s: путь кончается у цели" % name)
		var off := 0.0
		for i in pts.size() - 1:
			off = maxf(off, lay.distance_to_graph((pts[i] + pts[i + 1]) * 0.5))
		runner._check(off < 0.5, "%s: путь идёт по дорожкам (отклонение %.1f)" % [name, off])


## Избы, рынок, поля, места лесорубов, загоны и предметы попарно не пересекаются
## (кроме колодца и скамейки на площади — они стоят на ней).
func test_no_overlaps(lay, name: String) -> void:
	var rects: Array = []
	for h in lay.houses:
		rects.append(["изба", h.rect])
	rects.append(["рынок", lay.market.rect])
	for w in lay.workplaces:
		rects.append([w.kind, w.rect])
	for p in lay.pens:
		rects.append(["загон", p.rect])
	for o in lay.objects:
		rects.append([o.kind, o.rect])
	var bad := 0
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i][1].intersects(rects[j][1]):
				bad += 1
				if bad <= 3:
					runner._check(false, "%s: %s и %s пересекаются" % [name, rects[i][0], rects[j][0]])
	runner._check(bad == 0, "%s: предметы не пересекаются (пересечений: %d)" % [name, bad])
	for o in lay.objects:
		if o.kind != "well" and o.kind != "bench":
			if o.rect.intersects(lay.plaza.rect):
				runner._check(false, "%s: %s на площади" % [name, o.kind])


## Нарисованные дорожки (их оси) не проходят через избы, рынок, загоны, поля и предметы.
func test_paths_avoid_buildings(lay, name: String) -> void:
	var solids: Array = []
	for h in lay.houses:
		solids.append(h.rect)
	solids.append(lay.market.rect)
	for p in lay.pens:
		solids.append(p.rect)
	for w in lay.workplaces:
		solids.append(w.rect)
	for o in lay.objects:
		if o.kind != "pier":
			solids.append(o.rect)
	var bad := 0
	for path in lay.paths:
		var pts: PackedVector2Array = path.points
		for i in pts.size() - 1:
			var seg := Rect2(pts[i], Vector2.ZERO).expand(pts[i + 1])
			for r in solids:
				# Ось дорожки может касаться края (вход на поле), но не заходить внутрь.
				if r.grow(-1.0).intersects(seg, true):
					bad += 1
	runner._check(bad == 0, "%s: дорожки не идут через постройки и предметы (%d)" % [name, bad])


func test_inside(lay, name: String) -> void:
	var area := Rect2(Vector2.ZERO, SIZE)
	var bad := 0
	for h in lay.houses:
		bad += 0 if area.encloses(h.rect) else 1
	for w in lay.workplaces:
		bad += 0 if area.encloses(w.rect) else 1
	for p in lay.pens:
		bad += 0 if area.encloses(p.rect) else 1
	runner._check(bad == 0, "%s: всё в пределах карты (вылезло: %d)" % [name, bad])
	if lay.water_side == "south":
		for h in lay.houses:
			if h.rect.intersects(lay.water_rect):
				runner._check(false, "%s: изба в воде" % name)
				break


## Поля бывают и слева, и справа (по seed).
func test_mirrored_both_ways() -> void:
	var sides := {}
	for s in range(1, 9):
		var lay = _make([s, 12, 6, 6, "meadow", ""])
		sides[lay.mirrored] = true
		var farm_left: bool = lay.farm_center.x < lay.forest_center.x
		runner._check(farm_left != lay.mirrored, "seed %d: поля со стороны, указанной mirrored" % s)
	runner._check(sides.size() == 2, "по разным seed поля бывают с обеих сторон")


## Жители прототипа: у каждого рабочее место своей профессии; за двое суток все ходят только по дорожкам.
func test_villagers_work_and_walk_paths() -> void:
	var world = World.new(11, 24)
	var lay = world.layout
	for v in world.villagers:
		var ok: bool = v.workplace >= 0
		if ok:
			var w: Dictionary = lay.workplaces[v.workplace]
			ok = w.profession == World.PROFESSION_KEYS[v.profession] and v.work in w.spots
		runner._check(ok, "%s (%s): рабочее место своей профессии" % [v.name, v.profession_name()])
		runner._check(v.home == lay.houses[v.id].door, "%s живёт в своей избе" % v.name)
	var worst := 0.0
	var at_work := {}
	for i in SimClock.TICKS_PER_DAY * 2:
		world.tick()
		for v in world.villagers:
			worst = maxf(worst, lay.distance_to_graph(v.position))
			if v.state == Villager.State.WORKING and v.position == v.work:
				at_work[v.id] = true
	runner._check(worst < 0.5, "жители ходят только по дорожкам (дальше всех от них: %.1f px)" % worst)
	runner._check(
		at_work.size() >= int(world.villagers.size() * 0.8),
		"за двое суток работали на своём месте хотя бы 80%% жителей: %d" % at_work.size()
	)


func test_change_profession_moves_work() -> void:
	var world = World.new(12, 24)
	var v = world.villagers[0]
	v.change_profession(world, Villager.Profession.WOODCUTTER)
	var w: Dictionary = world.layout.workplaces[v.workplace]
	runner._check(w.profession == "woodcutter", "после смены профессии — место лесоруба")
	runner._check(v.work in w.spots, "место у работы — точка рабочего места")


## На одной точке рабочего места — один работник, пока свободные точки есть; освобождённую точку
## занимает следующий.
func test_one_worker_per_spot() -> void:
	var lay = _make(CASES[0])
	var cap := 0
	for i in lay.workplaces_for("farmer"):
		cap += lay.workplaces[i].spots.size()
	var seen := {}
	var dup := 0
	for n in cap:
		var ws: Vector2i = lay.take_spot("farmer")
		if seen.has(ws):
			dup += 1
		seen[ws] = true
	runner._check(dup == 0 and seen.size() == cap, "точек столько, сколько работников, повторов нет (%d)" % dup)
	var freed: Vector2i = seen.keys()[3]
	lay.free_spot(freed)
	runner._check(lay.take_spot("farmer") == freed, "освобождённую точку занимает следующий")
	runner._check(lay.take_spot("nobody") == Vector2i(-1, -1), "мест чужой профессии нет")


## Баг из ревью PR #140: на поле две точки, ушёл стоявший на точке 0 — пришедший встаёт на неё,
## а не на точку 1, где уже стоит второй. И после многих смен профессий двое на одной точке не стоят.
func test_spot_after_profession_change() -> void:
	var world = World.new(12, 24)
	var lay = world.layout
	var pair := []
	for v in world.villagers:
		if v.profession == Villager.Profession.FARMER and v.work_spot == 0:
			for u in world.villagers:
				if u != v and u.workplace == v.workplace and u.profession == Villager.Profession.FARMER:
					pair = [v, u]
	runner._check(not pair.is_empty(), "есть поле, где работают двое")
	if pair.is_empty():
		return
	var place: int = pair[0].workplace
	pair[0].change_profession(world, Villager.Profession.WOODCUTTER)
	# Все остальные поля заняты полностью: пришедший пойдёт на освободившееся место.
	var newcomer = null
	for v in world.villagers:
		if v.profession == Villager.Profession.WOODCUTTER and v != pair[0]:
			newcomer = v
			break
	newcomer.change_profession(world, Villager.Profession.FARMER)
	if newcomer.workplace == place:
		runner._check(newcomer.work_spot == 0, "пришедший встал на свободную точку 0, а не к оставшемуся")
	runner._check(_shared_spots(world) == 0, "после смены профессии двое на одной точке не стоят")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0
	for step in 60:
		var v = world.villagers[rng.randi() % world.villagers.size()]
		var to := (
			Villager.Profession.WOODCUTTER if v.profession == Villager.Profession.FARMER else Villager.Profession.FARMER
		)
		var key: String = World.PROFESSION_KEYS[to]
		var cap := 0
		for i in lay.workplaces_for(key):
			cap += lay.workplaces[i].spots.size()
		var have := 0
		for u in world.villagers:
			if u.profession == to:
				have += 1
		if have >= cap:
			continue  # мест не хватит — это уже не про точки
		v.change_profession(world, to)
		worst = maxi(worst, _shared_spots(world))
	runner._check(worst == 0, "за 60 смен профессий двое на одной точке не стояли ни разу")
	for v in world.villagers:
		var ok: bool = v.workplace >= 0 and v.work == lay.workplaces[v.workplace].spots[v.work_spot]
		runner._check(ok, "%s: место у работы — его точка" % v.name)


## Сколько точек занято больше чем одним жителем.
func _shared_spots(world) -> int:
	var seen := {}
	var shared := 0
	for v in world.villagers:
		var key := Vector2i(v.workplace, v.work_spot)
		if seen.has(key):
			shared += 1
		seen[key] = true
	return shared


func _make_early(c: Array, capital := ""):
	var rng := RandomNumberGenerator.new()
	rng.seed = c[0]
	var water: float = c[4]
	var params := {
		"early": true,
		"dwellings": c[1],
		"dwelling_size": Vector2(36, 34),
		"plots": c[2],
		"professions": c[3],
		"clear": 210.0,
		"capital": capital,
	}
	if water != 0.0:
		params["dry"] = func(p: Vector2) -> bool: return _dry(p, water)
	if c[5]:
		params["forest"] = func(p: Vector2) -> float: return 0.8 if p.y < -120.0 else 0.0
	return SettlementLayout.new(rng, params)


## Суша по условию случая: вода справа от x (water > 0) или слева (water < 0).
static func _dry(p: Vector2, water: float) -> bool:
	return p.x < water if water > 0.0 else p.x > water


func test_early_deterministic() -> void:
	var a = _make_early(EARLY_CASES[0])
	var b = _make_early(EARLY_CASES[0])
	var other = _make_early([42] + EARLY_CASES[0].slice(1))
	runner._check(a.signature() == b.signature(), "early: одинаковый seed — одинаковая планировка")
	runner._check(a.signature() != other.signature(), "early: другой seed — другая планировка")


## Поселение первых эпох: рабочие места по занятиям; тропинки связывают входы жилищ, костёр и все точки
## рабочих мест; ничего не пересекается, тропы не идут через постройки; ничего не стоит в воде.
func test_early(c: Array) -> void:
	var lay = _make_early(c)
	var name := "early seed %d, %d жилищ, %d делянок" % [c[0], c[1], c[2]]
	var water: float = c[4]
	runner._check(lay.houses.size() >= maxi(c[1] - 1, 1), "%s: жилища встали (%d)" % [name, lay.houses.size()])
	for prof in c[3]:
		var ok: bool = not lay.workplaces_for(prof).is_empty()
		if prof == "farmer":
			ok = lay.workplaces_for(prof).size() >= mini(c[2], 1)
		runner._check(ok, "%s: есть рабочее место «%s»" % [name, prof])
		for i in lay.workplaces_for(prof):
			runner._check(lay.workplaces[i].kind == EARLY_KINDS[prof], "%s: %s работают на своём месте" % [name, prof])
	runner._check(lay.workplaces_for("farmer").size() <= c[2], "%s: делянок не больше просимого" % name)
	if c[5]:
		var woods := 0
		for i in lay.workplaces_for("gatherer"):
			if lay.workplaces[i].pos.y < -120.0:
				woods += 1
		runner._check(woods > 0, "%s: собиратели идут к лесу" % name)
	# Все постройки: костёр, жилища, вещи, рабочие места, загоны.
	var rects: Array = [Rect2(Vector2(-8, -15), Vector2(16, 18))]
	for h in lay.houses:
		rects.append(h.rect)
	for o in lay.objects:
		rects.append(o.rect)
	for w in lay.workplaces:
		rects.append(w.rect)
	var overlaps := 0
	var wet := 0
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				overlaps += 1
		if water != 0.0:
			var r: Rect2 = rects[i]
			for p in [r.position, r.end, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y)]:
				if not _dry(p, water):
					wet += 1
	runner._check(overlaps == 0, "%s: постройки не пересекаются (%d)" % [name, overlaps])
	runner._check(wet == 0, "%s: ничего не стоит в воде (%d углов)" % [name, wet])
	var crossings := 0
	for t in lay.paths:
		# Тропа — ломаная (чуть изогнута): постройки, у которых она начинается и кончается, не в счёт.
		var a0: Vector2 = t.points[0]
		var b0: Vector2 = t.points[t.points.size() - 1]
		for i in t.points.size() - 1:
			var a: Vector2 = t.points[i]
			var b: Vector2 = t.points[i + 1]
			for r in rects:
				if r.grow(2.0).has_point(a0) or r.grow(2.0).has_point(b0):
					continue
				if SettlementLayout.seg_hits_rect(a, b, r):
					crossings += 1
			if water != 0.0 and (not _dry(a, water) or not _dry(b, water)):
				wet += 1
	runner._check(crossings == 0, "%s: тропы не идут через постройки (%d)" % [name, crossings])
	runner._check(wet == 0, "%s: тропы не уходят в воду" % name)
	# Связность: от костра по графу — до каждого входа и каждой точки рабочих мест.
	var reach := _reachable(lay, lay.nearest_node(Vector2.ZERO))
	var lost := 0
	var targets: Array = []
	for h in lay.houses:
		targets.append(h.door)
	for w in lay.workplaces:
		if w.profession != "":  # делянки, к которым тропу не провести, без работников
			targets.append_array(w.spots)
	for p in targets:
		var n: int = lay.nearest_node(p)
		if lay.nodes[n].distance_to(p) > 0.5 or not reach.has(n):
			lost += 1
	runner._check(lost == 0, "%s: тропинки связывают жилища и рабочие места (не связано: %d)" % [name, lost])
	runner._check(lay.nodes[lay.nearest_node(Vector2.ZERO)] == Vector2.ZERO, "%s: тропы сходятся у костра" % name)
	if c[1] >= 2:
		var rack := false
		for o in lay.objects:
			rack = rack or o.kind == "drying_rack"
		runner._check(rack, "%s: у костра есть навес для сушки" % name)


## Тропы протоптаны (#143, возврат): изогнуты (ломаная, а не прямая), к соседним рабочим местам —
## развилкой от уже протоптанной тропы, а не каждая своей спицей от костра.
func test_early_trails_branch() -> void:
	var bent := 0
	var forks := 0
	for c in EARLY_CASES:
		var lay = _make_early(c)
		var doors := {}
		for h in lay.houses:
			doors[h.door] = true
		for t in lay.paths:
			if t.points.size() > 2:
				bent += 1
			var start: Vector2 = t.points[0]
			if start == Vector2.ZERO or doors.has(start):
				continue
			# Начало тропы — посреди другой тропы: развилка.
			for o in lay.paths:
				if o == t:
					continue
				for i in o.points.size() - 1:
					var a: Vector2 = o.points[i]
					var b: Vector2 = o.points[i + 1]
					var on := Geometry2D.get_closest_point_to_segment(start, a, b).distance_to(start) < 0.5
					if (
						on
						and start.distance_to(o.points[0]) > 0.5
						and start.distance_to(o.points[o.points.size() - 1]) > 0.5
					):
						forks += 1
	runner._check(bent > 0, "early: тропы изогнуты (%d)" % bent)
	runner._check(forks > 0, "early: тропы ветвятся (%d развилок)" % forks)


func _reachable(lay, start: int) -> Dictionary:
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var u: int = stack.pop_back()
		for v in lay.adjacency[u]:
			if not seen.has(v):
				seen[v] = true
				stack.append(v)
	return seen


## Столица (#154): у раннего государства — дом правителя, знамя, капище с идолом и огнями, частокол с воротами;
## у союза племён — шатёр вождя, знамя, тотем, круг менгиров. Всё на суше, ничего не пересекается с
## жилищами, вещами, рабочими местами и друг с другом; без столицы — словарь пуст.
func test_early_capital(c: Array, kind: String) -> void:
	var lay = _make_early(c, kind)
	var name := "столица %s, seed %d" % [kind, c[0]]
	var cap: Dictionary = lay.capital
	runner._check(_make_early(c).capital.is_empty(), "не столица — построек столицы нет")
	runner._check(cap.get("kind", "") == kind, name + ": вид столицы")
	runner._check(cap.has("house"), name + ": есть дом правителя / шатёр вождя")
	if not cap.has("house"):
		return
	var want := "chief_house" if kind == "state" else "chief_hut"
	runner._check(cap["house"]["kind"] == want, name + ": " + cap["house"]["kind"])
	runner._check(cap.has("banner"), name + ": есть знамя")
	runner._check(cap.has("shrine"), name + ": есть капище")
	if kind == "chiefdom":
		runner._check(cap.has("totem"), name + ": есть тотем")
		runner._check(not cap.has("palisade"), name + ": у союза племён стен нет")
		if cap.has("shrine"):
			runner._check(cap["shrine"]["menhirs"].size() >= 5, name + ": круг менгиров")
	else:
		runner._check(cap.has("palisade"), name + ": есть частокол")
		if cap.has("shrine"):
			runner._check(cap["shrine"].has("idol") and cap["shrine"]["fires"].size() == 2, name + ": идол и огни")
	var rects: Array = []
	for key in ["house", "banner", "totem", "shrine"]:
		if cap.has(key):
			rects.append([key, cap[key]["rect"]])
	var gates := 0
	var walls := 0
	if cap.has("palisade"):
		for sc in cap["palisade"]["sections"]:
			rects.append([sc["kind"], sc["foot"]])
			walls += 1
			if sc["kind"] == "palisade_gate":
				gates += 1
		runner._check(walls >= 8, name + ": секций частокола %d" % walls)
		runner._check(gates >= 1, name + ": в частоколе есть ворота")
	var water: float = c[4]
	var others: Array = []
	for h in lay.houses:
		others.append(h.rect)
	for o in lay.objects:
		others.append(o.rect)
	for w in lay.workplaces:
		others.append(w.rect)
	for pen in lay.pens:
		others.append(pen.rect)
	var bad := 0
	var wet := 0
	for i in rects.size():
		var r: Rect2 = rects[i][1]
		if water != 0.0:
			for q in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
				if not _dry(q, water):
					wet += 1
		for o in others:
			if r.intersects(o):
				bad += 1
		for j in range(i + 1, rects.size()):
			if r.intersects(rects[j][1]):
				bad += 1
	runner._check(wet == 0, name + ": постройки столицы не в воде (%d углов в воде)" % wet)
	runner._check(bad == 0, name + ": постройки столицы ни на что не налезают (%d)" % bad)


func test_early_capital_deterministic() -> void:
	for kind in ["state", "chiefdom"]:
		var a = _make_early(EARLY_CASES[2], kind)
		var b = _make_early(EARLY_CASES[2], kind)
		runner._check(str(a.capital) == str(b.capital), "столица %s: одинаковый seed — те же постройки" % kind)
	# Без столицы планировка та же, что до #154: хэши signature() всех EARLY_CASES сняты кодом main (68effd7^).
	for k in EARLY_CASES.size():
		var h: int = _make_early(EARLY_CASES[k]).signature().hash()
		runner._check(h == EARLY_SIGNATURES[k], "без столицы — прежняя планировка (случай %d)" % k)

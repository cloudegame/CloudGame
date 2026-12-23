extends RefCounted
## Тесты генератора планировки поселения (#13): scripts/sim/settlement_layout.gd и жители прототипа на ней.
## Планировка детерминирована по seed; дорожки связывают все избы, рабочие места и рынок; предметы
## не пересекаются, дорожки не идут через избы; у каждого жителя — рабочее место своей профессии,
## и ходит он по дорожкам. Подключены в run_tests.gd (test_settlement_layout). Без окна.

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

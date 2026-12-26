extends RefCounted
## Тесты планировки поселения по районам (#237): scripts/view/world3d/district_plan.gd.
## Ремёсла с огнём — не ближе порога к жилью и полям (на многих зёрнах, ветрах и полях), с подветренной стороны;
## дома по родам и не на полях; богатые ближе к площади; дороги по рельефу, не прямые; причал у воды; кладбище за
## поселением; рост районами; пустыри у края; детерминированность. Подключены в run_tests.gd (test_district_plan).

const DistrictPlan = preload("res://scripts/view/world3d/district_plan.gd")

const TRADES := ["priest", "smith", "potter", "hunter", "farmer", "herder"]

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_craft_thresholds()
	test_districts()
	test_roads_follow_relief()
	test_growth()
	test_lost_and_deterministic()


## Поселение у (0, 0): поля — клетки 8×8 в секторе вокруг угла field_a, вода восточнее x = water_x.
func _site(seed_value: int, houses: int, wind: Vector2, field_a: float, water_x := INF) -> Dictionary:
	var fields: Array = []
	for k in 6:
		var a := field_a + (k - 2.5) * 0.35
		var cc := (
			Vector2.from_angle(a) * (DistrictPlan.home_radius(houses, DistrictPlan.PLAZA_R_CORE) + 6.0 + k % 2 * 8)
		)
		fields.append(Rect2(cc - Vector2(4, 4), Vector2(8, 8)))
	return {
		"seed": seed_value,
		"center": Vector2.ZERO,
		"houses": houses,
		"chief": false,
		"trades": TRADES,
		"fields": fields,
		"wind": wind,
		"layout": ["ring", "cluster", "street"][seed_value % 3],
		"dry": func(p: Vector2) -> bool: return p.x < water_x - 1.5,
		"height": func(p: Vector2) -> float: return 2.0 + sin(p.x * 0.3) * 1.5 + cos(p.y * 0.25),
		"water": func(p: Vector2) -> bool: return p.x >= water_x,
		"neighbours": [Vector2(-40, 10)],
		"lost": 0,
	}


## Главный критерий: мастерские с огнём и шумом не соседствуют с полями и жильём ближе порога — при любых
## ветре, полях, воде и почерке; и стоят с подветренной стороны.
func test_craft_thresholds() -> void:
	var bad := 0
	var placed := 0
	var downwind := 0
	for seed_value in range(1, 41):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var wind := Vector2.from_angle(rng.randf() * TAU)
		var field_a := rng.randf() * TAU
		var water := rng.randf_range(10.0, 20.0) if seed_value % 2 == 0 else INF
		var site := _site(seed_value, rng.randi_range(5, 40), wind, field_a, water)
		var p := DistrictPlan.plan(site)
		for w in p.shops:
			if not w.trade in DistrictPlan.NOISY:
				continue
			placed += 1
			if (w.p as Vector2).dot(wind) > 0.0:
				downwind += 1
			if DistrictPlan.field_dist(w.p, site.fields) < DistrictPlan.CRAFT_FIELD_MIN:
				bad += 1
			for h in p.homes:
				if (h.p as Vector2).distance_to(w.p) < DistrictPlan.CRAFT_HOME_MIN:
					bad += 1
	runner._check(placed >= 40 * 3 * 0.8, "мастерские с огнём построены: %d из %d" % [placed, 40 * 3])
	runner._check(bad == 0, "мастерские с огнём не ближе порога к жилью и полям: нарушений %d" % bad)
	runner._check(downwind >= placed * 0.85, "ремёсла — с подветренной стороны: %d из %d" % [downwind, placed])


## Районы: дома по родам (ближе к своему двору, чем к чужим), не на полях и не кольцом; богатые у площади;
## амбар ближе к полям, чем загон; причал у воды; кладбище за жильём; святилище в центре.
func test_districts() -> void:
	var site := _site(7, 30, Vector2(1, 0.2), PI, 14.0)
	var p := DistrictPlan.plan(site)
	runner._check(p.homes.size() >= 24, "домов почти столько, сколько надо: %d из 30" % p.homes.size())
	var clans := {}
	for d in p.districts:
		if d.kind == "home":
			clans[d.clan] = d.c
	runner._check(clans.size() == 6, "районов родов — по 5 домов: %d" % clans.size())
	var own := 0
	var on_field := 0
	var radii: Array = []
	for h in p.homes:
		var mine: float = (h.p as Vector2).distance_to(clans[h.clan])
		var closest := true
		for k in clans:
			closest = closest and (k == h.clan or (h.p as Vector2).distance_to(clans[k]) >= mine - 0.01)
		own += int(closest)
		on_field += int(DistrictPlan.field_dist(h.p, site.fields) < DistrictPlan.FIELD_KEEP)
		radii.append((h.p as Vector2).length())
	runner._check(own >= p.homes.size() * 0.8, "дома рода — у своего двора: %d из %d" % [own, p.homes.size()])
	runner._check(on_field == 0, "дома — не на полях")
	var mean := 0.0
	for r in radii:
		mean += r
	mean /= radii.size()
	var dev := 0.0
	for r in radii:
		dev += absf(r - mean)
	dev /= radii.size()
	runner._check(dev > mean * 0.15, "дома не кольцом: разброс %.2f при среднем радиусе %.2f" % [dev, mean])
	var rich := 0.0
	var poor := 0.0
	for h in p.homes:
		if h.rank < 0.2:
			rich = maxf(rich, (h.p as Vector2).length())
		elif h.rank > 0.8:
			poor = maxf(poor, (h.p as Vector2).length())
	runner._check(rich < poor, "богатые дворы — ближе к площади")
	var by := {}
	for w in p.shops:
		by[w.trade] = w
	runner._check(by.has("priest") and (by.priest.p as Vector2).length() <= p.plaza_r, "святилище — у площади")
	runner._check(by.has("farmer") and by.has("herder"), "амбар и загон построены")
	if by.has("farmer") and by.has("herder"):
		runner._check(
			DistrictPlan.field_dist(by.farmer.p, site.fields) < DistrictPlan.field_dist(by.herder.p, site.fields),
			"амбар — ближе к полям, чем загон"
		)
	runner._check(by.has("fisher") and (by.fisher.p as Vector2).x > 10.0, "причал — у воды")
	runner._check(p.cemetery != null, "есть кладбище")
	if p.cemetery != null:
		runner._check((p.cemetery as Vector2).length() > p.home_r, "кладбище — за жильём")
	runner._check(p.roads.size() >= 5, "дороги к полям, ремёслам, амбару, загону, воде: %d" % p.roads.size())


## Дороги по рельефу: на склонах изгибаются (не прямые), а подъём за шаг меньше, чем у прямой дороги.
func test_roads_follow_relief() -> void:
	var site := _site(3, 20, Vector2(0, 1), 0.0)
	var h: Callable = site.height
	var p := DistrictPlan.plan(site)
	var bent := 0
	var climb := 0.0
	var straight := 0.0
	for r in p.roads:
		var pts: PackedVector2Array = r.points
		var a := pts[0]
		var b := pts[pts.size() - 1]
		var far := 0.0
		for q in pts:
			far = maxf(far, q.distance_to(Geometry2D.get_closest_point_to_segment(q, a, b)))
		bent += int(far > 0.3)
		for k in pts.size() - 1:
			climb += absf(float(h.call(pts[k + 1])) - float(h.call(pts[k])))
		var n := pts.size() - 1
		for k in n:
			straight += absf(float(h.call(a.lerp(b, float(k + 1) / n))) - float(h.call(a.lerp(b, float(k) / n))))
	runner._check(bent >= p.roads.size() / 2, "дороги изгибаются: %d из %d" % [bent, p.roads.size()])
	runner._check(climb < straight, "дороги обходят подъёмы: %.1f против %.1f у прямых" % [climb, straight])


## Рост: больше домов — больше районов и шире жильё; первые роды — у площади.
func test_growth() -> void:
	var prev := -1
	var prev_r := 0.0
	var first0 := INF
	var grows := true
	for n in [6, 18, 38]:
		var p := DistrictPlan.plan(_site(11, n, Vector2(1, 0), PI))
		var clans := 0
		var first := INF
		var last := 0.0
		for d in p.districts:
			if d.kind == "home":
				clans += 1
				last = maxf(last, (d.c as Vector2).length())
				if d.clan == 0:
					first = (d.c as Vector2).length()
		first0 = minf(first0, first)
		grows = grows and clans > prev and p.home_r > prev_r and first <= first0 + 1.0 and last >= first
		prev = clans
		prev_r = p.home_r
	runner._check(grows, "поселение растёт районами: новые роды — дальше, первый — у площади")


## Пустыри после мора — у края; тот же site — тот же план.
func test_lost_and_deterministic() -> void:
	var site := _site(5, 20, Vector2(-1, 0), 0.5)
	site.lost = 4
	var p := DistrictPlan.plan(site)
	var empty: Array = p.homes.filter(func(h): return h.state == "abandoned")
	runner._check(empty.size() == 4, "пустыри после мора: %d" % empty.size())
	var edge := true
	for h in empty:
		edge = edge and h.rank >= 0.7
	runner._check(edge, "пустыри — у края поселения")
	var q := DistrictPlan.plan(site)
	runner._check(str(p.homes) == str(q.homes) and str(p.roads) == str(q.roads), "тот же мир — то же поселение")
	site.seed = 6
	runner._check(str(DistrictPlan.plan(site).homes) != str(p.homes), "другое зерно — другое поселение")

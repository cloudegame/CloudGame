extends RefCounted
## Тесты гладкой карты мира и подписей (#59): данные карты (scripts/view/map_data.gd),
## раскладка подписей (scripts/view/label_layout.gd), укрупнённые моря (scripts/sim/seas.gd).
## Подключены в run_tests.gd (test_world_map_view). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const LabelLayout = preload("res://scripts/view/label_layout.gd")
const Seas = preload("res://scripts/sim/seas.gd")

const SCREEN := Rect2(0, 0, 1280, 720)
const FAR_CELL_PX := 2.4  # клетка карты на экране при виде «карта целиком» (мир 512×256 на 1280×720)
const NEAR_CELL_PX := 16.0  # клетка при сильном приближении
const TEXT_PX_PER_CHAR := 7.0  # грубая ширина буквы подписи

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_map_data_from_world()
	test_label_overlap_hidden()
	test_label_off_screen_hidden()
	test_label_area_shifts_aside()
	test_sea_label_avoids_land()
	test_labels_fewer_when_far()
	test_seas_are_large()


## Данные карты: размеры картинок совпадают с картой, реки попали в картинку рек, глубина моря 0..1, на суше 0.
func test_map_data_from_world() -> void:
	var w = GameWorld.new({"seed": 5, "width": 128, "height": 64})
	var m = w.map
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var d := MapData.new()
	d.build(w, rng)
	var n: int = m.cell_count()
	runner._check(d.biomes.size() == n, "биом карты в каждой клетке")
	runner._check(d.lake_img.size() == n, "картинка озёр размером с карту")
	runner._check(
		d.water_img.size() == n * MapData.WATER_SCALE * MapData.WATER_SCALE, "картинка рек вчетверо подробнее"
	)
	runner._check(d.sea_shape.size() == n, "глубина моря в каждой клетке")
	var shape_ok := true
	for i in n:
		var v: float = d.sea_shape[i]
		if v < 0.0 or v > 1.0 or (m.heights[i] >= w.params.sea_level and v != 0.0):
			shape_ok = false
			break
	runner._check(shape_ok, "глубина моря в пределах 0..1, на суше 0")
	# Каждая нарисованная река оставила след в картинке рек.
	var ws: int = m.width * MapData.WATER_SCALE
	var drawn := 0
	for path in d.rivers:
		var p: Vector2 = path[path.size() / 2] * MapData.WATER_SCALE
		if d.water_img[int(p.y) * ws + int(p.x)] > 0:
			drawn += 1
	runner._check(d.rivers.size() > 0, "на карте есть реки")
	runner._check(drawn == d.rivers.size(), "все реки нарисованы (%d из %d)" % [drawn, d.rivers.size()])
	var lake_ok := true
	for i in n:
		if (d.lake_img[i] == 255) != m.is_lake(i % m.width, i / m.width):
			lake_ok = false
			break
	runner._check(lake_ok, "картинка озёр — ровно клетки озёр")
	# Тот же мир и тот же генератор — та же картинка рек.
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 1
	var d2 := MapData.new()
	d2.build(w, rng2)
	runner._check(d2.water_img == d.water_img, "картинка рек детерминирована")


func _label(kind: String, center: Vector2, width: float, weight := 10.0, angle := 0.0) -> Dictionary:
	return {"kind": kind, "center": center, "angle": angle, "size": Vector2(width, 16), "weight": weight}


## Из двух пересекающихся подписей остаётся важнейшая; повёрнутая подпись мимо — остаётся.
func test_label_overlap_hidden() -> void:
	var labels := [
		_label("river", Vector2(400, 300), 80, 20),
		_label("sea", Vector2(410, 305), 100, 50),
		_label("river", Vector2(420, 310), 80, 40),
		_label("lake", Vector2(700, 300), 60, 5, 0.6),
	]
	var shown := LabelLayout.place(labels, SCREEN)
	runner._check(shown.has(1), "море важнее реки — показано")
	runner._check(not shown.has(0) and not shown.has(2), "реки под морем скрыты")
	runner._check(shown.has(3), "подпись в стороне показана")
	# Повёрнутые подписи крест-накрест пересекаются.
	var cross := [_label("river", Vector2(300, 300), 120, 30, 0.8), _label("river", Vector2(300, 300), 120, 20, -0.8)]
	runner._check(LabelLayout.place(cross, SCREEN).size() == 1, "крест-накрест — одна подпись")
	# Параллельные близкие, но не касающиеся подписи обе видны.
	var par := [_label("river", Vector2(300, 300), 120, 30, 0.5), _label("river", Vector2(300, 360), 120, 20, 0.5)]
	runner._check(LabelLayout.place(par, SCREEN).size() == 2, "параллельные подписи без касания — обе видны")
	# Занятое место (панель подсказки) не перекрывается.
	var under_hud := [_label("ocean", Vector2(60, 20), 100)]
	runner._check(
		LabelLayout.place(under_hud, SCREEN, [Rect2(0, 0, 300, 120)]).is_empty(), "подпись под панелью подсказки скрыта"
	)


## Подпись, которая вылезает за край экрана, скрывается; подпись области у нижнего края поднимается.
func test_label_off_screen_hidden() -> void:
	var labels := [_label("sea", Vector2(1270, 300), 100), _label("river", Vector2(640, 715), 100)]
	runner._check(LabelLayout.place(labels, SCREEN).is_empty(), "обрезанные краем экрана подписи скрыты")
	var low := [_label("sea", Vector2(640, 712), 100)]
	runner._check(LabelLayout.place(low, SCREEN).size() == 1, "море у нижнего края — подпись поднята")
	runner._check(low[0]["placed"].y + 8.0 <= SCREEN.end.y, "поднятая подпись целиком на экране")


## Подпись области сдвигается, если её место занято хребтом; подпись реки не сдвигается.
func test_label_area_shifts_aside() -> void:
	var labels := [_label("continent", Vector2(500, 300), 80, 1000), _label("range", Vector2(500, 300), 160, 50)]
	var shown := LabelLayout.place(labels, SCREEN)
	runner._check(shown.size() == 2, "континент и хребет в одной точке — видны оба")
	runner._check(labels[1]["placed"] == Vector2(500, 300), "хребет — на своём месте")
	runner._check(labels[0]["placed"] != Vector2(500, 300), "название континента сдвинуто")
	var rivers := [_label("range", Vector2(500, 300), 160, 50), _label("river", Vector2(500, 300), 80, 50)]
	runner._check(LabelLayout.place(rivers, SCREEN).size() == 1, "река под хребтом не сдвигается — скрыта")


## Подпись моря не ложится на сушу (#71): место на «острове» отвергается, подпись уходит вбок;
## если суша всюду — подпись скрыта. Остальные виды подписей проверка не трогает.
func test_sea_label_avoids_land() -> void:
	var island := Rect2(560, 260, 120, 80)  # «остров» на экране; подпись моря шириной 160 в его середине
	var blocked := func(l: Dictionary, c: Vector2) -> bool:
		return l["kind"] == "sea" and Rect2(c - l["size"] * 0.5, l["size"]).intersects(island)
	var labels := [_label("sea", Vector2(620, 300), 160)]
	runner._check(LabelLayout.place(labels, SCREEN, [], 6.0, blocked).size() == 1, "подпись моря нашла место")
	var p: Vector2 = labels[0]["placed"]
	runner._check(
		not Rect2(p - labels[0]["size"] * 0.5, labels[0]["size"]).intersects(island), "подпись моря — не на острове"
	)
	var everywhere := func(l: Dictionary, _c: Vector2) -> bool: return l["kind"] == "sea"
	var hidden := [_label("sea", Vector2(620, 300), 160)]
	runner._check(LabelLayout.place(hidden, SCREEN, [], 6.0, everywhere).is_empty(), "суша всюду — подпись моря скрыта")
	var lake := [_label("lake", Vector2(620, 300), 160)]
	runner._check(LabelLayout.place(lake, SCREEN, [], 6.0, everywhere).size() == 1, "подписи озёр проверка не касается")
	runner._check(lake[0]["placed"] == Vector2(620, 300), "подпись озера на своём месте")


## При отдалении подписей заметно меньше, но континенты и океаны есть; при приближении появляются мелкие.
## Мир seed 3: в нём есть реки длиннее своей подписи издалека (в seed 1 после #56 и в seed 2 после #197 таких нет).
func test_labels_fewer_when_far() -> void:
	var m = GameWorld.new({"seed": 3}).map
	var far := {}
	var near := {}
	var far_total := 0
	var near_total := 0
	for f in m.features:
		if f.get("title", "") == "":
			continue
		var kind: String = f["kind"]
		var extent := _extent(f)
		var tw: float = f["title"].length() * TEXT_PX_PER_CHAR
		if LabelLayout.wanted(kind, extent, FAR_CELL_PX, tw):
			far[kind] = far.get(kind, 0) + 1
			far_total += 1
		if LabelLayout.wanted(kind, extent, NEAR_CELL_PX, tw):
			near[kind] = near.get(kind, 0) + 1
			near_total += 1
	runner._check(far.get("continent", 0) >= 1 and far.get("ocean", 0) >= 1, "издалека видны континент и океан")
	runner._check(far.get("range", 0) >= 1, "издалека видны главные хребты")
	runner._check(far.get("peak", 0) == 0 and far.get("bay", 0) <= 1, "издалека нет вершин и мелких заливов")
	runner._check(
		far.get("river", 0) >= 1 and far.get("river", 0) * 3 <= m.features_of("river").size(),
		"издалека подписаны только самые длинные реки (%d из %d)" % [far.get("river", 0), m.features_of("river").size()]
	)
	runner._check(
		near_total >= far_total * 2, "вблизи подписей заметно больше (%d против %d)" % [near_total, far_total]
	)
	runner._check(near.get("peak", 0) >= 1, "вблизи подписаны вершины")


func _extent(f: Dictionary) -> float:
	if f["kind"] == "river":
		return float(f.get("length", 0))
	if f["kind"] == "range":
		var pts: PackedVector2Array = f["points"]
		var length := 0.0
		for i in range(1, pts.size()):
			length += pts[i - 1].distance_to(pts[i])
		return length
	return sqrt(float(f.get("cells", 0)))


## Морей немного, и каждое не меньше SEA_MIN_AREA (мелкие слиты с соседями).
func test_seas_are_large() -> void:
	for cfg in [[1, 1], [2, 1], [3, 4]]:
		var m = GameWorld.new({"seed": cfg[0], "continents": cfg[1]}).map
		var seas: Array = m.features_of("sea")
		var small := 0
		for f in seas:
			if f["cells"] < Seas.SEA_MIN_AREA:
				small += 1
		runner._check(
			small == 0, "seed %d: нет морей меньше %d клеток (мелких %d)" % [cfg[0], Seas.SEA_MIN_AREA, small]
		)
		runner._check(
			seas.size() <= 10, "seed %d, континентов %d: морей не больше 10 (%d)" % [cfg[0], cfg[1], seas.size()]
		)

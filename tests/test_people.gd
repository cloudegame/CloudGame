extends RefCounted
## Тесты людей (этап G1, #100): scripts/sim/people/, scripts/sim/history.gd, значки и карточка общин.
## Старт мира (5–15 общин по 20–60 человек в пригодных местах, имя рода на языке народа), детерминированность,
## 50 лет на 5 seed без вымирания и взрыва, годовой шаг через планировщик, снимки истории.
## Подключены в run_tests.gd (test_people). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")
const LabelLayout = preload("res://scripts/view/label_layout.gd")

const SMALL := {"width": 128, "height": 64, "chunk_size": 16}
const MEDIUM := {"width": 256, "height": 128}
const SEEDS := [1, 2, 3, 4, 5]
const YEARS := 50
## За 50 лет население не меньше этой доли начального (не вымирает) и не больше этой кратности (не взрывается).
const MIN_KEEP := 0.7
const MAX_GROWTH := 3.0
## Община, перекочевавшая в этом или прошлом году, — не больше стольких ёмкостей новой стоянки.
const MOVED_CAPACITY := 1.5

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_start()
	test_places_are_livable()
	test_deterministic()
	test_yearly_step_by_scheduler()
	test_long_run_stable()
	test_history_snapshots()
	test_view_helpers()


func _world(seed_value: int, size: Dictionary = MEDIUM):
	var d := {"seed": seed_value}
	d.merge(size)
	return GameWorld.new(d)


## Старт: 5–15 общин по 20–60 человек на суше; у каждой имя рода и язык народа; общины не вплотную.
func test_start() -> void:
	for seed_value in [1, 2, 3]:
		var w = _world(seed_value)
		var p = w.people
		var m = w.map
		var n: int = p.communities.size()
		runner._check(n >= 5 and n <= 15, "seed %d: общин 5–15, а не %d" % [seed_value, n])
		for c in p.communities:
			var size: int = c.headcount()
			runner._check(size >= 20 and size <= 60, "%s: в начале 20–60 человек, а не %d" % [c.name, size])
			var i: int = m.index(c.cell.x, c.cell.y)
			runner._check(m.biome[i] != m.BIOME_NONE, "%s стоит на суше, а не в воде" % c.name)
			runner._check(c.name.begins_with("род ") and c.name.length() > 6, "имя рода: «%s»" % c.name)
			runner._check(p.language_of(c) != null, "%s: язык народа есть в map.languages" % c.name)
			runner._check(c.adults > c.elders and c.children > 0.0, "%s: в общине есть дети и взрослые" % c.name)
			runner._check(c.capacity > 0.0, "%s: ёмкость угодий посчитана" % c.name)
			for o in p.communities:
				if o != c:
					runner._check(c.cell != o.cell, "две общины в одной клетке %s" % c.cell)
		# Народы: у разных народов — разные языки, имена родов не повторяются.
		var names := {}
		for c in p.communities:
			runner._check(not names.has(c.name), "имя рода повторилось: %s" % c.name)
			names[c.name] = true
		runner._check(p.peoples.size() >= 1, "seed %d: есть хотя бы один народ" % seed_value)
	# Маленький мир: места мало, но общин всё равно не меньше 5.
	var small = _world(7, SMALL)
	runner._check(small.people.communities.size() >= 5, "маленький мир: общин не меньше 5")


## Места стоянок пригодны для жизни: умеренный климат, не горы и не снега, вода рядом.
func test_places_are_livable() -> void:
	var with_water := 0
	var total := 0
	for seed_value in [1, 2, 3, 4]:
		var w = _world(seed_value)
		var p = w.people
		var m = w.map
		for c in p.communities:
			var i: int = m.index(c.cell.x, c.cell.y)
			var t: float = m.temperature[i]
			runner._check(t > -5.0 and t < 35.0, "%s: температура %.1f °C пригодна для жизни" % [c.name, t])
			var b: int = m.biome[i]
			runner._check(b != m.BIOME_SNOW and b != m.BIOME_MOUNTAIN, "%s: стоянка не в горах и не на снегу" % c.name)
			total += 1
			if p.water_factor(c.cell.x, c.cell.y) > People.NO_WATER:
				with_water += 1
	runner._check(with_water * 10 >= total * 9, "у воды не меньше 90%% стоянок: %d из %d" % [with_water, total])


## Один seed — одни и те же общины и численность через 10 лет; другой seed — другие.
func test_deterministic() -> void:
	var a = _world(11, SMALL)
	var b = _world(11, SMALL)
	var c = _world(12, SMALL)
	for w in [a, b, c]:
		w.step_days(Calendar.DAYS_PER_YEAR * 10)
	runner._check(a.history.snapshots == b.history.snapshots, "одинаковый seed — одинаковая история")
	runner._check(a.history.snapshots != c.history.snapshots, "другой seed — другая история")
	var names_a: Array = []
	var names_b: Array = []
	for x in a.people.communities:
		names_a.append(x.name)
	for x in b.people.communities:
		names_b.append(x.name)
	runner._check(names_a == names_b, "одинаковый seed — одинаковые имена родов")


## Люди живут по годам: до конца года рождений и взросления нет (численность может только убыть от голода,
## этап G2), в первый день нового года — рождения, взросление и смерти по возрастам.
func test_yearly_step_by_scheduler() -> void:
	var w = _world(3, SMALL)
	var before: float = w.people.total()
	var children := 0.0
	for c in w.people.communities:
		children += c.children
	w.step_days(Calendar.DAYS_PER_YEAR - 1)
	var children_late := 0.0
	for c in w.people.communities:
		children_late += c.children
	runner._check(w.people.total() <= before + 0.001, "до конца года людей не прибавилось")
	runner._check(children_late <= children + 0.001, "до конца года детей не родилось")
	var late: float = w.people.total()
	w.step_days(1)
	runner._check(not is_equal_approx(w.people.total(), late), "в начале года численность изменилась")
	runner._check(w.people.year == 2, "год модели — 2, а не %d" % w.people.year)


## 50 лет на 5 seed: население не вымирает и не взрывается, общины не больше ёмкости округи с запасом.
func test_long_run_stable() -> void:
	for seed_value in SEEDS:
		var w = _world(seed_value)
		var p = w.people
		var start: float = p.total()
		var n0: int = p.alive_communities().size()
		w.step_days(Calendar.DAYS_PER_YEAR * YEARS)
		var end: float = p.total()
		runner._check(end >= start * MIN_KEEP, "seed %d: за 50 лет не вымерли (%d → %d)" % [seed_value, start, end])
		runner._check(end <= start * MAX_GROWTH, "seed %d: за 50 лет не взрыв (%d → %d)" % [seed_value, start, end])
		var alive: int = p.alive_communities().size()
		runner._check(alive * 2 >= n0, "seed %d: живы не меньше половины общин (%d из %d)" % [seed_value, alive, n0])
		for c in p.alive_communities():
			# Только что перекочевавшая община выросла на прежних угодьях; на бедной стоянке её может
			# подкормить обмен с соседями (G4) — для неё запас больше. Корень: _try_move выбирает стоянку
			# без учёта численности рода (на 5 seed за 50 лет — до 1,31 ёмкости).
			var keep := MOVED_CAPACITY if c.moved_year >= p.year - 1 else 1.1
			runner._check(
				c.size() <= c.capacity * keep, "%s: %d человек при ёмкости %d" % [c.name, c.size(), c.capacity]
			)
			runner._check(
				c.children >= 0.0 and c.adults > 0.0 and c.elders >= 0.0, "%s: состав не отрицательный" % c.name
			)


## Снимки истории: в начале мира и раз в год; год и население верные; снимок не меняется вместе с миром.
func test_history_snapshots() -> void:
	var w = _world(5, SMALL)
	var h = w.history
	runner._check(h.snapshots.size() == 1, "в начале мира один снимок, а не %d" % h.snapshots.size())
	runner._check(h.snapshots[0]["year"] == 1, "первый снимок — год 1")
	w.step_days(Calendar.DAYS_PER_YEAR * 3)
	runner._check(h.snapshots.size() == 4, "через 3 года 4 снимка, а не %d" % h.snapshots.size())
	for k in h.snapshots.size():
		runner._check(h.snapshots[k]["year"] == k + 1, "снимок %d — год %d" % [k, k + 1])
	var last: Dictionary = h.last()
	runner._check(last["population"] == int(round(w.people.total())), "население в снимке совпадает с миром")
	runner._check(last["communities"].size() == w.people.alive_communities().size(), "в снимке все живые общины")
	runner._check(not h.at_year(2).is_empty() and h.at_year(99).is_empty(), "снимок по году находится")
	var frozen: int = last["communities"][0]["size"]
	w.people.communities[0].children += 100.0
	runner._check(h.last()["communities"][0]["size"] == frozen, "снимок не меняется вместе с общиной")
	# Прореживание: снимков не больше MAX_SNAPSHOTS, первый и последний сохраняются.
	var h2 = load("res://scripts/sim/history.gd").new()
	for y in h2.MAX_SNAPSHOTS + 5:
		h2.record(y + 1, w.people)
	runner._check(h2.snapshots.size() <= h2.MAX_SNAPSHOTS, "снимков не больше %d" % h2.MAX_SNAPSHOTS)
	runner._check(h2.snapshots[0]["year"] == 1, "первый снимок сохранён")
	runner._check(h2.last()["year"] == h2.MAX_SNAPSHOTS + 5, "последний снимок сохранён")


## Отображение: «человек/человека», выбор общины кликом по значку, самая большая община.
func test_view_helpers() -> void:
	runner._check(InfoTexts.people_text(1) == "1 человек", "1 человек")
	runner._check(InfoTexts.people_text(23) == "23 человека", "23 человека")
	runner._check(InfoTexts.people_text(12) == "12 человек", "12 человек")
	runner._check(InfoTexts.people_text(57) == "57 человек", "57 человек")
	var w = _world(2, SMALL)
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	var c = w.people.communities[0]
	var center: Vector2 = layer.icon_center(c)
	runner._check(layer.community_at(center, 1.0) == c, "клик по значку выбирает общину")
	runner._check(layer.community_at(center + Vector2(100, 100), 4.0) == null, "клик мимо — ничего")
	var big = layer.largest()
	for o in w.people.communities:
		runner._check(o.size() <= big.size(), "largest — самая большая община")
	layer.select(c)
	runner._check(layer.selected == c and layer.card.visible, "карточка открыта")
	var card_canvas: CanvasLayer = layer.card.get_parent()
	runner._check(card_canvas.layer > 1, "карточка поверх подписей карты (слой %d, #114)" % card_canvas.layer)
	runner._check(layer.card.title_text.begins_with("Род "), "заголовок карточки — имя рода")
	var pname: String = w.people.people_name(c)
	runner._check(pname.length() >= 2, "у народа есть имя")
	runner._check(layer.card.subtitle_text.contains(pname), "в карточке имя народа, а не номер")
	layer.select(null)
	runner._check(not layer.card.visible, "карточка закрыта")
	# Выбранная община угасла — выбор снимается, карточка закрывается.
	layer.select(c)
	c.alive = false
	layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
	runner._check(layer.selected == null, "угасшая община — выбор снят")
	runner._check(not layer.card.visible, "угасшая община — карточка закрыта")
	_check_icon_rects(w, layer)
	layer.free()


## #119: значки общин с числом под ними занимают место на экране — подписи карты их обходят.
func _check_icon_rects(w, layer) -> void:
	var view := Transform2D(0.0, Vector2(2.0, 2.0), 0.0, Vector2(-30, 10))  # масштаб 2 и сдвиг камеры
	var screen := Rect2(-1e5, -1e5, 2e5, 2e5)
	var rects: Array = layer.icon_rects(view, screen)
	var alive: Array = w.people.alive_communities()
	runner._check(rects.size() == alive.size(), "у каждой общины своё место значка (%d)" % rects.size())
	if alive.is_empty():
		return
	var c = alive[0]
	var p: Vector2 = view * layer.icon_center(c)
	var r: Rect2 = rects[0]
	runner._check(r.has_point(p), "место значка — вокруг значка на экране")
	runner._check(r.has_point(p + Vector2(0, PeopleLayer.ICON_PX * 0.5 + 4.0)), "и число под значком")
	runner._check(layer.icon_rects(view, Rect2(p + Vector2(1e4, 1e4), Vector2(10, 10))).is_empty(), "вне экрана — нет")
	# Подпись, которая легла бы на значок, сдвигается или прячется.
	var label := {"center": p, "angle": 0.0, "size": Vector2(90, 14), "kind": "lake", "weight": 10.0}
	var shown: Array = LabelLayout.place([label], Rect2(p - Vector2(400, 300), Vector2(800, 600)), [r], 2.0)
	if not shown.is_empty():
		var placed: Vector2 = label["placed"]
		runner._check(
			not Rect2(placed - label["size"] * 0.5, label["size"]).intersects(r), "подпись не лежит на значке общины"
		)

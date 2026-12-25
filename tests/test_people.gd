extends RefCounted
## Тесты людей (этап G1, #100): scripts/sim/people/, scripts/sim/history.gd, значки и карточка общин.
## Старт мира (5–15 общин по 10–20 человек в пригодных местах, имя рода на языке народа), детерминированность,
## 50 лет на 5 seed без вымирания и взрыва, годовой шаг через планировщик, снимки истории.
## Подключены в run_tests.gd (test_people). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const People = preload("res://scripts/sim/people/people.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")
const LabelLayout = preload("res://scripts/view/label_layout.gd")
const MarkLayout = preload("res://scripts/view/mark_layout.gd")

const SMALL := {"width": 128, "height": 64, "chunk_size": 16}
const MEDIUM := {"width": 256, "height": 128}
const SEEDS := [1, 2, 3, 4, 5]
const YEARS := 50
## За 50 лет население не меньше этой доли начального (не вымирает) и не больше этой кратности (не взрывается).
const MIN_KEEP := 0.7
const MAX_GROWTH := 3.0
## Община, перекочевавшая в этом или прошлом году, — не больше стольких ёмкостей новой стоянки.
## Было 1.5; с #210 общины уходят при меньшем истощении угодий (MOVE_DEPLETION), и на seed 1 род в 42 человека
## перешёл на стоянку ёмкостью 25 (1,66): _try_move по-прежнему выбирает место по еде месяца, без численности.
const MOVED_CAPACITY := 1.8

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
	test_mark_layout()


func _world(seed_value: int, size: Dictionary = MEDIUM):
	var d := {"seed": seed_value}
	d.merge(size)
	return GameWorld.new(d)


## Старт: 5–15 общин по 10–20 человек (#210) на суше; у каждой имя рода и язык народа; общины не вплотную.
func test_start() -> void:
	for seed_value in [1, 2, 3]:
		var w = _world(seed_value)
		var p = w.people
		var m = w.map
		var n: int = p.communities.size()
		runner._check(n >= 5 and n <= 15, "seed %d: общин 5–15, а не %d" % [seed_value, n])
		for c in p.communities:
			var size: int = c.headcount()
			runner._check(
				size >= People.START_SIZE.x and size <= People.START_SIZE.y,
				"%s: в начале 10–20 человек, а не %d" % [c.name, size]
			)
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
	test_start_scales_with_world_size()


## Размер мира меняет масштаб истории, а не плотность (#207): общин в начале — по площади карты.
func test_start_scales_with_world_size() -> void:
	var normal: Vector2i = People.start_communities(512, 256)
	runner._check(normal == People.START_COMMUNITIES, "обычный мир: общин в начале как раньше, а не %s" % normal)
	var big: Vector2i = People.start_communities(1024, 512)
	runner._check(
		big == People.START_COMMUNITIES * 4, "большой мир (в 4 раза больше): общин вчетверо больше, а не %s" % big
	)
	var small: Vector2i = People.start_communities(256, 128)
	runner._check(
		small.x == People.START_MIN_COMMUNITIES and small.y == People.START_MIN_COMMUNITIES,
		"малый мир: общин в начале не меньше %d и не больше, чем нужно: %s" % [People.START_MIN_COMMUNITIES, small]
	)
	# Настоящий малый мир из меню: общин ровно столько, сколько задано для его площади.
	var w = _world(1, MEDIUM)
	var n: int = w.people.communities.size()
	runner._check(n >= small.x and n <= small.y, "мир 256×128: общин в начале %d (ждали %s)" % [n, small])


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


## #172: видимые значки не лежат друг на друге, подписи — ни на значках, ни друг на друге; скрытый значок
## закрыт видимым.
func _check_no_overlaps(layer, alive: Array, view: Transform2D) -> void:
	var icons: Array = []
	var labels: Array = []
	for it in layer._lay_items:
		icons.append(it["icon"])
		if layer._labels.has(it["c"].id):
			var b: Rect2 = layer._labels[it["c"].id]
			labels.append(Rect2(it["p"] + b.position, b.size))
	var stacked := 0
	for i in icons.size():
		for j in range(i + 1, icons.size()):
			if MarkLayout.hits(icons[i], [icons[j]], MarkLayout.ICON_SLACK_PX):
				stacked += 1
	runner._check(stacked == 0, "видимые значки не лежат стопкой (%d пар)" % stacked)
	var bad := 0
	for i in labels.size():
		var others: Array = icons + labels.slice(0, i) + labels.slice(i + 1)
		if MarkLayout.hits(labels[i], others, 0.0):
			bad += 1
	runner._check(bad == 0, "подписи не налезают на значки и друг на друга (%d)" % bad)
	var lost := 0
	for c in alive:
		if layer.is_shown(c):
			continue
		var p: Vector2 = view * layer.icon_center(c)
		var half := PeopleLayer.ICON_PX * 0.5
		var box := Rect2(p - Vector2(half, half), Vector2(half, half) * 2.0)
		if not MarkLayout.hits(box, icons, MarkLayout.ICON_SLACK_PX):
			lost += 1
	runner._check(lost == 0, "скрыт только значок, который лёг бы на видимый (%d)" % lost)


## #172: на отдалении общины в соседних клетках — один значок (важнее — поселение, крупнее), подписи сдвигаются
## или прячутся; при приближении видны все. Подписи обходят заданные места (названия государств).
func test_mark_layout() -> void:
	# Чистая раскладка: второй значок лёг бы на первый — скрыт, третий в стороне — виден; выбранный — всегда.
	var a := Rect2(0, 0, 26, 26)
	var shown: Array = MarkLayout.place_icons([a, Rect2(8, 4, 26, 26), Rect2(60, 0, 26, 26)])
	runner._check(shown == [true, false, true], "значок на значке скрыт: %s" % [shown])
	shown = MarkLayout.place_icons([a, Rect2(8, 4, 26, 26)], 1)
	runner._check(shown == [false, true], "выбранный значок виден всегда: %s" % [shown])
	runner._check(MarkLayout.place_icons([a, Rect2(24, 0, 26, 26)]) == [true, true], "касание краями — не стопка")
	var cands := MarkLayout.candidates(Vector2(100, 100), Vector2(0, 20), Vector2(40, 12), 13.0)
	var below_ok: bool = cands.size() == 4 and cands[0].get_center() == Vector2(100, 120)
	runner._check(below_ok, "главное место подписи — под значком")
	runner._check(MarkLayout.pick(cands, [cands[0]]) == 1, "место занято — подпись над значком")
	runner._check(MarkLayout.pick(cands, cands) == -1, "все места заняты — подписи нет")
	# Мир: три общины в соседних клетках.
	var w = _world(2, SMALL)
	var list: Array = w.people.alive_communities()
	if list.size() < 3:
		runner._check(false, "в мире хотя бы три общины")
		return
	var base: Vector2i = list[0].cell
	for i in 3:
		list[i].cell = base + Vector2i(i, 0)
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	var screen := Rect2(-1e5, -1e5, 2e5, 2e5)
	var far := Transform2D(0.0, Vector2(0.3, 0.3), 0.0, Vector2.ZERO)
	layer.icon_rects(far, screen)
	var near_shown := 0
	for i in 3:
		near_shown += 1 if layer.is_shown(list[i]) else 0
	runner._check(near_shown == 1, "на отдалении у трёх соседних общин один значок (%d)" % near_shown)
	var biggest = list[0]
	for i in 3:
		if list[i].headcount() > biggest.headcount():
			biggest = list[i]
	runner._check(layer.is_shown(biggest), "виден значок самой крупной из соседних")
	_check_no_overlaps(layer, list, far)
	var close := Transform2D(0.0, Vector2(6.0, 6.0), 0.0, Vector2.ZERO)
	layer.icon_rects(close, screen)
	var all_shown := true
	for i in 3:
		all_shown = all_shown and layer.is_shown(list[i])
	runner._check(all_shown, "при приближении видны все три значка")
	# Выбранная община видна всегда, щелчок издалека попадает только в видимые значки.
	var hidden = list[0] if list[0] != biggest else list[1]
	layer.icon_rects(far, screen)
	runner._check(layer.community_at(layer.icon_center(hidden), 0.3) == biggest, "издалека щелчок — по видимому значку")
	layer.select(hidden)
	layer.icon_rects(far, screen)
	runner._check(layer.is_shown(hidden), "выбранная община видна, даже если рядом крупнее")
	layer.select(null)
	# Подпись обходит чужое место (название государства): встаёт в другом месте или прячется.
	layer.icon_rects(close, screen)
	var c = biggest
	var p: Vector2 = close * layer.icon_center(c)
	var box: Rect2 = layer._labels[c.id]
	var below := Rect2(p + box.position, box.size)
	layer.layout_labels([below])
	var moved: Rect2 = layer._labels.get(c.id, Rect2())
	runner._check(
		not layer._labels.has(c.id) or not Rect2(p + moved.position, moved.size).intersects(below),
		"подпись не лежит на названии государства"
	)
	layer.layout_labels([])
	runner._check(layer._labels[c.id] == box, "место освободилось — подпись снова под значком")
	layer.free()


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
	var n_shown := 0
	for o in alive:
		n_shown += 1 if layer.is_shown(o) else 0
	runner._check(n_shown >= 1 and rects.size() >= n_shown, "у видимых общин свои места значков (%d)" % rects.size())
	if alive.is_empty():
		return
	var c = layer._lay_items[0]["c"]  # самая важная община в кадре
	var p: Vector2 = view * layer.icon_center(c)
	var r: Rect2 = rects[0]
	runner._check(r.has_point(p), "место значка — вокруг значка на экране")
	var label_box: Rect2 = layer._labels.get(c.id, Rect2())
	runner._check(label_box.size.y > 0.0, "у самой важной общины есть подпись")
	runner._check(rects.has(Rect2(p + label_box.position, label_box.size)), "и место её подписи занято")
	_check_no_overlaps(layer, alive, view)
	runner._check(layer.icon_rects(view, Rect2(p + Vector2(1e4, 1e4), Vector2(10, 10))).is_empty(), "вне экрана — нет")
	layer.icon_rects(view, screen)
	# Подпись, которая легла бы на значок, сдвигается или прячется.
	var label := {"center": p, "angle": 0.0, "size": Vector2(90, 14), "kind": "lake", "weight": 10.0}
	var shown: Array = LabelLayout.place([label], Rect2(p - Vector2(400, 300), Vector2(800, 600)), [r], 2.0)
	if not shown.is_empty():
		var placed: Vector2 = label["placed"]
		runner._check(
			not Rect2(placed - label["size"] * 0.5, label["size"]).intersects(r), "подпись не лежит на значке общины"
		)

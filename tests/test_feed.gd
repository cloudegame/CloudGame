extends RefCounted
## Тесты ленты событий и списков мира (#190): событие «первым в мире вступил в эпоху», отбор важных событий
## летописи (scripts/view/event_feed.gd), списки государств, поселений и народов (scripts/view/world_lists.gd),
## панель ленты, окно списков, перелёт камеры, флажок «Пауза на событиях» в настройках.
## Подключены в run_tests.gd (test_feed). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const EventFeed = preload("res://scripts/view/event_feed.gd")
const WorldLists = preload("res://scripts/view/world_lists.gd")
const EventFeedPanel = preload("res://scripts/view/ui/event_feed_panel.gd")
const WorldListsWindow = preload("res://scripts/view/ui/world_lists_window.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const Settings = preload("res://scripts/view/settings.gd")

const WORLD := {"seed": 3, "width": 256, "height": 128}
const YEARS := 150  # лет истории: появляются поселения, государства и новые эпохи
const TEST_CFG := "user://test_feed_settings.cfg"

var runner
var world


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	world = GameWorld.new(WORLD)
	world.step_days(Calendar.DAYS_PER_YEAR * YEARS)
	test_era_first()
	test_feed_selects_important()
	test_lists()
	test_feed_panel()
	test_lists_window()
	test_camera_fly()
	test_pause_setting()


## «Первым в мире вступил в эпоху»: эпохи объявляются по порядку, каждая позже прошлой; самая поздняя эпоха
## родов мира объявлена, эпоха начала мира — нет. Мир из старого сохранения (eras_reached пуст) не объявляет
## эпоху, в которой уже есть другие рода.
func test_era_first() -> void:
	var p = world.people
	var events: Array = world.chronicle.of_kind(Chronicle.ERA_FIRST)
	var announced := {}
	var last_rank := -1
	for e in events:
		var rank := WorldLists.era_rank(e["era"])
		runner._check(rank > last_rank, "эпоха «%s» позже прошлой объявленной" % e["era_title"])
		last_rank = rank
		announced[e["era"]] = e["year"]
		runner._check(e["era_title"] != "" and Chronicle.what(e).contains(e["era_title"]), "в строке — название эпохи")
	var start_era: String = Tech.era_of(Tech.start_techs())["id"]
	var top := 0
	for c in p.communities:
		top = maxi(top, WorldLists.era_rank(c.era))
	runner._check(top > WorldLists.era_rank(start_era), "за %d лет хоть один род вступил в новую эпоху" % YEARS)
	runner._check(last_rank == top, "самая поздняя эпоха мира объявлена")
	runner._check(not announced.has(start_era), "эпоха начала мира не объявляется")
	# Старое сохранение: известных эпох нет — эпоха, в которой уже есть другие рода, не новость.
	var a = p.alive_communities()[0]
	var b = p.alive_communities()[1] if p.alive_communities().size() > 1 else null
	if b != null:
		var count_before: int = world.chronicle.count()
		var saved: Dictionary = p.eras_reached.duplicate()
		p.eras_reached.clear()
		var era_was: String = a.era
		a.era = b.era
		p._note_era(a, start_era if b.era != start_era else "")
		a.era = era_was
		runner._check(world.chronicle.count() == count_before, "старое сохранение: эпоха других родов — не новость")
		p.eras_reached = saved


## Лента: при открытии — последние важные события (новые первыми, не больше FEED_MAX); новые события — через
## poll; засуха одного рода и технология — не важные; пауза — на государствах и эпохах, но не на засухе.
func test_feed_selects_important() -> void:
	var feed := EventFeed.new()
	feed.reset(world)
	runner._check(not feed.items.is_empty(), "за %d лет есть важные события" % YEARS)
	runner._check(feed.items.size() <= EventFeed.FEED_MAX, "в ленте не больше FEED_MAX")
	var ordered := true
	for k in range(1, feed.items.size()):
		ordered = ordered and feed.items[k - 1]["year"] >= feed.items[k]["year"]
		runner._check(EventFeed.is_important(feed.items[k]), "в ленте только важное")
	runner._check(ordered, "новые события сверху")
	runner._check(feed.poll(world).is_empty(), "без новых событий poll пуст")
	var ch = world.chronicle
	var cs: Array = world.people.alive_communities()
	var c = cs[0]
	var y: int = world.calendar.year()
	ch.add(y, Chronicle.TECH, c, {"tech": "x"})
	ch.add_group(y, Chronicle.DROUGHT, [c])
	runner._check(feed.poll(world).is_empty(), "технология и засуха одного рода — не в ленте")
	var founded: Dictionary = ch.add(y, Chronicle.STATE_FOUNDED, c, {"state": 999, "state_name": "Проба"})
	var fresh: Array = feed.poll(world)
	runner._check(fresh.size() == 1 and fresh[0] == founded, "новое государство — в ленте")
	runner._check(feed.items[0] == founded, "и сверху")
	runner._check(EventFeed.pause_event(fresh) == founded, "на основании государства — пауза")
	runner._check(EventFeed.cell_of(founded) == c.cell, "место события — стоянка рода")
	if cs.size() > 1:
		var dry: Dictionary = ch.add_group(y, Chronicle.DROUGHT, [cs[0], cs[1]])
		var f2: Array = feed.poll(world)
		runner._check(f2.size() == 1 and f2[0] == dry, "засуха нескольких родов — в ленте")
		runner._check(EventFeed.pause_event(f2).is_empty(), "на засухе паузы нет")
	for k in EventFeed.FEED_MAX + 5:
		ch.add(y, Chronicle.RULER_CHANGED, c, {"state": 999, "state_name": "Проба"})
	runner._check(feed.poll(world).size() == EventFeed.FEED_MAX + 5, "poll отдаёт все новые события")
	runner._check(feed.items.size() == EventFeed.FEED_MAX, "лента держит последние FEED_MAX")


## Списки: все живые государства, поселения и народы; сортировка; поиск без учёта регистра; место — на карте.
func test_lists() -> void:
	var st: Array = WorldLists.rows(world, WorldLists.STATES, WorldLists.SORT_POP)
	runner._check(st.size() == world.states.alive_states().size(), "государства — все живые (%d)" % st.size())
	var sl: Array = WorldLists.rows(world, WorldLists.SETTLEMENTS, WorldLists.SORT_POP)
	runner._check(sl.size() == world.people.alive_settlements().size(), "поселения — все живые (%d)" % sl.size())
	runner._check(not sl.is_empty(), "за %d лет есть поселения" % YEARS)
	var pl: Array = WorldLists.rows(world, WorldLists.PEOPLES, WorldLists.SORT_POP)
	var alive_peoples := {}
	for c in world.people.alive_communities():
		alive_peoples[c.people_id] = true
	runner._check(pl.size() == alive_peoples.size(), "народы — с живыми родами (%d)" % pl.size())
	var pop_sum := 0
	for r in pl:
		pop_sum += r["pop"]
	runner._check(absi(pop_sum - int(round(world.people.total()))) <= pl.size(), "люди народов — все люди мира")
	for tab in [WorldLists.STATES, WorldLists.SETTLEMENTS, WorldLists.PEOPLES]:
		var by_pop: Array = WorldLists.rows(world, tab, WorldLists.SORT_POP)
		for k in range(1, by_pop.size()):
			runner._check(by_pop[k - 1]["pop"] >= by_pop[k]["pop"], "по населению — большие первыми")
		var by_age: Array = WorldLists.rows(world, tab, WorldLists.SORT_AGE)
		for k in range(1, by_age.size()):
			runner._check(by_age[k - 1]["age"] >= by_age[k]["age"], "по возрасту — старые первыми")
		var by_era: Array = WorldLists.rows(world, tab, WorldLists.SORT_ERA)
		for k in range(1, by_era.size()):
			runner._check(by_era[k - 1]["era"] >= by_era[k]["era"], "по эпохе — поздние первыми")
		var by_name: Array = WorldLists.rows(world, tab, WorldLists.SORT_NAME)
		for k in range(1, by_name.size()):
			runner._check(
				(by_name[k - 1]["name"] as String).naturalnocasecmp_to(by_name[k]["name"]) <= 0, "по названию — алфавит"
			)
		for r in by_pop:
			runner._check(world.map.in_bounds(r["cell"].x, r["cell"].y), "место строки на карте: %s" % r["name"])
			runner._check(r["age"] >= 0 and r["era_title"] != "", "возраст и эпоха есть: %s" % r["name"])
		if by_pop.is_empty():
			continue
		var name: String = by_pop[0]["name"]
		var q := name.substr(1, 3).to_upper()
		var found: Array = WorldLists.rows(world, tab, WorldLists.SORT_POP, " " + q + " ")
		runner._check(found.has(by_pop[0]), "поиск «%s» находит %s" % [q, name])
		for r in found:
			runner._check((r["name"] as String).to_lower().contains(q.to_lower()), "найдено только с «%s»" % q)
		runner._check(WorldLists.rows(world, tab, WorldLists.SORT_POP, "щщщщ").is_empty(), "нет совпадений — пусто")


## Панель ленты: строка на событие (не больше ROWS_SHOWN), пусто — подсказка; клик по строке — сигнал с событием;
## свёрнутая лента — только шапка.
func test_feed_panel() -> void:
	var feed := EventFeed.new()
	feed.reset(world)
	var panel := EventFeedPanel.new()
	panel.set_events([])
	runner._check(panel.row_count == 0 and panel.rows.get_child_count() == 1, "пустая лента — подсказка")
	panel.set_events(feed.items)
	runner._check(panel.row_count == mini(feed.items.size(), EventFeedPanel.ROWS_SHOWN), "строка на событие")
	var got: Array = []
	panel.event_pressed.connect(func(e): got.append(e))
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	panel.rows.get_child(0).gui_input.emit(click)
	runner._check(got.size() == 1 and got[0] == feed.items[0], "клик по строке — её событие")
	panel.set_collapsed(true)
	runner._check(not panel.scroll.visible and not panel.pause_check.visible, "свёрнута — только шапка")
	panel.set_collapsed(false)
	runner._check(panel.pause_check.visible, "развёрнута — флажок паузы виден")
	panel.set_auto_collapsed(true)
	runner._check(not panel.scroll.visible and panel.is_folded(), "карта свернула ленту на время")
	runner._check(not panel.collapsed, "выбор игрока не изменился")
	panel.set_auto_collapsed(false)
	runner._check(panel.pause_check.visible, "карточка закрыта — лента снова развёрнута")
	panel.free()


## Окно списков: строки вкладки, поиск без совпадений — «Ничего не нашлось», клик — сигнал со строкой.
func test_lists_window() -> void:
	var win := WorldListsWindow.new()
	win.show_world(world)
	var want: int = mini(world.states.alive_states().size(), WorldListsWindow.ROWS_SHOWN)
	runner._check(win.row_buttons.size() == want, "вкладка государств: %d строк" % want)
	win.set_tab(WorldLists.SETTLEMENTS)
	var n: int = mini(world.people.alive_settlements().size(), WorldListsWindow.ROWS_SHOWN)
	runner._check(win.row_buttons.size() == n, "вкладка поселений: %d строк" % n)
	var got: Array = []
	win.row_pressed.connect(func(r): got.append(r))
	if n > 0:
		win.row_buttons[0].pressed.emit()
		runner._check(got.size() == 1 and got[0] == win.shown_rows[0], "клик — своя строка")
		runner._check(got[0]["ref"] == world.people.community_by_id(got[0]["ref"].id), "строка поселения — его род")
	win.set_sort(WorldLists.SORT_NAME)
	runner._check(win.sort_buttons[WorldLists.SORT_NAME].button_pressed, "кнопка сортировки нажата")
	win.set_query("щщщщ")
	runner._check(win.row_buttons.is_empty() and win.status_label.text == WorldListsWindow.NOT_FOUND, "не нашлось")
	win.free()


## Перелёт камеры: долетает до точки и масштаба; колесо мыши перелёт прерывает.
func test_camera_fly() -> void:
	var cam := CameraController.new()
	cam.world_rect = Rect2(0, 0, 4000, 2000)
	cam.zoom_min = 0.2
	cam.zoom_max = 8.0
	cam.position = Vector2(100, 100)
	cam.zoom = Vector2(0.5, 0.5)
	cam.fly_to(Vector2(3000, 1500), 2.0)
	var steps := 0
	while not cam.fly_step(1.0 / 60.0) and steps < 600:
		steps += 1
	runner._check(steps < 600, "перелёт закончился за %d кадров" % steps)
	runner._check(cam.position == Vector2(3000, 1500) and cam.zoom.x == 2.0, "камера на месте и в масштабе")
	cam.fly_to(Vector2(-500, 9000))
	runner._check(cam.fly_target == Vector2(0, 2000) and cam.fly_zoom == 2.0, "цель — в пределах мира, масштаб прежний")
	cam.fly_step(1.0 / 60.0)
	runner._check(cam.fly_target != null, "перелёт идёт")
	cam.free()


## «Пауза на событиях» записывается в настройки и читается.
func test_pause_setting() -> void:
	var s := Settings.new()
	runner._check(not s.pause_on_events, "по умолчанию пауза на событиях выключена")
	s.pause_on_events = true
	s.save_to(TEST_CFG)
	var t := Settings.new()
	t.load_from(TEST_CFG)
	runner._check(t.pause_on_events, "пауза на событиях прочитана")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))

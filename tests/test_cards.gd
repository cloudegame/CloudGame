extends RefCounted
## Тесты этапа I1 (#150): карточки государства, поселения и рода (scripts/view/ui/info_card.gd, card_kit.gd),
## летопись государства (Chronicle.of_state), клик по землям государства, легенда карты (map_legend.gd).
## Подключены в run_tests.gd (test_cards). Без окна.

const StatesTests = preload("res://tests/test_states.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")
const InfoCard = preload("res://scripts/view/ui/info_card.gd")
const CardKit = preload("res://scripts/view/ui/card_kit.gd")
const MapLegend = preload("res://scripts/view/ui/map_legend.gd")
const WorldHud = preload("res://scripts/view/ui/world_hud.gd")

const FAR := Vector2(-1.0e6, -1.0e6)  # точка мира, где нет ни одной общины

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_state_chronicle()
	test_icons_exist()
	test_texts()
	test_row_edges()
	var w = StatesTests.new(runner)._world_with_state()
	runner._check(w != null, "есть мир с государством для проверки карточек")
	if w != null:
		test_state_card(w)
		test_settlement_card(w)
		test_card_links_and_click(w)
		test_card_refresh(w)
	test_legend()


## Летопись государства: события с полем state или other_state — в его списке, не больше STATE_EVENTS.
func test_state_chronicle() -> void:
	var ch := Chronicle.new()
	var com = _Com.new()
	ch.add(1, Chronicle.STATE_FOUNDED, com, {"state": 7, "state_name": "Мока"})
	ch.add(2, Chronicle.TECH, com, {"tech": "fire"})
	ch.add(3, Chronicle.STATE_MERGED, com, {"state": 7, "state_name": "Мока", "other_state": 9})
	runner._check(ch.of_state(7).size() == 2, "у государства 7 — основание и слияние")
	runner._check(ch.of_state(9).size() == 1, "вошедшее государство видит слияние в своей летописи")
	runner._check(ch.of_state(1).is_empty(), "у чужого государства событий нет")
	for k in Chronicle.STATE_EVENTS + 5:
		ch.add(10 + k, Chronicle.RULER_CHANGED, com, {"state": 7, "state_name": "Мока"})
	runner._check(ch.of_state(7).size() == Chronicle.STATE_EVENTS, "летопись государства не длиннее STATE_EVENTS")
	runner._check(ch.of_state(7).back()["year"] == 10 + Chronicle.STATE_EVENTS + 4, "последнее событие — свежее")
	var total := ch.state_count(7)
	runner._check(total == Chronicle.STATE_EVENTS + 7, "счётчик событий государства растёт и за пределом: %d" % total)
	var n_com := 3 + Chronicle.STATE_EVENTS + 5
	runner._check(ch.community_count(com.id) == n_com, "счётчик событий общины: %d" % ch.community_count(com.id))
	# Два разных события с одинаковыми полями — оба в летописи (дубль отсекается только для одного и того же).
	ch.add(100, Chronicle.STATE_RISE, com, {"state": 7, "state_name": "Мока"})
	ch.add(100, Chronicle.STATE_RISE, com, {"state": 7, "state_name": "Мока"})
	runner._check(ch.state_count(7) == total + 2, "одинаковые по содержимому события — оба записаны")
	var same = ch.add(101, Chronicle.STATE_MERGED, com, {"state": 7, "other_state": 7})
	runner._check(ch.state_count(7) == total + 3 and ch.of_state(7).back() == same, "одно событие — один раз")


## Община-заглушка для летописи (id, name, cell).
class _Com:
	var id := 5
	var name := "род Ведомир"
	var cell := Vector2i(3, 4)


## Иконки карточек есть для всех эпох, технологий и видов событий летописи.
func test_icons_exist() -> void:
	for e in Tech.eras():
		var p := CardKit.ICON_DIR % Array(CardKit.era_icon_path(e["id"]).split("/"))
		runner._check(ResourceLoader.exists(p), "иконка эпохи %s: %s" % [e["id"], p])
	for t in Tech.techs():
		var p := CardKit.ICON_DIR % Array(CardKit.tech_icon_path(t["id"]).split("/"))
		runner._check(ResourceLoader.exists(p), "иконка технологии %s: %s" % [t["id"], p])
	for kind in CardKit.EVENT_ICONS:
		var p := CardKit.ICON_DIR % Array(CardKit.event_icon_path({"kind": kind}).split("/"))
		runner._check(ResourceLoader.exists(p), "иконка события %s: %s" % [kind, p])
	var era := CardKit.event_icon_path({"kind": Chronicle.STATE_ERA, "era": "farmers"})
	runner._check(era == "era/first_farmers", "событие эпохи — медальон эпохи: %s" % era)
	runner._check(CardKit.capitalized("род Ведомир угас") == "Род Ведомир угас", "первая буква заглавная")


## Тексты: доли (самые большие, по убыванию, без нулей), «поселения и стоянки».
func test_texts() -> void:
	var items: Array = []
	for k in 5:
		var it := {"name": "культура %d" % k, "spirit_name": "дух %d" % k}
		items.append(it)
	var list := InfoCard.share_list({0: 0.1, 1: 0.5, 2: 0.0, 3: 0.3, 4: 0.1}, items, false)
	runner._check(list.size() == InfoCard.SHARES_SHOWN, "в полосе долей — %d самых больших" % InfoCard.SHARES_SHOWN)
	runner._check(list[0][0] == "1" and list[1][0] == "3", "доли по убыванию, «культура» срезана: %s" % [list])
	var faiths := InfoCard.share_list({4: 1.0}, items, true)
	runner._check(faiths[0][0] == "Дух 4", "вера — по имени духа: %s" % [faiths])
	runner._check(InfoCard.settlements_text(2, 3) == "2 поселения и 3 стоянки", InfoCard.settlements_text(2, 3))
	runner._check(InfoCard.settlements_text(1, 0) == "1 поселение", InfoCard.settlements_text(1, 0))
	runner._check(InfoCard.settlements_text(0, 0) == "нет", "нет ни поселений, ни стоянок")
	runner._check(InfoCard.years_text(24) == "24 года" and InfoCard.years_text(45) == "45 лет", "годы правителя")
	var st := {"dynasty_name": "Квица", "dynasty_clan": "род Ципатль", "dynasty_since": 181, "dynasty_female": true}
	var dyn := InfoCard.dynasty_text(st)
	runner._check(dyn == "род Ципатль с 181 года, основательница — Квица", "династия по роду, как в летописи: " + dyn)
	runner._check(InfoCard.ruler_number_text(2, true) == "2-я правительница государства", "номер правительницы")
	runner._check(InfoCard.ruler_number_text(3, false) == "3-й правитель государства", "номер правителя")


## Видимая часть сведений кончается на границе строки: края строк вложенных рядов, края узлов.
func test_row_edges() -> void:
	var root := Control.new()
	var a := Control.new()
	a.position = Vector2(0, 0)
	a.size = Vector2(100, 20)
	root.add_child(a)
	var box := VBoxContainer.new()
	box.position = Vector2(0, 24)
	box.size = Vector2(100, 40)
	root.add_child(box)
	var b := Control.new()
	b.position = Vector2(0, 0)
	b.size = Vector2(100, 18)
	box.add_child(b)
	var c := Control.new()
	c.position = Vector2(0, 22)
	c.size = Vector2(100, 18)
	box.add_child(c)
	var hidden := Control.new()
	hidden.visible = false
	hidden.position = Vector2(0, 70)
	hidden.size = Vector2(100, 10)
	root.add_child(hidden)
	var edges := InfoCard._row_bottoms(root)
	runner._check(edges == [20.0, 42.0, 64.0], "края строк: %s" % [edges])
	root.free()


## Карточка государства: название, столица, правитель, население, эпоха, технологии, летопись государства.
func test_state_card(w) -> void:
	var s = _biggest(w)
	var card := InfoCard.new()
	card.show_state(w, s)
	runner._check(card.visible and card.title_text == s.name, "заголовок — название государства")
	runner._check(card.subtitle_text.contains(str(s.founded_year)), "в подзаголовке год основания")
	var cap = w.people.community_by_id(s.capital_id)
	var cap_name: String = cap.settlement.name if cap.settlement != null else cap.name
	runner._check(card.facts.get("Столица", "").contains(cap_name), "столица: %s" % card.facts.get("Столица"))
	var key := "Правительница" if s.ruler.get("female", false) else "Правитель"
	runner._check(card.facts.get(key, "").begins_with(s.ruler["name"]), "правитель: %s" % card.facts.get(key))
	runner._check(card.facts.has("Династия") and card.facts.has("Население"), "династия и население")
	runner._check(not s.dynasty_clan.is_empty(), "у династии есть род")
	var dyn: String = card.facts.get("Династия", "")
	runner._check(dyn.begins_with(s.dynasty_clan) and dyn.contains(s.dynasty_name), "род и основатель: " + dyn)
	runner._check(not dyn.contains("правителей"), "число правителей — не в строке династии")
	# Летопись о новой династии называет тот же род, что и карточка.
	for e in w.chronicle.of_state(s.id):
		if e["kind"] == Chronicle.RULER_CHANGED and not e.get("same_clan", true) and e["year"] == s.dynasty_since:
			runner._check(e.get("clan_name", "") == s.dynasty_clan, "летопись и карточка: одна династия")
	if s.rulers > 1:
		runner._check(card.facts.get(key, "").contains("%d-" % s.rulers), "номер правителя — в строке правителя")
	runner._check(card.facts.get("Эпоха", "") == s.era_title, "эпоха государства")
	runner._check(not s.techs.is_empty(), "у государства есть технологии")
	if not s.techs.is_empty():
		runner._check(card.techs_text.begins_with(Tech.title(s.techs[0])), "технологии: " + card.techs_text)
	var events: Array = w.chronicle.of_state(s.id)
	runner._check(not events.is_empty(), "у государства есть летопись")
	runner._check(card.chronicle_count == events.size(), "в карточке вся летопись государства")
	var found := false
	for e in events:
		found = found or e["kind"] in [Chronicle.STATE_FOUNDED, Chronicle.STATE_BROKE]
	runner._check(found, "в летописи государства — его основание")
	runner._check(card.custom_minimum_size.y <= InfoCard.SCREEN_FALLBACK.y - InfoCard.CARD_POS.y, "карточка в экране")
	card.free()


## Карточка поселения (осевший род государства) и рода на стоянке.
func test_settlement_card(w) -> void:
	var s = _biggest(w)
	var card := InfoCard.new()
	for id in s.members:
		var c = w.people.community_by_id(id)
		card.show_community(w, c)
		runner._check(card.facts.get("Государство", "").begins_with(s.name), "поселение знает своё государство")
		runner._check(
			card.facts.has("Эпоха") and card.facts.has("Занятия") and card.facts.has("Вера"), "эпоха, занятия, вера"
		)
		if c.settlement != null:
			runner._check(card.title_text == c.settlement.name, "заголовок — название поселения")
			runner._check(card.facts.has("Жителей") and card.facts.has("Поля"), "жители и поля поселения")
		else:
			runner._check(card.title_text.begins_with("Род "), "стоянка — карточка рода")
		runner._check(card.chronicle_count == w.chronicle.of_community(c.id).size(), "своя летопись")
	var free = null
	for c in w.people.alive_communities():
		if w.states.state_of(c) == null:
			free = c
			break
	if free != null:
		card.show_community(w, free)
		runner._check(card.facts.get("Государство", "") == "свободный род", "род вне государства — свободный")
	card.free()


## Ссылки карточек (государство ↔ поселение) и клик: по общине — её карточка, по землям — государства, мимо — закрыть.
func test_card_links_and_click(w) -> void:
	var s = _biggest(w)
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	var cap = w.people.community_by_id(s.capital_id)
	layer.select(cap)
	layer.card.state_requested.emit(s)
	runner._check(layer.selected == null and layer.selected_state == s, "ссылка на государство открыла его карточку")
	runner._check(layer.card.title_text == s.name, "карточка государства по ссылке")
	layer.card.community_requested.emit(cap)
	runner._check(layer.selected == cap and layer.selected_state == null, "ссылка на поселение открыла его карточку")
	layer.state_at = func(_pos): return s
	layer.click_at(FAR)
	runner._check(layer.selected_state == s and layer.card.visible, "клик по землям — карточка государства")
	layer.click_at(layer.icon_center(cap))
	runner._check(layer.selected == cap, "клик по значку — карточка поселения, а не государства")
	layer.state_at = func(_pos): return null
	layer.click_at(FAR)
	runner._check(not layer.card.visible and layer.selected == null, "клик мимо — карточка закрыта")
	layer.select_state(s)
	layer.card.closed.emit()
	runner._check(not layer.card.visible and layer.selected_state == null, "крестик закрывает карточку")
	runner._check(layer.card_rect() == Rect2(), "закрытая карточка не занимает места")
	layer.free()


## Карточка пересобирается, только когда изменились данные; исчезло государство — карточка закрывается.
func test_card_refresh(w) -> void:
	var s = _biggest(w)
	var layer = PeopleLayer.new()
	layer.setup(w, 8.0)
	layer.select_state(s)
	var body: Node = layer.card.get_child(0)
	layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
	runner._check(layer.card.get_child(0) == body, "без изменений карточка не пересобирается каждый кадр")
	# Событие чужой общины, не из этого государства, — карточка государства не пересобирается.
	var other = null
	for c in w.people.communities:
		if c.alive and not s.members.has(c.id):
			other = c
			break
	if other != null:
		w.chronicle.add(w.states.year, Chronicle.FAMINE, other, {"deaths": 1})
		layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
		runner._check(layer.card.get_child(0) == body, "событие чужой общины — карточка государства та же")
	# Событие своей летописи — пересобрана в тот же год.
	var cap = w.people.community_by_id(s.capital_id)
	w.chronicle.add(w.states.year, Chronicle.STATE_RISE, cap, {"state": s.id, "state_name": s.name})
	layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
	runner._check(layer.card.get_child(0) != body, "новое событие летописи государства — карточка пересобрана")
	body = layer.card.get_child(0)
	w.step_days(Calendar.DAYS_PER_YEAR)
	runner._check(s.alive, "самое большое государство живо через год (иначе проверка ниже ничего не значит)")
	layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
	if s.alive:
		runner._check(layer.card.get_child(0) != body, "прошёл год — карточка пересобрана")
		# Государство исчезло — карточка закрывается (флаг возвращаем: государство на деле живо).
		s.alive = false
		layer.update_view(Rect2(0, 0, 100, 100), 1.0, 0.0)
		runner._check(layer.selected_state == null and not layer.card.visible, "государство исчезло — карточка закрыта")
		s.alive = true
	layer.free()


## Легенда: природная и политическая, кнопка и место на экране.
func test_legend() -> void:
	var legend := MapLegend.new()
	runner._check(
		"поселение" in _texts(legend) and "засуха" in _texts(legend), "природная легенда: %s" % [_texts(legend)]
	)
	legend.set_political(true)
	var t := _texts(legend)
	runner._check("столица государства" in t and "ставка вождя" in t and "ничьи земли" in t, "политическая: %s" % [t])
	legend.free()
	var hud := WorldHud.new()
	runner._check(not hud.legend.visible, "легенда скрыта по умолчанию")
	var n: int = hud.reserved_rects().size()
	hud.show_legend(true)
	runner._check(hud.legend.visible and hud.legend_button.button_pressed, "кнопка «Легенда» показывает легенду")
	runner._check(hud.reserved_rects().size() == n + 1, "легенда занимает место (подписи карты её обходят)")
	hud.set_political(true)
	runner._check(hud.legend.political, "легенда следует за режимом карты")
	var mode := Rect2(hud.mode_panel.position, hud.mode_panel.size)
	runner._check(not mode.intersects(Rect2(hud.legend.position, hud.legend.size)), "легенда под переключателем")
	hud.show_legend(false)
	runner._check(not hud.legend.visible, "легенда скрыта")
	hud.free()


static func _texts(n: Node) -> Array:
	var out: Array = []
	for ch in n.find_children("*", "Label", true, false):
		out.append((ch as Label).text)
	return out


static func _biggest(w):
	var best = null
	for s in w.states.alive_states():
		if best == null or s.members.size() > best.members.size():
			best = s
	return best

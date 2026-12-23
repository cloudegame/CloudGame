extends PanelContainer
## Карточки наблюдателя (этап I1, #150) в стиле лаборатории интерфейса художника (ui_lab.gd):
## - карточка государства (клик по его землям на политической карте): герб, название, вид и год основания,
##   столица, правитель и династия, население, поселения, эпоха, доли культур и вер, указы, технологии,
##   поселения списком (ссылки) и летопись государства;
## - карточка поселения (клик по осевшей общине): название, государство (ссылка), жители, поля, еда, эпоха,
##   занятия и обмен, культура и вера, технологии, своя летопись;
## - карточка рода (клик по кочевой общине): то же для стоянки — численность, сытость, еда, кочевья.
## Только отображение: читает мир (world.people, world.states, world.chronicle). Карточка пересобирается,
## когда меняются данные (раз в месяц мира для общины, раз в год для государства, или в её летописи новое
## событие), а не каждый кадр.
## Высота карточки — до низа экрана: верх (сведения) прокручивается, если не влез, летопись занимает остаток.
## Видимая часть сведений кончается на границе строки (не режет строку посередине).

## Нажат крестик.
signal closed
## Нажата ссылка на государство (в карточке поселения).
signal state_requested(s)
## Нажата ссылка на поселение (в карточке государства).
signal community_requested(c)

const UI_THEME := preload("res://assets/ui/observer_theme.tres")
const CardKit = preload("res://scripts/view/ui/card_kit.gd")
const CoatOfArms = preload("res://scripts/view/ui/coat_of_arms.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const MapLab = preload("res://scripts/view/map_lab.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")
const State = preload("res://scripts/sim/people/state.gd")
const InfoTexts = preload("res://scripts/view/ui/info_texts.gd")

const CARD_POS := Vector2(16, 74)  # левый верхний угол на экране (ниже панели времени)
const CARD_WIDTH := 400.0
const BOTTOM_MARGIN := 12.0
const SCREEN_FALLBACK := Vector2(1280, 720)  # вне дерева (тесты)
const ARMS_SIZE := Vector2(52, 62)
const EMBLEM_PX := 44.0
const ARMS_SEED_SALT := 7919  # герб государства: seed мира × это + id государства
const SETTLEMENTS_SHOWN := 10  # в карточке государства — столько поселений ссылками, остальные — «и ещё N»
## Вид поселения по численности (размеры значков MapMarks): хутор, деревня, село, город.
const SETTLEMENT_KINDS := ["Хутор", "Деревня", "Село", "Город"]
## Цвета долей культур и вер (по id, по кругу) — спокойные, как полосы лаборатории интерфейса.
const SHARE_COLORS := [
	Color("a8322a"),
	Color("d9a948"),
	Color("2f5d8a"),
	Color("5d7f8f"),
	Color("6a8f3a"),
	Color("8e6bb0"),
	Color("c8703a"),
	Color("3c8a7a"),
]
const SHARES_SHOWN := 3  # в полосе долей — столько самых больших, остальные — «прочие»

var world
var community = null  # показанная община (Community) или null
var state = null  # показанное государство (State) или null
## Что сейчас в карточке (для тестов и проверок): заголовок, подзаголовок, ключ → значение строк,
## технологии строкой, число событий летописи.
var title_text := ""
var subtitle_text := ""
var facts := {}
var techs_text := ""
var chronicle_count := 0
var _key := ""  # что и на какую дату собрано: пересобрать, только если изменилось
var _body: VBoxContainer
var _upper: ScrollContainer  # сведения (прокрутка, если не влезли)
var _upper_box: VBoxContainer
var _chronicle_scroll: ScrollContainer
var _keep_upper_h := 0.0  # высота сведений до пересборки
var _keep_scroll := Vector2i.ZERO  # прокрутка сведений и летописи до пересборки (вернуть после раскладки)


func _init() -> void:
	theme = UI_THEME
	position = CARD_POS
	custom_minimum_size = Vector2(CARD_WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


## Показать карточку общины c (поселения, если она осела, иначе рода).
func show_community(w, c) -> void:
	world = w
	community = c
	state = null
	_key = ""
	visible = true
	refresh()


## Показать карточку государства s.
func show_state(w, s) -> void:
	world = w
	state = s
	community = null
	_key = ""
	visible = true
	refresh()


func hide_card() -> void:
	community = null
	state = null
	_key = ""
	visible = false


## Данные мира могли измениться: пересобрать карточку, если изменились (раз в месяц или год мира).
## Община угасла или государство исчезло — карточка закрывается (возвращает false).
func refresh() -> bool:
	if not visible:
		return false
	if community != null and not community.alive or state != null and not state.alive:
		hide_card()
		return false
	var key := _data_key()
	if key == _key:
		return true
	var same := _key != "" and _key.get_slice(":", 0) == key.get_slice(":", 0)
	_key = key
	_rebuild(same)
	return true


## Прямоугольник карточки на экране (пустой, если скрыта).
func rect() -> Rect2:
	return Rect2(position, size) if visible else Rect2()


## Что показано и на какую дату: год (государство) или месяц (община) и число событий своей летописи.
func _data_key() -> String:
	if state != null:
		return "s%d:%d:%d" % [state.id, world.states.year, world.chronicle.state_count(state.id)]
	return "c%d:%d:%d" % [community.id, world.people.months, world.chronicle.community_count(community.id)]


func _screen() -> Vector2:
	return get_viewport_rect().size if is_inside_tree() else SCREEN_FALLBACK


## --------------------------------------------------------------- сборка


## same — та же община или государство, что и до пересборки (прокрутку сохранить).
func _rebuild(same := false) -> void:
	_keep_scroll = Vector2i(_upper.scroll_vertical, _chronicle_scroll.scroll_vertical) if same else Vector2i.ZERO
	_keep_upper_h = _upper.custom_minimum_size.y if same else 0.0
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	facts = {}
	techs_text = ""
	var h := _screen().y - CARD_POS.y - BOTTOM_MARGIN
	custom_minimum_size = Vector2(CARD_WIDTH, h)
	size = custom_minimum_size
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	add_child(_body)
	var parts: Array = _build_state() if state != null else _build_community()
	var head: Array = CardKit.header(parts[0], title_text, subtitle_text)
	(head[1] as Button).pressed.connect(func(): closed.emit())
	_body.add_child(head[0])
	_body.add_child(HSeparator.new())
	_upper = ScrollContainer.new()
	_upper.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_upper_box = parts[1]
	_upper_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_upper.add_child(_upper_box)
	_body.add_child(_upper)
	_body.add_child(CardKit.section("chronicle", "Летопись"))
	var events: Array = parts[2]
	chronicle_count = events.size()
	var ch: Array = CardKit.chronicle(events)
	_chronicle_scroll = ch[1]
	_body.add_child(ch[0])
	# Высота сведений — как у прежней карточки того же места (без мигания), точная — после раскладки (_fit).
	_upper.custom_minimum_size.y = _keep_upper_h if same else 0.0
	_fit.call_deferred()


## Высота верхней части: сколько ей нужно, но вся карточка — не выше h (летописи — не меньше CHRONICLE_MIN_H).
## Сколько места занимает остальное (шапка, поля панели, заголовок летописи), узнаём по наименьшему размеру
## содержимого: он = остальное + верх + летопись. Переносы строк известны только после раскладки (_fit).
func _upper_height(h: float) -> float:
	var cur := _upper.custom_minimum_size.y
	var content := _body.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y
	var excess := content - h
	var need := _upper_box.get_combined_minimum_size().y
	var fit := clampf(cur - excess, 0.0, need)
	return fit if fit >= need else _row_edge(fit)


## Нижний край последней строки сведений, которая целиком влезает в высоту fit (строки не режутся посередине).
## Строка — ряд содержимого: строка факта, заголовок раздела, полоса долей, строка текста с переносами.
## Ничего не влезло — fit как есть.
func _row_edge(fit: float) -> float:
	var edge := 0.0
	for y in _row_bottoms(_upper_box):
		if y <= fit + 0.5:
			edge = maxf(edge, y)
	return edge if edge > 0.0 else fit


## Нижние края строк узла n (в его координатах): у текста с переносами — каждой строки текста, у ряда ссылок
## (HFlowContainer) — каждой ссылки, у остального — всего узла.
static func _row_bottoms(n: Control) -> Array:
	var out: Array = []
	for ch in n.get_children():
		var c := ch as Control
		if c == null or not c.visible:
			continue
		if c is VBoxContainer or c is HFlowContainer:
			for y in _row_bottoms(c):
				out.append(c.position.y + y)
		elif c is Label and (c as Label).get_line_count() > 1:
			var l := c as Label
			var line_h := l.size.y / l.get_line_count()
			for k in l.get_line_count():
				out.append(l.position.y + line_h * (k + 1))
		else:
			out.append(c.position.y + c.size.y)
	return out


## После раскладки (переносы строк известны по ширине) — уточнить высоту верхней части (дважды: после первого
## раза переносы могли поменяться из-за полосы прокрутки).
func _fit(again := true) -> void:
	if _upper == null or not is_instance_valid(_upper):
		return
	_upper.custom_minimum_size.y = _upper_height(custom_minimum_size.y)
	reset_size()
	if again:
		_fit.call_deferred(false)
	else:
		# Та же карточка пересобрана (прошёл месяц) — прокрутка остаётся, где была.
		_upper.scroll_vertical = _keep_scroll.x
		_chronicle_scroll.scroll_vertical = _keep_scroll.y


## Карточка государства: [герб, сведения, события летописи].
func _build_state() -> Array:
	var s = state
	var st = world.states
	var color: Color = MapLab.STATE_COLORS[s.color % MapLab.STATE_COLORS.size()]
	var arms := CoatOfArms.new()
	if s.kind == State.KIND_EARLY:
		arms.shape = CoatOfArms.Shape.STANDARD
	arms.setup_early(world.params.seed_value * ARMS_SEED_SALT + s.id, color)
	arms.custom_minimum_size = ARMS_SIZE
	title_text = s.name
	var early: bool = s.kind == State.KIND_EARLY
	subtitle_text = (
		"%s · %s в %d году" % [CardKit.capitalized(s.kind_title()), "основано" if early else "основан", s.founded_year]
	)
	if s.unrest_until >= st.year:
		subtitle_text += " · смута"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var cap = world.people.community_by_id(s.capital_id)
	var capital := "—"
	if cap != null:
		capital = cap.settlement.name if cap.settlement != null else "стоянка, " + cap.name
	_add_fact(box, "capital", "Столица", capital)
	var female: bool = s.ruler.get("female", false)
	var ruler := "%s, %s, правит с %d года" % [s.ruler.get("name", "—"), years_text(st.ruler_age(s)), s.ruler_since]
	if s.rulers > 1:
		ruler += ", " + ruler_number_text(s.rulers, female)
	_add_fact(box, "leader", "Правительница" if female else "Правитель", ruler)
	_add_fact(box, "founded", "Династия", dynasty_text(s))
	var towns := 0
	var list: Array = []  # роды государства: столица первой, дальше по численности
	for id in s.members:
		var c = world.people.community_by_id(id)
		if c != null and c.alive:
			list.append(c)
			if c.settlement != null:
				towns += 1
	list.sort_custom(func(a, b): return _member_before(a, b, s.capital_id))
	_add_fact(
		box,
		"population",
		"Население",
		"%s, родов %d" % [InfoTexts.people_text(int(round(st.population(s)))), list.size()]
	)
	_add_fact(box, "settlement", "Поселения", settlements_text(towns, list.size() - towns))
	facts["Эпоха"] = s.era_title if s.era_title != "" else s.era
	box.add_child(CardKit.fact_era(s.era, facts["Эпоха"]))
	box.add_child(CardKit.section("culture", "Культура"))
	box.add_child(CardKit.shares(share_list(s.culture, world.people.cultures, false)))
	box.add_child(CardKit.section("religion", "Вера"))
	box.add_child(CardKit.shares(share_list(s.faith, world.people.faiths, true)))
	for d in s.decrees:
		if d["kind"] == st.DECREE_FAITH:
			box.add_child(
				CardKit.label("Указ %d года: %s — вера государства" % [d["year"], d["title"]], "Caption", true)
			)
	_add_techs(box, s.techs)
	box.add_child(CardKit.section("settlement", "Роды и поселения"))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 0)
	for k in mini(list.size(), SETTLEMENTS_SHOWN):
		var c = list[k]
		var place: String = c.settlement.name if c.settlement != null else c.name
		var b := CardKit.link("%s (%d)" % [place, c.headcount()])
		b.tooltip_text = "Открыть карточку: " + place
		b.pressed.connect(func(): community_requested.emit(c))
		flow.add_child(b)
	if list.size() > SETTLEMENTS_SHOWN:
		flow.add_child(CardKit.label("и ещё %d" % (list.size() - SETTLEMENTS_SHOWN), "Caption"))
	box.add_child(flow)
	return [arms, box, world.chronicle.of_state(s.id)]


## Карточка поселения (осевшая община) или рода (стоянка): [эмблема, сведения, события летописи].
func _build_community() -> Array:
	var c = community
	var p = world.people
	var s = world.states.state_of(c) if world.get("states") != null else null
	var emblem: Control
	var town = c.settlement
	if s != null and town != null:
		var arms := CoatOfArms.new()
		if s.kind == State.KIND_EARLY:
			arms.shape = CoatOfArms.Shape.STANDARD
		arms.setup_early(
			world.params.seed_value * ARMS_SEED_SALT + s.id, MapLab.STATE_COLORS[s.color % MapLab.STATE_COLORS.size()]
		)
		arms.custom_minimum_size = ARMS_SIZE
		emblem = arms
	else:
		emblem = CardKit.icon("stat/settlement" if town != null else CardKit.era_icon_path(c.era), EMBLEM_PX)
		emblem.custom_minimum_size = Vector2(ARMS_SIZE.x, EMBLEM_PX)
	if town != null:
		title_text = town.name
		var kind: String = SETTLEMENT_KINDS[MapMarks.settlement_tier(c.headcount())]
		subtitle_text = "%s рода %s · основано в %d году" % [kind, c.name.trim_prefix("род "), town.founded_year]
	else:
		title_text = "Род " + c.name.trim_prefix("род ")
		subtitle_text = "Стоянка · народ %s, %s семья" % [p.people_name(c), p.family_title(c)]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	var state_row := CardKit.fact("capital", "Государство", "")
	var value: Label = state_row.get_child(2)
	if s != null:
		value.text = "(столица)" if s.capital_id == c.id else ""
		var b := CardKit.link(s.name)
		b.tooltip_text = "Открыть карточку государства"
		b.pressed.connect(func(): state_requested.emit(s))
		state_row.add_child(b)
		state_row.move_child(b, 2)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		facts["Государство"] = s.name + (" (столица)" if s.capital_id == c.id else "")
	else:
		value.text = "свободный род"
		facts["Государство"] = value.text
	box.add_child(state_row)
	var ages := "дети %d, взрослые %d, старики %d" % [round(c.children), round(c.adults), round(c.elders)]
	_add_fact(box, "population", "Жителей" if town != null else "Численность", InfoTexts.people_text(c.headcount()))
	_add_fact(box, "", "Возрасты", ages)
	if town != null:
		_add_fact(box, "culture", "Народ", "%s, %s семья" % [p.people_name(c), p.family_title(c)])
	_add_fact(
		box,
		"biome",
		"Сытость",
		"%d%%, силы %d%%, от голода умерло %d" % [round(c.satiety * 100.0), round(c.strength * 100.0), round(c.starved)]
	)
	_add_fact(box, "forest", "Еда за месяц", InfoTexts.food_text(c))
	if town != null:
		_add_fact(box, "settlement", "Поля", "%d%%, угодья кормят %d" % [round(town.soil * 100.0), round(c.capacity)])
	else:
		_add_fact(box, "river", "Кочевий", "%d, угодья кормят %d" % [c.moves, round(c.capacity)])
	facts["Эпоха"] = p.era_title(c)
	box.add_child(CardKit.fact_era(c.era, facts["Эпоха"]))
	box.add_child(CardKit.section("", "Чем живут"))
	var prof := InfoTexts.professions_text(c.professions)
	facts["Занятия"] = prof
	box.add_child(CardKit.label(CardKit.capitalized(prof), "FactValue", true))
	var trade := InfoTexts.trade_text(c.last_trade)
	facts["Обмен"] = trade
	box.add_child(CardKit.label("Обмен за год: " + trade, "Caption", true))
	box.add_child(CardKit.section("culture", "Культура"))
	box.add_child(CardKit.shares(share_list(c.culture, p.cultures, false)))
	var cu = p.main_culture(c)
	if cu != null and not cu.traits.is_empty():
		box.add_child(CardKit.label(InfoTexts.titles(cu.traits), "Caption", true))
	box.add_child(CardKit.section("religion", "Вера"))
	box.add_child(CardKit.shares(share_list(c.faith, p.faiths, true)))
	var fa = p.main_faith(c)
	facts["Вера"] = InfoTexts.faith_text(fa)
	if fa != null:
		box.add_child(CardKit.label(InfoTexts.faith_text(fa), "Caption", true))
	_add_techs(box, c.techs)
	return [emblem, box, world.chronicle.of_community(c.id)]


## Строка факта (icon_name "" — без значка, место под него остаётся).
func _add_fact(box: VBoxContainer, icon_name: String, key: String, value: String) -> void:
	box.add_child(CardKit.fact(icon_name, key, value))
	facts[key] = value


func _add_techs(box: VBoxContainer, have: Array) -> void:
	box.add_child(CardKit.section("", "Технологии"))
	box.add_child(CardKit.techs(have, func(id): return CardKit.capitalized(Tech.title(id))))
	techs_text = InfoTexts.tech_text(have)


## Столица — первой, дальше поселения, потом стоянки; внутри — по численности.
static func _member_before(a, b, capital_id: int) -> bool:
	if (a.id == capital_id) != (b.id == capital_id):
		return a.id == capital_id
	if (a.settlement != null) != (b.settlement != null):
		return a.settlement != null
	return a.size() > b.size() or (a.size() == b.size() and a.id < b.id)


## Доли (id → доля) для полосы: SHARES_SHOWN самых больших с именами (вера — по имени духа), остальное — «прочие».
static func share_list(shares: Dictionary, items: Array, faith: bool) -> Array:
	var list: Array = []
	for id in shares:
		if float(shares[id]) > 0.0 and int(id) < items.size():
			list.append([float(shares[id]), int(id)])
	list.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and a[1] < b[1]))
	var out: Array = []
	for k in mini(list.size(), SHARES_SHOWN):
		var it = items[list[k][1]]
		var nm: String = it.spirit_name if faith else String(it.name).trim_prefix("культура ")
		out.append([CardKit.capitalized(nm), list[k][0], SHARE_COLORS[list[k][1] % SHARE_COLORS.size()]])
	return out


## «2 поселения и 3 стоянки», «1 поселение», «нет».
static func settlements_text(towns: int, camps: int) -> String:
	var parts: PackedStringArray = []
	if towns > 0:
		parts.append(InfoTexts.plural(towns, "поселение", "поселения", "поселений"))
	if camps > 0:
		parts.append(InfoTexts.plural(camps, "стоянка", "стоянки", "стоянок"))
	return " и ".join(parts) if not parts.is_empty() else "нет"


## Династия так же, как в летописи (по роду), и её основатель: «род Ципатль с 181 года, основательница — Квица».
static func dynasty_text(s) -> String:
	if s.dynasty_name == "":
		return "—"
	if s.dynasty_clan == "":
		return "%s, с %d года" % [s.dynasty_name, s.dynasty_since]
	var who := "основательница" if s.dynasty_female else "основатель"
	return "%s с %d года, %s — %s" % [s.dynasty_clan, s.dynasty_since, who, s.dynasty_name]


## Какой по счёту правитель государства: «2-й правитель государства», «3-я правительница государства».
static func ruler_number_text(n: int, female: bool) -> String:
	return "%d-%s государства" % [n, "я правительница" if female else "й правитель"]


## «1 год», «24 года», «45 лет».
static func years_text(n: int) -> String:
	return InfoTexts.plural(n, "год", "года", "лет")

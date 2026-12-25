extends RefCounted
## Летопись мира (этап G4, #103): события как данные — кто, что, где, когда (docs/vision.md, раздел 12).
## Из них строятся карточки, а позже — мифы, руины и родословные. Пишут системы мира (сейчас — люди).
##
## Событие — словарь простых типов: {year, kind, community (id), name (имя рода), x, y (клетка)}
## и по виду: other/other_name (второй род), place (поселение), new_place, from_place, tech, deaths, size,
## names (все рода события о нескольких общинах — засуха, холодная зима); у событий государств (H1) —
## state (id), state_name, state_kind, ruler, old_ruler, female, same_clan, clan_name, members;
## H2 — other_state/other_state_name (второе государство), reason (почему род ушёл), reign (лет правления),
## old_female, no_heir, dynasty, era/era_title, decree/title.
## Имена записываются в момент события: летопись не меняется вместе с миром.
## У каждой общины — свой короткий список событий (её и тех, где она вторая сторона), у государства (I1) —
## свой (события с полем state или other_state).
##
## Только RefCounted и массивы: без узлов Godot.

const APPEARED := "appeared"  # род появился в начале мира
const SETTLED := "settled"  # основал поселение
const SPLIT := "split"  # часть рода ушла и основала новое поселение
const TECH := "tech"  # освоил технологию
const FAMINE := "famine"  # голод (умерли люди)
const DROUGHT := "drought"
const COLD_WINTER := "cold_winter"
const ABANDONED := "abandoned"  # покинул поселение
const EXTINCT := "extinct"  # род угас
const EXCHANGE := "exchange"  # первый обмен двух родов
# Государства (этап H1): событие про род столицы (или вступивший род), поля state, state_name, ruler…
const STATE_FOUNDED := "state_founded"  # рода объединились в союз племён
const STATE_JOINED := "state_joined"  # род (поселение) присоединился к государству
const RULER_CHANGED := "ruler_changed"  # сменился правитель
const STATE_RISE := "state_rise"  # союз племён стал ранним государством
const STATE_FELL := "state_fell"  # государство исчезло: угасли все его рода
# Жизнь государств (этап H2).
const STATE_LEFT := "state_left"  # род вышел из государства (reason: hunger, far, large, unrest)
const STATE_BROKE := "state_broke"  # ушедшие рода основали своё государство (other_state — прежнее)
const STATE_MERGED := "state_merged"  # государство other_state мирно вошло в state
const STATE_ERA := "state_era"  # государство вступило в новую эпоху
const DECREE := "decree"  # указ правителя (заготовка: в 0.1 на людей не влияет)
## Новая эпоха мира (#190): род первым в мире вступил в эпоху (era, era_title) — для ленты событий и перемотки.
const ERA_FIRST := "era_first"
## Почему род вышел из государства — для строки летописи.
const LEFT_REASONS := {
	"hunger": "из-за голода",
	"far": "далеко от столицы",
	"large": "земли государства слишком велики",
	"unrest": "в смуту",
}

## Не больше стольких событий в общем списке (старые отбрасываются по EVENTS_DROP за раз).
const MAX_EVENTS := 20000
const EVENTS_DROP := 2000
## Не больше стольких событий в списке одной общины (старые отбрасываются).
const COMMUNITY_EVENTS := 40
## Не больше стольких событий в списке одного государства (I1: летопись в карточке государства).
const STATE_EVENTS := 60
const NAMES_SHOWN := 3  # в строке о засухе — не больше стольких имён родов

var events: Array = []
var _total := 0  # сколько событий записано за всё время (номер следующего события)
var _dropped := 0  # сколько старых событий отброшено из events
var _by_community := {}  # id общины → её события (от старых к новым)
var _by_state := {}  # id государства → его события (от старых к новым; и где оно вторая сторона — other_state)
## Сколько событий записано за всё время в летопись общины / государства id (список упирается в предел,
## а счётчик растёт — по нему карточка узнаёт, что появилось новое событие).
var _community_total := {}
var _state_total := {}


## Записать событие kind года year про общину c; extra — поля события по виду.
func add(year: int, kind: String, c, extra: Dictionary = {}) -> Dictionary:
	var e := {"year": year, "kind": kind, "community": c.id, "name": c.name, "x": c.cell.x, "y": c.cell.y}
	e.merge(extra)
	events.append(e)
	_total += 1
	_link(c.id, e)
	if extra.has("other"):
		_link(extra["other"], e)
	if extra.has("state"):
		_link_state(extra["state"], e)
	if extra.has("other_state"):
		_link_state(extra["other_state"], e)
	if events.size() > MAX_EVENTS:
		events = events.slice(EVENTS_DROP)
		_dropped += EVENTS_DROP
	return e


## Одно событие kind года year про несколько общин list (засуха, холодная зима): в списке каждой из них.
## Первая община — главная (community, name), имена всех — в names.
func add_group(year: int, kind: String, list: Array, extra: Dictionary = {}) -> Dictionary:
	var names: Array = []
	for c in list:
		names.append(c.name)
	var e := extra.duplicate()
	e["names"] = names
	e = add(year, kind, list[0], e)
	for k in range(1, list.size()):
		_link(list[k].id, e)
	return e


## Сколько событий записано за всё время (курсор для since()).
func count() -> int:
	return _total


## События, записанные после курсора n (count() в прошлый раз), по порядку.
func since(n: int) -> Array:
	return events.slice(maxi(0, n - _dropped))


## События общины id (от старых к новым).
func of_community(id: int) -> Array:
	return _by_community.get(id, [])


## События государства id (от старых к новым): его основание, правители, рода, слияния, эпохи, указы.
func of_state(id: int) -> Array:
	return _by_state.get(id, [])


## Сколько событий за всё время попало в летопись общины id (растёт и тогда, когда список упёрся в предел).
func community_count(id: int) -> int:
	return _community_total.get(id, 0)


## Сколько событий за всё время попало в летопись государства id.
func state_count(id: int) -> int:
	return _state_total.get(id, 0)


## События вида kind.
func of_kind(kind: String) -> Array:
	var out: Array = []
	for e in events:
		if e["kind"] == kind:
			out.append(e)
	return out


func _link(id: int, e: Dictionary) -> void:
	var list: Array = _by_community.get(id, [])
	if list.is_empty():
		_by_community[id] = list
	list.append(e)
	_community_total[id] = _community_total.get(id, 0) + 1
	if list.size() > COMMUNITY_EVENTS:
		list.pop_front()


func _link_state(id: int, e: Dictionary) -> void:
	if id <= 0:
		return
	var list: Array = _by_state.get(id, [])
	if list.is_empty():
		_by_state[id] = list
	if not list.is_empty() and is_same(list.back(), e):
		return  # событие уже в списке (state и other_state — одно государство)
	list.append(e)
	_state_total[id] = _state_total.get(id, 0) + 1
	if list.size() > STATE_EVENTS:
		list.pop_front()


## Строка летописи по-русски: «Год 41: род Ведомир основал поселение Ривохаваи».
static func text(e: Dictionary) -> String:
	return "Год %d: %s" % [e["year"], what(e)]


## Что случилось (без года).
static func what(e: Dictionary) -> String:
	var n: String = e["name"]
	var place: String = e.get("place", "")
	var other: String = e.get("other_name", "")
	var sn: String = e.get("state_name", "")
	var t := "%s: %s" % [n, e["kind"]]
	match e["kind"]:
		APPEARED:
			t = "%s разбил первую стоянку" % n
		SETTLED:
			t = "%s осел и основал поселение %s" % [n, place]
		SPLIT:
			# Названия не склоняются, поэтому стоят после слова-определения: «из поселения Бахейм» (#185).
			var from: String = e.get("from_place", "")
			t = "часть рода (%d чел.) " % e.get("size", 0)
			t += ("ушла из поселения %s" % from) if from != "" else ("отделилась от рода %s" % n)
			if place != "":
				t += " и основала поселение %s" % place
			t += " — %s" % other
		TECH:
			t = "%s освоил %s" % [n, e.get("tech_acc", e.get("tech", ""))]
		FAMINE:
			t = "голод: %s потерял %d чел." % [n, e.get("deaths", 0)]
		DROUGHT:
			t = "засуха: %s %s" % [_suffered(e), _names(e)]
		COLD_WINTER:
			t = "холодная зима: %s %s" % [_suffered(e), _names(e)]
		ABANDONED:
			t = "%s покинул поселение %s" % [n, place]
			if e.has("new_place"):
				t += " и основал %s" % e["new_place"]
		EXTINCT:
			t = "%s угас" % n
		EXCHANGE:
			t = "начался обмен: %s и %s" % [n, other]
		STATE_FOUNDED:
			t = "%s и соседи (родов: %d) основали %s %s" % [n, e.get("members", 2), e.get("state_kind", ""), sn]
			if place != "":
				t += " со столицей %s" % place
			t += ", %s — %s" % ["правительница" if e.get("female", false) else "правитель", e.get("ruler", "")]
		STATE_JOINED:
			t = "%s присоединился к государству %s" % [n, sn]
			if place != "":
				t += " вместе с поселением %s" % place
		RULER_CHANGED:
			# Имена не склоняются: «умер правитель Давуш», а не «после смерти Давуш» (#185).
			var old_female: bool = e.get("old_female", false)
			t = "%s: %s %s" % [sn, "умерла правительница" if old_female else "умер правитель", e.get("old_ruler", "")]
			if e.has("reign"):
				t += " (%s %s)" % ["правила" if old_female else "правил", _years(int(e["reign"]))]
			var who := "новая правительница" if e.get("female", false) else "новый правитель"
			t += ", %s — %s" % [who, e.get("ruler", "")]
			if e.get("no_heir", false):
				t += "; наследника не осталось — смута"
			if not e.get("same_clan", true):
				t += ", новая династия (%s)" % e.get("clan_name", "")
		STATE_RISE:
			t = "%s: союз племён стал ранним государством" % sn
		STATE_FELL:
			t = "государство %s исчезло: угасли его рода" % sn
		STATE_LEFT:
			t = "%s вышел из государства %s" % [n, sn]
			if place != "":
				t += " вместе с поселением %s" % place
			var why: String = LEFT_REASONS.get(e.get("reason", ""), "")
			if why != "":
				t += " (%s)" % why
		STATE_BROKE:
			t = (
				"от государства %s отделились рода (%d) и основали %s %s"
				% [e.get("other_state_name", ""), e.get("members", 2), e.get("state_kind", ""), sn]
			)
			if place != "":
				t += " со столицей %s" % place
			t += ", %s — %s" % ["правительница" if e.get("female", false) else "правитель", e.get("ruler", "")]
		STATE_MERGED:
			var who2 := "общая правительница" if e.get("female", false) else "общий правитель"
			t = (
				"государство %s мирно вошло в государство %s; %s — %s"
				% [e.get("other_state_name", ""), sn, who2, e.get("ruler", "")]
			)
		STATE_ERA:
			t = "государство %s вступило в эпоху «%s»" % [sn, e.get("era_title", "")]
		ERA_FIRST:
			t = "%s первым в мире вступил в эпоху «%s»" % [n, e.get("era_title", "")]
		DECREE:
			var who3 := "правительница" if e.get("female", false) else "правитель"
			t = "%s: %s %s издал указ" % [sn, who3, e.get("ruler", "")]
			if e.get("female", false):
				t = "%s: %s %s издала указ" % [sn, who3, e.get("ruler", "")]
			if e.get("decree", "") == "state_faith":
				t += ": %s — вера государства" % e.get("title", "")
	return t


## «1 год», «3 года», «11 лет».
static func _years(n: int) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 == 1 and m100 != 11:
		return "%d год" % n
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return "%d года" % n
	return "%d лет" % n


## Имена родов события через запятую (не больше NAMES_SHOWN, остальные — «и ещё N»).
## «пострадал род X» — один род, «пострадали род X, род Y» — несколько (#169).
static func _suffered(e: Dictionary) -> String:
	var names: Array = e.get("names", [e["name"]])
	return "пострадал" if names.size() == 1 else "пострадали"


static func _names(e: Dictionary) -> String:
	var names: Array = e.get("names", [e["name"]])
	var shown: PackedStringArray = []
	for k in mini(names.size(), NAMES_SHOWN):
		shown.append(names[k])
	var t := ", ".join(shown)
	if names.size() > NAMES_SHOWN:
		t += " и ещё %d" % (names.size() - NAMES_SHOWN)
	return t

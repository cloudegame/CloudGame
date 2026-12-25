extends RefCounted
## Перемотка до эпохи (0.1.2, #191): мир считается день за днём без отрисовки, пока один из родов
## или государств не достигнет цели — эпохи (племя, первые земледельцы, медный век) или первого государства.
## Остановка — ровно в день события: условие проверяется после каждого дня (дёшево — только если
## в летописи появилось новое событие: эпохи и государства меняются вместе с записью в летописи).
## Затем — сводка за перемотанный период по направлениям (state, peoples, faiths, techs, economy, nature,
## population) из летописи и снимков истории.
##
## Без узлов Godot и без системного времени: сколько дней считать за раз, решает отображение.
## Случайность — только мира (world.rng): перемотка детерминирована, как обычный ход времени.

## Состояние перемотки.
enum Status { IDLE, RUNNING, REACHED, CANCELLED, LIMIT }

const Tech = preload("res://scripts/sim/people/tech.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const State = preload("res://scripts/sim/people/state.gd")

## Цели «первое государство» (любое: союз племён) и «первое раннее государство».
const TARGET_STATE := "state"
const TARGET_EARLY_STATE := "early_state"
## Дальше этого перемотка не идёт: цель может быть недостижима в этом мире (нет руды — нет меди).
const MAX_YEARS := 1500
## Сводка: событий на вкладке не больше стольких (свежие), долей культур и вер — не больше стольких.
const TAB_EVENTS := 40
const TOP_SHARES := 5
## Точек ряда населения на вкладке «Население» не больше стольких (лишние снимки прореживаются).
const SERIES_POINTS := 120

var world
var target := ""
var status := Status.IDLE
var start_year := 1
var start_days := 0  # calendar.total_days в начале перемотки
var start_population := 0
var start_communities := 0
var start_settlements := 0
var start_states := 0
var start_techs := {}  # id технологии → сколько родов её знали в начале
var max_years := MAX_YEARS  # предел лет (тесты уменьшают)
var result := {}  # кто достиг цели: {who: "community"|"state", name, x, y, era, state_name}
var _chronicle_from := 0  # с какого события летописи начинается период
var _seen := -1  # сколько событий летописи было при последней проверке цели


## Цели перемотки по порядку: эпохи данных (кроме первой — она у всех с начала) и государства.
## [{id, title}] — title для кнопки: «Племя», «Первые земледельцы», «Первое государство».
static func targets() -> Array:
	var out: Array = []
	var eras: Array = Tech.eras()
	for k in range(1, eras.size()):
		out.append({"id": eras[k]["id"], "title": _capital(eras[k]["title"])})
	out.append({"id": TARGET_STATE, "title": "Первое государство"})
	out.append({"id": TARGET_EARLY_STATE, "title": "Первое раннее государство"})
	return out


## Название цели по id.
static func target_title(id: String) -> String:
	for t in targets():
		if t["id"] == id:
			return t["title"]
	return id


## Начать перемотку мира w до цели target_id. Если цель уже достигнута — сразу REACHED (дней 0).
func start(w, target_id: String) -> void:
	world = w
	target = target_id
	result = {}
	start_year = w.calendar.year()
	start_days = w.calendar.total_days
	start_population = int(round(w.people.total()))
	start_communities = w.people.alive_communities().size()
	start_settlements = w.people.alive_settlements().size()
	start_states = w.states.alive_states().size()
	start_techs = _tech_counts(w.people.alive_communities())
	_chronicle_from = w.chronicle.count()
	_seen = -1
	status = Status.RUNNING
	_check()


## Прожить не больше max_days дней (или до цели). Возвращает true, если перемотка закончилась.
func run(max_days: int) -> bool:
	if status != Status.RUNNING:
		return true
	for i in max_days:
		world.step_day()
		if _check():
			return true
		if years_passed() >= max_years:
			status = Status.LIMIT
			return true
	return false


## Остановить перемотку (кнопка «Отмена»): мир остаётся там, куда дошёл.
func cancel() -> void:
	if status == Status.RUNNING:
		status = Status.CANCELLED


func running() -> bool:
	return status == Status.RUNNING


## Сколько дней прожито с начала перемотки.
func days_passed() -> int:
	return world.calendar.total_days - start_days if world != null else 0


## Сколько полных лет прожито с начала перемотки.
func years_passed() -> int:
	return days_passed() / Calendar.DAYS_PER_YEAR


## Доля пути до предела MAX_YEARS (для полосы, пока цель не достигнута).
func progress() -> float:
	return clampf(float(days_passed()) / float(max_years * Calendar.DAYS_PER_YEAR), 0.0, 1.0)


## Проверить цель после дня. Новых событий в летописи нет — эпохи и государства не менялись.
func _check() -> bool:
	var n: int = world.chronicle.count()
	if n == _seen:
		return false
	_seen = n
	var r := reached(world, target)
	if r.is_empty():
		return false
	result = r
	status = Status.REACHED
	return true


## Кто в мире w достиг цели target_id: {who, name, x, y, era, state_name} или пустой словарь.
## Первым смотрится государство (оно «народ» крупнее рода), затем рода по порядку списка — детерминированно.
static func reached(w, target_id: String) -> Dictionary:
	if target_id == TARGET_STATE or target_id == TARGET_EARLY_STATE:
		for s in w.states.alive_states():
			if target_id == TARGET_STATE or s.kind == State.KIND_EARLY:
				return _state_info(w, s)
		return {}
	var want := era_rank(target_id)
	if want < 0:
		return {}
	for s in w.states.alive_states():
		if era_rank(s.era) >= want:
			return _state_info(w, s)
	for c in w.people.alive_communities():
		if era_rank(c.era) >= want:
			var st = w.states.state_of(c)
			return {
				"who": "community",
				"name": c.name,
				"people": w.people.people_name(c),
				"x": c.cell.x,
				"y": c.cell.y,
				"era": c.era,
				"state_name": st.name if st != null else "",
			}
	return {}


static func _state_info(w, s) -> Dictionary:
	var cap = w.people.community_by_id(s.capital_id)
	var cell: Vector2i = cap.cell if cap != null else Vector2i.ZERO
	return {
		"who": "state",
		"name": s.name,
		"kind": s.kind_title(),
		"x": cell.x,
		"y": cell.y,
		"era": s.era,
		"state_name": s.name,
	}


## Номер эпохи по порядку данных (−1 — такой нет).
static func era_rank(id: String) -> int:
	var eras: Array = Tech.eras()
	for k in eras.size():
		if eras[k]["id"] == id:
			return k
	return -1


## Строка «кто достиг цели» по-русски.
func result_text() -> String:
	match status:
		Status.REACHED:
			if result.is_empty():
				return ""
			var t := ""
			if target == TARGET_STATE or target == TARGET_EARLY_STATE:
				t = "%s %s" % [_capital(result.get("kind", "")), result["name"]]
			else:
				if result["who"] == "state":
					t = "Государство %s первым достигло эпохи «%s»" % [result["name"], _era_title(target)]
				else:
					t = (
						"%s (%s) первым достиг эпохи «%s»"
						% [_capital(result["name"]), result["people"], _era_title(target)]
					)
				if result["era"] != target:
					t += " — и сразу «%s»" % _era_title(result["era"])
				if result["who"] == "community" and result.get("state_name", "") != "":
					t += ", государство %s" % result["state_name"]
			if target == TARGET_STATE or target == TARGET_EARLY_STATE:
				t += " — первое в мире" if days_passed() > 0 else " — уже было в мире"
			return t
		Status.CANCELLED:
			return "Перемотка остановлена: цель «%s» ещё не достигнута" % target_title(target)
		Status.LIMIT:
			return "За %s цель «%s» не достигнута" % [years_text(max_years), target_title(target)]
	return ""


static func _era_title(id: String) -> String:
	for e in Tech.eras():
		if e["id"] == id:
			return e["title"]
	return id


## Сводка за перемотанный период: вкладки [{id, title, facts: [[ключ, значение]], events: [события летописи],
## series (только population): [[год, население]]}]. События — свежие сверху не нужны: по порядку, последние TAB_EVENTS.
func summary() -> Array:
	var events: Array = world.chronicle.since(_chronicle_from)
	var by_kind := {"": events}  # "" — все события периода по порядку
	for e in events:
		var list: Array = by_kind.get(e["kind"], [])
		if list.is_empty():
			by_kind[e["kind"]] = list
		list.append(e)
	return [
		_tab_states(by_kind),
		_tab_peoples(by_kind),
		_tab_faiths(by_kind),
		_tab_techs(by_kind),
		_tab_economy(by_kind),
		_tab_nature(by_kind),
		_tab_population(),
	]


## Строка периода: «Годы 1–163 (162 года)».
func period_text() -> String:
	var y: int = world.calendar.year()
	return "Годы %d–%d (%s)" % [start_year, y, years_text(years_passed())]


## «1 год», «3 года», «11 лет».
static func years_text(n: int) -> String:
	return Chronicle._years(n)


func _tab_states(by_kind: Dictionary) -> Dictionary:
	var alive: Array = world.states.alive_states()
	var facts: Array = []
	facts.append(["Государств", "%d (было %d)" % [alive.size(), start_states]])
	facts.append(["Основано", str(_count(by_kind, Chronicle.STATE_FOUNDED) + _count(by_kind, Chronicle.STATE_BROKE))])
	facts.append(["Ранних государств", str(_count(by_kind, Chronicle.STATE_RISE))])
	facts.append(["Мирных слияний", str(_count(by_kind, Chronicle.STATE_MERGED))])
	facts.append(["Исчезло", str(_count(by_kind, Chronicle.STATE_FELL))])
	facts.append(["Смен правителей", str(_count(by_kind, Chronicle.RULER_CHANGED))])
	var biggest = null
	var most := -1.0
	for s in alive:
		var pop: float = world.states.population(s)
		if pop > most:
			biggest = s
			most = pop
	if biggest != null:
		facts.append(["Самое большое", "%s, %d чел." % [biggest.name, int(round(most))]])
	var kinds := [
		Chronicle.STATE_FOUNDED,
		Chronicle.STATE_BROKE,
		Chronicle.STATE_RISE,
		Chronicle.STATE_MERGED,
		Chronicle.STATE_FELL,
		Chronicle.STATE_ERA,
	]
	return {"id": "states", "title": "Государства", "facts": facts, "events": _events(by_kind, kinds)}


func _tab_peoples(by_kind: Dictionary) -> Dictionary:
	var people = world.people
	var alive: Array = people.alive_communities()
	var facts: Array = []
	facts.append(["Народов", str(people.peoples.size())])
	facts.append(["Родов", "%d (было %d)" % [alive.size(), start_communities]])
	facts.append(["Новых родов", str(_count(by_kind, Chronicle.SPLIT))])
	facts.append(["Угасло родов", str(_count(by_kind, Chronicle.EXTINCT))])
	for pair in _shares(alive, "culture", people.cultures):
		facts.append(pair)
	return {
		"id": "peoples",
		"title": "Народы и культуры",
		"facts": facts,
		"events": _events(by_kind, [Chronicle.SPLIT, Chronicle.EXTINCT]),
	}


func _tab_faiths(by_kind: Dictionary) -> Dictionary:
	var people = world.people
	var facts: Array = []
	facts.append(["Вер", str(people.faiths.size())])
	var state_faiths: Array = []
	for e in by_kind.get(Chronicle.DECREE, []):
		if e.get("decree", "") == "state_faith":
			state_faiths.append(e)
	facts.append(["Вер государств", str(state_faiths.size())])
	for pair in _shares(people.alive_communities(), "faith", people.faiths):
		facts.append(pair)
	return {"id": "faiths", "title": "Верования", "facts": facts, "events": _last(state_faiths)}


## Технологии: сколько родов знает каждую сейчас (и сколько знало в начале); события — первые открытия за период.
func _tab_techs(by_kind: Dictionary) -> Dictionary:
	var now := _tech_counts(world.people.alive_communities())
	var facts: Array = []
	for t in Tech.techs():
		if t.get("start", false):
			continue
		var id: String = t["id"]
		var was: int = start_techs.get(id, 0)
		var have: int = now.get(id, 0)
		if was == 0 and have == 0:
			continue
		facts.append([_capital(t["title"]), "родов: %d (было %d)" % [have, was]])
	var first: Array = []
	var seen := {}
	for e in by_kind.get(Chronicle.TECH, []):
		var id: String = e.get("tech", "")
		if seen.has(id) or start_techs.get(id, 0) > 0:
			continue
		seen[id] = true
		first.append(e)
	# Эпохи, в которые род вступил первым в мире (#190), — рядом с первыми открытиями, по годам
	first.append_array(by_kind.get(Chronicle.ERA_FIRST, []))
	first.sort_custom(func(a, b): return int(a.get("year", 0)) < int(b.get("year", 0)))
	if facts.is_empty():
		facts.append(["Открытий", "нет"])
	return {"id": "techs", "title": "Технологии", "facts": facts, "events": _last(first)}


func _tab_economy(by_kind: Dictionary) -> Dictionary:
	var alive: Array = world.people.alive_communities()
	var farmers := 0
	var herders := 0
	var trading := 0
	for c in alive:
		if c.farms:
			farmers += 1
		if c.herds:
			herders += 1
		if c.last_trade.get("in", 0.0) > 0.0 or c.last_trade.get("out", 0.0) > 0.0:
			trading += 1
	var facts: Array = []
	var towns: int = world.people.alive_settlements().size()
	facts.append(["Поселений", "%d (было %d)" % [towns, start_settlements]])
	facts.append(["Основано", str(_count(by_kind, Chronicle.SETTLED))])
	facts.append(["Покинуто", str(_count(by_kind, Chronicle.ABANDONED))])
	facts.append(["Земледельцев", "родов: %d" % farmers])
	facts.append(["Скотоводов", "родов: %d" % herders])
	facts.append(["В обмене", "родов: %d" % trading])
	facts.append(["Новых связей обмена", str(_count(by_kind, Chronicle.EXCHANGE))])
	return {
		"id": "economy",
		"title": "Экономика и обмен",
		"facts": facts,
		"events": _events(by_kind, [Chronicle.SETTLED, Chronicle.ABANDONED, Chronicle.EXCHANGE]),
	}


func _tab_nature(by_kind: Dictionary) -> Dictionary:
	var deaths := 0
	for e in by_kind.get(Chronicle.FAMINE, []):
		deaths += int(e.get("deaths", 0))
	var facts: Array = []
	facts.append(["Засух", str(_count(by_kind, Chronicle.DROUGHT))])
	facts.append(["Холодных зим", str(_count(by_kind, Chronicle.COLD_WINTER))])
	facts.append(["Голодных лет у родов", str(_count(by_kind, Chronicle.FAMINE))])
	facts.append(["Умерло от голода", "%d чел." % deaths])
	return {
		"id": "nature",
		"title": "Природа и катаклизмы",
		"facts": facts,
		"events": _events(by_kind, [Chronicle.DROUGHT, Chronicle.COLD_WINTER, Chronicle.FAMINE]),
	}


## Население: было → стало, наибольшее за период; ряд [[год, население]] из снимков истории.
func _tab_population() -> Dictionary:
	var series: Array = []
	for s in world.history.snapshots:
		if s["year"] >= start_year:
			series.append([s["year"], s["population"]])
	var now := int(round(world.people.total()))
	if series.is_empty() or series[-1][0] != world.calendar.year():
		series.append([world.calendar.year(), now])
	if series[0][0] != start_year or series[0][1] != start_population:
		series.insert(0, [start_year, start_population])
	var top: Array = series[0]
	for p in series:
		if p[1] > top[1]:
			top = p
	var facts: Array = []
	facts.append(["Было", "%d чел." % start_population])
	facts.append(["Стало", "%d чел." % now])
	facts.append(["Больше всего", "%d чел. (год %d)" % [top[1], top[0]]])
	return {"id": "population", "title": "Население", "facts": facts, "events": [], "series": thin(series)}


## Ряд не длиннее SERIES_POINTS: каждая k-я точка, первая и последняя сохраняются.
static func thin(series: Array) -> Array:
	if series.size() <= SERIES_POINTS:
		return series
	var step := ceili(float(series.size()) / SERIES_POINTS)
	var out: Array = []
	for k in series.size():
		if k % step == 0 or k == series.size() - 1:
			out.append(series[k])
	return out


## Доли культур или вер (key — поле рода: id → доля) по численности: [["культура X", "34%"], …].
static func _shares(list: Array, key: String, entities: Array) -> Array:
	var total := 0.0
	var by_id := {}
	for c in list:
		var n: float = c.headcount()
		total += n
		var d: Dictionary = c.get(key)
		for id in d:
			by_id[id] = by_id.get(id, 0.0) + n * float(d[id])
	var ids: Array = by_id.keys()
	ids.sort_custom(func(a, b): return by_id[a] > by_id[b] or (by_id[a] == by_id[b] and a < b))
	var out: Array = []
	for k in mini(ids.size(), TOP_SHARES):
		var id: int = ids[k]
		var title: String = entities[id].name if id >= 0 and id < entities.size() else str(id)
		out.append([_capital(title), "%d%%" % int(round(100.0 * by_id[id] / maxf(total, 1.0)))])
	return out


## Сколько родов знает каждую технологию: id → число.
static func _tech_counts(list: Array) -> Dictionary:
	var out := {}
	for c in list:
		for id in c.techs:
			out[id] = out.get(id, 0) + 1
	return out


static func _count(by_kind: Dictionary, kind: String) -> int:
	return by_kind.get(kind, []).size()


## События видов kinds по порядку летописи, последние TAB_EVENTS.
static func _events(by_kind: Dictionary, kinds: Array) -> Array:
	var list: Array = []
	for e in by_kind[""]:
		if kinds.has(e["kind"]):
			list.append(e)
	return _last(list)


static func _last(list: Array) -> Array:
	return list.slice(maxi(0, list.size() - TAB_EVENTS))


static func _capital(t: String) -> String:
	return t.substr(0, 1).to_upper() + t.substr(1) if not t.is_empty() else t

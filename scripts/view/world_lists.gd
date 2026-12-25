extends RefCounted
## Списки мира (#190): государства, поселения и народы — строки с численностью, возрастом и эпохой,
## сортировка и поиск по названию. Только чтение мира; окно со списками — scripts/view/ui/world_lists_window.gd.
##
## Строка: {name, pop (людей), age (лет), era (номер эпохи по порядку), era_title, info (пояснение),
## cell (клетка для камеры), ref (State / Community / id народа)}.

const Tech = preload("res://scripts/sim/people/tech.gd")
const Families = preload("res://scripts/sim/names/families.gd")

const STATES := 0
const SETTLEMENTS := 1
const PEOPLES := 2
const TAB_TITLES := ["Государства", "Поселения", "Народы"]

const SORT_POP := 0
const SORT_AGE := 1
const SORT_ERA := 2
const SORT_NAME := 3
const SORT_TITLES := ["Население", "Возраст", "Эпоха", "Название"]


## Строки списка tab мира w, отсортированные по sort, только с query в названии (без учёта регистра).
static func rows(w, tab: int, sort: int, query := "") -> Array:
	var list: Array
	match tab:
		STATES:
			list = _state_rows(w)
		SETTLEMENTS:
			list = _settlement_rows(w)
		_:
			list = _people_rows(w)
	var q := query.strip_edges().to_lower()
	if q != "":
		var found: Array = []
		for r in list:
			if (r["name"] as String).to_lower().contains(q):
				found.append(r)
		list = found
	list.sort_custom(func(a, b): return _before(a, b, sort))
	return list


## Порядок строк: по численности, возрасту и эпохе — большее первым, по названию — по алфавиту;
## при равенстве — по названию.
static func _before(a: Dictionary, b: Dictionary, sort: int) -> bool:
	var key: String = ["pop", "age", "era", ""][clampi(sort, 0, 3)]
	if key != "" and a[key] != b[key]:
		return a[key] > b[key]
	if key == "era" and a["pop"] != b["pop"]:
		return a["pop"] > b["pop"]  # одна эпоха — крупные первыми
	return (a["name"] as String).naturalnocasecmp_to(b["name"]) < 0


## Номер эпохи по порядку (Tech.eras): чем позже эпоха, тем больше.
static func era_rank(era_id: String) -> int:
	var eras: Array = Tech.eras()
	for k in eras.size():
		if eras[k]["id"] == era_id:
			return k
	return 0


static func era_title(era_id: String) -> String:
	for e in Tech.eras():
		if e["id"] == era_id:
			return e["title"]
	return era_id


static func _state_rows(w) -> Array:
	var out: Array = []
	var year: int = w.calendar.year()
	var by_id := _communities_by_id(w)
	for s in w.states.alive_states():
		var cap = by_id.get(s.capital_id)
		var info: String = s.kind_title()
		if cap != null and cap.settlement != null:
			info += ", столица %s" % cap.settlement.name
		info += ", родов %d" % s.members.size()
		(
			out
			. append(
				{
					"name": s.name,
					"pop": int(round(w.states.population(s))),
					"age": maxi(0, year - s.founded_year),
					"era": era_rank(s.era),
					"era_title": era_title(s.era),
					"info": info,
					"cell": cap.cell if cap != null else Vector2i(-1, -1),
					"ref": s,
				}
			)
		)
	return out


static func _settlement_rows(w) -> Array:
	var out: Array = []
	var year: int = w.calendar.year()
	var by_id := _communities_by_id(w)
	for s in w.people.alive_settlements():
		var c = by_id.get(s.community_id)
		if c == null:
			continue
		var info: String = c.name
		var st = w.states.state_of(c)
		if st != null:
			info += ", " + st.name
		(
			out
			. append(
				{
					"name": s.name,
					"pop": c.headcount(),
					"age": maxi(0, year - s.founded_year),
					"era": era_rank(c.era),
					"era_title": era_title(c.era),
					"info": info,
					"cell": s.cell,
					"ref": c,
				}
			)
		)
	return out


## Народы с живыми родами: людей — сумма по родам, возраст — от первого рода, эпоха — самая поздняя из родов,
## место — стоянка самого большого рода.
static func _people_rows(w) -> Array:
	var p = w.people
	var year: int = w.calendar.year()
	var agg := {}  # id народа → {pop, first, era, biggest, clans, places}
	for c in p.communities:
		var a: Dictionary = agg.get(c.people_id, {})
		if a.is_empty():
			a = {"pop": 0.0, "first": c.founded_year, "era": -1, "biggest": null, "clans": 0, "places": 0}
			agg[c.people_id] = a
		a["first"] = mini(a["first"], c.founded_year)
		if not c.alive:
			continue
		a["pop"] += c.size()
		a["clans"] += 1
		if c.settlement != null:
			a["places"] += 1
		var r := era_rank(c.era)
		if r > a["era"]:
			a["era"] = r
		if a["biggest"] == null or c.size() > a["biggest"].size():
			a["biggest"] = c
	var eras: Array = Tech.eras()
	var out: Array = []
	for id in agg:
		var a: Dictionary = agg[id]
		if a["biggest"] == null:
			continue  # народ угас
		var pd: Dictionary = p.peoples[id]
		(
			out
			. append(
				{
					"name": pd["name"],
					"pop": int(round(a["pop"])),
					"age": maxi(0, year - int(a["first"])),
					"era": a["era"],
					"era_title": eras[a["era"]]["title"],
					"info": "%s, родов %d, поселений %d" % [Families.phrase(pd["family"]), a["clans"], a["places"]],
					"cell": a["biggest"].cell,
					"ref": id,
				}
			)
		)
	return out


static func _communities_by_id(w) -> Dictionary:
	var out := {}
	for c in w.people.communities:
		out[c.id] = c
	return out

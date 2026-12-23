extends RefCounted
## История мира в 0.1 (docs/roadmap.md): снимок состояния раз в игровой год — основа для машины времени (0.2).
## Сейчас в снимке население: общины (место, численность, состав, сытость) и сумма людей мира,
## поселения (G3: имя, место, состояние полей), а также катаклизмы года (засуха, холодная зима).
## G4: у общин — доли культур и вер, занятия, обмен; в снимке — культуры и веры мира и события летописи,
## записанные с прошлого снимка. H1: государства (название, вид, столица, рода, правитель, население);
## H2: границы государств (States.borders_snapshot, сжаты по строкам; States.decode_borders — обратно),
## у государств — династия, эпоха, технологии, преобладающие культура и вера.
## Только простые типы (словари, массивы, числа, строки): снимок не меняется вместе с миром.

## Не больше стольких снимков в памяти (на долгих прогонах старые прореживаются вдвое).
const MAX_SNAPSHOTS := 2000

## {year, population, communities: [Community.snapshot()], settlements: [Settlement.snapshot()], events,
##  chronicle: [события летописи], cultures: [Culture.snapshot()], faiths: [Faith.snapshot()],
##  states: [State.snapshot()], borders: States.borders_snapshot()}
var snapshots: Array = []
var _chronicle_cursor := 0  # сколько событий летописи уже попало в снимки


## Записать снимок на начало года year. disasters — катаклизмы мира (или null): в снимок идут события
## прошедшего года (бросаются в январе, снимок пишется в первый день следующего года).
func record(year: int, people, disasters = null, states = null) -> void:
	var list: Array = []
	for c in people.alive_communities():
		list.append(c.snapshot())
	var towns: Array = []
	for s in people.alive_settlements():
		towns.append(s.snapshot())
	var events: Array = []
	if disasters != null:
		for e in disasters.events:
			if e["year"] == year - 1:
				events.append(e.duplicate())
	var pop := int(round(people.total()))
	var snap := {"year": year, "population": pop, "communities": list, "settlements": towns, "events": events}
	var chron: Array = []
	var cultures: Array = []
	var faiths: Array = []
	if people.get("chronicle") != null:
		for e in people.chronicle.since(_chronicle_cursor):
			chron.append(e.duplicate())
		_chronicle_cursor = people.chronicle.count()
		for cu in people.cultures:
			cultures.append(cu.snapshot())
		for fa in people.faiths:
			faiths.append(fa.snapshot())
	snap["chronicle"] = chron
	snap["cultures"] = cultures
	snap["faiths"] = faiths
	snap["states"] = states.snapshot() if states != null else []
	snap["borders"] = states.borders_snapshot() if states != null else {}
	snapshots.append(snap)
	if snapshots.size() > MAX_SNAPSHOTS:
		_thin()


## Границы государств пересчитаны (по дням, после шага года): обновить их в снимке года year, если он последний.
func refresh_borders(year: int, states) -> void:
	if not snapshots.is_empty() and snapshots[-1]["year"] == year:
		snapshots[-1]["borders"] = states.borders_snapshot()


func last() -> Dictionary:
	return snapshots[-1] if not snapshots.is_empty() else {}


## Снимок года year (или пустой словарь, если такого нет).
func at_year(year: int) -> Dictionary:
	for s in snapshots:
		if s["year"] == year:
			return s
	return {}


## Оставить каждый второй снимок (первый и последний сохраняются).
func _thin() -> void:
	var kept: Array = []
	for k in snapshots.size():
		if k % 2 == 0 or k == snapshots.size() - 1:
			kept.append(snapshots[k])
	snapshots = kept

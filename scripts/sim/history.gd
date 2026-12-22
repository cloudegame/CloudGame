extends RefCounted
## История мира в 0.1 (docs/roadmap.md): снимок состояния раз в игровой год — основа для машины времени (0.2).
## Сейчас в снимке население: общины (место, численность, состав, сытость) и сумма людей мира,
## поселения (G3: имя, место, состояние полей), а также катаклизмы года (засуха, холодная зима).
## Границы, культуры и религии добавятся в снимок с их этапами (G4–H).
## Только простые типы (словари, массивы, числа, строки): снимок не меняется вместе с миром.

## Не больше стольких снимков в памяти (на долгих прогонах старые прореживаются вдвое).
const MAX_SNAPSHOTS := 2000

## {year, population, communities: [Community.snapshot()], settlements: [Settlement.snapshot()], events}
var snapshots: Array = []


## Записать снимок на начало года year. disasters — катаклизмы мира (или null): в снимок идут события
## прошедшего года (бросаются в январе, снимок пишется в первый день следующего года).
func record(year: int, people, disasters = null) -> void:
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
	snapshots.append({"year": year, "population": pop, "communities": list, "settlements": towns, "events": events})
	if snapshots.size() > MAX_SNAPSHOTS:
		_thin()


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

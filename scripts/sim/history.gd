extends RefCounted
## История мира в 0.1 (docs/roadmap.md): снимок состояния раз в игровой год — основа для машины времени (0.2).
## Сейчас в снимке население: общины (место, численность, состав) и сумма людей мира.
## Границы, поселения, культуры и религии добавятся в снимок с их этапами (G3–H).
## Только простые типы (словари, массивы, числа, строки): снимок не меняется вместе с миром.

## Не больше стольких снимков в памяти (на долгих прогонах старые прореживаются вдвое).
const MAX_SNAPSHOTS := 2000

var snapshots: Array = []  # {year, population, communities: [Community.snapshot()]}


## Записать снимок на начало года year.
func record(year: int, people) -> void:
	var list: Array = []
	for c in people.alive_communities():
		list.append(c.snapshot())
	snapshots.append({"year": year, "population": int(round(people.total())), "communities": list})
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

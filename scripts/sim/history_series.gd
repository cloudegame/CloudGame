extends RefCounted
## Ряды для графиков истории (#192): из годовых снимков History.snapshots — население мира и самых больших
## государств, число государств, умершие от голода, засухи и холодные зимы, доли населения по эпохам.
## Только чтение снимков: мир не меняется. Без узлов Godot.

const Tech = preload("res://scripts/sim/people/tech.gd")

## Сколько государств показывать отдельными линиями (самые населённые на пике).
const TOP_STATES := 5
const DROUGHT := "drought"
const COLD_WINTER := "cold_winter"


## Ряды по снимкам. Каждый ряд — по одному числу на снимок (год — years[k]):
## {years, population, states_count, starved, droughts, cold,
##  states: [{id, name, color, peak, population}], eras: [{id, title, share}]}.
## Государство, которого в этот год не было, — 0. Доли эпох в год в сумме 1 (если люди есть).
static func build(snapshots: Array, top := TOP_STATES) -> Dictionary:
	var n := snapshots.size()
	var years := PackedInt32Array()
	var population := PackedFloat32Array()
	var states_count := PackedFloat32Array()
	var starved := PackedFloat32Array()
	var droughts := PackedFloat32Array()
	var cold := PackedFloat32Array()
	for a in [years, population, states_count, starved, droughts, cold]:
		a.resize(n)
	var eras: Array = []
	var era_index := {}
	for e in Tech.eras():
		era_index[e["id"]] = eras.size()
		var share := PackedFloat32Array()
		share.resize(n)
		eras.append({"id": e["id"], "title": e["title"], "share": share})
	var state_pop := {}  # id государства → PackedFloat32Array
	var state_info := {}  # id → {name, color, peak}
	var prev_starved := {}  # id общины → умерло от голода к прошлому снимку (счётчик общины растёт)
	for k in n:
		var snap: Dictionary = snapshots[k]
		years[k] = int(snap.get("year", 0))
		population[k] = float(snap.get("population", 0))
		var states: Array = snap.get("states", [])
		states_count[k] = states.size()
		for s in states:
			var id: int = s["id"]
			if not state_pop.has(id):
				var arr := PackedFloat32Array()
				arr.resize(n)
				state_pop[id] = arr
				state_info[id] = {"name": s["name"], "color": s["color"], "peak": 0.0}
			var p := float(s["population"])
			state_pop[id][k] = p
			state_info[id]["name"] = s["name"]  # последнее название
			state_info[id]["peak"] = maxf(state_info[id]["peak"], p)
		# Умершие от голода между снимками: прирост счётчиков общин (угасшие за год в снимок не попали).
		var died := 0.0
		var now := {}
		var by_era := PackedFloat32Array()
		by_era.resize(eras.size())
		var total := 0.0
		for c in snap.get("communities", []):
			var st := float(c.get("starved", 0))
			now[c["id"]] = st
			if k > 0:
				died += maxf(0.0, st - float(prev_starved.get(c["id"], 0.0)))
			var size := float(c.get("size", 0))
			total += size
			by_era[era_index.get(c.get("era", ""), 0)] += size
		prev_starved = now
		starved[k] = died
		for j in eras.size():
			eras[j]["share"][k] = by_era[j] / total if total > 0.0 else 0.0
		for e in snap.get("events", []):
			if e.get("kind", "") == DROUGHT:
				droughts[k] += 1.0
			elif e.get("kind", "") == COLD_WINTER:
				cold[k] += 1.0
	# Самые населённые государства (по пику) — отдельными линиями; при равенстве — раньше основанное (меньший id).
	var ids: Array = state_pop.keys()
	ids.sort_custom(
		func(a, b):
			return (
				state_info[a]["peak"] > state_info[b]["peak"]
				or (state_info[a]["peak"] == state_info[b]["peak"] and a < b)
			)
	)
	var top_states: Array = []
	for id in ids.slice(0, top):
		var info: Dictionary = state_info[id]
		top_states.append(
			{"id": id, "name": info["name"], "color": info["color"], "peak": info["peak"], "population": state_pop[id]}
		)
	return {
		"years": years,
		"population": population,
		"states_count": states_count,
		"starved": starved,
		"droughts": droughts,
		"cold": cold,
		"states": top_states,
		"eras": eras,
	}

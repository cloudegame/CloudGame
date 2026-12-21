extends RefCounted
## Географические названия мира.
## 1. Дополняет список объектов: крупные острова, высокие вершины, лесные массивы, пустыни,
##    моря и заливы (seas.gd), притоки рек; у рек находит русло от устья к истоку.
## 2. Даёт каждому объекту место и направление подписи на карте (горы — вдоль хребта, реки — вдоль русла).
## 3. Называет все объекты на «древнем языке» — языке народа, жившего до начала истории.
##    У названия хранится язык происхождения и год: позже народы смогут переименовывать объекты.
## Случайность только из rng мира. Без узлов Godot.

const Language = preload("res://scripts/sim/names/language.gd")
const Families = preload("res://scripts/sim/names/families.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const Seas = preload("res://scripts/sim/seas.gd")

## Год древних названий: 0 — до начала истории (летосчисление мира начинается с 1 года).
const ANCIENT_YEAR := 0

const LARGE_ISLAND_CELLS := 60  # остров меньше — без названия (не попадает в объекты)
const PEAK_MIN_ELEVATION := 0.6  # вершина не ниже этой высоты над морем (0…1)
const PEAK_SPACING := 30  # вершины не ближе друг к другу, клеток
const PEAKS_PER_CONTINENT := 3  # сколько вершин называть (на каждый континент)
const FOREST_MIN_CELLS := 250  # меньший лесной участок — не массив
const DESERT_MIN_CELLS := 150
const TRIBUTARY_MIN_LENGTH := 22  # притоки короче (клеток от истока) без названия
const TRIBUTARY_LEVELS := 3  # притоки притоков — до этой глубины
const RIVER_LABEL_SPAN := 0.15  # направление подписи реки — по участку русла ±15% от середины

## Порядок, в котором объекты получают названия, и вид названия в языке.
const NAME_KINDS := {
	"continent": Language.CONTINENT,
	"ocean": Language.OCEAN,
	"sea": Language.SEA,
	"bay": Language.BAY,
	"island": Language.ISLAND,
	"range": Language.RANGE,
	"peak": Language.MOUNTAIN,
	"river": Language.RIVER,
	"lake": Language.LAKE,
	"forest": Language.FOREST,
	"desert": Language.DESERT,
}

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRS8 := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1)
]


## g — генератор мира (world_generator.gd) после сбора основных объектов.
static func generate(g) -> void:
	var map = g.map
	map.features.append_array(Seas.generate(g))
	map.features.append_array(_islands(g))
	map.features.append_array(_peaks(g))
	map.features.append_array(
		_biome_massifs(
			g,
			[map.BIOME_TAIGA, map.BIOME_MIXED_FOREST, map.BIOME_BROADLEAF_FOREST, map.BIOME_JUNGLE],
			"forest",
			FOREST_MIN_CELLS
		)
	)
	map.features.append_array(_biome_massifs(g, [map.BIOME_DESERT, map.BIOME_HOT_DESERT], "desert", DESERT_MIN_CELLS))
	_trace_rivers(g)
	_place_labels(g)
	_give_names(g)


# ---------------------------------------------------------------- новые объекты


## Крупные острова: связные массивы суши, не входящие в континенты.
static func _islands(g) -> Array:
	var map = g.map
	var out: Array = []
	for comp in _components(map.width, map.height, func(i): return map.continent[i] == map.ISLAND, DIRS8):
		if comp.size() >= LARGE_ISLAND_CELLS:
			out.append({"kind": "island", "cells": comp.size(), "label": _central_cell(map, comp), "name": ""})
	return out


## Высокие вершины: самые высокие местные максимумы, не ближе PEAK_SPACING друг к другу.
static func _peaks(g) -> Array:
	var map = g.map
	var w: int = map.width
	var h: int = map.height
	var cand: Array = []
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var i := y * w + x
			if map.water[i] != map.WATER_NONE or g.elevation[i] < PEAK_MIN_ELEVATION:
				continue
			var top := true
			for d in DIRS8:
				if map.heights[(y + d.y) * w + x + d.x] > map.heights[i]:
					top = false
					break
			if top:
				cand.append(i)
	# Сначала самые высокие; при равной высоте — по номеру клетки (детерминированно).
	cand.sort_custom(func(a, b): return map.heights[a] > map.heights[b] or (map.heights[a] == map.heights[b] and a < b))
	var limit: int = PEAKS_PER_CONTINENT * g.continents.size()
	var out: Array = []
	var picked: Array = []
	for i in cand:
		if out.size() >= limit:
			break
		var p := Vector2(i % w, i / w)
		var near := false
		for q in picked:
			if p.distance_to(q) < PEAK_SPACING:
				near = true
				break
		if near:
			continue
		picked.append(p)
		out.append(
			{
				"kind": "peak",
				"cell": Vector2i(p),
				"elevation": g.elevation[i],
				"label": p + Vector2(0.5, 0.5),
				"name": ""
			}
		)
	return out


## Массивы одного биома (лес одного типа, пустыня) не меньше min_cells клеток.
static func _biome_massifs(g, biomes: Array, kind: String, min_cells: int) -> Array:
	var map = g.map
	var out: Array = []
	for b in biomes:
		for comp in _components(map.width, map.height, func(i): return map.biome[i] == b, DIRS4):
			if comp.size() >= min_cells:
				out.append(
					{"kind": kind, "biome": b, "cells": comp.size(), "label": _central_cell(map, comp), "name": ""}
				)
	return out


## Русла рек: главное русло от устья вверх по самому полноводному притоку.
## Длинные притоки (и притоки притоков) становятся отдельными реками с полем "tributary_of".
static func _trace_rivers(g) -> void:
	var map = g.map
	var n: int = map.cell_count()
	var river: int = map.WATER_RIVER
	# Длина реки выше клетки (в клетках до самого дальнего истока) и главный приток каждой клетки.
	var length := PackedInt32Array()
	length.resize(n)
	var order: PackedInt32Array = g.flow_order
	for k in range(order.size() - 1, -1, -1):
		var c := order[k]
		if (map.water[c] & river) == 0:
			continue
		length[c] += 1
		var p: int = map.flow_to[c]
		if p >= 0 and (map.water[p] & river) != 0:
			length[p] = maxi(length[p], length[c])
	var upstream := PackedInt32Array()
	upstream.resize(n)
	upstream.fill(-1)
	for j in n:
		if (map.water[j] & river) == 0:
			continue
		var p: int = map.flow_to[j]
		if p < 0 or (map.water[p] & river) == 0:
			continue
		var u := upstream[p]
		if u < 0 or map.river_flow[j] > map.river_flow[u]:
			upstream[p] = j
	var on_stem := PackedByteArray()
	on_stem.resize(n)
	var rivers: Array = map.features_of("river")
	for f in rivers:
		f["points"] = _stem(map, map.index(f["mouth"].x, f["mouth"].y), upstream, on_stem)
	# Притоки: река, впадающая в уже прослеженное русло, но не продолжающая его.
	for level in TRIBUTARY_LEVELS:
		var found: Array = []
		for j in n:
			if (map.water[j] & river) == 0 or on_stem[j] == 1 or length[j] < TRIBUTARY_MIN_LENGTH:
				continue
			var p: int = map.flow_to[j]
			if p >= 0 and on_stem[p] == 1:
				found.append(j)
		if found.is_empty():
			break
		for j in found:
			if on_stem[j] == 1:
				continue
			var p: int = map.flow_to[j]
			map.features.append(
				{
					"kind": "river",
					"mouth": Vector2i(j % map.width, j / map.width),
					"flow": map.river_flow[j],
					"length": length[j],
					"into": "river",
					"tributary_of": Vector2i(p % map.width, p / map.width),
					"level": level + 1,
					"points": _stem(map, j, upstream, on_stem),
					"name": ""
				}
			)


static func _stem(map, start: int, upstream: PackedInt32Array, on_stem: PackedByteArray) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := start
	while c >= 0 and on_stem[c] == 0:
		on_stem[c] = 1
		pts.append(Vector2(c % map.width, c / map.width) + Vector2(0.5, 0.5))
		c = upstream[c]
	return pts


# ---------------------------------------------------------------- подписи


## Место (в координатах клеток) и угол подписи для объектов, у которых их ещё нет.
static func _place_labels(g) -> void:
	var map = g.map
	for f in map.features:
		if not f.has("label_angle"):
			f["label_angle"] = 0.0
		if f.has("label"):
			continue
		match f["kind"]:
			"continent", "lake":
				f["label"] = Vector2(f["center"]) + Vector2(0.5, 0.5)
			"range":
				var pts: PackedVector2Array = f["points"]
				f["label"] = pts[pts.size() / 2]
				f["label_angle"] = _readable_angle(pts[pts.size() - 1] - pts[0])
			"river":
				var pts: PackedVector2Array = f["points"]
				var a := pts[clampi(int(pts.size() * (0.5 - RIVER_LABEL_SPAN)), 0, pts.size() - 1)]
				var b := pts[clampi(int(pts.size() * (0.5 + RIVER_LABEL_SPAN)), 0, pts.size() - 1)]
				f["label"] = pts[pts.size() / 2]
				f["label_angle"] = _readable_angle(b - a)
			_:
				f["label"] = Vector2(map.width, map.height) * 0.5


## Угол надписи вдоль направления, но так, чтобы текст не читался вверх ногами.
static func _readable_angle(dir: Vector2) -> float:
	if dir.length_squared() < 0.0001:
		return 0.0
	var a := dir.angle()
	if a > PI / 2.0:
		a -= PI
	elif a < -PI / 2.0:
		a += PI
	return a


# ---------------------------------------------------------------- названия


## Древний язык мира и названия всех объектов на нём (уникальные, через один реестр).
## Семья древнего языка выбирается по seed (решение владельца 21.12): каждый мир звучит по-своему.
static func _give_names(g) -> void:
	var map = g.map
	var lang = Language.generate(ancient_family(g.rng), g.rng)
	map.languages[map.LANGUAGE_ANCIENT] = lang
	var names = NameGenerator.new(lang, g.rng)
	for kind in NAME_KINDS:
		var name_kind: String = NAME_KINDS[kind]
		for f in map.features:
			if f["kind"] != kind:
				continue
			var name: String = names.generate(name_kind)
			f["name"] = name
			f["title"] = Language.title(name_kind, name)
			f["language"] = map.LANGUAGE_ANCIENT
			f["year"] = ANCIENT_YEAR


## Языковая семья древнего языка мира — одна из Families.IDS, по rng мира.
static func ancient_family(rng: RandomNumberGenerator) -> String:
	return Families.IDS[rng.randi_range(0, Families.IDS.size() - 1)]


# ---------------------------------------------------------------- помощники


## Связные области клеток, для которых pred(i) истинно.
static func _components(w: int, h: int, pred: Callable, dirs: Array) -> Array:
	var seen := PackedByteArray()
	seen.resize(w * h)
	var out: Array = []
	for start in w * h:
		if seen[start] == 1 or not pred.call(start):
			continue
		var cells := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < cells.size():
			var c := cells[head]
			head += 1
			for d in dirs:
				var nx: int = c % w + d.x
				var ny: int = c / w + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if seen[ni] == 0 and pred.call(ni):
					seen[ni] = 1
					cells.append(ni)
		out.append(cells)
	return out


## Клетка области, ближайшая к её центру тяжести (чтобы подпись не попала мимо, например, у кольца).
static func _central_cell(map, comp: PackedInt32Array) -> Vector2:
	var sum := Vector2.ZERO
	for c in comp:
		sum += Vector2(c % map.width, c / map.width)
	var mid := sum / float(comp.size())
	var best := comp[0]
	var best_d := INF
	for c in comp:
		var d := Vector2(c % map.width, c / map.width).distance_squared_to(mid)
		if d < best_d:
			best_d = d
			best = c
	return Vector2(best % map.width, best / map.width) + Vector2(0.5, 0.5)

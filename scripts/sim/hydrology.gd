extends RefCounted
## Реки и озёра.
## 1. «Затопление от моря» (priority-flood): обходим сушу от берега вверх, всегда с самой низкой клетки.
##    Каждая клетка запоминает, откуда к ней пришли, — туда из неё и стекает вода. Так вода с любой
##    клетки суши по цепочке доходит до моря, и каждый шаг идёт вниз.
## 2. Низины, откуда воде некуда стечь (клетка ниже соседей, через которых её достигли): большие и
##    глубокие становятся озёрами, мелкие ямки засыпаются до уровня перелива.
## 3. Расход воды: каждая клетка даёт дождь по своей влажности, всё стекает вниз и суммируется.
##    Там, где расход больше порога, — река. Чем больше расход, тем шире река.
## Без узлов Godot.

const RegionCenter = preload("res://scripts/sim/region_center.gd")

const FILL_STEP := 0.00002  # на столько засыпанная ямка выше клетки, через которую сливается
const LAKE_MIN_CELLS := 10  # меньшие низины засыпаются, а не становятся озёрами
const LAKE_MIN_DEPTH := 0.004  # и слишком мелкие тоже
const LAKE_MAX_CELLS := 700  # огромные котловины остаются сухими равнинами (как бессточные впадины)
const RAIN_MOUNTAIN_BONUS := 1.5  # в горах дождя больше: реки начинаются там
const RIVER_MIN_FLOW_PER_CELLS := 0.00055  # порог реки: столько «клеток дождя» на каждую клетку карты
const RIVER_MIN_FLOW := 25.0  # но не меньше этого
const MAJOR_RIVER_LENGTH := 12  # реки короче (в клетках от истока до устья) не попадают в список объектов

const DIRS := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1)
]


static func generate(g) -> void:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var n: int = w * h
	var ocean: PackedByteArray = g.ocean
	var heights: PackedFloat32Array = map.heights

	# --- 1. Затопление от моря (двоичная куча по высоте) ---
	var filled := heights.duplicate()
	var closed := PackedByteArray()
	closed.resize(n)
	var pit := PackedByteArray()
	pit.resize(n)
	var parent := PackedInt32Array()
	parent.resize(n)
	parent.fill(map.NO_CELL)
	var order := PackedInt32Array()  # порядок обхода: от моря вверх по течению
	order.resize(n)
	var order_len := 0
	var heap_key := PackedFloat32Array()
	var heap_val := PackedInt32Array()
	heap_key.resize(n)
	heap_val.resize(n)
	var heap_size := 0
	for i in n:
		if ocean[i] == 1:
			closed[i] = 1
	# Начинаем с морских клеток у берега.
	for i in n:
		if ocean[i] != 1:
			continue
		var cx := i % w
		var cy := i / w
		var coastal := false
		for d in DIRS:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx >= 0 and ny >= 0 and nx < w and ny < h and ocean[ny * w + nx] == 0:
				coastal = true
				break
		if coastal:
			heap_size = _heap_push(heap_key, heap_val, heap_size, filled[i], i)
	while heap_size > 0:
		var c := heap_val[0]
		var key := heap_key[0]
		heap_size = _heap_pop(heap_key, heap_val, heap_size)
		var cx := c % w
		var cy := c / w
		for d in DIRS:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if closed[ni] == 1:
				continue
			closed[ni] = 1
			parent[ni] = c
			if heights[ni] <= key:
				# Ниже уровня, с которого пришли: вода тут застаивается.
				pit[ni] = 1
				filled[ni] = key + FILL_STEP
				if filled[ni] <= key:  # точности float32 не хватило
					filled[ni] = key + FILL_STEP * 10.0
			order[order_len] = ni
			order_len += 1
			heap_size = _heap_push(heap_key, heap_val, heap_size, filled[ni], ni)

	# --- 2. Озёра и засыпанные ямки ---
	var lakes: Array = []
	var comp_queue := PackedInt32Array()
	comp_queue.resize(n)
	var seen := PackedByteArray()
	seen.resize(n)
	for start in n:
		if pit[start] == 0 or seen[start] == 1:
			continue
		var head := 0
		var tail := 0
		comp_queue[tail] = start
		tail += 1
		seen[start] = 1
		var min_bed := INF
		var max_level := -INF
		while head < tail:
			var c := comp_queue[head]
			head += 1
			min_bed = minf(min_bed, heights[c])
			max_level = maxf(max_level, filled[c])
			var cx := c % w
			var cy := c / w
			for d in DIRS:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if pit[ni] == 1 and seen[ni] == 0:
					seen[ni] = 1
					comp_queue[tail] = ni
					tail += 1
		var is_lake := tail >= LAKE_MIN_CELLS and tail <= LAKE_MAX_CELLS and max_level - min_bed >= LAKE_MIN_DEPTH
		for k in tail:
			var c := comp_queue[k]
			if is_lake:
				map.water[c] = map.WATER_LAKE
			else:
				heights[c] = filled[c]
		if is_lake:
			lakes.append(comp_queue.slice(0, tail))
	# Дно озера не выше самого низкого берега (через него озеро и переливается).
	for lake in lakes:
		var level := INF
		for c in lake:
			var cx: int = c % w
			var cy: int = c / w
			for d in DIRS:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and map.water[ny * w + nx] == map.WATER_NONE:
					level = minf(level, heights[ny * w + nx])
		for c in lake:
			heights[c] = minf(heights[c], level - FILL_STEP)

	# --- 3. Расход воды и реки ---
	var elev: PackedFloat32Array = g.elevation
	var flow: PackedFloat32Array = map.river_flow
	for i in n:
		flow[i] = 0.0
	for k in range(order_len - 1, -1, -1):
		var c := order[k]
		flow[c] += map.moisture[c] * (1.0 + RAIN_MOUNTAIN_BONUS * maxf(elev[c], 0.0))
		var p := parent[c]
		if p >= 0 and ocean[p] == 0:
			flow[p] += flow[c]
	var threshold := maxf(RIVER_MIN_FLOW, RIVER_MIN_FLOW_PER_CELLS * n)
	map.river_min_flow = threshold
	for i in n:
		map.flow_to[i] = parent[i] if ocean[i] == 0 else map.NO_CELL
		if ocean[i] == 0 and map.water[i] == map.WATER_NONE and flow[i] >= threshold:
			map.water[i] = map.WATER_RIVER
	map.heights = heights
	g.flow_order = order.slice(0, order_len)


## Реки (по устьям) и озёра для списка географических объектов.
static func collect_features(g) -> Array:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var n: int = w * h
	var out := []
	# Длина реки от самого дальнего истока: обходим от истоков вниз по течению.
	var order: PackedInt32Array = g.flow_order
	var length := PackedInt32Array()
	length.resize(n)
	for k in range(order.size() - 1, -1, -1):
		var c := order[k]
		if (map.water[c] & map.WATER_RIVER) == 0:
			continue
		length[c] += 1
		var p: int = map.flow_to[c]
		if p >= 0 and (map.water[p] & map.WATER_RIVER) != 0:
			length[p] = maxi(length[p], length[c])
	for i in n:
		if (map.water[i] & map.WATER_RIVER) == 0:
			continue
		var p: int = map.flow_to[i]
		if p >= 0 and (map.water[p] & map.WATER_RIVER) != 0:
			continue  # не устье
		if length[i] < MAJOR_RIVER_LENGTH:
			continue
		out.append(
			{
				"kind": "river",
				"mouth": Vector2i(i % w, i / w),
				"flow": map.river_flow[i],
				"length": length[i],
				"into": "lake" if p >= 0 and (map.water[p] & map.WATER_LAKE) != 0 else "sea",
				"name": ""
			}
		)
	# Озёра: связные области клеток озера.
	var seen := PackedByteArray()
	seen.resize(n)
	var queue := PackedInt32Array()
	queue.resize(n)
	for start in n:
		if (map.water[start] & map.WATER_LAKE) == 0 or seen[start] == 1:
			continue
		var head := 0
		var tail := 0
		queue[tail] = start
		tail += 1
		seen[start] = 1
		var sum := Vector2.ZERO
		while head < tail:
			var c := queue[head]
			head += 1
			sum += Vector2(c % w, c / w)
			for d in DIRS:
				var nx: int = c % w + d.x
				var ny: int = c / w + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if seen[ni] == 0 and (map.water[ni] & map.WATER_LAKE) != 0:
					seen[ni] = 1
					queue[tail] = ni
					tail += 1
		# Подпись — в самой глубокой клетке озера: у изогнутого озера центр тяжести лежит на суше (#64).
		var label := RegionCenter.deepest_cell(queue.slice(0, tail), w)
		(
			out
			. append(
				{
					"kind": "lake",
					"cells": tail,
					"center": Vector2i((sum / float(tail)).round()),
					"label": label,
					"name": "",
				}
			)
		)
	return out


static func _heap_push(keys: PackedFloat32Array, vals: PackedInt32Array, size: int, key: float, val: int) -> int:
	var i := size
	while i > 0:
		var p := (i - 1) >> 1
		if keys[p] <= key:
			break
		keys[i] = keys[p]
		vals[i] = vals[p]
		i = p
	keys[i] = key
	vals[i] = val
	return size + 1


static func _heap_pop(keys: PackedFloat32Array, vals: PackedInt32Array, size: int) -> int:
	size -= 1
	if size == 0:
		return 0
	var key := keys[size]
	var val := vals[size]
	var i := 0
	while true:
		var l := i * 2 + 1
		if l >= size:
			break
		var r := l + 1
		var m := l
		if r < size and keys[r] < keys[l]:
			m = r
		if keys[m] >= key:
			break
		keys[i] = keys[m]
		vals[i] = vals[m]
		i = m
	keys[i] = key
	vals[i] = val
	return size

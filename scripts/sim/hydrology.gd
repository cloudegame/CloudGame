extends RefCounted
## Реки и озёра.
## 1. «Затопление от моря» (priority-flood): обходим сушу от берега вверх, всегда с самой низкой клетки.
##    Каждая клетка запоминает, откуда к ней пришли, — туда из неё и стекает вода. Так вода с любой
##    клетки суши по цепочке доходит до моря, и каждый шаг идёт вниз.
## 2. Низины, откуда воде некуда стечь (клетка ниже соседей, через которых её достигли): большие и
##    глубокие становятся озёрами, мелкие ямки засыпаются до уровня перелива.
## 3. Расход воды: каждая клетка даёт дождь по своей влажности, всё стекает вниз и суммируется.
##    Там, где расход больше порога, — река. Чем больше расход, тем шире река.
## 4. Бессточные озёра (#55): если приток в озеро меньше испарения с его глади (сухо и жарко),
##    вода из озера не вытекает — озеро солёное, уровень ниже (оно меньше котловины), а осушенное
##    дно котловины — солончак. Совсем маленький приток — котловина высохла целиком: только солончак.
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
# Испарение с клетки озера (в тех же «клетках дождя», что и расход): EVAP_BASE × сухость × тепло.
const EVAP_BASE := 7.0
const EVAP_DRY_MOISTURE := 0.5  # при такой влажности и выше испарение не больше дождя (сухость 0)
const EVAP_WARM_T := Vector2(-5.0, 20.0)  # тепло 0…1 между этими температурами (°C), дальше растёт до EVAP_WARM_MAX
const EVAP_WARM_MAX := 1.2
const SALT_BALANCE := 1.0  # приток / испарение ниже этого — озеро бессточное и солёное
const DRY_BALANCE := 0.3  # ниже этого — котловина пересохла: только солончак
const SALT_LAKE_SHRINK := 0.8  # солёное озеро занимает долю котловины = баланс × это (уровень ниже)
const SALT_LAKE_MIN_CELLS := 3  # солёное озеро меньше этого не остаётся — котловина сухая
const ENDORHEIC_PASSES := 4  # сколько раз пересчитывать расход: бессточное озеро выше по течению
## уменьшает приток в озёра ниже (обычно хватает 2 проходов)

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

	# --- 3. Расход воды; 4. бессточные озёра ---
	var region := PackedInt32Array()  # номер котловины озера в клетке (индекс в lakes), -1 — нет
	region.resize(n)
	region.fill(-1)
	for li in lakes.size():
		for c in lakes[li]:
			region[c] = li
	var evap := PackedFloat32Array()  # испарение с глади каждого озера
	evap.resize(lakes.size())
	for li in lakes.size():
		for c in lakes[li]:
			evap[li] += evaporation(map.moisture[c], map.temperature[c])
	var elev: PackedFloat32Array = g.elevation
	var flow: PackedFloat32Array = map.river_flow
	var closed_lake := PackedByteArray()  # 1 — озеро бессточное: из него вода не вытекает
	closed_lake.resize(lakes.size())
	var balance := PackedFloat32Array()
	balance.resize(lakes.size())
	var changed := true
	var passes := 0
	while changed and passes < ENDORHEIC_PASSES:
		var inflow := _accumulate_flow(map, order, order_len, parent, ocean, elev, region, closed_lake, flow)
		passes += 1
		changed = false
		for li in lakes.size():
			balance[li] = inflow[li] / maxf(evap[li], 1e-6)
			if closed_lake[li] == 0 and balance[li] < SALT_BALANCE:
				closed_lake[li] = 1
				changed = true
	if changed:
		# На последнем проходе появились новые бессточные озёра: сток ниже них пересчитать ещё раз
		# (баланс уже решённых озёр не трогаем — их приток от этого только уменьшается).
		_accumulate_flow(map, order, order_len, parent, ocean, elev, region, closed_lake, flow)
	_shrink_closed_lakes(map, lakes, closed_lake, balance)
	var threshold := maxf(RIVER_MIN_FLOW, RIVER_MIN_FLOW_PER_CELLS * n)
	map.river_min_flow = threshold
	for i in n:
		map.flow_to[i] = parent[i] if ocean[i] == 0 else map.NO_CELL
		var dry_bed: bool = map.salt_flat[i] == 1
		if ocean[i] == 0 and map.water[i] == map.WATER_NONE and not dry_bed and flow[i] >= threshold:
			map.water[i] = map.WATER_RIVER
	map.heights = heights
	g.flow_order = order.slice(0, order_len)


## Испарение с клетки озера (в «клетках дождя») по влажности и температуре климата.
static func evaporation(moisture: float, temperature: float) -> float:
	var dry := clampf((EVAP_DRY_MOISTURE - moisture) / EVAP_DRY_MOISTURE, 0.0, 1.0)
	var warm := clampf((temperature - EVAP_WARM_T.x) / (EVAP_WARM_T.y - EVAP_WARM_T.x), 0.0, EVAP_WARM_MAX)
	return EVAP_BASE * dry * warm


## Расход воды по всей карте (от истоков вниз по течению). Из бессточного озера вода дальше не идёт.
## Возвращает приток в каждое озеро (всё, что дошло до его выходов, вместе с дождём на гладь).
static func _accumulate_flow(
	map,
	order: PackedInt32Array,
	order_len: int,
	parent: PackedInt32Array,
	ocean: PackedByteArray,
	elev: PackedFloat32Array,
	region: PackedInt32Array,
	closed_lake: PackedByteArray,
	flow: PackedFloat32Array
) -> PackedFloat32Array:
	var inflow := PackedFloat32Array()
	inflow.resize(closed_lake.size())
	for i in flow.size():
		flow[i] = 0.0
	for k in range(order_len - 1, -1, -1):
		var c := order[k]
		flow[c] += map.moisture[c] * (1.0 + RAIN_MOUNTAIN_BONUS * maxf(elev[c], 0.0))
		var p := parent[c]
		var li := region[c]
		if li >= 0 and (p < 0 or region[p] != li):
			# Выход из котловины озера: всё, что в неё стекло.
			inflow[li] += flow[c]
			if closed_lake[li] == 1:
				continue
		if p >= 0 and ocean[p] == 0:
			flow[p] += flow[c]
	return inflow


## Бессточные озёра: вода остаётся в самых глубоких клетках котловины (доля по балансу), остальное дно —
## солончак; при совсем малом притоке озера нет, вся котловина — солончак. Список озёр — в map.lakes.
static func _shrink_closed_lakes(map, lakes: Array, closed_lake: PackedByteArray, balance: PackedFloat32Array) -> void:
	map.lakes.clear()
	map.lake_id.fill(-1)
	for li in lakes.size():
		var cells: PackedInt32Array = lakes[li]
		var keep := cells.size()
		if closed_lake[li] == 1:
			keep = int(floor(cells.size() * balance[li] * SALT_LAKE_SHRINK))
			if balance[li] < DRY_BALANCE or keep < SALT_LAKE_MIN_CELLS:
				keep = 0
		var sorted := Array(cells)
		if keep < cells.size():
			# Самые глубокие клетки — первыми (при равной высоте — по номеру клетки: детерминированно).
			sorted.sort_custom(
				func(a: int, b: int) -> bool:
					return map.heights[a] < map.heights[b] or (map.heights[a] == map.heights[b] and a < b)
			)
		var water_cells := PackedInt32Array()
		for k in sorted.size():
			var c: int = sorted[k]
			if k < keep:
				water_cells.append(c)
			else:
				map.water[c] = map.WATER_NONE
				map.salt_flat[c] = 1
		if keep == 0:
			continue
		var id: int = map.lakes.size()
		for c in water_cells:
			map.lake_id[c] = id
		(
			map
			. lakes
			. append(
				{
					"cells": water_cells,
					"basin": cells.size(),
					"salt": closed_lake[li] == 1,
					"balance": balance[li],
					"fullness": 1.0,
				}
			)
		)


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
					"salt": map.is_salt_lake(start),  # бессточное солёное озеро (#55)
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

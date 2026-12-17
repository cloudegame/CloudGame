extends RefCounted
## Моря, заливы и океаны: морская вода делится на области, у каждой — граница (клетки) и место под название.
## 1. «Закрытость» воды: из точки во все стороны пускаем лучи и считаем, какая доля упирается в сушу.
##    Считаем на грубой сетке (быстро) и сглаженно переносим на клетки.
## 2. Сильно закрытая вода — заливы (маленькие) и внутренние моря (большие).
##    Далёкая от суши открытая вода — океаны. Остальное (прибрежная вода, проливы между континентами)
##    делится на окраинные моря примерно равного размера.
## 3. Мелкие обрывки присоединяются к соседней области. Каждая клетка моря принадлежит ровно одной области.
## 4. Моря меньше SEA_MIN_AREA сливаются с соседней областью (с которой у них самая длинная граница):
##    на карте несколько крупных морей, а не десятки мелких (#59).
## Без узлов Godot. Случайность не нужна: деление зависит только от формы берегов.

const SAMPLE_STEP := 4  # шаг грубой сетки для оценки закрытости, клеток
const RAY_COUNT := 16  # лучей из каждой точки
const RAY_LENGTH := 40.0  # длина луча, клеток
const RAY_STEP := 2.0  # шаг по лучу, клеток
const BAY_ENCLOSURE := 0.62  # с такой закрытости вода — залив или внутреннее море
const OPEN_MAX_ENCLOSURE := 0.4  # открытый океан не бывает закрытее этого
const OPEN_OCEAN_DIST := 12  # открытый океан не ближе к суше, клеток
const BAY_MIN_CELLS := 60  # меньший закрытый участок — не отдельный залив
const BAY_MAX_CELLS := 1500  # больший закрытый участок — внутреннее море, а не залив
const OCEAN_MIN_CELLS := 2500  # меньший участок открытой воды — не океан, а часть моря
const SEA_MIN_CELLS := 1200  # меньший прибрежный участок присоединяется к соседнему
const SEA_SPACING := 260  # окраинные моря примерно такого поперечника, клеток
const SEA_MIN_AREA := 2000  # меньшее море сливается с соседней областью (заливы не трогаем), клеток

const KIND_OCEAN := "ocean"
const KIND_SEA := "sea"
const KIND_BAY := "bay"

const CLASS_NONE := 0  # не море
const CLASS_CLOSED := 1
const CLASS_OPEN := 2
const CLASS_MARGINAL := 3

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]


## Разделить море карты на области: заполнить map.sea_region и вернуть список объектов
## {"kind", "region", "cells", "label"}. g — генератор мира (нужны map и dist_to_ocean).
static func generate(g) -> Array:
	var map = g.map
	var w: int = map.width
	var h: int = map.height
	var n: int = w * h
	var enclosure := _enclosure(map, g.dist_to_ocean)
	var cls := PackedByteArray()
	cls.resize(n)
	for i in n:
		if (map.water[i] & map.WATER_SEA) == 0:
			continue
		if enclosure[i] >= BAY_ENCLOSURE:
			cls[i] = CLASS_CLOSED
		elif g.dist_to_ocean[i] > OPEN_OCEAN_DIST and enclosure[i] < OPEN_MAX_ENCLOSURE:
			cls[i] = CLASS_OPEN
		else:
			cls[i] = CLASS_MARGINAL
	var region := PackedInt32Array()
	region.resize(n)
	region.fill(-1)
	var kinds: Array = []
	# Заливы и внутренние моря.
	for comp in _components(cls, CLASS_CLOSED, w, h):
		if comp.size() >= BAY_MIN_CELLS:
			kinds.append(KIND_BAY if comp.size() <= BAY_MAX_CELLS else KIND_SEA)
			for c in comp:
				region[c] = kinds.size() - 1
	# Океаны; маленькие участки открытой воды отходят к прибрежной.
	for comp in _components(cls, CLASS_OPEN, w, h):
		if comp.size() >= OCEAN_MIN_CELLS:
			kinds.append(KIND_OCEAN)
			for c in comp:
				region[c] = kinds.size() - 1
		else:
			for c in comp:
				cls[c] = CLASS_MARGINAL
	# Окраинные моря: большие прибрежные участки делим на части примерно одного размера.
	for comp in _components(cls, CLASS_MARGINAL, w, h):
		if comp.size() >= SEA_MIN_CELLS:
			_split_into_seas(comp, region, kinds, w, h)
	_absorb_leftovers(map, region, kinds)
	_merge_small_seas(map, region, kinds)
	map.sea_region = region
	return _region_features(map, region, kinds)


## Закрытость воды в каждой клетке: доля лучей, упёршихся в сушу (у суши — 1).
## dist_to_land — у клеток моря расстояние до суши (клеток): из далёкой от суши воды луч сушу не найдёт.
static func _enclosure(map, dist_to_land: PackedInt32Array) -> PackedFloat32Array:
	var w: int = map.width
	var h: int = map.height
	var gw := w / SAMPLE_STEP + 2
	var gh := h / SAMPLE_STEP + 2
	var grid := PackedFloat32Array()
	grid.resize(gw * gh)
	# Смещения точек каждого луча (в клетках) считаем один раз.
	var steps := int(RAY_LENGTH / RAY_STEP)
	var ray_dx := PackedInt32Array()
	var ray_dy := PackedInt32Array()
	for k in RAY_COUNT:
		var a := TAU * k / RAY_COUNT
		for s in range(1, steps + 1):
			ray_dx.append(int(round(cos(a) * s * RAY_STEP)))
			ray_dy.append(int(round(sin(a) * s * RAY_STEP)))
	for gy in gh:
		for gx in gw:
			var x := mini(gx * SAMPLE_STEP, w - 1)
			var y := mini(gy * SAMPLE_STEP, h - 1)
			if (map.water[y * w + x] & map.WATER_SEA) == 0:
				grid[gy * gw + gx] = 1.0
				continue
			if dist_to_land[y * w + x] > RAY_LENGTH + 1.0:
				continue  # суша дальше любого луча: закрытость 0
			var hits := 0
			for k in RAY_COUNT:
				for s in steps:
					var px := x + ray_dx[k * steps + s]
					var py := y + ray_dy[k * steps + s]
					if px < 0 or py < 0 or px >= w or py >= h:
						break  # ушёл за край карты — там открытое море
					if (map.water[py * w + px] & map.WATER_SEA) == 0:
						hits += 1
						break
			grid[gy * gw + gx] = float(hits) / RAY_COUNT
	var out := PackedFloat32Array()
	out.resize(w * h)
	for y in h:
		var fy := float(y) / SAMPLE_STEP
		var y0 := int(fy)
		var ty := fy - y0
		for x in w:
			var fx := float(x) / SAMPLE_STEP
			var x0 := int(fx)
			var tx := fx - x0
			var a := lerpf(grid[y0 * gw + x0], grid[y0 * gw + x0 + 1], tx)
			var b := lerpf(grid[(y0 + 1) * gw + x0], grid[(y0 + 1) * gw + x0 + 1], tx)
			out[y * w + x] = lerpf(a, b, ty)
	return out


## Связные (по 4 соседям) участки клеток класса value. Порядок обхода — по индексу клетки.
static func _components(cls: PackedByteArray, value: int, w: int, h: int) -> Array:
	var seen := PackedByteArray()
	seen.resize(w * h)
	var out: Array = []
	for start in w * h:
		if cls[start] != value or seen[start] == 1:
			continue
		var cells := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < cells.size():
			var c := cells[head]
			head += 1
			var cx := c % w
			var cy := c / w
			for d in DIRS4:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if seen[ni] == 0 and cls[ni] == value:
					seen[ni] = 1
					cells.append(ni)
		out.append(cells)
	return out


## Разбить участок на моря: центры ставим по очереди в самую далёкую от уже поставленных клетку
## (пока такие клетки дальше SEA_SPACING / 2), каждая клетка отходит к ближайшему центру.
static func _split_into_seas(comp: PackedInt32Array, region: PackedInt32Array, kinds: Array, w: int, h: int) -> void:
	var local := PackedInt32Array()  # номер клетки внутри участка или -1
	local.resize(w * h)
	local.fill(-1)
	for k in comp.size():
		local[comp[k]] = k
	var dist := PackedInt32Array()
	dist.resize(comp.size())
	dist.fill(1 << 30)
	var label := PackedInt32Array()
	label.resize(comp.size())
	var seed_k := 0
	var queue := PackedInt32Array()
	while true:
		var id := kinds.size()
		kinds.append(KIND_SEA)
		dist[seed_k] = 0
		label[seed_k] = id
		queue.resize(0)
		queue.append(seed_k)
		var head := 0
		while head < queue.size():
			var k := queue[head]
			head += 1
			var c := comp[k]
			var cx := c % w
			var cy := c / w
			for d in DIRS4:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var nk := local[ny * w + nx]
				if nk >= 0 and dist[nk] > dist[k] + 1:
					dist[nk] = dist[k] + 1
					label[nk] = id
					queue.append(nk)
		var far := 0
		for k in comp.size():
			if dist[k] > dist[far]:
				far = k
		if dist[far] * 2 < SEA_SPACING:
			break
		seed_k = far
	for k in comp.size():
		region[comp[k]] = label[k]


## Клетки моря без области присоединяются к соседней области (по 4 соседям, волной).
## Если у целого участка моря нет ни одной области (крошечный мир), он сам становится морем.
static func _absorb_leftovers(map, region: PackedInt32Array, kinds: Array) -> void:
	var w: int = map.width
	var h: int = map.height
	var n := w * h
	var queue := PackedInt32Array()
	for i in n:
		if region[i] >= 0:
			queue.append(i)
	var head := 0
	while true:
		while head < queue.size():
			var c := queue[head]
			head += 1
			var cx := c % w
			var cy := c / w
			for d in DIRS4:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni := ny * w + nx
				if region[ni] < 0 and (map.water[ni] & map.WATER_SEA) != 0:
					region[ni] = region[c]
					queue.append(ni)
		var orphan := -1
		for i in n:
			if region[i] < 0 and (map.water[i] & map.WATER_SEA) != 0:
				orphan = i
				break
		if orphan < 0:
			break
		kinds.append(KIND_SEA)
		region[orphan] = kinds.size() - 1
		queue.append(orphan)


## Слить мелкие моря с соседями: море меньше SEA_MIN_AREA целиком отходит к соседней области,
## с которой у него самая длинная граница. Сначала сливаются самые маленькие; размер соседа растёт,
## поэтому повторяем, пока есть что сливать. Море без соседей (отдельный водоём) остаётся как есть.
static func _merge_small_seas(map, region: PackedInt32Array, kinds: Array) -> void:
	var w: int = map.width
	var h: int = map.height
	var cells: Array = []  # клетки каждой области (PackedInt32Array)
	for r in kinds.size():
		cells.append(PackedInt32Array())
	for i in w * h:
		if region[i] >= 0:
			cells[region[i]].append(i)
	var stuck := {}  # моря без соседей: их больше не проверяем
	while true:
		var smallest := -1
		for r in kinds.size():
			var size: int = cells[r].size()
			if kinds[r] != KIND_SEA or size == 0 or size >= SEA_MIN_AREA or stuck.has(r):
				continue
			if smallest < 0 or size < cells[smallest].size():
				smallest = r
		if smallest < 0:
			return
		# Длина общей границы с каждым соседом.
		var border := {}
		for i in cells[smallest]:
			var x: int = i % w
			var y: int = i / w
			for d in DIRS4:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var nr := region[ny * w + nx]
				if nr >= 0 and nr != smallest:
					border[nr] = border.get(nr, 0) + 1
		var target := -1
		for nr in border:
			if target < 0 or border[nr] > border[target] or (border[nr] == border[target] and nr < target):
				target = nr
		if target < 0:
			stuck[smallest] = true
			continue
		for i in cells[smallest]:
			region[i] = target
		cells[target].append_array(cells[smallest])
		cells[smallest] = PackedInt32Array()


## Объекты областей. Место подписи — клетка, дальше всех от границы области («полюс недоступности»).
static func _region_features(map, region: PackedInt32Array, kinds: Array) -> Array:
	var w: int = map.width
	var h: int = map.height
	var n := w * h
	var depth := PackedInt32Array()
	depth.resize(n)
	depth.fill(-1)
	var queue := PackedInt32Array()
	for i in n:
		if region[i] < 0:
			continue
		var x := i % w
		var y := i / w
		var edge := x == 0 or y == 0 or x == w - 1 or y == h - 1
		if not edge:
			for d in DIRS4:
				if region[(y + d.y) * w + x + d.x] != region[i]:
					edge = true
					break
		if edge:
			depth[i] = 0
			queue.append(i)
	var head := 0
	while head < queue.size():
		var c := queue[head]
		head += 1
		var cx := c % w
		var cy := c / w
		for d in DIRS4:
			var nx: int = cx + d.x
			var ny: int = cy + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if depth[ni] < 0 and region[ni] == region[c]:
				depth[ni] = depth[c] + 1
				queue.append(ni)
	var cells := PackedInt32Array()
	cells.resize(kinds.size())
	var best := PackedInt32Array()
	best.resize(kinds.size())
	best.fill(-1)
	for i in n:
		var r := region[i]
		if r < 0:
			continue
		cells[r] += 1
		if best[r] < 0 or depth[i] > depth[best[r]]:
			best[r] = i
	var out: Array = []
	for r in kinds.size():
		if cells[r] == 0:
			continue  # область целиком поглощена соседями (не бывает, но на всякий случай)
		out.append(
			{
				"kind": kinds[r],
				"region": r,
				"cells": cells[r],
				"label": Vector2(best[r] % w, best[r] / w) + Vector2(0.5, 0.5),
				"label_angle": 0.0,
				"name": ""
			}
		)
	return out

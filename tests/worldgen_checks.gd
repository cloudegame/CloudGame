extends RefCounted
## Проверки и замеры сгенерированного мира. Общие для быстрых тестов (run_tests.gd)
## и медленного отчёта по 50 мирам (worldgen_report.gd). Только читают карту, ничего не меняют.

const WorldMap = preload("res://scripts/sim/world_map.gd")
const Climate = preload("res://scripts/sim/climate.gd")

const DIRS4 := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIRS8 := [
	Vector2i(1, 0),
	Vector2i(-1, 0),
	Vector2i(0, 1),
	Vector2i(0, -1),
	Vector2i(1, 1),
	Vector2i(-1, 1),
	Vector2i(1, -1),
	Vector2i(-1, -1),
]

# Пороги «странного мира».
const MIN_LAND := 0.15  # суши меньше — почти пустой мир
const MAX_LAND := 0.55  # суши больше — почти нет воды
const POLAR_LAT := 72.0  # ближе к полюсам (|широта| больше) — холодные края карты
const EQUATOR_LAT := 20.0  # ближе к экватору — жаркий пояс
const MISPLACED_SHARE := 0.01  # биом не на своём месте, если таких клеток больше 1% суши зоны
const SHELF_NEAR := 5  # мелководье: клетки моря не дальше стольких клеток от суши (шельф генератора)


## Все замеры одного мира. sea_level — уровень моря из параметров мира.
static func analyze(m, sea_level: float) -> Dictionary:
	var r := {}
	var n: int = m.cell_count()
	var land := 0
	var biome_cells := PackedInt32Array()
	biome_cells.resize(WorldMap.BIOME_COUNT)
	for i in n:
		if (m.water[i] & (WorldMap.WATER_SEA | WorldMap.WATER_LAKE)) == 0:
			land += 1
			biome_cells[m.biome[i]] += 1
	r["land"] = float(land) / float(n)
	var shares := {}
	for b in range(1, WorldMap.BIOME_COUNT):
		shares[b] = float(biome_cells[b]) / maxf(1.0, float(land))
	r["biomes"] = shares
	var rivers: Array = m.features_of("river")
	var len_sum := 0
	for f in rivers:
		len_sum += int(f["length"])
	r["rivers"] = rivers.size()
	r["river_len"] = float(len_sum) / maxf(1.0, float(rivers.size()))
	r["lakes"] = m.features_of("lake").size()
	r.merge(check_drainage(m))
	r.merge(check_lakes(m))
	r.merge(check_biome_zones(m))
	r.merge(continent_shapes(m))
	r.merge(shelf_shape(m, sea_level))
	return r


## Сток воды: из каждой клетки суши вода идёт вниз и по цепочке доходит до моря.
## uphill — клеток (не озёр и не солончаков), откуда вода течёт вверх или по ровному;
## dead_end — клеток суши, которым некуда стекать; river_dead_end — рек, кончившихся на суше
## (река, которая уходит в солончак бессточной котловины, #55, — не обрыв).
static func check_drainage(m) -> Dictionary:
	var uphill := 0
	var river_uphill := 0
	var dead_end := 0
	var river_dead_end := 0
	for i in m.cell_count():
		var wf: int = m.water[i]
		if (wf & WorldMap.WATER_SEA) != 0:
			continue
		var to: int = m.flow_to[i]
		if to < 0:
			dead_end += 1
			continue
		# Дно котловины — озеро или солончак высохшего бессточного озера (#55): там вода стоит, а не течёт.
		var is_lake: bool = (wf & WorldMap.WATER_LAKE) != 0 or m.salt_flat[i] == 1
		if not is_lake and m.heights[to] >= m.heights[i]:
			uphill += 1
			if (wf & WorldMap.WATER_RIVER) != 0:
				river_uphill += 1
		if (wf & WorldMap.WATER_RIVER) != 0 and m.water[to] == WorldMap.WATER_NONE and m.salt_flat[to] == 0:
			river_dead_end += 1
	# Цепочки стока доходят до моря (без петель): идём от каждой клетки, запоминая уже проверенные.
	var ok := PackedByteArray()
	ok.resize(m.cell_count())
	var loops := 0
	var path := PackedInt32Array()
	for start in m.cell_count():
		if ok[start] == 1 or (m.water[start] & WorldMap.WATER_SEA) != 0:
			continue
		path.clear()
		var c: int = start
		var good := false
		while path.size() <= m.cell_count():
			if c < 0:
				break
			if ok[c] == 1 or (m.water[c] & WorldMap.WATER_SEA) != 0:
				good = true
				break
			path.append(c)
			c = m.flow_to[c]
		if good:
			for p in path:
				ok[p] = 1
		elif c >= 0:
			loops += 1
			for p in path:
				ok[p] = 1  # не считать ту же петлю много раз
	var r := {"uphill": uphill, "river_uphill": river_uphill, "dead_end": dead_end}
	r["river_dead_end"] = river_dead_end
	r["loops"] = loops
	return r


## Озёра на склонах: дно озера выше самого низкого берега (вода бы вытекла).
static func check_lakes(m) -> Dictionary:
	var bad := 0
	var total := 0
	for lake in components(m, func(i): return (m.water[i] & WorldMap.WATER_LAKE) != 0):
		total += 1
		var bed := -INF
		var shore := INF
		for c in lake:
			bed = maxf(bed, m.heights[c])
			for d in DIRS8:
				var x: int = c % m.width + d.x
				var y: int = c / m.width + d.y
				if not m.in_bounds(x, y):
					continue
				var j: int = m.index(x, y)
				if (m.water[j] & (WorldMap.WATER_LAKE | WorldMap.WATER_SEA)) == 0:
					shore = minf(shore, m.heights[j])
		if bed > shore:
			bad += 1
	return {"lakes_on_slope": bad, "lake_bodies": total}


## Биомы не на своём месте: пустыня и широколиственный лес на холодном севере,
## тундра и тайга на жарком юге (горные снега не считаются — им можно быть где угодно).
static func check_biome_zones(m) -> Dictionary:
	var polar_land := 0
	var equator_land := 0
	var hot_polar := 0
	var cold_equator := 0
	var hot := [
		WorldMap.BIOME_HOT_DESERT, WorldMap.BIOME_JUNGLE, WorldMap.BIOME_SAVANNA, WorldMap.BIOME_BROADLEAF_FOREST
	]
	for y in m.height:
		var lat := absf(Climate.latitude(y, m.height))
		for x in m.width:
			var i: int = y * m.width + x
			var b: int = m.biome[i]
			if b == WorldMap.BIOME_NONE:
				continue
			if lat > POLAR_LAT:
				polar_land += 1
				if b in hot:
					hot_polar += 1
			elif lat < EQUATOR_LAT:
				equator_land += 1
				if b == WorldMap.BIOME_TUNDRA or b == WorldMap.BIOME_TAIGA:
					cold_equator += 1
	var hot_share := float(hot_polar) / maxf(1.0, float(polar_land))
	var cold_share := float(cold_equator) / maxf(1.0, float(equator_land))
	return {
		"hot_near_poles": hot_share,
		"cold_near_equator": cold_share,
		"polar_land": polar_land,
		"equator_land": equator_land,
	}


## Прямые широтные границы биомов (#197): граница между биомами «по климату» (тундра, тайга, леса, степь,
## пустыни, джунгли, саванна), которая идёт строго по одной строке карты на run_len клеток и больше.
## straight_share — доля таких границ среди всех границ этих биомов, longest_run — самая длинная, клеток.
static func straight_biome_borders(m, run_len: int) -> Dictionary:
	var climatic := PackedByteArray()
	climatic.resize(WorldMap.BIOME_COUNT)
	for b in [
		WorldMap.BIOME_TUNDRA,
		WorldMap.BIOME_TAIGA,
		WorldMap.BIOME_MIXED_FOREST,
		WorldMap.BIOME_BROADLEAF_FOREST,
		WorldMap.BIOME_STEPPE,
		WorldMap.BIOME_DESERT,
		WorldMap.BIOME_JUNGLE,
		WorldMap.BIOME_SAVANNA,
		WorldMap.BIOME_HOT_DESERT,
	]:
		climatic[b] = 1
	var w: int = m.width
	var total := 0
	var straight := 0
	var longest := 0
	for y in m.height - 1:
		var run := 0
		for x in w:
			var a: int = m.biome[y * w + x]
			var b: int = m.biome[(y + 1) * w + x]
			var edge := a != b and climatic[a] == 1 and climatic[b] == 1
			if x + 1 < w:
				var c: int = m.biome[y * w + x + 1]
				if a != c and climatic[a] == 1 and climatic[c] == 1:
					total += 1
			if edge:
				total += 1
				run += 1
			if not edge or x == w - 1:
				if run >= run_len:
					straight += run
				longest = maxi(longest, run)
				run = 0
	return {"straight_share": float(straight) / maxf(1.0, float(total)), "longest_run": longest}


## Форма континентов.
## coast_index — длина береговой линии (рёбра клеток) к длине берега «пиксельного круга» той же площади:
##   1.0 — круглое пятно, чем больше — тем изрезаннее берег.
## solidity — доля площади выпуклой оболочки, занятая сушей: 1.0 — выпуклое пятно без заливов,
##   у Земли заметно меньше (заливы, полуострова, внутренние моря).
## size_ratio — самый маленький континент к самому большому.
static func continent_shapes(m) -> Dictionary:
	var count := 0
	for f in m.features_of("continent"):
		count = maxi(count, int(f["id"]))
	var area := PackedInt32Array()
	var edges := PackedInt32Array()
	area.resize(count + 1)
	edges.resize(count + 1)
	var points: Array = []
	for k in count + 1:
		points.append(PackedVector2Array())
	for i in m.cell_count():
		var c: int = m.continent[i]
		if c == WorldMap.CONTINENT_NONE or c == WorldMap.ISLAND:
			continue
		area[c] += 1
		var x: int = i % m.width
		var y: int = i / m.width
		var border := false
		for d in DIRS4:
			var nx: int = x + d.x
			var ny: int = y + d.y
			if not m.in_bounds(nx, ny) or m.continent[m.index(nx, ny)] != c:
				edges[c] += 1
				border = true
		if border:
			points[c].append(Vector2(x, y))
	var coast := []
	var solid := []
	var smallest := INF
	var largest := 0.0
	for k in range(1, count + 1):
		var a := float(area[k])
		if a <= 0.0:
			continue
		smallest = minf(smallest, a)
		largest = maxf(largest, a)
		# У «пиксельного круга» радиуса r длина берега по рёбрам клеток ≈ 8r.
		coast.append(float(edges[k]) / (8.0 * sqrt(a / PI)))
		solid.append(a / maxf(1.0, _hull_area(points[k])))
	var ratio := smallest / maxf(1.0, largest) if coast.size() > 0 else 0.0
	return {"continents_found": coast.size(), "coast_index": coast, "solidity": solid, "size_ratio": ratio}


static func _hull_area(pts: PackedVector2Array) -> float:
	if pts.size() < 3:
		return 0.0
	var hull := Geometry2D.convex_hull(pts)
	var s := 0.0
	for i in hull.size() - 1:
		s += hull[i].x * hull[i + 1].y - hull[i + 1].x * hull[i].y
	# Клетки — квадраты 1×1, а точки — их левые верхние углы: добавим полосу по краю оболочки.
	var perimeter := 0.0
	for i in hull.size() - 1:
		perimeter += hull[i].distance_to(hull[i + 1])
	return absf(s) * 0.5 + perimeter * 0.5 + 1.0


## Мелководье у берегов: по какому расстоянию до берега считается глубина моря.
## Для клеток моря у берега (до SHELF_NEAR клеток) сравниваем, с чем сильнее связана глубина:
## с «квадратным» расстоянием (по 8 соседям, max(|dx|,|dy|)) или с честным (по прямой).
## Если с квадратным — линии равной глубины идут квадратами и «ступеньками», а не вдоль берега.
static func shelf_shape(m, sea_level: float) -> Dictionary:
	var depth := PackedFloat32Array()
	var cheb := PackedFloat32Array()
	var eucl := PackedFloat32Array()
	for y in m.height:
		for x in m.width:
			var i: int = y * m.width + x
			if (m.water[i] & WorldMap.WATER_SEA) == 0:
				continue
			var best_e := INF
			var best_c := INF
			for dy in range(-SHELF_NEAR, SHELF_NEAR + 1):
				for dx in range(-SHELF_NEAR, SHELF_NEAR + 1):
					var nx: int = x + dx
					var ny: int = y + dy
					if not m.in_bounds(nx, ny) or (m.water[ny * m.width + nx] & WorldMap.WATER_SEA) != 0:
						continue
					best_e = minf(best_e, sqrt(float(dx * dx + dy * dy)))
					best_c = minf(best_c, float(maxi(absi(dx), absi(dy))))
			if best_c <= SHELF_NEAR:
				depth.append(m.heights[i] - sea_level)
				cheb.append(best_c)
				eucl.append(best_e)
	var corr_square := _corr(depth, cheb)
	var corr_true := _corr(depth, eucl)
	return {"shelf_cells": depth.size(), "shelf_corr_square": corr_square, "shelf_corr_true": corr_true}


## Коэффициент корреляции Пирсона (по модулю).
static func _corr(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var n := a.size()
	if n < 2:
		return 0.0
	var ma := 0.0
	var mb := 0.0
	for i in n:
		ma += a[i]
		mb += b[i]
	ma /= n
	mb /= n
	var sab := 0.0
	var saa := 0.0
	var sbb := 0.0
	for i in n:
		sab += (a[i] - ma) * (b[i] - mb)
		saa += (a[i] - ma) * (a[i] - ma)
		sbb += (b[i] - mb) * (b[i] - mb)
	return absf(sab) / maxf(sqrt(saa * sbb), 1e-9)


## Связные области клеток, для которых pred(i) истинно (по 8 соседям).
static func components(m, pred: Callable) -> Array:
	var seen := PackedByteArray()
	seen.resize(m.cell_count())
	var out := []
	for start in m.cell_count():
		if seen[start] == 1 or not pred.call(start):
			continue
		var cells := PackedInt32Array([start])
		seen[start] = 1
		var head := 0
		while head < cells.size():
			var c: int = cells[head]
			head += 1
			for d in DIRS8:
				var x: int = c % m.width + d.x
				var y: int = c / m.width + d.y
				if not m.in_bounds(x, y):
					continue
				var ni: int = m.index(x, y)
				if seen[ni] == 0 and pred.call(ni):
					seen[ni] = 1
					cells.append(ni)
		out.append(cells)
	return out


## Список проблем мира по замерам (пустой — мир нормальный).
static func problems(r: Dictionary, continents: int) -> Array:
	var out := []
	if r["land"] < MIN_LAND:
		out.append("почти нет суши (%.0f%%)" % (r["land"] * 100.0))
	if r["land"] > MAX_LAND:
		out.append("почти нет воды (суши %.0f%%)" % (r["land"] * 100.0))
	if r["uphill"] > 0:
		out.append("вода течёт вверх или по ровному: %d клеток (рек %d)" % [r["uphill"], r["river_uphill"]])
	if r["dead_end"] > 0 or r["loops"] > 0:
		out.append("сток в никуда: %d клеток без стока, %d петель" % [r["dead_end"], r["loops"]])
	if r["river_dead_end"] > 0:
		out.append("реки кончаются на суше: %d" % r["river_dead_end"])
	if r["lakes_on_slope"] > 0:
		out.append("озёра на склонах: %d" % r["lakes_on_slope"])
	if r["hot_near_poles"] > MISPLACED_SHARE:
		out.append("жаркие биомы у полюсов: %.1f%% суши полярных краёв" % (r["hot_near_poles"] * 100.0))
	if r["cold_near_equator"] > MISPLACED_SHARE:
		out.append("тундра/тайга у экватора: %.1f%% суши пояса" % (r["cold_near_equator"] * 100.0))
	if r["continents_found"] != continents:
		out.append("континентов %d вместо %d (слиплись или пропали)" % [r["continents_found"], continents])
	if r["rivers"] == 0:
		out.append("нет больших рек")
	return out

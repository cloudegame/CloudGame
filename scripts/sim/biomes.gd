extends RefCounted
## Биомы суши, а также начальные лесистость и плодородие почвы.
## Основа — таблица «температура × влажность → биом»; поверх неё горы и снега по высоте,
## побережье у моря и болота в сырых низинах. Без узлов Godot.

const WorldMap = preload("res://scripts/sim/world_map.gd")

## Границы полос температуры (°C) и влажности (0…1) для таблицы.
## 6 полос: холодно, прохладно, умеренно, тепло, жарко, тропики.
const TEMP_BANDS := [-7.0, 2.0, 9.0, 16.0, 20.0]
const MOISTURE_BANDS := [0.16, 0.3, 0.45]  # 4 полосы: сухо, полусухо, влажно, сыро

## Таблица биомов: строка — полоса температуры (от холодной), столбец — полоса влажности (от сухой).
const BIOME_TABLE := [
	[WorldMap.BIOME_TUNDRA, WorldMap.BIOME_TUNDRA, WorldMap.BIOME_TUNDRA, WorldMap.BIOME_TUNDRA],
	[WorldMap.BIOME_STEPPE, WorldMap.BIOME_TAIGA, WorldMap.BIOME_TAIGA, WorldMap.BIOME_TAIGA],
	[WorldMap.BIOME_STEPPE, WorldMap.BIOME_STEPPE, WorldMap.BIOME_MIXED_FOREST, WorldMap.BIOME_MIXED_FOREST],
	[WorldMap.BIOME_DESERT, WorldMap.BIOME_STEPPE, WorldMap.BIOME_BROADLEAF_FOREST, WorldMap.BIOME_BROADLEAF_FOREST],
	[WorldMap.BIOME_HOT_DESERT, WorldMap.BIOME_STEPPE, WorldMap.BIOME_STEPPE, WorldMap.BIOME_BROADLEAF_FOREST],
	[WorldMap.BIOME_HOT_DESERT, WorldMap.BIOME_SAVANNA, WorldMap.BIOME_SAVANNA, WorldMap.BIOME_JUNGLE],
]

const MOUNTAIN_HEIGHT := 0.4  # выше (высота над морем 0…1) — горы
const SNOW_HEIGHT := 0.82  # выше — вечные снега, если вершина не в тёплых краях
const SNOW_PEAK_TEMP := -12.0  # высокая вершина теплее этого (тропики) — горы без снега
const SNOW_TEMP := -17.0  # в горах холоднее этого — снега
const ICE_TEMP := -14.0  # на равнине холоднее этого — ледник (тоже «снега»)
const COAST_HEIGHT := 0.05  # низкий берег у моря — побережье
const COAST_CELLS := 1  # на столько клеток от моря
const COAST_MIN_TEMP := -3.0  # на холодных берегах остаётся тундра
const SWAMP_HEIGHT := 0.11  # болота только в низинах
const SWAMP_MOISTURE := 0.62  # и только в сырых местах
const SWAMP_MAX_SLOPE := 0.012  # и только на ровном месте
const SWAMP_MIN_TEMP := -4.0
const SWAMP_RIVER_BONUS := 0.08  # у рек и озёр болото возникает и при меньшей влажности

## Лесистость и плодородие по биомам (номер биома → значение 0…1).
## Порядок: вода, тундра, тайга, смешанный, широколиственный, степь, холодная пустыня, болото, горы, снега,
## побережье, джунгли, саванна, жаркая пустыня.
const FOREST_BY_BIOME := [0.0, 0.08, 0.85, 0.85, 0.9, 0.1, 0.0, 0.45, 0.25, 0.0, 0.15, 0.95, 0.18, 0.0]
const FERTILITY_BY_BIOME := [0.0, 0.1, 0.35, 0.65, 0.75, 0.8, 0.08, 0.4, 0.15, 0.0, 0.35, 0.5, 0.5, 0.04]
const FOREST_MOISTURE_EFFECT := 0.4  # во влажных местах лесистость выше
const FERTILITY_MOISTURE_EFFECT := 0.3
const FERTILITY_RIVER_BONUS := 0.15  # у рек и озёр почва плодороднее (наносы)
const NATURE_NOISE := 0.12  # пятнистость лесов и почв
const NATURE_NOISE_FREQUENCY := 14.0


static func generate(g) -> void:
	var map = g.map
	var w: int = g.w
	var h: int = g.h
	var elev: PackedFloat32Array = g.elevation
	var dist: PackedInt32Array = g.dist_to_ocean
	var forest_noise = g.make_noise(NATURE_NOISE_FREQUENCY, 3)
	var soil_noise = g.make_noise(NATURE_NOISE_FREQUENCY, 3)
	for y in h:
		for x in w:
			var i := y * w + x
			var wf: int = map.water[i]
			if (wf & (map.WATER_SEA | map.WATER_LAKE)) != 0:
				map.biome[i] = map.BIOME_NONE
				map.forest[i] = 0.0
				map.fertility[i] = 0.0
				continue
			var near_water: bool = (wf & map.WATER_RIVER) != 0 or _touches(map, x, y, map.WATER_RIVER | map.WATER_LAKE)
			var b := _pick_biome(map, i, x, y, maxf(elev[i], 0.0), dist[i], near_water)
			map.biome[i] = b
			var m: float = map.moisture[i]
			var f: float = FOREST_BY_BIOME[b] * (1.0 - FOREST_MOISTURE_EFFECT + FOREST_MOISTURE_EFFECT * 2.0 * m)
			f += forest_noise.get_noise_2d(x, y) * NATURE_NOISE * (1.0 if FOREST_BY_BIOME[b] > 0.0 else 0.0)
			map.forest[i] = clampf(f, 0.0, 1.0)
			var s: float = (
				FERTILITY_BY_BIOME[b] * (1.0 - FERTILITY_MOISTURE_EFFECT + FERTILITY_MOISTURE_EFFECT * 2.0 * m)
			)
			if near_water and FERTILITY_BY_BIOME[b] > 0.0:
				s += FERTILITY_RIVER_BONUS
			s += soil_noise.get_noise_2d(x, y) * NATURE_NOISE * (1.0 if FERTILITY_BY_BIOME[b] > 0.0 else 0.0)
			map.fertility[i] = clampf(s, 0.0, 1.0)
			if map.salt_flat[i] == 1:
				# Солончак (#55): солёное дно высохшей котловины — ни леса, ни плодородной почвы.
				map.forest[i] = 0.0
				map.fertility[i] = 0.0


static func _pick_biome(map, i: int, x: int, y: int, e: float, dist_sea: int, near_water: bool) -> int:
	var t: float = map.temperature[i]
	var m: float = map.moisture[i]
	if (e >= SNOW_HEIGHT and t < SNOW_PEAK_TEMP) or (e >= MOUNTAIN_HEIGHT and t < SNOW_TEMP) or t < ICE_TEMP:
		return map.BIOME_SNOW
	if e >= MOUNTAIN_HEIGHT:
		return map.BIOME_MOUNTAIN
	if dist_sea <= COAST_CELLS and e < COAST_HEIGHT and t >= COAST_MIN_TEMP:
		return map.BIOME_COAST
	var swamp_m := SWAMP_MOISTURE - (SWAMP_RIVER_BONUS if near_water else 0.0)
	if e < SWAMP_HEIGHT and m >= swamp_m and t >= SWAMP_MIN_TEMP and _slope(map, x, y) <= SWAMP_MAX_SLOPE:
		return map.BIOME_SWAMP
	return lookup(t, m)


## Биом по таблице «температура × влажность».
static func lookup(t: float, m: float) -> int:
	var row := 0
	while row < TEMP_BANDS.size() and t >= TEMP_BANDS[row]:
		row += 1
	var col := 0
	while col < MOISTURE_BANDS.size() and m >= MOISTURE_BANDS[col]:
		col += 1
	return BIOME_TABLE[row][col]


## Наибольший перепад высоты до соседей по сторонам.
static func _slope(map, x: int, y: int) -> float:
	var w: int = map.width
	var c: float = map.heights[y * w + x]
	var s := 0.0
	if x > 0:
		s = maxf(s, absf(c - map.heights[y * w + x - 1]))
	if x < w - 1:
		s = maxf(s, absf(c - map.heights[y * w + x + 1]))
	if y > 0:
		s = maxf(s, absf(c - map.heights[(y - 1) * w + x]))
	if y < map.height - 1:
		s = maxf(s, absf(c - map.heights[(y + 1) * w + x]))
	return s


static func _touches(map, x: int, y: int, mask: int) -> bool:
	var w: int = map.width
	if x > 0 and (map.water[y * w + x - 1] & mask) != 0:
		return true
	if x < w - 1 and (map.water[y * w + x + 1] & mask) != 0:
		return true
	if y > 0 and (map.water[(y - 1) * w + x] & mask) != 0:
		return true
	if y < map.height - 1 and (map.water[(y + 1) * w + x] & mask) != 0:
		return true
	return false

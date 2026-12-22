extends RefCounted
## Тесты бессточных солёных озёр и солончаков (#55): scripts/sim/hydrology.gd, scripts/sim/lakes.gd.
## В сухом жарком климате пресных озёр заметно меньше, часть солёные, часть высохли в солончак;
## во влажном климате озёра пресные и проточные; наполненность солёных озёр меняется по годам.
## Подключены в run_tests.gd (test_lakes). Без окна.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Hydrology = preload("res://scripts/sim/hydrology.gd")
const Lakes = preload("res://scripts/sim/lakes.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const Foraging = preload("res://scripts/sim/people/foraging.gd")
const People = preload("res://scripts/sim/people/people.gd")

const SEEDS := [1, 2, 3, 4, 5]
const ARID_MOISTURE := 0.2  # котловина суше этого (средняя влажность) …
const ARID_TEMP := 5.0  # … и теплее этого — сухой климат
const HUMID_MOISTURE := 0.4  # влажнее этого — влажный климат

var runner
var _worlds: Array = []


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	for s in SEEDS:
		_worlds.append(GameWorld.new({"seed": s}))
	test_dry_climate_fewer_salt_lakes()
	test_salt_lake_has_no_outflow()
	test_salt_flat_cells()
	test_evaporation()
	test_fullness_by_year()
	test_drought_lowers_lake()
	test_map_colors()
	test_deterministic()
	test_salt_lake_not_fresh_water()


## Котловины озёр (озеро вместе с солончаком вокруг) с климатом: [{cells, moisture, temp, kind}],
## kind — fresh (пресное), salt (солёное), dry (высохла, только солончак).
static func basins(m) -> Array:
	var out: Array = []
	var seen := PackedByteArray()
	seen.resize(m.cell_count())
	for start in m.cell_count():
		if seen[start] == 1 or not _in_basin(m, start):
			continue
		var cells := [start]
		seen[start] = 1
		var head := 0
		while head < cells.size():
			var c: int = cells[head]
			head += 1
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var x: int = c % m.width + dx
					var y: int = c / m.width + dy
					if not m.in_bounds(x, y):
						continue
					var j: int = m.index(x, y)
					if seen[j] == 0 and _in_basin(m, j):
						seen[j] = 1
						cells.append(j)
		var mo := 0.0
		var t := 0.0
		var water := 0
		var salt := false
		for c in cells:
			mo += m.moisture[c]
			t += m.temperature[c]
			if (m.water[c] & m.WATER_LAKE) != 0:
				water += 1
				salt = salt or m.is_salt_lake(c)
		var kind := "dry" if water == 0 else ("salt" if salt else "fresh")
		out.append({"cells": cells, "moisture": mo / cells.size(), "temp": t / cells.size(), "kind": kind})
	return out


static func _in_basin(m, i: int) -> bool:
	return (m.water[i] & m.WATER_LAKE) != 0 or m.salt_flat[i] == 1


## Сухой жаркий климат: меньше половины котловин с пресной водой, есть солёные и высохшие;
## влажный климат: почти все озёра пресные.
func test_dry_climate_fewer_salt_lakes() -> void:
	var arid := {"fresh": 0, "salt": 0, "dry": 0}
	var humid := {"fresh": 0, "salt": 0, "dry": 0}
	for w in _worlds:
		for b in basins(w.map):
			if b["moisture"] < ARID_MOISTURE and b["temp"] > ARID_TEMP:
				arid[b["kind"]] += 1
			elif b["moisture"] >= HUMID_MOISTURE:
				humid[b["kind"]] += 1
	var arid_n: int = arid["fresh"] + arid["salt"] + arid["dry"]
	var humid_n: int = humid["fresh"] + humid["salt"] + humid["dry"]
	runner._check(
		arid_n >= 10 and humid_n >= 10, "есть котловины в сухом (%d) и влажном (%d) климате" % [arid_n, humid_n]
	)
	var arid_fresh := float(arid["fresh"]) / maxf(1.0, arid_n)
	var humid_fresh := float(humid["fresh"]) / maxf(1.0, humid_n)
	runner._check(arid_fresh < 0.6, "в сухом климате пресных озёр мало: %.0f%% (%s)" % [arid_fresh * 100.0, str(arid)])
	runner._check(arid["salt"] > 0 and arid["dry"] > 0, "в сухом климате есть солёные и высохшие озёра")
	runner._check(
		humid_fresh >= 0.95, "во влажном климате озёра пресные: %.0f%% (%s)" % [humid_fresh * 100.0, str(humid)]
	)


## Пресное озеро проточное: вода из него вытекает дальше (расход ниже по течению не меньше притока).
## Солёное — бессточное: ниже котловины расход меньше, чем стекло в озеро. Баланс озера: < 1 — солёное.
func test_salt_lake_has_no_outflow() -> void:
	var bad_fresh := 0
	var bad_salt := 0
	var salt_n := 0
	for w in _worlds:
		var m = w.map
		for lake in m.lakes:
			var cells: PackedInt32Array = lake["cells"]
			var inflow := 0.0
			for c in cells:
				inflow = maxf(inflow, m.river_flow[c])
			if lake["salt"]:
				salt_n += 1
				var out := _below_basin(m, cells[0])
				var out_flow: float = m.river_flow[out] if out >= 0 else INF
				if lake["balance"] >= Hydrology.SALT_BALANCE or out_flow >= inflow:
					bad_salt += 1
			elif lake["balance"] < Hydrology.SALT_BALANCE or not _drains(m, cells):
				bad_fresh += 1
	runner._check(salt_n > 0, "солёные озёра есть (%d)" % salt_n)
	runner._check(bad_fresh == 0, "пресные озёра проточные (нарушений %d)" % bad_fresh)
	runner._check(bad_salt == 0, "из солёных озёр вода не вытекает (нарушений %d)" % bad_salt)


## Первая клетка ниже по течению за пределами котловины (озеро и солончак), -1 — море или край.
static func _below_basin(m, c: int) -> int:
	var steps := 0
	while c >= 0 and _in_basin(m, c) and steps < m.cell_count():
		c = m.flow_to[c]
		steps += 1
	if c < 0 or (m.water[c] & m.WATER_SEA) != 0:
		return -1
	return c


## Вода из озера вытекает: через все выходы (у большого озера их бывает несколько) ниже по течению
## проходит не меньше, чем вытекло из озера (с запасом на точность float).
static func _drains(m, cells: PackedInt32Array) -> bool:
	var id: int = m.lake_id[cells[0]]
	var out_of_lake := 0.0
	var below := {}
	for c in cells:
		var t: int = m.flow_to[c]
		if t >= 0 and m.lake_id[t] != id:
			out_of_lake += m.river_flow[c]
			if (m.water[t] & m.WATER_SEA) != 0:
				return true
			below[t] = true
	var passed := 0.0
	for t in below:
		passed += m.river_flow[t]
	return out_of_lake > 0.0 and passed >= out_of_lake * 0.99


## Солончак: суша без леса и плодородия; у солёного озера уровень ниже — оно меньше котловины,
## остальное дно — солончак рядом с озером.
func test_salt_flat_cells() -> void:
	var bad := 0
	var flats := 0
	var smaller := true
	var ringed := true
	for w in _worlds:
		var m = w.map
		for i in m.cell_count():
			if m.salt_flat[i] == 1:
				flats += 1
				if m.water[i] != m.WATER_NONE or m.fertility[i] != 0.0 or m.forest[i] != 0.0:
					bad += 1
		for lake in m.lakes:
			if not lake["salt"]:
				continue
			var cells: PackedInt32Array = lake["cells"]
			if cells.size() >= lake["basin"]:
				smaller = false
			var touches := false
			for c in cells:
				for d in [-1, 1, -m.width, m.width]:
					var j: int = c + d
					if j >= 0 and j < m.cell_count() and m.salt_flat[j] == 1:
						touches = true
			ringed = ringed and touches
	runner._check(flats > 0, "солончаки есть (%d клеток)" % flats)
	runner._check(bad == 0, "солончак — суша без леса и плодородия (нарушений %d)" % bad)
	runner._check(smaller, "солёное озеро меньше своей котловины (уровень ниже)")
	runner._check(ringed, "у солёного озера на берегу солончак")


## Испарение: сухо и жарко — больше, влажно или холодно — меньше (до нуля).
func test_evaporation() -> void:
	var desert := Hydrology.evaporation(0.05, 22.0)
	var steppe := Hydrology.evaporation(0.25, 10.0)
	runner._check(desert > steppe and steppe > 0.0, "в пустыне испаряется больше, чем в степи")
	runner._check(Hydrology.evaporation(0.7, 25.0) == 0.0, "во влажном климате испарение не больше дождя")
	runner._check(Hydrology.evaporation(0.05, -10.0) == 0.0, "в холоде не испаряется")


## Наполненность солёного озера: в сухой год меньше, во влажный — больше, в засуху высыхает;
## пресное всегда полное; ежегодный шаг идёт через планировщик.
func test_fullness_by_year() -> void:
	var w = _salt_world()
	runner._check(w != null, "есть мир с солёным озером")
	if w == null:
		return
	var id := -1
	var fresh := -1
	for k in w.map.lakes.size():
		if w.map.lakes[k]["salt"] and id < 0:
			id = k
		elif not w.map.lakes[k]["salt"] and fresh < 0:
			fresh = k
	var lake: Dictionary = w.map.lakes[id]
	runner._check(lake["fullness"] == 1.0, "в начале озеро полное")
	w.lakes.apply_year(id, 0.6)
	var after_dry: float = lake["fullness"]
	runner._check(after_dry < 1.0, "в сухой год озеро мелеет (%.2f)" % after_dry)
	w.lakes.apply_year(id, 1.3)
	runner._check(lake["fullness"] > after_dry, "во влажный год наполняется (%.2f)" % lake["fullness"])
	for k in 10:
		w.lakes.apply_year(id, 0.3)
	runner._check(w.lakes.is_dry(id), "в долгую засуху озеро пересыхает")
	for k in 30:
		w.lakes.apply_year(id, 1.0)
	runner._check(lake["fullness"] > 0.9, "в обычные годы снова наполняется (%.2f)" % lake["fullness"])
	if fresh >= 0:
		w.lakes.apply_year(fresh, 0.2)
		runner._check(w.map.lakes[fresh]["fullness"] == 1.0, "пресное проточное озеро не мелеет")
	# Через планировщик: за 5 лет наполненность меняется, но остаётся в 0…1.
	var before: float = lake["fullness"]
	w.step_days(365 * 5)
	var f: float = lake["fullness"]
	runner._check(f != before and f >= 0.0 and f <= 1.0, "ежегодный шаг меняет наполненность (%.2f)" % f)


## Засуха (G2, #101): в засушливый год солёное озеро в зоне засухи мелеет сильнее, чем без засухи
## (при той же случайной влажности года); озеро вне зоны засухи и пресное — не чувствуют её.
func test_drought_lowers_lake() -> void:
	var w = _salt_world()
	runner._check(w != null, "есть мир с солёным озером для засухи")
	if w == null:
		return
	runner._check(w.lakes.disasters == w.disasters, "озёра знают о катаклизмах мира")
	var id := -1
	for k in w.map.lakes.size():
		if w.map.lakes[k]["salt"]:
			id = k
			break
	var chunk: int = w.lakes.lake_chunk(id)
	var lake: Dictionary = w.map.lakes[id]
	var start := 0.8
	var results := []
	for sev in [0.0, 0.8]:
		w.disasters.drought.fill(0.0)
		w.disasters.drought[chunk] = sev
		for k in w.map.lakes.size():
			w.map.lakes[k]["fullness"] = start
		var r := RandomNumberGenerator.new()
		r.seed = 5
		var lk = Lakes.new(w.map, r, w.disasters)
		runner._check(is_equal_approx(lk.drought_at(id), sev), "засуха у озера — сила засухи его участка")
		lk.step_year()
		results.append(lake["fullness"])
	runner._check(
		results[1] < results[0] - 0.1,
		"в засуху озеро мелеет сильнее (%.2f против %.2f без засухи)" % [results[1], results[0]]
	)
	# Без катаклизмов (disasters = null) — как раньше, засухи нет.
	var lk0 = Lakes.new(w.map, w.rng)
	runner._check(lk0.drought_at(id) == 0.0, "без катаклизмов засухи у озера нет")
	# Засуха в другом участке озеро не трогает.
	w.disasters.drought.fill(0.0)
	w.disasters.drought[(chunk + 1) % w.map.chunk_count()] = 1.0
	runner._check(w.lakes.drought_at(id) == 0.0, "засуха в соседнем участке не у этого озера")
	w.disasters.drought.fill(0.0)
	for k in w.map.lakes.size():
		w.map.lakes[k]["fullness"] = 1.0


func _salt_world():
	for w in _worlds:
		for lake in w.map.lakes:
			if lake["salt"]:
				return w
	return null


## Временная карта: солончак — свой биом карты, солёное озеро — в своей картинке (другой цвет воды).
func test_map_colors() -> void:
	var w = _salt_world()
	if w == null:
		return
	var m = w.map
	var d := MapData.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	d.build(w, rng)
	var bad := 0
	var salt_px := 0
	for i in m.cell_count():
		if m.salt_flat[i] == 1 and d.biomes[i] != MapData.Biome.SALT_FLAT:
			bad += 1
		if m.is_salt_lake(i):
			salt_px += 1
			if d.salt_img[i] != 255:
				bad += 1
		elif d.salt_img[i] != 0:
			bad += 1
	runner._check(salt_px > 0 and bad == 0, "солончаки и солёные озёра отмечены на карте (ошибок %d)" % bad)
	runner._check(d.map_shader_params().has("salt_lake_map"), "картинка солёных озёр передаётся шейдеру карты")


## Один seed — одни и те же солёные озёра и солончаки.
func test_deterministic() -> void:
	var a = _worlds[0].map
	var b = GameWorld.new({"seed": SEEDS[0]}).map
	runner._check(a.salt_flat == b.salt_flat and a.lake_id == b.lake_id, "солончаки и озёра одинаковые при одном seed")


## Солёное озеро — не пресная вода (#124): в нём не пьют (место у него без реки и пресного озера —
## не «пресная вода рядом») и нет рыбы (угодья у солёного озера не богаче, чем были бы без рыбы).
func test_salt_lake_not_fresh_water() -> void:
	var checked := 0
	for k in _worlds.size():
		var w = _worlds[k]
		var sd: int = SEEDS[k]
		var m = w.map
		var salt := -1
		for i in m.cell_count():
			if m.water[i] & m.WATER_LAKE and m.is_salt_lake(i) and not (m.water[i] & m.WATER_RIVER):
				salt = i
				break
		if salt < 0:
			continue
		checked += 1
		runner._check(not m.is_fresh_water(salt), "seed %d: солёное озеро — не пресная вода" % sd)
		# Места вокруг солёного озера: «пресная вода рядом» только если рядом есть река или пресное озеро.
		var sx: int = salt % m.width
		var sy: int = salt / m.width
		var r: int = People.WATER_RADIUS
		var wrong := 0
		for y in range(sy - r, sy + r + 1):
			for x in range(sx - r, sx + r + 1):
				if m.in_bounds(x, y) and m.water[m.index(x, y)] == m.WATER_NONE:
					var fresh := _fresh_near(m, x, y, r)
					if (w.people.water_factor(x, y) == 1.0) != fresh:
						wrong += 1
		runner._check(wrong == 0, "seed %d: у солёного озера «пресная вода» только при реке рядом (%d)" % [sd, wrong])
		# Рыба: если бы озеро было пресным, угодья квадрата были бы богаче.
		var cell := Vector2i(sx, sy)
		var real: float = Foraging.new(m).range_food_year(cell)
		var id: int = m.lake_id[salt]
		m.lakes[id]["salt"] = false
		var as_fresh: float = Foraging.new(m).range_food_year(cell)
		m.lakes[id]["salt"] = true
		runner._check(as_fresh > real, "seed %d: в солёном озере нет рыбы (%.1f < %.1f)" % [sd, real, as_fresh])
	for w in _worlds:
		var m = w.map
		for i in m.cell_count():
			if m.water[i] & m.WATER_LAKE and m.lake_id[i] >= 0 and not m.is_salt_lake(i):
				runner._check(m.is_fresh_water(i), "пресное озеро — пресная вода")
				break
	runner._check(checked > 0, "нашлись солёные озёра для проверки (%d)" % checked)


static func _fresh_near(m, x: int, y: int, r: int) -> bool:
	for ny in range(y - r, y + r + 1):
		for nx in range(x - r, x + r + 1):
			if not m.in_bounds(nx, ny):
				continue
			var w: int = m.water[m.index(nx, ny)]
			if w & m.WATER_RIVER or (w & m.WATER_LAKE and not m.is_salt_lake(m.index(nx, ny))):
				return true
	return false

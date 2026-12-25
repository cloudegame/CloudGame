extends SceneTree
## Выгрузка куска мира для пробы 3D (#181): окно клеток вокруг одного поселения ранней эпохи —
## высоты, вода, биомы, лесистость, реки (ломаные по стоку), поселения окна, государство и его цвет.
## Проба 3D (`probe3d/`, отдельный проект) читает этот файл и строит по нему рельеф.
## Запуск: godot --headless -s res://tests/export_region_3d.gd -- [--seed=1] [--days=36000] [--size=32]
##   [--out=probe3d/data/region_seed1.json]

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Tech = preload("res://scripts/sim/people/tech.gd")

const DEFAULT_DAYS := 36000  # сто лет истории: появляются первые осевшие общины
const DEFAULT_SIZE := 32  # сторона окна в клетках мира
const STEP_DAYS := 360
## Цвета государств — как на политической карте (map_lab.gd STATE_COLORS).
const STATE_COLORS := ["c8553d", "3f7cac", "8e6bb0", "d39b2a", "3c9a6e", "b8487a", "5c6fc2", "9c7a4a"]
## Оценка окна: что нужно пробе — море, горы, река, лес.
const WANT_SEA_MIN := 0.15
const WANT_SEA_MAX := 0.45
const MOUNTAIN_H := 0.4  # высота клетки, с которой это горы
const WINDOW_SHIFT := 12  # насколько окно может сдвинуться от поселения (клеток), чтобы захватить берег и горы
const CENTER_FREE := 0.15  # сдвиг поселения от середины без штрафа (доля окна)
const CENTER_PENALTY := 6.0  # штраф за сдвиг дальше


func _initialize() -> void:
	var seed_value := 1
	var days := DEFAULT_DAYS
	var size := DEFAULT_SIZE
	var out := "res://probe3d/data/region_seed%d.json"
	for arg in OS.get_cmdline_user_args():
		var kv := arg.trim_prefix("--").split("=", true, 1)
		if kv.size() < 2:
			continue
		match kv[0]:
			"seed":
				seed_value = int(kv[1])
			"days":
				days = int(kv[1])
			"size":
				size = int(kv[1])
			"out":
				out = kv[1]
	if out.contains("%d"):
		out = out % seed_value
	var t0 := Time.get_ticks_msec()
	var w = GameWorld.new({"seed": seed_value})
	var done := 0
	var best := {}
	# Живём по году; берём лучшее окно вокруг поселения, как только поселения появились
	while done < days:
		w.step_days(mini(STEP_DAYS, days - done))
		done += STEP_DAYS
	best = _best_window(w, size)
	if best.is_empty():
		push_error("export_region_3d: в мире seed %d нет поселений за %d дней" % [seed_value, days])
		quit(1)
		return
	var data := _export(w, best, size, days)
	var path := ProjectSettings.globalize_path(out) if out.begins_with("res://") else out
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print(
		(
			"export_region_3d: seed %d, %d дней (%d мс): окно %s, поселение «%s» (%s), оценка %.2f → %s"
			% [
				seed_value,
				days,
				Time.get_ticks_msec() - t0,
				str(best.origin),
				data.settlement.name,
				data.settlement.era,
				best.score,
				path
			]
		)
	)
	quit()


## Лучшее окно: поселение примерно в середине, в окне есть море, горы, реки и лес.
func _best_window(w, size: int) -> Dictionary:
	var m = w.map
	var best := {}
	for s in w.people.alive_settlements():
		# поселение не точно в центре: сдвигаем окно, чтобы захватить берег и горы
		for oy in range(-WINDOW_SHIFT, WINDOW_SHIFT + 1, 2):
			for ox in range(-WINDOW_SHIFT, WINDOW_SHIFT + 1, 2):
				var o := Vector2i(s.cell.x - size / 2 + ox, s.cell.y - size / 2 + oy)
				if o.x < 0 or o.y < 0 or o.x + size > m.width or o.y + size > m.height:
					continue
				var sc := _score(m, o, size)
				# поселение у края окна хуже: камера пробы смотрит на него, вокруг должен быть край мира
				var off := maxi(absi(ox), absi(oy))
				sc -= maxf(0.0, off - size * CENTER_FREE) / size * CENTER_PENALTY
				if best.is_empty() or sc > best.score:
					best = {"origin": o, "score": sc, "settlement": s}
	return best


func _score(m, o: Vector2i, size: int) -> float:
	var sea := 0
	var mountains := 0
	var river := 0
	var forest := 0.0
	var top := -1.0
	for y in range(o.y, o.y + size):
		for x in range(o.x, o.x + size):
			var i: int = m.index(x, y)
			if m.is_sea(x, y):
				sea += 1
				continue
			var h: float = m.heights[i]
			top = maxf(top, h)
			if h > MOUNTAIN_H:
				mountains += 1
			if m.is_river(x, y):
				river += 1
			forest += m.forest[i]
	var n := float(size * size)
	var fs := sea / n
	var sc := 0.0
	sc += 1.0 if fs >= WANT_SEA_MIN and fs <= WANT_SEA_MAX else -absf(fs - 0.3) * 3.0
	sc += minf(mountains / (n * 0.06), 1.0) + clampf(top, 0.0, 1.0) * 1.5
	sc += minf(river / float(size) * 0.7, 1.0)
	sc += minf(forest / (n * 0.25), 1.0)
	return sc


func _export(w, best: Dictionary, size: int, days: int) -> Dictionary:
	var m = w.map
	var o: Vector2i = best.origin
	var heights: Array = []
	var water: Array = []
	var biome: Array = []
	var forest: Array = []
	var fert: Array = []
	var owner: Array = []  # 1 — клетка государства главного поселения (заливка на бумажной карте)
	var seas := {}  # название моря → сколько клеток окна
	var s = best.settlement
	var c = w.people.community_by_id(s.community_id)
	var st = w.states.state_of(c)
	for y in range(o.y, o.y + size):
		for x in range(o.x, o.x + size):
			var i: int = m.index(x, y)
			heights.append(snappedf(m.heights[i], 0.0001))
			water.append(m.water[i])
			biome.append(m.biome[i])
			forest.append(snappedf(m.forest[i], 0.001))
			fert.append(snappedf(m.fertility[i], 0.001))
			owner.append(1 if st != null and w.states.state_at(x, y) == st else 0)
			if m.is_sea(x, y):
				var sea: Dictionary = m.sea_at(x, y)
				if not sea.is_empty():
					seas[sea.get("title", "")] = int(seas.get(sea.get("title", ""), 0)) + 1
	var sea_name := ""
	for k in seas:
		if k != "" and (sea_name == "" or seas[k] > seas[sea_name]):
			sea_name = k
	var settlements: Array = []
	for other in w.people.alive_settlements():
		var rel: Vector2i = other.cell - o
		if rel.x >= 0 and rel.y >= 0 and rel.x < size and rel.y < size:
			var oc = w.people.community_by_id(other.community_id)
			settlements.append(
				{"name": other.name, "x": rel.x, "y": rel.y, "people": oc.headcount(), "main": other == s}
			)
	return {
		"seed": w.params.seed_value,
		"days": days,
		"year": w.calendar.year(),
		"origin": [o.x, o.y],
		"size": size,
		"world": [m.width, m.height],
		"heights": heights,
		"water": water,
		"biome": biome,
		"forest": forest,
		"fertility": fert,
		"owner": owner,
		"sea_name": sea_name,
		"rivers": _rivers(m, o, size),
		"settlement":
		{
			"name": s.name,
			"x": s.cell.x - o.x,
			"y": s.cell.y - o.y,
			"people": c.headcount(),
			"era": Tech.era_of(c.techs).get("title", c.era),
			"founded": s.founded_year,
		},
		"settlements": settlements,
		"state":
		{} if st == null else {"name": st.name, "color": STATE_COLORS[st.color % STATE_COLORS.size()], "kind": st.kind},
	}


## Реки окна ломаными: от каждого истока (речная клетка, в которую не втекает другая речная клетка окна)
## по стоку до моря, озера, края окна или уже пройденной реки (там — точка слияния). Ширина — в долях клетки.
func _rivers(m, o: Vector2i, size: int) -> Array:
	var inflow := {}
	for y in range(o.y, o.y + size):
		for x in range(o.x, o.x + size):
			var i: int = m.index(x, y)
			if m.is_river(x, y) and m.flow_to[i] != m.NO_CELL:
				inflow[m.flow_to[i]] = true
	var sources: Array = []
	for y in range(o.y, o.y + size):
		for x in range(o.x, o.x + size):
			var i: int = m.index(x, y)
			if m.is_river(x, y) and not inflow.has(i):
				sources.append(i)
	# сначала длинные (с большим расходом в устье) — они главные
	sources.sort_custom(func(a, b): return m.river_flow[a] < m.river_flow[b])
	var visited := {}
	var out: Array = []
	for start in sources:
		var line: Array = []
		var i: int = start
		while i != m.NO_CELL:
			var x: int = i % m.width
			var y: int = i / m.width
			var inside := x >= o.x and y >= o.y and x < o.x + size and y < o.y + size
			var wid: float = m.river_width(i)
			line.append([x - o.x, y - o.y, snappedf(wid, 0.01), m.water[i]])
			if not inside or visited.has(i) or (m.water[i] & (m.WATER_SEA | m.WATER_LAKE)) != 0:
				break
			visited[i] = true
			if not m.is_river(x, y):
				break
			i = m.flow_to[i]
		if line.size() >= 2:
			out.append(line)
	return out

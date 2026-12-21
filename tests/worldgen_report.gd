extends SceneTree
## Медленный отчёт по генератору мира: 50 миров стандартного размера с разными seed
## и числом континентов 1, 2, 4. Печатает таблицу в формате Markdown и список странных миров.
## Запуск (около 3 минут):
##   godot --headless -s res://tests/worldgen_report.gd
##   godot --headless -s res://tests/worldgen_report.gd -- --count=10 --first-seed=100
## Код выхода 0 — странных миров нет, 1 — есть (список в конце вывода).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")
const Checks = preload("res://tests/worldgen_checks.gd")

const DEFAULT_COUNT := 50
const CONTINENT_OPTIONS := [1, 2, 4]

# Сокращения биомов для таблицы.
const BIOME_SHORT := [
	"", "тун", "тай", "смеш", "шир", "степ", "хпуст", "бол", "гор", "снег", "поб", "джун", "сав", "жпуст"
]


func _initialize() -> void:
	var count := DEFAULT_COUNT
	var first_seed := 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--count="):
			count = maxi(1, int(a.get_slice("=", 1)))
		elif a.begins_with("--first-seed="):
			first_seed = int(a.get_slice("=", 1))
	var header := "| seed | конт. | суша | реки | ср. длина | озёра | берег | выпукл. | разм."
	header += " | шельф кв./чест. | мс |"
	for b in range(1, WorldMap.BIOME_COUNT):
		header += " %s |" % BIOME_SHORT[b]
	print(header)
	var sep := "|---|---|---|---|---|---|---|---|---|---|---|"
	for b in range(1, WorldMap.BIOME_COUNT):
		sep += "---|"
	print(sep)
	var strange := []
	var totals := {}
	var groups := {}
	for k in count:
		var seed_value := first_seed + k
		var conts: int = CONTINENT_OPTIONS[k % CONTINENT_OPTIONS.size()]
		var started := Time.get_ticks_msec()
		var world = GameWorld.new({"seed": seed_value, "continents": conts})
		var ms := Time.get_ticks_msec() - started
		var r: Dictionary = Checks.analyze(world.map, world.params.sea_level)
		r["ms"] = ms
		var line := "| %d | %d | %.0f%% |" % [seed_value, conts, r["land"] * 100.0]
		line += " %d | %.0f | %d |" % [r["rivers"], r["river_len"], r["lakes"]]
		line += " %s | %s | %.2f |" % [_list(r["coast_index"]), _list(r["solidity"]), r["size_ratio"]]
		line += " %.2f/%.2f | %d |" % [r["shelf_corr_square"], r["shelf_corr_true"], ms]
		for b in range(1, WorldMap.BIOME_COUNT):
			line += " %.0f |" % (r["biomes"][b] * 100.0)
		print(line)
		var probs: Array = Checks.problems(r, conts)
		if not probs.is_empty():
			strange.append("seed %d, континентов %d: %s" % [seed_value, conts, "; ".join(probs)])
		_accumulate(groups, conts, r)
		_accumulate(totals, 0, r)
	print("")
	print("Средние по числу континентов (берег — изрезанность, 1.0 = круг; выпукл. — 1.0 = без заливов):")
	for conts in CONTINENT_OPTIONS:
		if groups.has(conts):
			print("  %d: %s" % [conts, _summary(groups[conts])])
	print("  все: %s" % _summary(totals[0]))
	print("")
	if strange.is_empty():
		print("Странных миров нет.")
	else:
		print("Странные миры (%d):" % strange.size())
		for s in strange:
			print("  - " + s)
	quit(1 if not strange.is_empty() else 0)


func _list(values: Array) -> String:
	var parts := []
	for v in values:
		parts.append("%.2f" % v)
	return " ".join(parts)


func _accumulate(acc: Dictionary, key: int, r: Dictionary) -> void:
	if not acc.has(key):
		var fresh := {"n": 0, "land": 0.0, "rivers": 0.0, "river_len": 0.0, "lakes": 0.0, "ms": 0.0}
		fresh.merge({"coast": [], "solid": [], "ratio": 0.0, "sq": 0.0, "tr": 0.0, "biomes": {}})
		acc[key] = fresh
	var a: Dictionary = acc[key]
	a["n"] += 1
	for f in ["land", "rivers", "river_len", "lakes", "ms"]:
		a[f] += float(r[f])
	a["ratio"] += r["size_ratio"]
	a["sq"] += r["shelf_corr_square"]
	a["tr"] += r["shelf_corr_true"]
	a["coast"].append_array(r["coast_index"])
	a["solid"].append_array(r["solidity"])
	for b in r["biomes"]:
		a["biomes"][b] = a["biomes"].get(b, 0.0) + r["biomes"][b]


func _summary(a: Dictionary) -> String:
	var n := float(a["n"])
	var biomes := []
	for b in range(1, WorldMap.BIOME_COUNT):
		biomes.append("%s %.0f%%" % [BIOME_SHORT[b], a["biomes"].get(b, 0.0) / n * 100.0])
	var text := "миров %d, суша %.0f%%, рек %.1f," % [a["n"], a["land"] / n * 100.0, a["rivers"] / n]
	text += " ср. длина %.0f, озёр %.1f," % [a["river_len"] / n, a["lakes"] / n]
	text += " берег %s, выпукл. %s, разм. %.2f," % [_range(a["coast"]), _range(a["solid"]), a["ratio"] / n]
	text += " шельф кв./чест. %.2f/%.2f, %.0f мс; %s" % [a["sq"] / n, a["tr"] / n, a["ms"] / n, ", ".join(biomes)]
	return text


## «среднее (мин…макс)».
func _range(values: Array) -> String:
	if values.is_empty():
		return "—"
	var lo := INF
	var hi := -INF
	var s := 0.0
	for v in values:
		lo = minf(lo, v)
		hi = maxf(hi, v)
		s += v
	return "%.2f (%.2f…%.2f)" % [s / values.size(), lo, hi]

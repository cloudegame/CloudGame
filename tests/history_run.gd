extends SceneTree
## Ночной прогон истории мира: несколько миров живут N лет (по умолчанию 200), раз в год пишутся метрики.
## Отчёт — history_report.md (итоги, минимумы и максимумы, тревоги по каждому миру), CSV по годам
## и alarms.txt (по одной тревоге в строке; пустой — тревог нет). Запускает workflow «Nightly history».
## Запуск:
##   godot --headless -s res://tests/history_run.gd
##   godot --headless -s res://tests/history_run.gd -- --years=20 --worlds=1:1,3:4 --out=/tmp/history
##   ... -- --break=deer   нарочно ломает метрику (проверка тревог: значение вне пределов)
## Код выхода 0 всегда: о тревогах сообщает alarms.txt (workflow заводит по ним задачу).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")

const DEFAULT_YEARS := 200
## Миры прогона: [seed, континентов].
const DEFAULT_WORLDS := [[1, 1], [2, 1], [3, 4], [4, 1], [5, 4]]
const DEFAULT_OUT := "user://history"

## Метрики мира. Новая система добавляет свои метрики одной строкой здесь и веткой в _measure_world().
## id — имя (столбец CSV), title — подпись в отчёте, min/max — допустимые пределы,
## population — численность (по ней правила «вымер» и «рост в 10 раз»).
## Численность каждого вида животных добавляется сама (_species_metrics).
const METRICS := [
	{"id": "temperature", "title": "средняя температура суши, °C", "min": -40.0, "max": 40.0},
	{"id": "moisture", "title": "средняя влажность суши", "min": 0.0, "max": 1.0},
	{"id": "forest", "title": "средняя лесистость суши", "min": 0.0, "max": 1.0},
	{"id": "fertility", "title": "среднее плодородие суши", "min": 0.0, "max": 1.0},
	{"id": "land", "title": "доля суши", "min": 0.05, "max": 0.95},
	# Люди (этап G). Численность людей и общин (пределы зависят от суши) добавляет _people_metrics().
	{"id": "crowding", "title": "самая тесная община, людей на ёмкость округи", "min": 0.0, "max": 3.0},
]

## Правила тревог.
const BOOM_FACTOR := 10.0  # численность выросла во столько раз (от начала прогона) — тревога
const SPECIES_MAX_PER_CELL := 50.0  # зверей одного вида на клетку суши в среднем — больше быть не может
const PEOPLE_MAX_PER_CELL := 20.0  # людей на клетку суши в среднем — больше родовой строй не прокормит
## Общин больше, чем клеток суши на одну общину, быть не может (стоянки стоят не ближе ~14 клеток).
const LAND_CELLS_PER_COMMUNITY := 50.0


func _initialize() -> void:
	var years := DEFAULT_YEARS
	var worlds: Array = DEFAULT_WORLDS
	var out_dir := DEFAULT_OUT
	var broken := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--years="):
			years = maxi(1, arg.get_slice("=", 1).to_int())
		elif arg.begins_with("--worlds="):
			worlds = []
			for part in arg.get_slice("=", 1).split(","):
				worlds.append([part.get_slice(":", 0).to_int(), maxi(1, part.get_slice(":", 1).to_int())])
		elif arg.begins_with("--out="):
			out_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--break="):
			broken = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var report: PackedStringArray = []
	var all_alarms: PackedStringArray = []
	var t_all := Time.get_ticks_msec()
	for cfg in worlds:
		var res := run_world(cfg[0], cfg[1], years, broken)
		var tag := "seed%d_c%d" % [cfg[0], cfg[1]]
		_write(out_dir.path_join("history_%s.csv" % tag), res["csv"])
		report.append_array(res["report"])
		for a in res["alarms"]:
			all_alarms.append("seed %d, континентов %d: %s" % [cfg[0], cfg[1], a])
		print("seed %d/%d: %d лет за %d мс, тревог %d" % [cfg[0], cfg[1], years, res["ms"], res["alarms"].size()])
	var head: PackedStringArray = [
		"# Ночной прогон истории мира",
		"",
		"Лет: %d, миров: %d, время: %.0f с." % [years, worlds.size(), (Time.get_ticks_msec() - t_all) / 1000.0],
		"",
		"## Тревоги",
		"",
	]
	if all_alarms.is_empty():
		head.append("Тревог нет.")
	else:
		for a in all_alarms:
			head.append("- " + a)
	head.append("")
	head.append_array(report)
	_write(out_dir.path_join("history_report.md"), "\n".join(head) + "\n")
	_write(out_dir.path_join("alarms.txt"), "\n".join(all_alarms) + ("\n" if not all_alarms.is_empty() else ""))
	print("Отчёт: %s, тревог: %d" % [ProjectSettings.globalize_path(out_dir), all_alarms.size()])
	quit()


## Прогон одного мира. Возвращает {"csv", "report" (строки Markdown), "alarms", "ms"}.
func run_world(seed_value: int, continents: int, years: int, broken := "") -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var w = GameWorld.new({"seed": seed_value, "continents": continents})
	var metrics := METRICS.duplicate(true)
	metrics.append_array(_people_metrics(w))
	metrics.append_array(_species_metrics(w))
	var ids: PackedStringArray = []
	for m in metrics:
		ids.append(m["id"])
	var csv: PackedStringArray = ["year," + ",".join(ids)]
	var start := {}
	var lo := {}
	var hi := {}
	var last := {}
	var alarms: PackedStringArray = []
	var alarmed := {}  # метрика → уже есть тревога (каждую сообщаем один раз)
	for y in years + 1:
		if y > 0:
			w.step_days(Calendar.DAYS_PER_YEAR)
		var v := measure(w)
		if not broken.is_empty() and v.has(broken):
			v[broken] = -1.0e9  # нарочно сломанная метрика (проверка тревог)
		var row: PackedStringArray = [str(y)]
		for m in metrics:
			var id: String = m["id"]
			var x: float = v[id]
			row.append(str(snappedf(x, 0.0001)))
			if y == 0:
				start[id] = x
				lo[id] = x
				hi[id] = x
			lo[id] = minf(lo[id], x)
			hi[id] = maxf(hi[id], x)
			last[id] = x
			if alarmed.has(id):
				continue
			var msg := check(m, x, start[id], y)
			if not msg.is_empty():
				alarmed[id] = true
				alarms.append(msg)
		csv.append(",".join(row))
	var rep: PackedStringArray = [
		"## seed %d, континентов %d" % [seed_value, continents],
		"",
		"| метрика | в начале | через %d лет | мин | макс |" % years,
		"|---|---|---|---|---|",
	]
	for m in metrics:
		var id: String = m["id"]
		rep.append(
			"| %s | %s | %s | %s | %s |" % [m["title"], _fmt(start[id]), _fmt(last[id]), _fmt(lo[id]), _fmt(hi[id])]
		)
	rep.append("")
	if not alarms.is_empty():
		rep.append("Тревоги: " + "; ".join(alarms))
		rep.append("")
	return {"csv": "\n".join(csv) + "\n", "report": rep, "alarms": alarms, "ms": Time.get_ticks_msec() - t0}


## Тревога по метрике в этом году (пустая строка — всё в порядке).
static func check(m: Dictionary, x: float, x0: float, year: int) -> String:
	var title: String = m["title"]
	if is_nan(x) or is_inf(x):
		return "год %d: %s — не число (%s)" % [year, title, str(x)]
	if x < m["min"] or x > m["max"]:
		return "год %d: %s вне пределов %s…%s: %s" % [year, title, _fmt(m["min"]), _fmt(m["max"]), _fmt(x)]
	if m.get("population", false) and x0 > 0.0:
		if x <= 0.0:
			return "год %d: %s — вымерли полностью" % [year, title]
		if x >= x0 * BOOM_FACTOR:
			return "год %d: %s — рост в %.0f раз (%s → %s)" % [year, title, x / x0, _fmt(x0), _fmt(x)]
	return ""


## Метрики численности животных: по одной на вид.
static func _species_metrics(w) -> Array:
	var out: Array = []
	var land: float = float(w.map.cell_count()) * w.map.land_fraction()
	for s in w.animals.species_count():
		(
			out
			. append(
				{
					"id": w.animals.species_id(s),
					"title": "численность: %s" % w.animals.species_name(s),
					"min": 0.0,
					"max": land * SPECIES_MAX_PER_CELL,
					"population": true,
				}
			)
		)
	return out


## Метрики людей: всего людей и живых общин (численность — правила «вымерли» и «рост в 10 раз»).
static func _people_metrics(w) -> Array:
	var land: float = float(w.map.cell_count()) * w.map.land_fraction()
	var people := {"id": "people", "title": "людей всего", "min": 0.0, "max": land * PEOPLE_MAX_PER_CELL}
	var groups := {"id": "communities", "title": "живых общин", "min": 0.0, "max": land / LAND_CELLS_PER_COMMUNITY}
	people["population"] = true
	groups["population"] = true
	return [people, groups]


## Значения всех метрик мира сейчас: id → число.
static func measure(w) -> Dictionary:
	var v := _measure_world(w)
	v.merge(_measure_people(w))
	for s in w.animals.species_count():
		v[w.animals.species_id(s)] = w.animals.total(s)
	return v


## Метрики природы (средние по суше).
static func _measure_world(w) -> Dictionary:
	var m = w.map
	var n: int = m.cell_count()
	var land := 0
	var t := 0.0
	var wet := 0.0
	var forest := 0.0
	var fert := 0.0
	var water_mask: int = m.WATER_SEA | m.WATER_LAKE
	for i in n:
		if (m.water[i] & water_mask) != 0:
			continue
		land += 1
		t += m.temperature[i]
		wet += m.moisture[i]
		forest += m.forest[i]
		fert += m.fertility[i]
	var k := 1.0 / maxf(1.0, float(land))
	return {
		"temperature": t * k,
		"moisture": wet * k,
		"forest": forest * k,
		"fertility": fert * k,
		"land": float(land) / float(maxi(n, 1)),
	}


## Метрики людей: всего, живых общин и самая тесная община (людей на ёмкость её округи).
static func _measure_people(w) -> Dictionary:
	var alive: Array = w.people.alive_communities()
	var crowd := 0.0
	for c in alive:
		if c.capacity > 0.0:
			crowd = maxf(crowd, c.size() / c.capacity)
	return {"people": w.people.total(), "communities": float(alive.size()), "crowding": crowd}


static func _fmt(x: float) -> String:
	if absf(x) >= 100.0 or (x != 0.0 and x == roundf(x)):  # целые (число общин) — без дробной части
		return str(roundi(x))
	return "%.3f" % x


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("не удалось записать %s" % path)
		return
	f.store_string(text)

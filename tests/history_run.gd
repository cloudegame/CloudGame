extends SceneTree
## Ночной прогон истории мира: несколько миров живут N лет (по умолчанию 200), раз в год пишутся метрики.
## Отчёт — history_report.md (итоги, минимумы и максимумы, тревоги по каждому миру), CSV по годам
## и alarms.txt (по одной тревоге в строке; пустой — тревог нет). Запускает workflow «Nightly history».
## Запуск:
##   godot --headless -s res://tests/history_run.gd
##   godot --headless -s res://tests/history_run.gd -- --years=20 --worlds=1:1,3:4 --out=/tmp/history
##   ... -- --worlds=1:1:256,1:1:1024   третье число — ширина карты (высота вдвое меньше; без него — обычный мир)
##   ... -- --break=deer   нарочно ломает метрику (проверка тревог: значение вне пределов)
## Код выхода 0 всегда: о тревогах сообщает alarms.txt (workflow заводит по ним задачу).

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")

const DEFAULT_YEARS := 200
## Миры прогона: [seed, континентов] или [seed, континентов, ширина карты] (высота — вдвое меньше).
## Последний — малый мир из меню (#207): в нём история не должна быть теснее, чем в обычном.
const DEFAULT_WORLDS := [[1, 1], [2, 1], [3, 4], [4, 1], [5, 4], [1, 1, 256]]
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
	# Люди (этап G2): численность, живые общины, сытость, умершие от голода за год, кочевья за год.
	{"id": "people", "title": "люди: численность", "min": 0.0, "max": 1.0e6, "population": true},
	{"id": "communities", "title": "люди: живых общин", "min": 1.0, "max": 1000.0},
	# Теснота: самая тесная община — людей на ёмкость её угодий (Community.capacity, кормят без охоты).
	# Рост сдерживает еда; больше CROWD_MAX ёмкостей — община живёт не по средствам (рост без предела).
	{"id": "crowding", "title": "люди: теснота (людей на ёмкость угодий, макс.)", "min": 0.0, "max": CROWD_MAX},
	{"id": "satiety", "title": "люди: средняя сытость", "min": 0.5, "max": 1.0},
	{"id": "starved", "title": "люди: умерло от голода за год", "min": 0.0, "max": 1.0e5},
	{"id": "moves", "title": "люди: кочевий за год", "min": 0.0, "max": 1.0e4},
	# Этап G3: поселения и технологии.
	{"id": "settlements", "title": "люди: поселений", "min": 0.0, "max": 1000.0},
	{"id": "techs", "title": "люди: технологий у общины в среднем", "min": 3.0, "max": 100.0},
	{"id": "disasters", "title": "катаклизмов за год", "min": 0.0, "max": 10.0},
	# Этап G4: натуральный обмен (еда, отданная соседям за прошлый год), летопись, разделения поселений.
	{"id": "exchange", "title": "люди: еды в обмене за год", "min": 0.0, "max": 1.0e5},
	{"id": "chronicle", "title": "летопись: событий за год", "min": 0.0, "max": CHRONICLE_MAX},
	{"id": "splits", "title": "люди: разделений поселений за всё время", "min": 0.0, "max": 1000.0},
	# Этап H1: государства — сколько живых, доля суши под ними (не «съедают» мир), основано за всё время.
	{"id": "states", "title": "государства: живых", "min": 0.0, "max": STATES_MAX},
	{"id": "state_land", "title": "государства: доля суши", "min": 0.0, "max": STATE_LAND_MAX},
	{"id": "states_founded", "title": "государства: основано за всё время", "min": 0.0, "max": 1000.0},
	# Этап H2: жизнь государств — слияния и распады за всё время, выходы родов за год.
	{"id": "state_merges", "title": "государства: слияний за всё время", "min": 0.0, "max": 1000.0},
	{"id": "state_breakups", "title": "государства: распадов за всё время", "min": 0.0, "max": 1000.0},
	{"id": "state_left", "title": "государства: родов вышло за год", "min": 0.0, "max": STATE_LEFT_MAX},
]

## Правила тревог.
const BOOM_FACTOR := 10.0  # численность выросла во столько раз (от начала прогона) — тревога
const SPECIES_MAX_PER_CELL := 50.0  # зверей одного вида на клетку суши в среднем — больше быть не может
const CROWD_MAX := 3.0  # людей в общине на ёмкость её угодий — больше быть не должно
const CHRONICLE_MAX := 200.0  # событий летописи за год — больше: летопись засоряется
const STATES_MAX := 40.0  # живых государств больше — объединение слишком лёгкое
const STATE_LAND_MAX := 0.5  # государства заняли больше этой доли суши — «съели» мир
const STATE_LEFT_MAX := 40.0  # родов вышло из государств за год больше — государства «рассыпаются»
## Прогон не короче стольких лет, а государств так и не было — тревога (H1: за 200 лет они появляются).
const STATES_BY_YEAR := 200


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
				var cfg := [part.get_slice(":", 0).to_int(), maxi(1, part.get_slice(":", 1).to_int())]
				if part.get_slice_count(":") > 2:
					cfg.append(maxi(16, part.get_slice(":", 2).to_int()))
				worlds.append(cfg)
		elif arg.begins_with("--out="):
			out_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--break="):
			broken = arg.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var report: PackedStringArray = []
	var all_alarms: PackedStringArray = []
	var t_all := Time.get_ticks_msec()
	for cfg in worlds:
		var width: int = cfg[2] if cfg.size() > 2 else 0
		var res := run_world(cfg[0], cfg[1], years, broken, width)
		var tag := "seed%d_c%d" % [cfg[0], cfg[1]] + ("_w%d" % width if width > 0 else "")
		_write(out_dir.path_join("history_%s.csv" % tag), res["csv"])
		report.append_array(res["report"])
		var title := world_title(cfg[0], cfg[1], width)
		for a in res["alarms"]:
			all_alarms.append("%s: %s" % [title, a])
		print("%s: %d лет за %d мс, тревог %d" % [title, years, res["ms"], res["alarms"].size()])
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


## Название мира в отчёте: «seed 1, континентов 1» (+ «карта 256×128», если размер не обычный).
static func world_title(seed_value: int, continents: int, width := 0) -> String:
	var t := "seed %d, континентов %d" % [seed_value, continents]
	if width > 0:
		t += ", карта %d×%d" % [width, width / 2]
	return t


## Прогон одного мира. Возвращает {"csv", "report" (строки Markdown), "alarms", "ms"}.
## width > 0 — ширина карты (высота вдвое меньше), 0 — мир обычного размера.
func run_world(seed_value: int, continents: int, years: int, broken := "", width := 0) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var params := {"seed": seed_value, "continents": continents}
	if width > 0:
		params["width"] = width
		params["height"] = width / 2
	var w = GameWorld.new(params)
	var metrics := METRICS.duplicate(true)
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
	if years >= STATES_BY_YEAR and last.get("states_founded", 0.0) <= 0.0:
		alarms.append("за %d лет не появилось ни одного государства" % years)
	var rep: PackedStringArray = [
		"## " + world_title(seed_value, continents, width),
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


## Значения всех метрик мира сейчас: id → число.
static func measure(w) -> Dictionary:
	var v := _measure_world(w)
	for s in w.animals.species_count():
		v[w.animals.species_id(s)] = w.animals.total(s)
	v.merge(_measure_people(w))
	return v


## Метрики людей (этап G2) — за прошедший год: замер идёт 1 января, после январских шагов, поэтому
## сытость — средняя за прошлый год (Community.close_year), катаклизмы — прошлого года, а не нового.
static func _measure_people(w) -> Dictionary:
	var p = w.people
	var moves := 0
	for c in p.communities:
		moves += c.moves
	var starved: float = p.starved_total()
	var prev: Dictionary = w.get_meta("history_run_prev", {"starved": 0.0, "moves": 0, "chronicle": 0})
	var chron: int = w.chronicle.count()
	var left: int = w.states.departures
	w.set_meta("history_run_prev", {"starved": starved, "moves": moves, "chronicle": chron, "state_left_total": left})
	var traded := 0.0
	for c in p.alive_communities():
		traded += c.last_trade.get("out", 0.0)
	var crowd := 0.0
	for c in p.alive_communities():
		crowd = maxf(crowd, c.size() / maxf(c.capacity, 1.0))
	return {
		"crowding": crowd,
		"people": p.total(),
		"communities": float(p.alive_communities().size()),
		"satiety": p.mean_last_year_satiety(),
		"starved": starved - prev["starved"],
		"moves": float(moves - prev["moves"]),
		"settlements": float(p.alive_settlements().size()),
		"techs": _mean_techs(p),
		"disasters": float(w.disasters.events_of(w.calendar.year() - 1).size()),
		"exchange": traded,
		"chronicle": float(chron - prev.get("chronicle", 0)),
		"splits": float(w.chronicle.of_kind("split").size()),
		"states": float(w.states.alive_states().size()),
		"state_land": _state_land(w),
		"states_founded": float(w.states.states.size()),
		"state_merges": float(w.states.merges),
		"state_breakups": float(w.states.breakups),
		"state_left": float(left - prev.get("state_left_total", 0)),
	}


## Доля суши (без моря) под государствами (H1).
static func _state_land(w) -> float:
	var m = w.map
	var land := 0
	var claimed := 0
	for i in m.cell_count():
		if (m.water[i] & m.WATER_SEA) != 0:
			continue
		land += 1
		if w.states.regions[i] >= 0:
			claimed += 1
	return float(claimed) / float(maxi(land, 1))


## Среднее число технологий у живой общины (G3).
static func _mean_techs(p) -> float:
	var list: Array = p.alive_communities()
	var sum := 0.0
	for c in list:
		sum += c.techs.size()
	return sum / list.size() if not list.is_empty() else 3.0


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


static func _fmt(x: float) -> String:
	if absf(x) >= 100.0:
		return str(roundi(x))
	return "%.3f" % x


static func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		push_error("не удалось записать %s" % path)
		return
	f.store_string(text)

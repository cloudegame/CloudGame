extends SceneTree
## Бенчмарк скорости и памяти симуляции (задача #45). Без окна.
##
## Замер (около 30 с на 3 повтора):
##   godot --headless -s res://tests/benchmark.gd -- --out=/tmp/bench.json [--repeats=3]
## Сравнение двух замеров (например, main и ветка PR; можно по несколько файлов через запятую):
##   godot --headless -s res://tests/benchmark.gd -- --compare --base=main.json --head=pr.json
##     [--report=bench.md] [--out=itog.json]
## Код выхода сравнения: 0 — не медленнее порогов, 1 — что-то медленнее порога.
##
## Пороги и список замеров — константы ниже, в одном месте.
## Новая система мира (животные, люди…) добавляется в бенчмарк одной строкой в SYSTEMS.
## В CI (workflow «Bench») этот же файл запускается и на main, и на ветке PR, по очереди 3 раза.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")

const FORMAT_VERSION := 1
const SEEDS := [1, 2, 3]  # миры стандартного размера (512×256), на которых меряем
const STEP_YEARS := 3  # сколько лет проживает каждый мир
const DEFAULT_REPEATS := 3  # повторов замера в одном запуске; итог — медиана
const SYSTEM_CALLS := 12  # сколько раз подряд вызываем шаг каждой системы напрямую
const MB := 1024.0 * 1024.0

# Замеры: подпись, единица, порог замедления (доля) и шум — разница, которую не считаем замедлением,
# даже если она больше порога в процентах (мелкие числа сильно скачут).
const MEASURES := {
	"worldgen_ms": {"label": "Генерация мира 512×256 (среднее по seed)", "unit": "мс", "threshold": 0.2, "noise": 50.0},
	"step_day_us": {"label": "Шаг обычного дня", "unit": "мкс", "threshold": 0.2, "noise": 20.0},
	"step_month_us": {"label": "Шаг первого дня месяца", "unit": "мкс", "threshold": 0.2, "noise": 100.0},
	"step_year_us": {"label": "Шаг первого дня года", "unit": "мкс", "threshold": 0.2, "noise": 200.0},
	"world_memory_mb": {"label": "Память одного мира", "unit": "МБ", "threshold": 0.2, "noise": 2.0},
	"peak_memory_mb": {"label": "Пиковая память процесса", "unit": "МБ", "threshold": 0.2, "noise": 5.0},
}
# Замеры шагов сравниваются, только если состав систем в планировщике одинаковый
# (новая система — это новая работа, а не замедление старой).
const STEP_MEASURES := ["step_day_us", "step_month_us", "step_year_us"]

# Системы мира: поле GameWorld, метод шага (получает календарь) и подпись.
# Каждая система — отдельный замер «system_<name>_us». Если у мира нет такого поля, замер пропускается.
# Пример: {"name": "animals", "field": "animals", "method": "step_month", "label": "Животные: шаг месяца"},
const SYSTEMS := [
	{"name": "animals", "field": "animals", "method": "step_month", "label": "Животные: шаг месяца"},
	{"name": "tech", "field": "people", "method": "step_develop", "label": "Развитие общин (G3): шаг года"},
	{"name": "states", "field": "states", "method": "step_year", "label": "Государства (H1): шаг года"},
]
const SYSTEM_THRESHOLD := 0.2
const SYSTEM_NOISE_US := 200.0

const STATUS_TEXT := {
	"ok": "в норме",
	"faster": "быстрее",
	"slower": "**МЕДЛЕННЕЕ**",
	"new": "новый замер",
	"removed": "замер убран",
	"systems_changed": "другой состав систем — не сравнивается",
	"no_data": "нет данных",
}


func _initialize() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	if args.has("compare"):
		quit(_run_compare(args))
		return
	var repeats := maxi(1, int(args.get("repeats", DEFAULT_REPEATS)))
	var out: String = args.get("out", "res://bench.json")
	var result := measure(SEEDS, STEP_YEARS, repeats)
	_save_json(out, result)
	print(report([], [result]))
	print("Записано: %s" % out)
	quit(0)


## Аргументы вида --key=value и --flag.
static func _parse_args(list: PackedStringArray) -> Dictionary:
	var d := {}
	for a in list:
		if not a.begins_with("--"):
			continue
		var s := a.substr(2)
		var eq := s.find("=")
		if eq < 0:
			d[s] = true
		else:
			d[s.substr(0, eq)] = s.substr(eq + 1)
	return d


## Замер: repeats раз по всем seed. extra — добавочные параметры мира (тестам — маленький мир).
static func measure(seeds: Array, years: int, repeats: int, extra := {}) -> Dictionary:
	var samples := {}
	var signature := ""
	for r in repeats:
		var one := _measure_once(seeds, years, extra)
		signature = one["signature"]
		for key in one["values"]:
			if not samples.has(key):
				samples[key] = []
			samples[key].append(one["values"][key])
	# Пиковая память — одна на весь процесс, после всех повторов.
	samples["peak_memory_mb"] = [OS.get_static_memory_peak_usage() / MB]
	var measures := {}
	for key in samples:
		var lim := limits(key)
		var m := {"value": median(samples[key]), "samples": samples[key], "label": lim["label"], "unit": lim["unit"]}
		if key in STEP_MEASURES:
			m["signature"] = signature
		measures[key] = m
	return {
		"format": FORMAT_VERSION,
		"godot": Engine.get_version_info()["string"],
		"seeds": seeds,
		"years": years,
		"repeats": repeats,
		"measures": measures,
	}


static func _measure_once(seeds: Array, years: int, extra: Dictionary) -> Dictionary:
	var gen_ms := 0.0
	var mem_mb := 0.0
	var sums := {"step_day_us": 0.0, "step_month_us": 0.0, "step_year_us": 0.0}
	var counts := {"step_day_us": 0, "step_month_us": 0, "step_year_us": 0}
	var sys_sums := {}
	var signature := ""
	for s in seeds:
		var params := extra.duplicate()
		params["seed"] = s
		var mem_before := OS.get_static_memory_usage()
		var t0 := Time.get_ticks_usec()
		var world = GameWorld.new(params)
		gen_ms += (Time.get_ticks_usec() - t0) / 1000.0
		var sch = world.scheduler
		signature = (
			"день %d, месяц %d, год %d"
			% [
				sch.subscriber_count(Scheduler.Period.DAILY),
				sch.subscriber_count(Scheduler.Period.MONTHLY),
				sch.subscriber_count(Scheduler.Period.YEARLY),
			]
		)
		for d in years * Calendar.DAYS_PER_YEAR:
			var t := Time.get_ticks_usec()
			world.step_day()
			var dt := float(Time.get_ticks_usec() - t)
			var key := "step_day_us"
			if world.calendar.is_year_start():
				key = "step_year_us"
			elif world.calendar.is_month_start():
				key = "step_month_us"
			sums[key] += dt
			counts[key] += 1
		for sys in SYSTEMS:
			var obj = world.get(sys["field"])
			if obj == null or not obj.has_method(sys["method"]):
				continue
			var t := Time.get_ticks_usec()
			for i in SYSTEM_CALLS:
				obj.call(sys["method"], world.calendar)
			var key: String = "system_%s_us" % sys["name"]
			sys_sums[key] = sys_sums.get(key, 0.0) + float(Time.get_ticks_usec() - t) / SYSTEM_CALLS
		mem_mb += (OS.get_static_memory_usage() - mem_before) / MB
		world = null  # освободить мир до замера памяти следующего
	var n := float(seeds.size())
	var values := {"worldgen_ms": gen_ms / n, "world_memory_mb": mem_mb / n}
	for key in sums:
		if counts[key] > 0:
			values[key] = sums[key] / counts[key]
	for key in sys_sums:
		values[key] = sys_sums[key] / n
	return {"values": values, "signature": signature}


## Подпись, единица, порог и шум замера (для систем — общие константы).
static func limits(key: String) -> Dictionary:
	if MEASURES.has(key):
		return MEASURES[key]
	var label := key
	for sys in SYSTEMS:
		if key == "system_%s_us" % sys["name"]:
			label = sys["label"]
	return {"label": label, "unit": "мкс", "threshold": SYSTEM_THRESHOLD, "noise": SYSTEM_NOISE_US}


static func median(list: Array) -> float:
	if list.is_empty():
		return 0.0
	var a := list.duplicate()
	a.sort()
	var k := a.size() / 2
	if a.size() % 2 == 1:
		return float(a[k])
	return (float(a[k - 1]) + float(a[k])) / 2.0


## Сравнить замеры main (base) и ветки (head). Каждый — список результатов measure() или файлов JSON.
## Возвращает строки таблицы и число замедлений.
static func compare(base: Array, head: Array) -> Dictionary:
	var b := _merge(base)
	var h := _merge(head)
	var keys: Array = []
	for key in MEASURES:
		if b.has(key) or h.has(key):
			keys.append(key)
	var extra: Array = []
	for d in [b, h]:
		for key in d:
			if not MEASURES.has(key) and not extra.has(key):
				extra.append(key)
	extra.sort()
	keys.append_array(extra)
	var rows := []
	var regressions := 0
	for key in keys:
		var lim := limits(key)
		var src: Dictionary = h[key] if h.has(key) else b[key]
		var row := {"key": key, "label": src.get("label", lim["label"]), "unit": src.get("unit", lim["unit"])}
		row["base"] = b[key]["value"] if b.has(key) else null
		row["head"] = h[key]["value"] if h.has(key) else null
		row["status"] = _status(key, b.get(key), h.get(key), lim)
		if row["status"] == "slower":
			regressions += 1
		rows.append(row)
	return {"rows": rows, "regressions": regressions}


static func _status(key: String, b, h, lim: Dictionary) -> String:
	if b == null and h == null:
		return "no_data"
	if b == null:
		return "new" if h != null else "no_data"
	if h == null:
		return "removed"
	if key in STEP_MEASURES and str(b.get("signature", "")) != str(h.get("signature", "")):
		return "systems_changed"
	var bv: float = b["value"]
	var hv: float = h["value"]
	if hv > bv * (1.0 + lim["threshold"]) and hv - bv > lim["noise"]:
		return "slower"
	if hv < bv * (1.0 - lim["threshold"]) and bv - hv > lim["noise"]:
		return "faster"
	return "ok"


## Несколько результатов одной стороны → медиана по каждому замеру.
static func _merge(results: Array) -> Dictionary:
	var values := {}
	var info := {}
	for r in results:
		var ms: Dictionary = r.get("measures", {})
		for key in ms:
			if not values.has(key):
				values[key] = []
				info[key] = ms[key]
			values[key].append(float(ms[key]["value"]))
	var out := {}
	for key in values:
		var m: Dictionary = info[key].duplicate()
		m["value"] = median(values[key])
		m["runs"] = values[key]
		out[key] = m
	return out


## Таблица Markdown «было → стало».
static func report(base: Array, head: Array) -> String:
	var c := compare(base, head)
	var lines := []
	lines.append("| Замер | было (main) | стало | изменение | итог |")
	lines.append("|---|---|---|---|---|")
	for row in c["rows"]:
		var unit: String = row["unit"]
		var was := "—" if row["base"] == null else "%s %s" % [_num(row["base"]), unit]
		var now := "—" if row["head"] == null else "%s %s" % [_num(row["head"]), unit]
		var change := "—"
		if row["base"] != null and row["head"] != null and float(row["base"]) > 0.0:
			change = "%+.0f%%" % ((float(row["head"]) / float(row["base"]) - 1.0) * 100.0)
		lines.append("| %s | %s | %s | %s | %s |" % [row["label"], was, now, change, STATUS_TEXT[row["status"]]])
	var text := "\n".join(lines)
	if base.is_empty():
		text += "\n\nСравнения нет: замеров main нет."
	elif c["regressions"] > 0:
		text += (
			"\n\nМедленнее порога: %d. Порог и шум каждого замера — `MEASURES` в `tests/benchmark.gd`."
			% [c["regressions"]]
		)
	else:
		text += "\n\nНичего не стало медленнее порога."
	return text


static func _num(v) -> String:
	var f := float(v)
	if absf(f) >= 100.0:
		return "%.0f" % f
	return "%.1f" % f


func _run_compare(args: Dictionary) -> int:
	var base := _load_list(str(args.get("base", "")))
	var head := _load_list(str(args.get("head", "")))
	if head.is_empty():
		printerr("Нет замеров ветки (--head)")
		return 1
	var text := report(base, head)
	print(text)
	if args.has("report"):
		var f := FileAccess.open(str(args["report"]), FileAccess.WRITE)
		if f:
			f.store_string(text + "\n")
	var c := compare(base, head)
	if args.has("out"):
		_save_json(str(args["out"]), {"format": FORMAT_VERSION, "regressions": c["regressions"], "rows": c["rows"]})
	return 1 if c["regressions"] > 0 else 0


## Файлы через запятую; отсутствующие и битые пропускаем с сообщением.
static func _load_list(paths: String) -> Array:
	var out := []
	for p in paths.split(",", false):
		var text := FileAccess.get_file_as_string(p)
		var data = JSON.parse_string(text) if text != "" else null
		if data is Dictionary and data.has("measures"):
			out.append(data)
		else:
			printerr("Пропущен файл замеров: %s" % p)
	return out


static func _save_json(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("Не удалось записать %s" % path)
		return
	f.store_string(JSON.stringify(data, "  ") + "\n")

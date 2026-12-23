extends SceneTree
## Долгий замер скорости и памяти симуляции (задача #160, проверка кандидата 0.1). Без окна.
## Один мир живёт N лет; раз в DECADE лет печатается строка: средний и худший шаг обычного дня,
## первого дня месяца и первого дня года (мкс), память процесса, людей, общин, поселений, государств,
## снимков истории и событий летописи. Рост памяти по десятилетиям показывает утечки
## (память должна расти только с историей и летописью).
## Дни дольше SPIKE_US печатаются как «рывки» с раскладкой по системам планировщика;
## в конце — время каждой системы за последнее десятилетие.
## Запуск:
##   godot --headless -s res://tests/long_run_probe.gd -- --seed=1 --years=200 [--continents=4]

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")

const DEFAULT_YEARS := 200
const DECADE := 10  # раз во столько лет печатается строка
const SPIKE_US := 30000.0  # шаг дня дольше этого — «рывок»
const MB := 1024.0 * 1024.0
const PERIODS := ["день", "месяц", "год"]
# Шаги — в мкс, МБ — память процесса.
const HEADER := "год;день;день_макс;месяц;месяц_макс;год;год_макс;МБ;людей;общин;поселений;государств;снимков;летопись"

# Время систем: «период/файл.метод» → [сумма мкс, вызовов, худший, последний вызов].
var sys_time := {}


func _initialize() -> void:
	var seed_value := 1
	var years := DEFAULT_YEARS
	var continents := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			seed_value = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--years="):
			years = maxi(1, arg.get_slice("=", 1).to_int())
		elif arg.begins_with("--continents="):
			continents = maxi(1, arg.get_slice("=", 1).to_int())
	var mem0 := OS.get_static_memory_usage()
	var t0 := Time.get_ticks_usec()
	var world = GameWorld.new({"seed": seed_value, "continents": continents})
	var gen_ms := (Time.get_ticks_usec() - t0) / 1000
	var world_mb := (OS.get_static_memory_usage() - mem0) / MB
	print("seed=%d: мир создан за %d мс, память мира %.1f МБ" % [seed_value, gen_ms, world_mb])
	_wrap_systems(world.scheduler)
	print(HEADER)
	var sums := {"d": 0.0, "m": 0.0, "y": 0.0}
	var counts := {"d": 0, "m": 0, "y": 0}
	var worst := {"d": 0.0, "m": 0.0, "y": 0.0}
	var total := years * Calendar.DAYS_PER_YEAR
	for day in total:
		for name in sys_time:
			sys_time[name][3] = 0.0
		var t := Time.get_ticks_usec()
		world.step_day()
		var dt := float(Time.get_ticks_usec() - t)
		var key := "d"
		if world.calendar.is_year_start():
			key = "y"
		elif world.calendar.is_month_start():
			key = "m"
		sums[key] += dt
		counts[key] += 1
		worst[key] = maxf(worst[key], dt)
		if dt > SPIKE_US:
			_print_spike(world, dt)
		if world.calendar.is_year_start() and (day + 1) % (DECADE * Calendar.DAYS_PER_YEAR) == 0:
			print(_line(world, (day + 1) / Calendar.DAYS_PER_YEAR, sums, counts, worst))
			if day + 1 < total:
				for name in sys_time:
					sys_time[name] = [0.0, 0, 0.0, 0.0]  # системы — за последнее десятилетие
			for k in sums:
				sums[k] = 0.0
				counts[k] = 0
				worst[k] = 0.0
	print("Системы за последнее десятилетие (среднее / худшее, мкс):")
	for name in sys_time:
		var v: Array = sys_time[name]
		print("  %s: %.0f / %.0f (вызовов %d)" % [name, v[0] / maxi(1, v[1]), v[2], v[1]])
	print("Пик памяти процесса: %.1f МБ" % (OS.get_static_memory_peak_usage() / MB))
	quit(0)


## Строка десятилетия (см. HEADER).
func _line(world, year: int, sums: Dictionary, counts: Dictionary, worst: Dictionary) -> String:
	var p = world.people
	var parts := [str(year)]
	for k in ["d", "m", "y"]:
		parts.append("%.0f" % (sums[k] / maxi(1, counts[k])))
		parts.append("%.0f" % worst[k])
	parts.append("%.1f" % (OS.get_static_memory_usage() / MB))
	parts.append(str(int(p.total())))
	parts.append(str(p.alive_communities().size()))
	parts.append(str(p.alive_settlements().size()))
	parts.append(str(world.states.alive_states().size()))
	parts.append(str(world.history.snapshots.size()))
	parts.append(str(world.chronicle.events.size()))
	return ";".join(parts)


## Обернуть подписчиков планировщика замером времени: каждая система копит своё время в sys_time.
func _wrap_systems(sch) -> void:
	for period in sch._subscribers:
		var list: Array = sch._subscribers[period]
		for i in list.size():
			var cb: Callable = list[i]
			var file: String = cb.get_object().get_script().resource_path.get_file()
			var name := "%s/%s.%s" % [PERIODS[period], file, cb.get_method()]
			sys_time[name] = [0.0, 0, 0.0, 0.0]
			list[i] = func(cal): _timed(name, cb, cal)


func _timed(name: String, cb: Callable, cal) -> void:
	var t := Time.get_ticks_usec()
	cb.call(cal)
	var dt := float(Time.get_ticks_usec() - t)
	var v: Array = sys_time[name]
	v[0] += dt
	v[1] += 1
	v[2] = maxf(v[2], dt)
	v[3] = dt


## Рывок: дата и системы, которые в этот день заняли больше десятой доли порога.
func _print_spike(world, dt: float) -> void:
	var parts: PackedStringArray = []
	for name in sys_time:
		var v: Array = sys_time[name]
		if v[3] > SPIKE_US / 10.0:
			parts.append("%s %.0f мс" % [name, v[3] / 1000.0])
	print("  рывок %s: %.0f мс (%s)" % [world.calendar.date_string(), dt / 1000.0, ", ".join(parts)])

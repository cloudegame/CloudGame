extends SceneTree
## Баланс животных на долгом прогоне: численность видов по годам на нескольких seed.
## Запуск: godot --headless -s res://tests/animal_balance.gd -- [--years=100] [--seeds=1,2,3,4,5]

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")


func _initialize() -> void:
	var years := 100
	var seeds := [1, 2, 3, 4, 5]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--years="):
			years = arg.get_slice("=", 1).to_int()
		elif arg.begins_with("--seeds="):
			seeds = Array(arg.get_slice("=", 1).split(",")).map(func(v): return int(v))
	for seed_value in seeds:
		var t0 := Time.get_ticks_msec()
		var w = GameWorld.new({"seed": seed_value})
		var a = w.animals
		print("seed %d: мир за %d мс" % [seed_value, Time.get_ticks_msec() - t0])
		_print_row(a, 0)
		t0 = Time.get_ticks_msec()
		for y in years:
			w.step_days(Calendar.DAYS_PER_YEAR)
			if (y + 1) % 10 == 0 or y < 3:
				_print_row(a, y + 1)
		print("  %d лет за %d мс" % [years, Time.get_ticks_msec() - t0])
	quit()


func _print_row(a, year: int) -> void:
	var parts: PackedStringArray = []
	for s in a.species_count():
		var occupied := 0
		for c in a.chunk_count:
			if a.population(s, c) > 0.0:
				occupied += 1
		parts.append("%s %d (%d уч.)" % [a.species_name(s), int(a.total(s)), occupied])
	print("  год %3d: %s" % [year, ", ".join(parts)])

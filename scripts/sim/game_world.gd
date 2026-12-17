extends RefCounted
## Мир версии 0.1: карта из участков, календарь и планировщик систем.
## Создаётся детерминированно из параметров (WorldParams). Без узлов Godot.
## Прототип деревни (world.gd) — отдельная старая модель, сохранена для будущего вселения.

const WorldParams = preload("res://scripts/sim/world_params.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")
const Calendar = preload("res://scripts/sim/calendar.gd")
const Scheduler = preload("res://scripts/sim/scheduler.gd")
const WorldGenerator = preload("res://scripts/sim/world_generator.gd")
const Animals = preload("res://scripts/sim/animals.gd")

var params
var rng := RandomNumberGenerator.new()
var map
var calendar
var scheduler
var animals  # дикие животные: популяции по участкам (этап F)


## params — WorldParams или словарь с теми же ключами (см. WorldParams.from_dict).
func _init(p = null) -> void:
	if p == null:
		params = WorldParams.new()
	elif p is Dictionary:
		params = WorldParams.from_dict(p)
	else:
		params = p
		params.clamp_values()  # параметры могли собрать вручную, без from_dict
	rng.seed = params.seed_value
	map = WorldMap.new(params.width, params.height, params.chunk_size)
	WorldGenerator.generate(map, params, rng)
	calendar = Calendar.new()
	scheduler = Scheduler.new(calendar)
	animals = Animals.new(map, rng)
	scheduler.subscribe(Scheduler.Period.MONTHLY, animals.step_month)


## Прожить один игровой день.
func step_day() -> void:
	scheduler.step_day()


## Прожить несколько дней подряд (столько, сколько насчитал TimeControl).
func step_days(n: int) -> void:
	for i in n:
		scheduler.step_day()

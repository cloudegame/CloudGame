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
const People = preload("res://scripts/sim/people/people.gd")
const History = preload("res://scripts/sim/history.gd")
const Lakes = preload("res://scripts/sim/lakes.gd")
const Disasters = preload("res://scripts/sim/disasters.gd")
const States = preload("res://scripts/sim/people/states.gd")

var params
var rng := RandomNumberGenerator.new()
var map
var calendar
var scheduler
var animals  # дикие животные: популяции по участкам (этап F)
var disasters  # катаклизмы: засуха и холодная зима (этап G2)
var people  # люди: родовые общины и народы (этап G)
var states  # государства: мирное объединение родов, правители, территория (этап H1)
var history  # снимки состояния мира раз в год (основа машины времени)
var chronicle  # летопись событий мира (G4): пока её пишут люди (people.chronicle)
var lakes  # наполненность солёных озёр по годам (#55)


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
	# Порядок месячного шага: звери (урожайность года) → катаклизмы (в январе — новые) → еда людей.
	disasters = Disasters.new(map, rng, animals)
	scheduler.subscribe(Scheduler.Period.MONTHLY, disasters.step_month)
	people = People.new(map, rng, animals, disasters)
	scheduler.subscribe(Scheduler.Period.MONTHLY, people.step_month)
	scheduler.subscribe(Scheduler.Period.YEARLY, people.step_year)
	scheduler.subscribe(Scheduler.Period.YEARLY, people.step_develop)  # технологии, оседание, рост (G3–G4)
	states = States.new(map, rng, people)
	scheduler.subscribe(Scheduler.Period.YEARLY, states.step_year)  # государства (H1), после развития общин
	chronicle = people.chronicle
	history = History.new()
	history.record(calendar.year(), people, disasters, states)
	scheduler.subscribe(Scheduler.Period.YEARLY, _record_history)
	lakes = Lakes.new(map, rng, disasters)
	scheduler.subscribe(Scheduler.Period.YEARLY, lakes.step_year)


## Прожить один игровой день.
func step_day() -> void:
	scheduler.step_day()


## Прожить несколько дней подряд (столько, сколько насчитал TimeControl).
func step_days(n: int) -> void:
	for i in n:
		scheduler.step_day()


## Снимок истории на начало нового года (после шага всех годовых систем).
func _record_history(cal) -> void:
	history.record(cal.year(), people, disasters, states)

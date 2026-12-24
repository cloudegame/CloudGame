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
const SAVE_SKIP := ["scheduler"]  # подписки планировщика — Callable, их восстанавливает rewire()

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
## generate = false — пустой мир без генерации: его заполняет загрузка сохранения (SaveCodec), затем rewire().
func _init(p = null, generate := true) -> void:
	if not generate:
		return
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
	animals = Animals.new(map, rng)
	# Порядок месячного шага: звери (урожайность года) → катаклизмы (в январе — новые) → еда людей.
	disasters = Disasters.new(map, rng, animals)
	people = People.new(map, rng, animals, disasters)
	states = States.new(map, rng, people)
	chronicle = people.chronicle
	history = History.new()
	history.record(calendar.year(), people, disasters, states)
	lakes = Lakes.new(map, rng, disasters)
	rewire()


## Подписать системы на шаги планировщика (новый планировщик на календаре мира). Порядок подписки —
## порядок вызова в одном дне, от него зависит история мира. Вызывается при создании и после загрузки
## (подписки — Callable, они не сохраняются).
func rewire() -> void:
	scheduler = Scheduler.new(calendar)
	scheduler.subscribe(Scheduler.Period.MONTHLY, animals.step_month)
	scheduler.subscribe(Scheduler.Period.MONTHLY, disasters.step_month)
	scheduler.subscribe(Scheduler.Period.MONTHLY, people.step_month)
	scheduler.subscribe(Scheduler.Period.YEARLY, people.step_year)
	scheduler.subscribe(Scheduler.Period.YEARLY, people.step_develop)  # технологии, оседание, рост (G3–G4)
	scheduler.subscribe(Scheduler.Period.DAILY, people.step_day)  # места для новых поселений — заранее (#162)
	scheduler.subscribe(Scheduler.Period.YEARLY, states.step_year)  # государства (H1), после развития общин
	scheduler.subscribe(Scheduler.Period.DAILY, _step_states_day)  # пересчёт территории — понемногу по дням (#162)
	scheduler.subscribe(Scheduler.Period.YEARLY, _record_history)
	scheduler.subscribe(Scheduler.Period.YEARLY, lakes.step_year)


## Прожить один игровой день.
func step_day() -> void:
	scheduler.step_day()


## Прожить несколько дней подряд (столько, сколько насчитал TimeControl).
func step_days(n: int) -> void:
	for i in n:
		scheduler.step_day()


## Шаг дня государств: доделать начатый в шаге года пересчёт территории. Готово — новые границы идут
## и в снимок истории этого года (он записан 1 января, пока границы были прежние).
func _step_states_day(cal) -> void:
	if not states.territory_pending():
		return
	states.step_day(cal)
	if not states.territory_pending():
		history.refresh_borders(cal.year(), states)


## Снимок истории на начало нового года (после шага всех годовых систем).
func _record_history(cal) -> void:
	history.record(cal.year(), people, disasters, states)

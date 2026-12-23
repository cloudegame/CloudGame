extends RefCounted
## Житель деревни: потребности, распорядок дня, работа и торговля.
## Пока житель не захвачен игроком, им управляет простой ИИ в tick().

enum Profession { FARMER, WOODCUTTER }
enum State { SLEEPING, WALKING, WORKING, IDLE }
enum Goal { HOME, WORK, MARKET }

const STEP := 40.0  # пикселей за тик при ходьбе
const ARRIVE_DIST := 4.0
const INTERACT_DIST := 40.0  # насколько близко игрок должен подойти к месту
const HUNGER_PER_TICK := 0.7  # ~100 за сутки
const ENERGY_AWAKE := 0.6
const ENERGY_SLEEP := 1.5
const EAT_THRESHOLD := 60.0
const FOOD_SATIATION := 40.0
const TICKS_PER_PRODUCT := 8  # за 8 часов работы ~6 единиц товара
const WOOD_PER_DAY := 2
const WORK_START := 8
const WORK_END := 17
const KEEP_FOOD := 3  # сколько еды житель оставляет себе
const KEEP_WOOD := 3

var id: int
var name: String
var profession: int
var state: int = State.SLEEPING
var goal: int = Goal.HOME

var position := Vector2.ZERO
var prev_position := Vector2.ZERO  # для плавной отрисовки между тиками
var home := Vector2.ZERO  # у двери своей избы
var work := Vector2.ZERO  # точка на своём рабочем месте
var workplace := -1  # номер рабочего места в world.layout.workplaces
var work_spot := -1  # номер точки на этом рабочем месте (у каждой точки — свой работник)

var hunger := 20.0  # 0 — сыт, 100 — голодает
var energy := 80.0  # 0 — валится с ног, 100 — бодр
var money := 30.0
var food := 3
var wood := 3

var sleep_hour := 22
var wake_hour := 6
var possessed := false
var starving_ticks := 0
var cold_days := 0
var _work_progress := 0
# Путь по дорожкам к текущей цели (#13).
var _route := PackedVector2Array()
var _route_i := 0
var _route_target := Vector2.INF


func profession_name() -> String:
	return "фермер" if profession == Profession.FARMER else "лесоруб"


func state_name() -> String:
	match state:
		State.SLEEPING:
			return "спит"
		State.WALKING:
			return "идёт"
		State.WORKING:
			return "работает"
	return "отдыхает"


func product() -> String:
	return "food" if profession == Profession.FARMER else "wood"


func is_sleep_time(hour: int) -> bool:
	return hour >= sleep_hour or hour < wake_hour


func tick(world) -> void:
	prev_position = position
	hunger = minf(hunger + HUNGER_PER_TICK, 100.0)
	starving_ticks = starving_ticks + 1 if hunger >= 100.0 else 0

	if state == State.SLEEPING:
		energy = minf(energy + ENERGY_SLEEP, 100.0)
	else:
		energy = maxf(energy - ENERGY_AWAKE, 0.0)

	if possessed:
		# Телом управляет игрок. Работа, начатая клавишей E, идёт с той же скоростью,
		# что у ИИ, пока игрок стоит у места работы.
		if state == State.WORKING and position.distance_to(work) < INTERACT_DIST:
			_do_work()
		return

	_think(world)


func _think(world) -> void:
	var hour: int = world.clock.hour()

	if state == State.SLEEPING:
		if not is_sleep_time(hour) and energy > 50.0:
			state = State.IDLE
		else:
			return

	if hunger > EAT_THRESHOLD and food > 0:
		_eat()

	# Выбор цели по приоритетам.
	if is_sleep_time(hour) or energy < 5.0:
		goal = Goal.HOME
	elif hunger > EAT_THRESHOLD and food == 0 and money >= world.market.buy_cost("food", 1):
		goal = Goal.MARKET
	elif hour >= WORK_START and hour < WORK_END:
		goal = Goal.WORK
	elif _has_surplus() or wood < WOOD_PER_DAY or food < KEEP_FOOD:
		goal = Goal.MARKET
	else:
		goal = Goal.HOME

	var target := _goal_position(world)
	if position.distance_to(target) > ARRIVE_DIST:
		state = State.WALKING
		if target != _route_target or _route_i >= _route.size():
			_route = world.route(position, target)
			_route_i = 0
			_route_target = target
		_walk(STEP)
		return

	_act_at_goal(world)


func _goal_position(world) -> Vector2:
	match goal:
		Goal.WORK:
			return work
		Goal.MARKET:
			return world.market_pos
	return home


## Пройти по пути до step пикселей: точки пути проходятся одна за другой.
func _walk(step: float) -> void:
	var budget := step
	while budget > 0.0 and _route_i < _route.size():
		var p := _route[_route_i]
		var d := position.distance_to(p)
		if d <= budget:
			position = p
			budget -= d
			_route_i += 1
		else:
			position = position.move_toward(p, budget)
			budget = 0.0


func clear_route() -> void:
	_route = PackedVector2Array()
	_route_i = 0
	_route_target = Vector2.INF


func _act_at_goal(world) -> void:
	match goal:
		Goal.HOME:
			if is_sleep_time(world.clock.hour()) or energy < 5.0:
				state = State.SLEEPING
			else:
				state = State.IDLE
		Goal.WORK:
			state = State.WORKING
			_do_work()
		Goal.MARKET:
			state = State.IDLE
			_trade(world.market)


func _do_work() -> void:
	_work_progress += 1
	if _work_progress >= TICKS_PER_PRODUCT:
		_work_progress = 0
		if profession == Profession.FARMER:
			food += 1
		else:
			wood += 1


func _eat() -> void:
	food -= 1
	hunger = maxf(hunger - FOOD_SATIATION, 0.0)


func _has_surplus() -> bool:
	return food > KEEP_FOOD + 2 or wood > KEEP_WOOD + 2


func _trade(market) -> void:
	# Продаём излишки.
	if food > KEEP_FOOD:
		money += market.sell("food", food - KEEP_FOOD)
		food = KEEP_FOOD
	if wood > KEEP_WOOD:
		money += market.sell("wood", wood - KEEP_WOOD)
		wood = KEEP_WOOD
	# Докупаем нужное, пока хватает денег.
	while food < KEEP_FOOD and money >= market.buy_cost("food", 1) and market.buy("food", 1):
		money -= market.prices["food"]
		food += 1
	while wood < WOOD_PER_DAY and money >= market.buy_cost("wood", 1) and market.buy("wood", 1):
		money -= market.prices["wood"]
		wood += 1
	if hunger > EAT_THRESHOLD and food > 0:
		_eat()


## Вызывается раз в сутки (в полночь).
func daily_update(_world) -> void:
	if wood >= WOOD_PER_DAY:
		wood -= WOOD_PER_DAY
	else:
		wood = 0
		cold_days += 1
		energy = maxf(energy - 20.0, 0.0)  # ночь в холодном доме


func change_profession(world, new_profession: int) -> void:
	profession = new_profession
	world.assign_work(self)
	_work_progress = 0


## Действие игрока (клавиша E) рядом с местом: дома — поесть, у работы — поработать, на рынке — торговать.
func player_action(world) -> String:
	if position.distance_to(world.market_pos) < INTERACT_DIST * 2.0:
		_trade(world.market)
		return "Поторговал на рынке"
	if position.distance_to(work) < INTERACT_DIST:
		# Работа занимает игровое время: товар появится через TICKS_PER_PRODUCT тиков,
		# как у жителей под управлением ИИ. Шаг в сторону (WASD) прерывает работу.
		var item := "еда" if profession == Profession.FARMER else "дрова"
		if state == State.WORKING:
			return "Работаешь: +1 %s каждые %d ч" % [item, TICKS_PER_PRODUCT]
		state = State.WORKING
		return "Начал работать: +1 %s каждые %d ч" % [item, TICKS_PER_PRODUCT]
	if position.distance_to(home) < INTERACT_DIST and food > 0:
		_eat()
		return "Поел дома"
	return "Здесь нечего делать"

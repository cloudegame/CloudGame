extends RefCounted
## Мир симуляции. Не зависит от узлов Godot и отрисовки:
## его можно гонять в тестах без окна и при необходимости перенести на другой движок.

const SimClock = preload("res://scripts/sim/sim_clock.gd")
const Market = preload("res://scripts/sim/market.gd")
const Villager = preload("res://scripts/sim/villager.gd")
const SettlementLayout = preload("res://scripts/sim/settlement_layout.gd")

const NAMES := [
	"Иван",
	"Марья",
	"Пётр",
	"Анна",
	"Фёдор",
	"Дарья",
	"Никита",
	"Ольга",
	"Степан",
	"Агафья",
	"Семён",
	"Варвара",
	"Григорий",
	"Аксинья",
	"Тимофей",
	"Ульяна",
	"Борис",
	"Злата",
	"Лука",
	"Василиса",
	"Матвей",
	"Пелагея",
	"Егор",
	"Ефросинья",
]

const MIN_PER_PROFESSION := 2
const VILLAGE_SIZE := Vector2(1280, 720)  # размер деревни в пикселях мира
const SPARE_WORKERS := 2  # рабочих мест с запасом: профессии меняются (_rebalance_professions)
const PROFESSION_KEYS := {Villager.Profession.FARMER: "farmer", Villager.Profession.WOODCUTTER: "woodcutter"}

var clock
var market
var rng := RandomNumberGenerator.new()
var villagers: Array = []
var possessed_id := -1

## Планировка деревни (#13): избы, дорожки, рабочие места. Жители ходят по её дорожкам.
var layout
var biome := "meadow"
var market_pos := Vector2(640, 380)
var field_pos := Vector2(190, 190)
var forest_pos := Vector2(1090, 190)
var _last_day := 1
var _work_load := {}  # номер рабочего места -> сколько жителей там работает


func _init(seed_value: int = 1, population: int = 24, p_biome := "meadow", water := "") -> void:
	rng.seed = seed_value
	biome = p_biome
	clock = SimClock.new()
	market = Market.new()
	var farmers := (population + 1) / 2
	var woodcutters := population / 2
	var params := {
		"size": VILLAGE_SIZE,
		"houses": population,
		"farmers": farmers + SPARE_WORKERS if population > 0 else 0,
		"woodcutters": woodcutters + SPARE_WORKERS if population > 0 else 0,
		"biome": biome,
		"water": water,
	}
	layout = SettlementLayout.new(rng, params)
	biome = layout.biome
	market_pos = layout.market_spot
	field_pos = layout.farm_center
	forest_pos = layout.forest_center
	for i in population:
		villagers.append(_make_villager(i))


func _make_villager(i: int) -> Variant:
	var v = Villager.new()
	v.id = i
	v.name = NAMES[i % NAMES.size()]
	v.profession = Villager.Profession.FARMER if i % 2 == 0 else Villager.Profession.WOODCUTTER
	var houses: Array = layout.houses
	v.home = houses[i % houses.size()].door if not houses.is_empty() else market_pos
	assign_work(v)
	v.position = v.home
	v.prev_position = v.home
	v.sleep_hour = rng.randi_range(21, 23)
	v.wake_hour = rng.randi_range(5, 7)
	v.money = rng.randf_range(20.0, 40.0)
	return v


## Дать жителю рабочее место его профессии: самое свободное (при равенстве — с меньшим номером).
## Место у работы — одна из точек этого места (на поле, у пня или козел).
func assign_work(v) -> void:
	if v.workplace >= 0:
		_work_load[v.workplace] = maxi(int(_work_load.get(v.workplace, 1)) - 1, 0)
	v.workplace = -1
	var best := -1
	var best_load := 1 << 30
	for i in layout.workplaces_for(PROFESSION_KEYS[v.profession]):
		var load: int = _work_load.get(i, 0)
		if load < best_load:
			best_load = load
			best = i
	if best < 0:
		v.work = field_pos if v.profession == Villager.Profession.FARMER else forest_pos
		return
	var spots: Array = layout.workplaces[best].spots
	v.workplace = best
	v.work = spots[best_load % spots.size()]
	_work_load[best] = best_load + 1


## Путь по дорожкам деревни (точки), последняя точка — to.
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	return layout.route(from, to)


func tick() -> void:
	clock.advance()
	for v in villagers:
		v.tick(self)
	if clock.day() != _last_day:
		_last_day = clock.day()
		for v in villagers:
			v.daily_update(self)
		_rebalance_professions()
		market.daily_update()


## Раз в сутки: если одного товара на рынке избыток, а другого не хватает,
## один житель переходит на дефицитную профессию. Так деревня сама подстраивается.
func _rebalance_professions() -> void:
	var pairs := [
		["food", "wood", Villager.Profession.FARMER, Villager.Profession.WOODCUTTER],
		["wood", "food", Villager.Profession.WOODCUTTER, Villager.Profession.FARMER],
	]
	for pair in pairs:
		if market.stock[pair[0]] > Market.TARGET_STOCK * 1.5 and market.stock[pair[1]] < Market.TARGET_STOCK:
			var candidates: Array = []
			for v in villagers:
				if v.profession == pair[2] and not v.possessed:
					candidates.append(v)
			if candidates.size() > MIN_PER_PROFESSION:
				var v = candidates[rng.randi_range(0, candidates.size() - 1)]
				v.change_profession(self, pair[3])
				return


func get_villager(id: int) -> Variant:
	for v in villagers:
		if v.id == id:
			return v
	return null


## Вселиться можно только в спящего. Персонаж просыпается под управлением игрока.
func possess(id: int) -> bool:
	var v = get_villager(id)
	if v == null or v.state != Villager.State.SLEEPING:
		return false
	release()
	v.possessed = true
	v.clear_route()
	v.state = Villager.State.IDLE
	possessed_id = id
	return true


## Покинуть тело. Дальше персонаж живёт сам по своему ИИ.
func release() -> void:
	var v = get_villager(possessed_id)
	if v != null:
		v.possessed = false
		v.clear_route()  # игрок мог увести тело с дорожки: путь строится заново
	possessed_id = -1


func possessed_villager() -> Variant:
	return get_villager(possessed_id)


func count_by_profession(profession: int) -> int:
	var n := 0
	for v in villagers:
		if v.profession == profession:
			n += 1
	return n


## Строка с состоянием мира: нужна тестам, чтобы проверять детерминированность.
func snapshot() -> String:
	var parts: PackedStringArray = []
	parts.append(str(clock.total_minutes))
	for v in villagers:
		parts.append("%d:%.2f,%.2f:%.2f:%d:%d" % [v.id, v.position.x, v.position.y, v.money, v.food, v.wood])
	parts.append("%.3f,%.3f" % [market.prices["food"], market.prices["wood"]])
	return "|".join(parts)

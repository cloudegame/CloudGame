extends RefCounted
## Еда родовых общин (этап G2): собирательство, рыбная ловля и охота, истощение угодий, выбор места кочевья.
##
## Мир для еды делится на квадраты BLOCK×BLOCK клеток. Угодья общины — квадраты вокруг стоянки
## (RANGE_BLOCKS в каждую сторону: 3×3 квадрата = 12×12 клеток).
## - Собирательство: у каждой клетки суши — запас съедобных растений в месяц (биом × плодородие),
##   зимой в холодном климате меньше. У воды (река, озеро, море) — ещё и рыба. Собранное истощает
##   угодья (depletion квадрата растёт), без людей они отрастают (REGROW в месяц).
## - Охота: олени и зайцы участка из модели зверей (#35) — люди забирают зверей из animals.pop.
##   Общине доступна часть зверей участка (доля её угодий в суше участка), за месяц — не больше
##   KILL_SHARE доступных, и в участке всегда остаются звери (Animals.HUNT_KEEP).
## - Катаклизмы (disasters.gd): засуха и холодная зима уменьшают сбор, холод увеличивает нужду в еде.
## Числа еды — в «человеко-месяцах»: 1 — месячная еда взрослого.
##
## Только RefCounted и массивы: без узлов Godot. Случайности здесь нет.

const Animals = preload("res://scripts/sim/animals.gd")
const Climate = preload("res://scripts/sim/climate.gd")

const BLOCK := 4  # сторона квадрата угодий, клетки
const RANGE_BLOCKS := 1  # угодья: столько квадратов в каждую сторону от квадрата стоянки

# --- Нужда в еде (человеко-месяцы в месяц) ---
const NEED_CHILD := 0.7
const NEED_ADULT := 1.0
const NEED_ELDER := 0.8

# --- Собирательство ---
## Растительной еды в клетке за месяц при лучшем биоме и плодородии (летом).
const GATHER_CELL := 2.4
## Насколько биом богат съедобными растениями (по номерам WorldMap.BIOME_*): вода, тундра, тайга,
## смешанный лес, широколиственный лес, степь, холодная пустыня, болото, горы, снега, побережье,
## джунгли, саванна, жаркая пустыня.
const GATHER_BIOME := [0.0, 0.2, 0.45, 0.85, 1.0, 0.6, 0.15, 0.6, 0.2, 0.0, 0.6, 1.0, 0.7, 0.1]
const FERT_BASE := 0.4  # доля сбора на бесплодной земле относительно плодородной
## Зима: сбор × от WINTER_MIN (средняя температура клетки ≤ WINTER_COLD_T) до 1 (≥ WINTER_WARM_T).
const WINTER_COLD_T := -5.0
const WINTER_WARM_T := 20.0
const WINTER_MIN := 0.1
## Вес зимы по месяцам северного полушария (1 — полная зима, 0 — лето). Январь — первый. Как у зверей.
## В южном полушарии месяц сдвинут на полгода (Climate.season_month, по середине участка).
const WINTER_WEIGHT := [1.0, 1.0, 0.5, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.5, 1.0]
## Рыба в клетке воды за месяц: река и пресное озеро, море у берега; в солёном озере рыбы нет (#124).
## Зимой — × FISH_WINTER.
const FISH_FRESH := 1.0
const FISH_SEA := 0.5
const FISH_WINTER := 0.6
## Сколько еды за месяц может собрать один работник: взрослый — 1, ребёнок и старик — доля.
const GATHER_PER_WORKER := 2.2
const WORK_CHILD := 0.3
const WORK_ELDER := 0.5
## Истощение угодий: + WEAR × (собрано / запас угодий) в месяц, отрастание — REGROW от истощения в месяц.
## При WEAR = REGROW угодья устойчиво кормят до половины своего запаса.
const WEAR := 0.18
const REGROW := 0.08
const DEPLETION_MIN := 0.001  # меньше — квадрат отрос полностью

# --- Охота ---
const MEAT_SHARE := 0.25  # такую долю еды община добывает охотой, даже если растений хватает
const MEAT_PER_FOOD := 2.0  # еды в одном звере: Animals.SPECIES.food × это (олень — 2 человеко-месяца)
const HUNTER_SHARE := 0.5  # охотятся столько взрослых
## Зверей одного охотника за месяц: олени, зайцы.
const KILLS_PER_HUNTER := {Animals.DEER: 0.4, Animals.HARE: 3.0}
const KILL_SHARE := 0.03  # за месяц не больше этой доли доступных зверей вида

## Ёмкость угодий для карточки и рождений: устойчивый сбор (доля SUSTAIN запаса) / нужда человека.
const SUSTAIN := 0.5
const NEED_AVERAGE := 0.88  # средняя нужда одного человека (дети, взрослые, старики)

var map
var animals  # Animals или null
var disasters  # Disasters или null
var blocks_x := 0
var blocks_y := 0
var depletion := PackedFloat32Array()  # истощение квадрата 0…1
## Запас еды квадрата летом и зимой (растения + рыба), посчитанный при первом обращении (-1 — ещё нет).
var _pot_summer := PackedFloat32Array()
var _pot_winter := PackedFloat32Array()
var _land := PackedInt32Array()  # клеток суши в квадрате
var _worn := {}  # квадраты с истощением > 0 (отрастают каждый месяц)
var _winter_months := 0.0  # сумма WINTER_WEIGHT: столько «полных зим» в году


func _init(world_map = null, world_animals = null, world_disasters = null) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if world_map == null:
		return
	map = world_map
	animals = world_animals
	disasters = world_disasters
	blocks_x = ceili(float(map.width) / BLOCK)
	blocks_y = ceili(float(map.height) / BLOCK)
	var n := blocks_x * blocks_y
	_pot_summer.resize(n)
	_pot_summer.fill(-1.0)
	_pot_winter.resize(n)
	_land.resize(n)
	depletion.resize(n)
	for w in WINTER_WEIGHT:
		_winter_months += w


## Квадрат клетки.
func block_of(cell: Vector2i) -> int:
	return (cell.y / BLOCK) * blocks_x + cell.x / BLOCK


## Участок карты клетки (cy * chunks_x + cx).
func chunk_of(cell: Vector2i) -> int:
	return (cell.y / map.chunk_size) * map.chunks_x + cell.x / map.chunk_size


## Месяц m календаря «по сезону» для клетки: на юге — со сдвигом на полгода (как у зверей — по середине
## участка), чтобы январь юга был летним.
func season_month(cell: Vector2i, m: int) -> int:
	var cs: int = map.chunk_size
	var mid_y: int = (cell.y / cs) * cs + cs / 2
	return Climate.season_month(m, Climate.latitude(mid_y, map.height))


## Сколько еды нужно общине в месяц (без катаклизмов).
static func need_of(c) -> float:
	return c.children * NEED_CHILD + c.adults * NEED_ADULT + c.elders * NEED_ELDER


## Работников-собирателей в общине (дети и старики — долей).
static func workers_of(c) -> float:
	return c.adults + c.children * WORK_CHILD + c.elders * WORK_ELDER


## Квадраты угодий вокруг клетки.
func range_blocks(cell: Vector2i) -> PackedInt32Array:
	var out := PackedInt32Array()
	var bx: int = cell.x / BLOCK
	var by: int = cell.y / BLOCK
	for y in range(maxi(0, by - RANGE_BLOCKS), mini(blocks_y, by + RANGE_BLOCKS + 1)):
		for x in range(maxi(0, bx - RANGE_BLOCKS), mini(blocks_x, bx + RANGE_BLOCKS + 1)):
			out.append(y * blocks_x + x)
	return out


## Запас еды угодий клетки в месяц m календаря (1…12): full — без истощения, иначе — что осталось.
## Зима — по полушарию клетки. Засуха и холодная зима участка учтены.
func range_food(cell: Vector2i, m: int, full: bool = false) -> float:
	var w: float = WINTER_WEIGHT[season_month(cell, m) - 1]
	var sum := 0.0
	for b in range_blocks(cell):
		_ensure(b)
		var p: float = lerpf(_pot_summer[b], _pot_winter[b], w)
		if not full:
			p *= 1.0 - depletion[b]
		sum += p
	if disasters != null:
		sum *= disasters.gather_factor(chunk_of(cell), m)
	return sum


## Средний за год запас угодий без истощения и катаклизмов (по весам зимы WINTER_WEIGHT).
func range_food_year(cell: Vector2i) -> float:
	var sum := 0.0
	for b in range_blocks(cell):
		_ensure(b)
		sum += _pot_summer[b] * (WINTER_WEIGHT.size() - _winter_months) + _pot_winter[b] * _winter_months
	return sum / WINTER_WEIGHT.size()


## Сколько людей угодья кормят устойчиво (без охоты) — ёмкость для карточки и рождений.
func capacity_at(cell: Vector2i) -> float:
	return range_food_year(cell) * SUSTAIN / NEED_AVERAGE


## Среднее истощение угодий клетки (0…1).
func range_depletion(cell: Vector2i) -> float:
	var sum := 0.0
	var list := range_blocks(cell)
	for b in list:
		sum += depletion[b]
	return sum / maxf(list.size(), 1.0)


## Клеток суши в угодьях.
func range_land(cell: Vector2i) -> int:
	var n := 0
	for b in range_blocks(cell):
		_ensure(b)
		n += _land[b]
	return n


## Сколько можно собрать при таком запасе и таком числе работников (не больше запаса).
static func gather_cap(avail: float, workers: float) -> float:
	if avail <= 0.0:
		return 0.0
	return avail * (1.0 - exp(-workers * GATHER_PER_WORKER / avail))


## Отрастание угодий (раз в месяц, до еды общин).
func regrow() -> void:
	var gone: Array = []
	for b in _worn:
		depletion[b] -= depletion[b] * REGROW
		if depletion[b] < DEPLETION_MIN:
			depletion[b] = 0.0
			gone.append(b)
	for b in gone:
		_worn.erase(b)


## Еда общины c за месяц m: собрать, поохотиться, истощить угодья. produced — еда с полей и от скота
## (этап G3): её едят первой, собирать и охотиться приходится только на остаток нужды.
## Технологии общины (G3): нужда × need_mult, запас угодий × gather_mult, добыча охотника × hunt_mult.
## Возвращает {need, gathered, hunted} (человеко-месяцы).
func feed(c, m: int, produced: float = 0.0) -> Dictionary:
	var chunk := chunk_of(c.cell)
	var need: float = need_of(c) * c.need_mult
	if disasters != null:
		need *= disasters.need_factor(chunk, m)
	var rest := maxf(need - produced, 0.0)
	var full: float = range_food(c.cell, m, true) * c.gather_mult
	var cap := gather_cap(range_food(c.cell, m) * c.gather_mult, workers_of(c))
	# Сначала растения и рыба (без доли мяса), потом охота на недостающее, потом добор растений.
	var gathered := minf(cap, rest * (1.0 - MEAT_SHARE))
	var hunted := _hunt(c, chunk, rest - gathered)
	gathered += clampf(rest - gathered - hunted, 0.0, cap - gathered)
	if full > 0.0 and gathered > 0.0:
		_wear(c.cell, WEAR * gathered / full)
	# spare — сколько ещё можно было бы собрать (излишки для обмена, этап G4).
	return {"need": need, "gathered": gathered, "hunted": hunted, "spare": maxf(0.0, cap - gathered)}


## Дособрать amount еды в угодьях общины c в месяц m (для обмена с соседями, этап G4):
## угодья истощаются так же, как от обычного сбора.
func gather_extra(c, m: int, amount: float) -> void:
	var full: float = range_food(c.cell, m, true) * c.gather_mult
	if full > 0.0 and amount > 0.0:
		_wear(c.cell, WEAR * amount / full)


func _wear(cell: Vector2i, wear: float) -> void:
	for b in range_blocks(cell):
		depletion[b] = minf(1.0, depletion[b] + wear)
		_worn[b] = true


## Сколько еды община могла бы добыть в угодьях клетки cell в месяц m (оценка места для кочевья):
## собирательство при нынешнем истощении + охота на доступных зверей.
func food_estimate(c, cell: Vector2i, m: int) -> float:
	var food := gather_cap(range_food(cell, m) * c.gather_mult, workers_of(c))
	if animals != null:
		var chunk := chunk_of(cell)
		var land: int = animals.land_cells(chunk)
		if land > 0:
			var acc := minf(1.0, float(range_land(cell)) / land)
			for s in KILLS_PER_HUNTER:
				var avail: float = maxf(animals.population(s, chunk) - Animals.HUNT_KEEP, 0.0) * acc
				var kills := minf(avail * KILL_SHARE, c.adults * HUNTER_SHARE * KILLS_PER_HUNTER[s] * c.hunt_mult)
				food += kills * Animals.SPECIES[s]["food"] * MEAT_PER_FOOD
	return food


## --------------------------------------------------------------- внутреннее


## Охота общины c в участке chunk: добыть до want еды. Возвращает добытое (человеко-месяцы).
func _hunt(c, chunk: int, want: float) -> float:
	if animals == null or want <= 0.0:
		return 0.0
	var land: int = animals.land_cells(chunk)
	if land <= 0:
		return 0.0
	var acc := minf(1.0, float(range_land(c.cell)) / land)
	var hunters: float = c.adults * HUNTER_SHARE * c.hunt_mult
	var got := 0.0
	for s in [Animals.DEER, Animals.HARE]:
		var meat: float = Animals.SPECIES[s]["food"] * MEAT_PER_FOOD
		var avail: float = maxf(animals.population(s, chunk) - Animals.HUNT_KEEP, 0.0) * acc
		var kills := minf(avail * KILL_SHARE, hunters * KILLS_PER_HUNTER[s])
		kills = minf(kills, (want - got) / meat)
		if kills <= 0.0:
			continue
		got += animals.hunt(s, chunk, kills) * meat
	return got


## Посчитать запас квадрата b, если ещё не посчитан.
func _ensure(b: int) -> void:
	if _pot_summer[b] >= 0.0:
		return
	var x0: int = (b % blocks_x) * BLOCK
	var y0: int = (b / blocks_x) * BLOCK
	var summer := 0.0
	var winter := 0.0
	var land := 0
	for y in range(y0, mini(y0 + BLOCK, map.height)):
		for x in range(x0, mini(x0 + BLOCK, map.width)):
			var i: int = map.index(x, y)
			var w: int = map.water[i]
			var t: float = map.temperature[i]
			var cold := clampf((t - WINTER_COLD_T) / (WINTER_WARM_T - WINTER_COLD_T), WINTER_MIN, 1.0)
			if map.is_fresh_water(i):
				summer += FISH_FRESH
				winter += FISH_FRESH * FISH_WINTER
			elif w & map.WATER_SEA:
				summer += FISH_SEA
				winter += FISH_SEA * FISH_WINTER
			var bio: int = map.biome[i]
			if bio == map.BIOME_NONE:
				continue
			land += 1
			var p: float = GATHER_CELL * GATHER_BIOME[bio] * (FERT_BASE + (1.0 - FERT_BASE) * map.fertility[i])
			summer += p
			winter += p * cold
	_pot_summer[b] = summer
	_pot_winter[b] = winter
	_land[b] = land

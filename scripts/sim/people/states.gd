extends RefCounted
## Государства (этап H1, #148): мирное объединение общин и поселений. В 0.1 — только мирно (войны — 0.2).
##
## Раз в год (через планировщик, после развития общин):
## - связи: какие рода менялись (обмен еды и товаров, exchange.gd) — помнятся TIE_YEARS лет;
## - правители стареют и умирают; наследник — из того же рода (династии), если род угас — из рода столицы;
## - основание: соседние рода одного народа или родственного (одна языковая семья), связанные обменом,
##   не раньше эпохи «племя» (MIN_ERA), вместе не меньше FORM_POP человек, — с вероятностью FORM_CHANCE
##   объединяются в союз племён (вождество). Столица — самое большое поселение (если поселений нет —
##   стоянка самого большого рода), правитель — именной персонаж на языке народа, название государства —
##   из генератора названий на языке ведущего народа;
## - присоединение: свободный род рядом с государством (JOIN_RADIUS от его рода), связанный с ним обменом
##   или отделившийся от его рода, родственного народа — с вероятностью JOIN_CHANCE входит в государство;
## - союз растёт в раннее государство: EARLY_MEMBERS родов, EARLY_POP человек и столица — поселение;
## - угасшие рода выбывают; государство без родов исчезает (распад и слияние — этап H2);
## - территория: зона влияния родов государства по численности и расстоянию (путь по суше дороже через
##   горы, болота и реки), ничейные земли — вне досягаемости; сглаживается (без одиночных клеток).
## Летопись: основано государство, присоединился род (поселение), сменился правитель, стало ранним государством.
##
## Только RefCounted и массивы: без узлов Godot. Случайность — только через world.rng.

const Tech = preload("res://scripts/sim/people/tech.gd")
const Language = preload("res://scripts/sim/names/language.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")
const State = preload("res://scripts/sim/people/state.gd")

# --- Условия объединения ---
const MIN_ERA := "tribe"  # не раньше этой эпохи (Tech.eras(): родовая община → племя → земледельцы → …)
const MIN_MEMBER_POP := 15.0  # род меньше — не вступает (слишком мал)
const FORM_POP := 90.0  # союз основывают рода, где вместе не меньше стольких людей
const FORM_CHANCE := 0.15  # в год, когда условия есть
const JOIN_RADIUS := 45.0  # свободный род не дальше стольких клеток от рода государства
const JOIN_CHANCE := 0.12  # в год, когда условия есть
const TIE_YEARS := 40  # связь обменом помнится столько лет после последнего обмена
const KIN_TIE := true  # род, отделившийся от рода государства (разделение), связан с ним и без обмена
## Союз становится ранним государством: родов не меньше, людей не меньше, столица — поселение.
const EARLY_MEMBERS := 4
const EARLY_POP := 280.0

# --- Правители ---
const RULER_AGE := Vector2i(24, 44)  # возраст нового правителя (от и до)
const HEIR_AGE := Vector2i(18, 36)  # возраст наследника
const RULER_DEATH := 0.015  # смертность правителя в год до RULER_OLD лет
const RULER_OLD := 50
const RULER_DEATH_PER_YEAR := 0.012  # после RULER_OLD смертность растёт на столько за каждый год
const RULER_MAX_AGE := 90
const FEMALE_RULER := 0.2  # доля правительниц

# --- Территория ---
## Досягаемость рода (в шагах по ровной суше): TERR_BASE + TERR_PER_SQRT × √численности, у столицы × CAPITAL_REACH,
## у раннего государства × EARLY_REACH. Не больше TERR_MAX.
const TERR_BASE := 8.0
const TERR_PER_SQRT := 1.6
const CAPITAL_REACH := 1.25
const EARLY_REACH := 1.15
const TERR_MAX := 40.0
## Цена шага по клетке (ровная суша — STEP_FLAT); горы, снега, болота, пустыни, реки и озёра дороже.
const STEP_FLAT := 2
const STEP_MOUNTAIN := 8
const STEP_SNOW := 12
const STEP_ROUGH := 2  # болото, пустыня
const STEP_RIVER := 3
const STEP_LAKE := 4
## Территория пересчитывается, когда меняется состав государств (основание, присоединение, выбывание, рост),
## и не реже раза в столько лет (численность родов меняется медленно).
const TERRITORY_YEARS := 5
## Сглаживание границ: столько проходов «большинства соседей» (3×3).
const SMOOTH_PASSES := 1
const COLORS := 8  # цветов государств на карте (палитра художника)
const COLOR_NEAR := 160.0  # государства ближе стольких клеток (столицы) не берут один цвет

const NONE := -1
const DX8 := [1, -1, 0, 0, 1, -1, 1, -1]  # соседи клетки: 4 по сторонам, затем 4 по диагоналям
const DY8 := [0, 0, 1, -1, 1, 1, -1, -1]

var map
var rng: RandomNumberGenerator
var people  # People
var states: Array = []  # State (исчезнувшие остаются с alive = false — для истории)
## Территория: клетка → id государства (NONE — ничья земля или море). Пересчёт — см. TERRITORY_YEARS.
var regions := PackedInt32Array()
var version := 0  # растёт при каждом пересчёте территории (отображение обновляет текстуру)
var territory_year := -1000  # год последнего пересчёта территории
var year := 1
var _dirty := true  # состав государств изменился — территорию пересчитать в этом году
var _ties := {}  # пара родов (меньший id × 2^20 + больший) → последний год обмена
var _member_of := {}  # id рода → id государства
var _next_id := 1
var _era_rank := {}  # id эпохи → номер по порядку
var _step_cost := PackedByteArray()  # клетка → цена шага (0 — море)
var _cells := {}  # id рода → клетка его стоянки при последнем пересчёте территории (род перешёл — пересчитать)
var _by_id := {}  # id рода → род: составляется раз за шаг года (people.community_by_id — линейный поиск)


func _init(world_map, world_rng: RandomNumberGenerator, world_people) -> void:
	map = world_map
	rng = world_rng
	people = world_people
	var eras: Array = Tech.eras()
	for k in eras.size():
		_era_rank[eras[k]["id"]] = k
	regions.resize(map.cell_count())
	regions.fill(NONE)
	_init_costs()


## Живые государства.
func alive_states() -> Array:
	var out: Array = []
	for s in states:
		if s.alive:
			out.append(s)
	return out


func state_by_id(id: int):
	for s in states:
		if s.id == id:
			return s
	return null


## Государство рода (Community) или null.
func state_of(c):
	var id: int = _member_of.get(c.id, NONE)
	return state_by_id(id) if id != NONE else null


## Государство, которому принадлежит клетка, или null.
func state_at(x: int, y: int):
	if not map.in_bounds(x, y):
		return null
	var id := regions[map.index(x, y)]
	return state_by_id(id) if id != NONE else null


## Шаг года (подписка на планировщик, после развития общин).
func step_year(cal) -> void:
	year = cal.year()
	_index_communities()
	_note_ties()
	for s in states:
		if s.alive:
			_update_members(s)
	for s in states:
		if s.alive:
			_age_ruler(s)
	_try_join()
	_try_found()
	for s in states:
		if s.alive:
			_maybe_rise(s)
	if _dirty or year - territory_year >= TERRITORY_YEARS:
		compute_territory()


## Словарь id → род на этот шаг (рода не появляются и не исчезают внутри шага государств).
func _index_communities() -> void:
	_by_id = {}
	for c in people.communities:
		_by_id[c.id] = c


## Род по id: из словаря шага, а род, которого там нет (появился позже), — поиском в people.
func _community(id: int):
	var c = _by_id.get(id)
	return c if c != null else people.community_by_id(id)


## --------------------------------------------------------------- условия


## Подходит ли род для государства: жив, не меньше MIN_MEMBER_POP людей, эпоха не раньше MIN_ERA.
func eligible(c) -> bool:
	return c.alive and c.size() >= MIN_MEMBER_POP and era_rank(c.era) >= era_rank(MIN_ERA)


func era_rank(era_id: String) -> int:
	return _era_rank.get(era_id, 0)


## Родственны ли народы родов a и b: один народ или одна языковая семья.
func related(a, b) -> bool:
	if a.people_id == b.people_id:
		return true
	return people.peoples[a.people_id]["family"] == people.peoples[b.people_id]["family"]


## Связаны ли рода a и b обменом за последние TIE_YEARS лет.
func tied(a, b) -> bool:
	var y: int = _ties.get(_pair(a.id, b.id), -100000)
	return year - y <= TIE_YEARS


## Запомнить, что рода a и b менялись в год y (связи читает _note_ties; тесты задают их напрямую).
func add_tie(a, b, y: int) -> void:
	_tie(a.id, b.id, y)


func _tie(a: int, b: int, y: int) -> void:
	var key := _pair(a, b)
	_ties[key] = maxi(_ties.get(key, y), y)


static func _pair(a: int, b: int) -> int:
	return mini(a, b) * 1048576 + maxi(a, b)


## Связи обмена прошлого года: партнёры в last_trade (январь закрыл год) и этого года (годовой обмен товарами).
func _note_ties() -> void:
	for c in people.communities:
		if not c.alive:
			continue
		for id in c.last_trade.get("partner_ids", []):
			_tie(c.id, id, year - 1)
		for id in c.trade_partners:
			_tie(c.id, id, year)


## --------------------------------------------------------------- основание и присоединение


## Свободные подходящие рода, связанные между собой обменом и родством, объединяются в союз.
func _try_found() -> void:
	var free: Array = []
	for c in people.communities:
		if eligible(c) and not _member_of.has(c.id):
			free.append(c)
	var used := {}
	for c in free:
		if used.has(c.id):
			continue
		var group := _group_of(c, free, used)
		if group.size() < 2:
			continue
		var pop := 0.0
		for g in group:
			pop += g.size()
		if pop < FORM_POP:
			continue
		for g in group:
			used[g.id] = true
		if rng.randf() >= FORM_CHANCE:
			continue
		found_state(group)


## Связная группа свободных родов вокруг c (обход по связям обмена между родственными родами).
func _group_of(c, free: Array, used: Dictionary) -> Array:
	var group: Array = [c]
	var seen := {c.id: true}
	var k := 0
	while k < group.size():
		var a = group[k]
		k += 1
		for b in free:
			if seen.has(b.id) or used.has(b.id):
				continue
			if related(a, b) and tied(a, b):
				seen[b.id] = true
				group.append(b)
	return group


## Основать союз племён из родов group. Возвращает государство.
func found_state(group: Array):
	var s = State.new()
	s.id = _next_id
	_next_id += 1
	s.founded_year = year
	s.kind = State.KIND_CHIEFDOM
	for c in group:
		s.members.append(c.id)
		_member_of[c.id] = s.id
	var cap = _pick_capital(s)
	s.capital_id = cap.id
	s.people_id = cap.people_id
	s.language_id = cap.language_id
	s.name = people.peoples[cap.people_id]["names"].generate(Language.STATE)
	s.color = _pick_color(cap.cell)
	s.ruler = _new_ruler(cap, RULER_AGE)
	s.ruler_since = year
	s.dynasty = s.ruler["clan"]
	states.append(s)
	_dirty = true
	(
		people
		. chronicle
		. add(
			year,
			Chronicle.STATE_FOUNDED,
			cap,
			{
				"state": s.id,
				"state_name": s.name,
				"state_kind": s.kind_title(),
				"ruler": s.ruler["name"],
				"female": s.ruler["female"],
				"members": group.size(),
				"place": cap.settlement.name if cap.settlement != null else "",
			}
		)
	)
	return s


## Свободные рода рядом с государством входят в него (родственный народ, связь обменом или родство родов).
func _try_join() -> void:
	var live := alive_states()
	if live.is_empty():
		return
	var r2 := JOIN_RADIUS * JOIN_RADIUS
	for c in people.communities:
		if not eligible(c) or _member_of.has(c.id):
			continue
		var best = null
		var best_d := r2
		for s in live:
			for id in s.members:
				var m = _community(id)
				if m == null or not m.alive or not related(c, m):
					continue
				var d2: float = Vector2(m.cell - c.cell).length_squared()
				if d2 > best_d:
					continue
				if not (tied(c, m) or (KIN_TIE and _kin(c, m))):
					continue
				best_d = d2
				best = s
		if best == null or rng.randf() >= JOIN_CHANCE:
			continue
		join(best, c)


## Род c отделился от рода m (или наоборот) — поселение одного родилось из поселения другого.
func _kin(c, m) -> bool:
	if c.settlement == null or m.settlement == null:
		return false
	return c.settlement.parent_id == m.settlement.id or m.settlement.parent_id == c.settlement.id


## Род c входит в государство s.
func join(s, c) -> void:
	s.members.append(c.id)
	_member_of[c.id] = s.id
	_dirty = true
	var cap = _community(s.capital_id)
	var extra := {"state": s.id, "state_name": s.name, "place": c.settlement.name if c.settlement != null else ""}
	people.chronicle.add(year, Chronicle.STATE_JOINED, c, extra)
	# Поселение больше столицы-стоянки — столица переходит в поселение.
	var best = _pick_capital(s)
	if best != cap and (cap == null or cap.settlement == null):
		s.capital_id = best.id


## Союз вырос в раннее государство.
func _maybe_rise(s) -> void:
	if s.kind != State.KIND_CHIEFDOM or s.members.size() < EARLY_MEMBERS:
		return
	var cap = _community(s.capital_id)
	if cap == null or cap.settlement == null or population(s) < EARLY_POP:
		return
	s.kind = State.KIND_EARLY
	s.kind_year = year
	_dirty = true
	people.chronicle.add(year, Chronicle.STATE_RISE, cap, {"state": s.id, "state_name": s.name})


## --------------------------------------------------------------- рода, столица, правитель


## Угасшие рода выбывают; столица — самое большое поселение (при основании и когда старая угасла или была
## стоянкой); государство без родов исчезает.
func _update_members(s) -> void:
	var kept: Array = []
	for id in s.members:
		var c = _community(id)
		if c != null and c.alive:
			kept.append(id)
			if _cells.get(id, c.cell) != c.cell:
				_dirty = true  # род перешёл на новое место (в любом месяце прошлого года) — зона влияния сдвинулась
		else:
			_member_of.erase(id)
			_dirty = true
	s.members = kept
	if kept.is_empty():
		s.alive = false
		s.fell_year = year
		var last = _community(s.capital_id)
		if last != null:
			people.chronicle.add(year, Chronicle.STATE_FELL, last, {"state": s.id, "state_name": s.name})
		return
	var cap = _community(s.capital_id)
	# Род столицы угас — или столица была стоянкой, а у государства появилось поселение: столица переходит.
	if cap == null or not cap.alive or cap.settlement == null:
		var best = _pick_capital(s)
		if best != cap:
			s.capital_id = best.id
			_dirty = true


## Столица: род самого большого поселения государства; поселений нет — самый большой род.
func _pick_capital(s):
	var best = null
	for id in s.members:
		var c = _community(id)
		if c == null or not c.alive:
			continue
		if best == null:
			best = c
			continue
		var c_town: bool = c.settlement != null
		var b_town: bool = best.settlement != null
		if (c_town and not b_town) or (c_town == b_town and c.size() > best.size()):
			best = c
	return best


## Людей в государстве.
func population(s) -> float:
	var sum := 0.0
	for id in s.members:
		var c = _community(id)
		if c != null and c.alive:
			sum += c.size()
	return sum


## Новый правитель из рода c: имя на языке народа, возраст из ages (от и до).
func _new_ruler(c, ages: Vector2i) -> Dictionary:
	var female := rng.randf() < FEMALE_RULER
	var nm: String = people.peoples[c.people_id]["names"].generate(Language.FEMALE if female else Language.MALE)
	var age := rng.randi_range(ages.x, ages.y)
	return {"name": nm, "female": female, "born": year - age, "clan": c.id, "clan_name": c.name}


## Возраст правителя государства s.
func ruler_age(s) -> int:
	return year - int(s.ruler["born"])


## Правитель стареет и может умереть; наследник — из его рода (если род жив и в государстве), иначе из рода столицы.
func _age_ruler(s) -> void:
	var age := ruler_age(s)
	var p := RULER_DEATH + maxf(0.0, age - RULER_OLD) * RULER_DEATH_PER_YEAR
	if age < RULER_MAX_AGE and rng.randf() >= p:
		return
	var old: Dictionary = s.ruler
	var clan = _community(int(old["clan"]))
	var same_clan: bool = clan != null and clan.alive and _member_of.get(clan.id, NONE) == s.id
	if not same_clan:
		clan = _community(s.capital_id)
	s.ruler = _new_ruler(clan, HEIR_AGE)
	s.ruler_since = year
	if not same_clan:
		s.dynasty = s.ruler["clan"]
	s.rulers += 1
	var cap = _community(s.capital_id)
	(
		people
		. chronicle
		. add(
			year,
			Chronicle.RULER_CHANGED,
			cap,
			{
				"state": s.id,
				"state_name": s.name,
				"old_ruler": old["name"],
				"ruler": s.ruler["name"],
				"female": s.ruler["female"],
				"same_clan": same_clan,
				"clan_name": s.ruler["clan_name"],
			}
		)
	)


## Цвет на карте: первый из COLORS, которого нет у живых государств ближе COLOR_NEAR клеток (иначе — реже всех).
func _pick_color(cell: Vector2i) -> int:
	var used := PackedInt32Array()
	used.resize(COLORS)
	for s in states:
		if not s.alive:
			continue
		var cap = _community(s.capital_id)
		var near: bool = cap != null and Vector2(cap.cell - cell).length() < COLOR_NEAR
		used[s.color] += 1000 if near else 1
	var best := 0
	for k in COLORS:
		if used[k] < used[best]:
			best = k
	return best


## --------------------------------------------------------------- территория


## Досягаемость рода c государства s в единицах цены пути.
func reach_of(s, c) -> int:
	var r := TERR_BASE + TERR_PER_SQRT * sqrt(maxf(c.size(), 0.0))
	if c.id == s.capital_id:
		r *= CAPITAL_REACH
	if s.kind == State.KIND_EARLY:
		r *= EARLY_REACH
	return int(round(minf(r, TERR_MAX) * STEP_FLAT))


## Зоны влияния: поиск по цене пути от всех родов всех государств сразу. Клетка достаётся роду, у которого
## «запас» (досягаемость − цена пути) больше; без запаса — ничья. Затем границы сглаживаются.
func compute_territory() -> void:
	_dirty = false
	territory_year = year
	regions.fill(NONE)
	_cells = {}
	var live := alive_states()
	version += 1
	if live.is_empty():
		return
	var top := int(TERR_MAX * CAPITAL_REACH * EARLY_REACH * STEP_FLAT) + 1
	# Цена в очереди — «потрачено от запаса»: старт рода = top − досягаемость, клетка доступна до top.
	var cost := PackedInt32Array()
	cost.resize(map.cell_count())
	cost.fill(1 << 30)
	var source := PackedByteArray()  # клетки стоянок родов: сглаживание их не трогает
	source.resize(map.cell_count())
	var buckets: Array = []
	for i in top + 1:
		buckets.append([])
	for s in live:
		for id in s.members:
			var c = _community(id)
			if c == null or not c.alive:
				continue
			var i: int = map.index(c.cell.x, c.cell.y)
			var start: int = maxi(0, top - reach_of(s, c))
			source[i] = 1
			_cells[id] = c.cell
			if start < cost[i]:
				cost[i] = start
				regions[i] = s.id
				buckets[start].append(i)
	var w: int = map.width
	var h: int = map.height
	var box := Rect2i()  # рамка занятых клеток: сглаживание только в ней
	var lo := Vector2i(w, h)
	var hi := Vector2i(-1, -1)
	for b in top + 1:
		var bucket: Array = buckets[b]
		var j := 0
		while j < bucket.size():
			var i: int = bucket[j]
			j += 1
			if cost[i] != b:
				continue
			var x: int = i % w
			var y: int = i / w
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
			for d in 8:
				var nx: int = x + DX8[d]
				var ny: int = y + DY8[d]
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni: int = ny * w + nx
				var step: int = _step_cost[ni]
				if step == 0:
					continue
				if d >= 4:
					step = (step * 3) >> 1  # по диагонали дороже в ~1.5 раза (почти √2): области без ромбов
				var nc: int = b + step
				# Стоянку рода не забирает соседнее государство, даже если его путь туда дешевле.
				if nc <= top and nc < cost[ni] and source[ni] == 0:
					cost[ni] = nc
					regions[ni] = regions[i]
					buckets[nc].append(ni)
		buckets[b] = []
	box = Rect2i(lo - Vector2i.ONE, hi - lo + Vector2i(3, 3))
	for k in SMOOTH_PASSES:
		_smooth(source, box)


## Сглаживание в рамке box: клетка суши берёт значение большинства (≥ 5 из 8) её соседей;
## клетки стоянок родов не меняются.
func _smooth(source: PackedByteArray, box: Rect2i) -> void:
	var w: int = map.width
	var h: int = map.height
	var out := regions.duplicate()
	for y in range(maxi(1, box.position.y), mini(h - 1, box.end.y)):
		var row := y * w
		for x in range(maxi(1, box.position.x), mini(w - 1, box.end.x)):
			var i := row + x
			var a := regions[i]
			# Внутри области (все 4 соседа те же) менять нечего — быстрый выход для большинства клеток.
			if regions[i - 1] == a and regions[i + 1] == a and regions[i - w] == a and regions[i + w] == a:
				continue
			if _step_cost[i] == 0 or source[i] == 1:
				continue
			var counts := {}
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if dx == 0 and dy == 0:
						continue
					var j := i + dy * w + dx
					if _step_cost[j] == 0:
						continue
					var v := regions[j]
					counts[v] = counts.get(v, 0) + 1
			for v in counts:
				if counts[v] >= 5 and v != a:
					out[i] = v
	regions = out


## Цена шага по каждой клетке (карта не меняется): 0 — море, дальше по биому, реке и озеру.
func _init_costs() -> void:
	var n: int = map.cell_count()
	_step_cost.resize(n)
	for i in n:
		var wf: int = map.water[i]
		if (wf & WorldMap.WATER_SEA) != 0:
			_step_cost[i] = 0
			continue
		var c := STEP_FLAT
		match map.biome[i]:
			WorldMap.BIOME_MOUNTAIN:
				c = STEP_MOUNTAIN
			WorldMap.BIOME_SNOW:
				c = STEP_SNOW
			WorldMap.BIOME_SWAMP, WorldMap.BIOME_DESERT, WorldMap.BIOME_HOT_DESERT:
				c += STEP_ROUGH
		if (wf & WorldMap.WATER_RIVER) != 0:
			c += STEP_RIVER
		if (wf & WorldMap.WATER_LAKE) != 0:
			c += STEP_LAKE
		_step_cost[i] = c


## Клеток у государства s (по последнему пересчёту территории).
func area_of(s) -> int:
	return regions.count(s.id)


## --------------------------------------------------------------- история


## Государства для снимка истории (только простые типы).
func snapshot() -> Array:
	var out: Array = []
	for s in alive_states():
		out.append(s.snapshot(population(s)))
	return out

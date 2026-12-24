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
## - угасшие рода выбывают; государство без родов исчезает;
## H2 (#149) — жизнь государств:
## - распад: род (не столица и не род правителя) может выйти из государства — от голода (сытость года ниже
##   HUNGER_SATIETY), если он дальше FAR_DIST от столицы, если в государстве больше CALM_MEMBERS родов
##   (слишком большие земли) и во время смуты (правитель умер без наследника). Шанс — сумма причин.
##   Ушедшие вместе соседние родственные рода (≥ 2, ≥ FORM_POP человек) основывают своё государство,
##   остальные становятся свободными и REJOIN_YEARS лет не возвращаются в прежнее государство;
## - мирное слияние: соседние государства родственных народов, связанные обменом, с шансом MERGE_CHANCE
##   (в смуту меньшего — больше) объединяются: меньшее входит в большее, общий правитель — правитель большего;
##   не больше MERGE_MAX_MEMBERS родов вместе; отделившееся государство REMERGE_YEARS лет не сливается с тем,
##   от которого отделилось (и с тем, куда оно вошло), и с государством, из которого недавно ушли его рода;
## - династии: наследник из рода правителя; с шансом NO_HEIR_CHANCE наследника нет — смута на UNREST_YEARS лет,
##   новая династия из другого рода; династия называется по имени основателя; правления — в списке reigns;
## - сводка раз в год: технологии (освоенные хоть одним родом), эпоха по ним, доли и преобладающие
##   культура и вера (по численности родов);
## - указы (заготовка): структура «указ правителя»; пример — раннее государство с преобладающей верой
##   объявляет её верой государства (DECREE_FAITH). В 0.1 указ на жизнь людей не влияет;
## - снимок границ для истории: территория сжата по строкам (borders_snapshot, decode_borders).
## - территория: зона влияния родов государства по численности и расстоянию (путь по суше дороже через
##   горы, болота и реки), ничейные земли — вне досягаемости; сглаживается (без одиночных клеток).
## Летопись: основано государство, присоединился род (поселение), сменился правитель, стало ранним государством;
## H2: род вышел из государства, отделилось новое государство, государства слились, новая эпоха, указ.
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
## Пересчёт территории идёт по дням (#162): за день — не меньше стольких клеток поиска по цене пути (~0,5–1 мс)
## и строк сглаживания. Границы на карте обновляются через несколько игровых дней после шага года.
const TERRITORY_CELLS_PER_DAY := 500
const TERRITORY_ROWS_PER_DAY := 16
## Большой пересчёт (много государств) не тянется неделями (#168): поиск укладывается примерно в столько дней
## (бюджет дня — по числу занятых клеток), сглаживание — ещё в столько же.
const TERRITORY_SEARCH_DAYS := 3
const TERRITORY_SMOOTH_DAYS := 3
const COLORS := 8  # цветов государств на карте (палитра художника)
const COLOR_NEAR := 160.0  # государства ближе стольких клеток (столицы) не берут один цвет

# --- Распад (H2) ---
const HUNGER_SATIETY := 0.75  # сытость года ниже — род недоволен (голод)
const SECEDE_HUNGER := 0.06  # шанс выйти в год от голода
const FAR_DIST := 70.0  # род дальше стольких клеток от столицы — «далеко» (у раннего государства × EARLY_REACH)
const SECEDE_FAR := 0.05  # шанс в год, когда род вдвое дальше FAR_DIST (растёт от 0 на FAR_DIST)
const CALM_MEMBERS := 10  # больше родов — земли слишком велики
const SECEDE_LARGE := 0.03  # шанс в год за каждые CALM_MEMBERS лишних родов
const SECEDE_UNREST := 0.06  # шанс в год во время смуты
const SECEDE_MAX := 0.25  # не больше этого в год
const REJOIN_YEARS := 30  # ушедший род столько лет не возвращается в прежнее государство
const BREAK_YEARS := 10  # ушедшие из одного государства за столько лет (и ещё свободные) отделяются вместе

# --- Слияние (H2) ---
const MERGE_RADIUS := 60.0  # государства — соседи, если их рода (связанные обменом) не дальше стольких клеток
const MERGE_CHANCE := 0.02  # в год для пары соседних родственных государств
const MERGE_UNREST := 0.15  # прибавка к шансу, когда в меньшем государстве смута
const MERGE_MAX_MEMBERS := CALM_MEMBERS  # слитое государство не больше стольких родов (иначе сразу распадается)
const REMERGE_YEARS := REJOIN_YEARS  # отделившееся государство столько лет не сливается с прежним

# --- Династии (H2) ---
const NO_HEIR_CHANCE := 0.12  # правитель умер, а наследника в его роду нет
const UNREST_YEARS := 5  # смута длится столько лет
const REIGNS_KEPT := 12  # прошлых правлений в списке государства

# --- Указы (H2, заготовка) ---
const DECREE_FAITH := "state_faith"  # «вера X — вера государства»
const DECREE_FAITH_SHARE := 0.6  # преобладающая вера у такой доли людей — можно объявить её верой государства
const DECREE_CHANCE := 0.04  # в год, когда условия есть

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
## Счётчики за всё время (H2, для ночного прогона истории): слияний, распадов (отделилось новое государство),
## выходов родов из государств.
var merges := 0
## Последнее событие государств в летописи (для строки сведений о мире; пусто — не было).
var last_event := {}
var breakups := 0
var departures := 0
## Шанс «наследника нет» (тесты ставят 0, чтобы проверить обычное наследование).
var no_heir_chance := NO_HEIR_CHANCE
var _dirty := true  # состав государств изменился — территорию пересчитать в этом году
var _ties := {}  # пара родов (меньший id × 2^20 + больший) → последний год обмена
var _member_of := {}  # id рода → id государства
var _next_id := 1
var _era_rank := {}  # id эпохи → номер по порядку
var _step_cost := PackedByteArray()  # клетка → цена шага (0 — море)
var _diag_cost := PackedByteArray()  # клетка → цена шага по диагонали (в ~1.5 раза дороже: области без ромбов)
var _cells := {}  # id рода → клетка его стоянки при последнем пересчёте территории (род перешёл — пересчитать)
var _by_id := {}  # id рода → род: составляется раз за шаг года (people.community_by_id — линейный поиск)
var _left := {}  # id рода → [id государства, год]: род вышел из государства (возврат — не раньше REJOIN_YEARS)
var _box := Rect2i()  # рамка занятых клеток при последнем пересчёте территории
var _borders := {}  # снимок границ для версии _borders_version (одинаковые снимки — общий словарь)
var _borders_version := -1
var _job := {}  # незаконченный пересчёт территории (доделывается по дням, см. step_day)


func _init(world_map = null, world_rng: RandomNumberGenerator = null, world_people = null) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if world_map == null:
		return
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
	if id == NONE:
		return null
	var s = state_by_id(id)
	return s if s != null and s.alive else null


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
	_try_secede()
	_try_join()
	_try_found()
	_try_merge()
	for s in states:
		if s.alive:
			_maybe_rise(s)
	for s in states:
		if s.alive:
			summarize(s)
			_maybe_decree(s)
	if _dirty or year - territory_year >= TERRITORY_YEARS:
		_begin_territory()  # доделают шаги дней (step_day)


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


## Основать союз племён из родов group. parent — государство, от которого group отделилась (или null).
## Возвращает государство.
func found_state(group: Array, parent = null):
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
	_new_dynasty(s)
	if parent != null:
		s.parent_id = parent.id
	states.append(s)
	summarize(s)
	_dirty = true
	var extra := {
		"state": s.id,
		"state_name": s.name,
		"state_kind": s.kind_title(),
		"ruler": s.ruler["name"],
		"female": s.ruler["female"],
		"members": group.size(),
		"place": cap.settlement.name if cap.settlement != null else "",
	}
	if parent != null:
		extra["other_state"] = parent.id
		extra["other_state_name"] = parent.name
	_log(year, Chronicle.STATE_BROKE if parent != null else Chronicle.STATE_FOUNDED, cap, extra)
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
				if _left_recently(c, s):
					break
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
	_log(year, Chronicle.STATE_JOINED, c, extra)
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
	_log(year, Chronicle.STATE_RISE, cap, {"state": s.id, "state_name": s.name})


## --------------------------------------------------------------- распад и слияние (H2)


## Род c вышел из государства s меньше REJOIN_YEARS лет назад.
func _left_recently(c, s) -> bool:
	var rec: Array = _left.get(c.id, [])
	return not rec.is_empty() and rec[0] == s.id and year - int(rec[1]) < REJOIN_YEARS


## Причины недовольства рода c государства s: {причина → шанс выйти в год}. Пусто — род доволен.
## Столица и род правителя не уходят.
func secede_reasons(s, c) -> Dictionary:
	var out := {}
	if c.id == s.capital_id or c.id == int(s.ruler.get("clan", NONE)):
		return out
	var cap = _community(s.capital_id)
	if c.last_year_satiety < HUNGER_SATIETY:
		out["hunger"] = SECEDE_HUNGER
	if cap != null:
		var far := FAR_DIST * (EARLY_REACH if s.kind == State.KIND_EARLY else 1.0)
		var d := Vector2(c.cell - cap.cell).length()
		if d > far:
			out["far"] = SECEDE_FAR * minf((d - far) / far, 1.0)
	if s.members.size() > CALM_MEMBERS:
		out["large"] = SECEDE_LARGE * float(s.members.size() - CALM_MEMBERS) / CALM_MEMBERS
	if year <= s.unrest_until:
		out["unrest"] = SECEDE_UNREST
	return out


## Шанс рода c выйти из государства s в этом году (сумма причин, не больше SECEDE_MAX).
func secede_chance(s, c) -> float:
	var p := 0.0
	var reasons := secede_reasons(s, c)
	for k in reasons:
		p += reasons[k]
	return minf(p, SECEDE_MAX)


## Недовольные рода выходят из государств; ушедшие вместе соседи могут основать своё государство.
func _try_secede() -> void:
	_prune_left()
	for s in alive_states():
		if s.members.size() < 2:
			continue
		var out: Array = []
		var why: Array = []
		for id in s.members:
			var c = _community(id)
			if c == null or not c.alive:
				continue
			var reasons := secede_reasons(s, c)
			if reasons.is_empty():
				continue
			if rng.randf() < secede_chance(s, c):
				out.append(c)
				why.append(_main_reason(reasons))
		for k in out.size():
			leave(s, out[k], why[k])
		if not out.is_empty():
			_split_off(s, _recent_leavers(s))


## Забыть выходы старше REJOIN_YEARS (и BREAK_YEARS): они больше ни на что не влияют.
func _prune_left() -> void:
	var keep := maxi(REJOIN_YEARS, BREAK_YEARS)
	for id in _left.keys():
		if year - int(_left[id][1]) >= keep:
			_left.erase(id)


## Главная причина — с самым большим шансом.
static func _main_reason(reasons: Dictionary) -> String:
	var best := ""
	for k in reasons:
		if best == "" or reasons[k] > reasons[best]:
			best = k
	return best


## Род c выходит из государства s (reason — hunger, far, large, unrest).
func leave(s, c, reason: String) -> void:
	s.members.erase(c.id)
	_member_of.erase(c.id)
	_left[c.id] = [s.id, year]
	departures += 1
	_dirty = true
	var extra := {
		"state": s.id,
		"state_name": s.name,
		"reason": reason,
		"place": c.settlement.name if c.settlement != null else "",
	}
	_log(year, Chronicle.STATE_LEFT, c, extra)


## Свободные живые рода, ушедшие из s за последние BREAK_YEARS лет (и в этом году).
func _recent_leavers(s) -> Array:
	var out: Array = []
	for id in _left:
		var rec: Array = _left[id]
		if rec[0] != s.id or year - int(rec[1]) > BREAK_YEARS or _member_of.has(id):
			continue
		var c = _community(id)
		if c != null and c.alive:
			out.append(c)
	return out


## Ушедшие из s рода (out): соседние родственные (≥ 2, вместе ≥ FORM_POP) основывают своё государство.
func _split_off(s, out: Array) -> void:
	var used := {}
	var r2 := JOIN_RADIUS * JOIN_RADIUS
	for c in out:
		if used.has(c.id):
			continue
		var group: Array = [c]
		used[c.id] = true
		var k := 0
		while k < group.size():
			var a = group[k]
			k += 1
			for b in out:
				if used.has(b.id) or not related(a, b):
					continue
				if Vector2(a.cell - b.cell).length_squared() <= r2:
					used[b.id] = true
					group.append(b)
		var pop := 0.0
		for g in group:
			pop += g.size()
		if group.size() >= 2 and pop >= FORM_POP:
			found_state(group, s)
			breakups += 1


## Соседние родственные государства, связанные обменом, мирно сливаются: меньшее входит в большее.
func _try_merge() -> void:
	var live := alive_states()
	for i in live.size():
		for j in range(i + 1, live.size()):
			var a = live[i]
			var b = live[j]
			if not a.alive or not b.alive:
				continue
			if a.members.size() + b.members.size() > MERGE_MAX_MEMBERS or not neighbors(a, b):
				continue
			if split_recently(a, b) or split_recently(b, a):
				continue
			var big = a
			var small = b
			if population(b) > population(a):
				big = b
				small = a
			var p := MERGE_CHANCE + (MERGE_UNREST if year <= small.unrest_until else 0.0)
			if rng.randf() < p:
				merge(big, small)


## Государство a недавно (меньше REMERGE_YEARS лет) откололось от b — само (parent_id, в том числе если
## прежнее государство с тех пор вошло в b) или его рода ушли из b меньше REJOIN_YEARS лет назад.
## Тогда a и b не сливаются: иначе маятник «отделение → слияние → отделение».
func split_recently(a, b) -> bool:
	if a.parent_id != 0 and year - a.founded_year < REMERGE_YEARS:
		var p = state_by_id(a.parent_id)
		var guard := 0
		while p != null and guard < 64:
			if p == b:
				return true
			if p.alive or p.merged_into == 0:
				break
			p = state_by_id(p.merged_into)
			guard += 1
	for id in a.members:
		var c = _community(id)
		if c != null and _left_recently(c, b):
			return true
	return false


## Государства a и b — родственные соседи: народы столиц родственны, а какие-то их рода связаны обменом
## и не дальше MERGE_RADIUS клеток.
func neighbors(a, b) -> bool:
	var ca = _community(a.capital_id)
	var cb = _community(b.capital_id)
	if ca == null or cb == null or not related(ca, cb):
		return false
	var r2 := MERGE_RADIUS * MERGE_RADIUS
	for ia in a.members:
		var x = _community(ia)
		if x == null:
			continue
		for ib in b.members:
			var y = _community(ib)
			if y != null and Vector2(x.cell - y.cell).length_squared() <= r2 and tied(x, y):
				return true
	return false


## Государство small мирно входит в big: его рода — в big, общий правитель — правитель big.
func merge(big, small) -> void:
	for id in small.members:
		big.members.append(id)
		_member_of[id] = big.id
	small.members = []
	_close_reign(small)
	small.alive = false
	small.fell_year = year
	small.merged_into = big.id
	merges += 1
	_dirty = true
	var cap = _community(big.capital_id)
	var best = _pick_capital(big)
	if best != cap and (cap == null or cap.settlement == null):
		big.capital_id = best.id
		cap = best
	summarize(big)
	var extra := {
		"state": big.id,
		"state_name": big.name,
		"other_state": small.id,
		"other_state_name": small.name,
		"ruler": big.ruler["name"],
		"female": big.ruler["female"],
	}
	_log(year, Chronicle.STATE_MERGED, cap, extra)


## --------------------------------------------------------------- сводка и указы (H2)


## Технологии, эпоха, доли культур и вер государства — по его родам (культура и вера по численности).
func summarize(s) -> void:
	var have := {}
	var cu := {}
	var fa := {}
	var total := 0.0
	for id in s.members:
		var c = _community(id)
		if c == null or not c.alive:
			continue
		for t in c.techs:
			have[t] = true
		var wgt: float = maxf(c.size(), 0.0)
		total += wgt
		for k in c.culture:
			cu[k] = cu.get(k, 0.0) + c.culture[k] * wgt
		for k in c.faith:
			fa[k] = fa.get(k, 0.0) + c.faith[k] * wgt
	var list: Array = []
	for t in Tech.techs():
		if have.has(t["id"]):
			list.append(t["id"])
	s.techs = list
	var e: Dictionary = Tech.era_of(list)
	var old_era: String = s.era
	s.era = e["id"]
	s.era_title = e.get("title", e["id"])
	s.culture = _shares(cu, total)
	s.faith = _shares(fa, total)
	s.main_culture = _main(s.culture)
	s.main_faith = _main(s.faith)
	# Новая эпоха (не при основании) — в летопись.
	if s.founded_year != year and era_rank(s.era) > era_rank(old_era):
		var cap = _community(s.capital_id)
		if cap != null:
			var extra := {"state": s.id, "state_name": s.name, "era": s.era, "era_title": s.era_title}
			_log(year, Chronicle.STATE_ERA, cap, extra)


static func _shares(sums: Dictionary, total: float) -> Dictionary:
	var out := {}
	if total <= 0.0:
		return out
	for k in sums:
		out[k] = sums[k] / total
	return out


## Ключ с самой большой долей (−1 — пусто).
static func _main(shares: Dictionary) -> int:
	var best := -1
	var best_v := -1.0
	for k in shares:
		if shares[k] > best_v:
			best_v = shares[k]
			best = int(k)
	return best


## Пример указа: раннее государство, где преобладающая вера у DECREE_FAITH_SHARE людей, объявляет её
## верой государства (один раз). В 0.1 на людей не влияет.
func _maybe_decree(s) -> void:
	if s.kind != State.KIND_EARLY or s.main_faith < 0 or s.has_decree(DECREE_FAITH):
		return
	if s.faith.get(s.main_faith, 0.0) < DECREE_FAITH_SHARE or rng.randf() >= DECREE_CHANCE:
		return
	var title := ""
	if s.main_faith < people.faiths.size():
		title = people.faiths[s.main_faith].name
	issue_decree(s, DECREE_FAITH, s.main_faith, title)


## Указ правителя государства s: вид kind, значение value (например, id веры), title — о чём (для летописи).
func issue_decree(s, kind: String, value, title: String) -> Dictionary:
	var d := {"kind": kind, "year": year, "ruler": s.ruler.get("name", ""), "value": value, "title": title}
	s.decrees.append(d)
	var cap = _community(s.capital_id)
	if cap != null:
		var extra := {
			"state": s.id,
			"state_name": s.name,
			"decree": kind,
			"title": title,
			"ruler": d["ruler"],
			"female": s.ruler.get("female", false),
		}
		_log(year, Chronicle.DECREE, cap, extra)
	return d


## Записать событие государств в летопись (и запомнить как последнее).
func _log(y: int, kind: String, c, extra: Dictionary) -> Dictionary:
	last_event = people.chronicle.add(y, kind, c, extra)
	return last_event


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
			_log(year, Chronicle.STATE_FELL, last, {"state": s.id, "state_name": s.name})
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


## Правитель стареет и может умереть; наследник — из его рода (если род жив и в государстве), иначе из рода
## столицы. С шансом no_heir_chance наследника в роду нет: смута, новая династия из другого рода.
func _age_ruler(s) -> void:
	var age := ruler_age(s)
	var p := RULER_DEATH + maxf(0.0, age - RULER_OLD) * RULER_DEATH_PER_YEAR
	if age < RULER_MAX_AGE and rng.randf() >= p:
		return
	var old: Dictionary = s.ruler
	var old_since: int = s.ruler_since
	var clan = _community(int(old["clan"]))
	var same_clan: bool = clan != null and clan.alive and _member_of.get(clan.id, NONE) == s.id
	var no_heir := false
	if same_clan and rng.randf() < no_heir_chance:
		var other = _largest_member(s, clan.id)
		if other != null:
			no_heir = true
			same_clan = false
			clan = other
	if not same_clan and not no_heir:
		clan = _community(s.capital_id)
	_close_reign(s)
	s.ruler = _new_ruler(clan, HEIR_AGE)
	s.ruler_since = year
	if not same_clan:
		_new_dynasty(s)
		s.unrest_until = year + UNREST_YEARS
	s.rulers += 1
	var cap = _community(s.capital_id)
	_log(
		year,
		Chronicle.RULER_CHANGED,
		cap,
		{
			"state": s.id,
			"state_name": s.name,
			"old_ruler": old["name"],
			"old_female": old["female"],
			"reign": year - old_since,
			"ruler": s.ruler["name"],
			"female": s.ruler["female"],
			"same_clan": same_clan,
			"no_heir": no_heir,
			"dynasty": s.dynasty_name,
			"clan_name": s.ruler["clan_name"],
		}
	)


## Новая династия: от рода нынешнего правителя, по его имени (и имя рода — для карточки и летописи).
func _new_dynasty(s) -> void:
	s.dynasty = int(s.ruler["clan"])
	s.dynasty_name = s.ruler["name"]
	s.dynasty_clan = s.ruler.get("clan_name", "")
	s.dynasty_female = s.ruler.get("female", false)
	s.dynasty_since = year


## Правление нынешнего правителя — в список прошлых правлений (не больше REIGNS_KEPT).
func _close_reign(s) -> void:
	var r: Dictionary = s.ruler
	(
		s
		. reigns
		. append(
			{
				"name": r.get("name", ""),
				"female": r.get("female", false),
				"clan_name": r.get("clan_name", ""),
				"dynasty": s.dynasty_name,
				"from": s.ruler_since,
				"to": year,
			}
		)
	)
	if s.reigns.size() > REIGNS_KEPT:
		s.reigns.pop_front()


## Самый большой живой род государства, кроме рода except (или null).
func _largest_member(s, except: int):
	var best = null
	for id in s.members:
		if id == except:
			continue
		var c = _community(id)
		if c != null and c.alive and (best == null or c.size() > best.size()):
			best = c
	return best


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
## Здесь — сразу целиком (тесты, отладка); в игре шаг года начинает пересчёт, а дни его доделывают (#162).
func compute_territory() -> void:
	_begin_territory()
	while not _job.is_empty():
		_advance_territory(1 << 30, 1 << 30)


## Шаг дня (подписка на планировщик): доделать начатый пересчёт территории понемногу — шаг года не подвисает.
## Сколько работы за день — константы TERRITORY_*_PER_DAY (не время: мир детерминирован).
func step_day(_cal = null) -> void:
	if not _job.is_empty():
		_advance_territory(_job["cells_per_day"], _job.get("rows_per_day", TERRITORY_ROWS_PER_DAY))


## Идёт ли пересчёт территории (границы на карте — ещё прежние).
func territory_pending() -> bool:
	return not _job.is_empty()


## Начать пересчёт территории: снять источники (стоянки родов и их досягаемость) на этот момент.
## Прежняя территория остаётся, пока новая не готова; начатый раньше пересчёт отменяется.
func _begin_territory() -> void:
	_dirty = false
	territory_year = year
	_cells = {}
	_job = {}
	_drop_dead_land()
	var live := alive_states()
	if live.is_empty():
		regions.fill(NONE)
		_box = Rect2i()
		version += 1
		return
	# Бюджет дня — по занятым сейчас клеткам (поиск обходит примерно их): большой пересчёт не тянется неделями.
	var claimed: int = regions.size() - regions.count(NONE)
	var cells_per_day := maxi(TERRITORY_CELLS_PER_DAY, ceili(float(claimed) / TERRITORY_SEARCH_DAYS))
	var top := int(TERR_MAX * CAPITAL_REACH * EARLY_REACH * STEP_FLAT) + 1
	# Цена в очереди — «потрачено от запаса»: старт рода = top − досягаемость, клетка доступна до top.
	var cost := PackedInt32Array()
	cost.resize(map.cell_count())
	cost.fill(1 << 30)
	var source := PackedByteArray()  # клетки стоянок родов: сглаживание их не трогает
	source.resize(map.cell_count())
	var reg := PackedInt32Array()
	reg.resize(map.cell_count())
	reg.fill(NONE)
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
				reg[i] = s.id
				buckets[start].append(i)
	_job = {
		"top": top,
		"cost": cost,
		"source": source,
		"reg": reg,
		"buckets": buckets,
		"b": 0,  # текущая корзина (цена)
		"j": 0,  # место в ней
		"lo": Vector2i(map.width, map.height),  # рамка занятых клеток
		"hi": Vector2i(-1, -1),
		"pass": -1,  # проход сглаживания (-1 — ещё поиск)
		"row": 0,
		"out": PackedInt32Array(),
		"cells_per_day": cells_per_day,
	}


## Земли исчезнувших государств — сразу, не дожидаясь пересчёта (#168): вошедшее в другое — земли того,
## распавшееся — ничьи. Иначе карта неделями показывала бы государство, которого уже нет.
func _drop_dead_land() -> void:
	for s in states:
		if s.alive or s.fell_year != year:
			continue  # исчезло раньше — его земли уже убраны прошлыми пересчётами
		var heir = state_by_id(s.merged_into) if s.merged_into != 0 else null
		var guard := 0
		while heir != null and not heir.alive and heir.merged_into != 0 and guard < 64:
			heir = state_by_id(heir.merged_into)
			guard += 1
		var to: int = heir.id if heir != null and heir.alive else NONE
		var i := regions.find(s.id)
		if i < 0:
			continue
		while i >= 0:
			regions[i] = to
			i = regions.find(s.id, i + 1)
		version += 1


## Продолжить пересчёт: не больше cells клеток поиска и rows строк сглаживания. Готово — новая территория.
func _advance_territory(cells: int, rows: int) -> void:
	var job := _job
	if job["pass"] < 0:
		_search(job, cells)
		if job["b"] <= job["top"]:
			return
		var lo: Vector2i = job["lo"]
		var hi: Vector2i = job["hi"]
		# Рамка занятых клеток (с полем в клетку): сглаживание только в ней.
		job["box"] = Rect2i(lo - Vector2i.ONE, hi - lo + Vector2i(3, 3)) if hi.x >= 0 else Rect2i()
		job["pass"] = 0
		job["row"] = 0
		job["out"] = (job["reg"] as PackedInt32Array).duplicate()
		job["buckets"] = []
		job["cost"] = PackedInt32Array()
		var box_h: int = (job["box"] as Rect2i).size.y
		job["rows_per_day"] = maxi(TERRITORY_ROWS_PER_DAY, ceili(float(box_h * SMOOTH_PASSES) / TERRITORY_SMOOTH_DAYS))
	var box: Rect2i = job["box"]
	var y0 := maxi(1, box.position.y)
	var y1 := mini(map.height - 1, box.end.y)
	while job["pass"] < SMOOTH_PASSES:
		var from: int = maxi(y0, job["row"])
		var to := mini(y1, from + rows)
		if from < to:
			_smooth_rows(job, box, from, to)
			rows -= to - from
		job["row"] = to
		if to < y1:
			return
		# Проход закончен: следующий читает его итог.
		job["reg"] = job["out"]
		job["pass"] += 1
		job["row"] = 0
		if job["pass"] < SMOOTH_PASSES:
			job["out"] = (job["reg"] as PackedInt32Array).duplicate()
		if rows <= 0 and job["pass"] < SMOOTH_PASSES:
			return
	regions = job["reg"]
	_box = box.intersection(Rect2i(0, 0, map.width, map.height)) if box.size.x > 0 else Rect2i()
	version += 1
	_job = {}


## Поиск по цене пути (корзины по цене): разобрать не больше budget клеток. Возвращает, сколько разобрано.
## Порядок обхода тот же, что за один раз: итог не зависит от того, по скольку клеток в день.
func _search(job: Dictionary, budget: int) -> int:
	var w: int = map.width
	var h: int = map.height
	var top: int = job["top"]
	var cost: PackedInt32Array = job["cost"]
	var source: PackedByteArray = job["source"]
	var reg: PackedInt32Array = job["reg"]
	var buckets: Array = job["buckets"]
	# Массивы забираются из задания на время поиска: иначе первая запись копировала бы их целиком.
	job["cost"] = null
	job["reg"] = null
	# Локальные ссылки и смещения соседей: внутренний цикл — самое дорогое место пересчёта (#162).
	var step_cost := _step_cost
	var diag_cost := _diag_cost
	var off := PackedInt32Array([1, -1, w, -w, w + 1, w - 1, -w + 1, -w - 1])
	var lo: Vector2i = job["lo"]
	var hi: Vector2i = job["hi"]
	var lo_x := lo.x
	var lo_y := lo.y
	var hi_x := hi.x
	var hi_y := hi.y
	var b: int = job["b"]
	var j: int = job["j"]
	var done := 0
	while b <= top and done < budget:
		var bucket: Array = buckets[b]
		while j < bucket.size() and done < budget:
			var i: int = bucket[j]
			j += 1
			if cost[i] != b:
				continue
			done += 1
			var x: int = i % w
			var y: int = i / w
			if x < lo_x:
				lo_x = x
			if x > hi_x:
				hi_x = x
			if y < lo_y:
				lo_y = y
			if y > hi_y:
				hi_y = y
			var id: int = reg[i]
			if x > 0 and y > 0 and x < w - 1 and y < h - 1:
				# Внутри карты: все 8 соседей есть, без проверок края.
				for d in 8:
					var ni: int = i + off[d]
					var step: int = step_cost[ni] if d < 4 else diag_cost[ni]
					if step == 0:
						continue
					var nc: int = b + step
					# Стоянку рода не забирает соседнее государство, даже если его путь туда дешевле.
					if nc <= top and nc < cost[ni] and source[ni] == 0:
						cost[ni] = nc
						reg[ni] = id
						buckets[nc].append(ni)
				continue
			for d in 8:
				var nx: int = x + DX8[d]
				var ny: int = y + DY8[d]
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var ni: int = ny * w + nx
				var step: int = step_cost[ni] if d < 4 else diag_cost[ni]
				if step == 0:
					continue
				var nc: int = b + step
				if nc <= top and nc < cost[ni] and source[ni] == 0:
					cost[ni] = nc
					reg[ni] = id
					buckets[nc].append(ni)
		if j >= bucket.size():
			buckets[b] = []
			b += 1
			j = 0
	job["b"] = b
	job["j"] = j
	job["lo"] = Vector2i(lo_x, lo_y)
	job["hi"] = Vector2i(hi_x, hi_y)
	job["cost"] = cost
	job["reg"] = reg
	return done


## Сглаживание строк [from, to) рамки box: клетка суши берёт значение большинства (≥ 5 из 8) её соседей
## (читается job.reg, пишется job.out); клетки стоянок родов не меняются.
func _smooth_rows(job: Dictionary, box: Rect2i, from: int, to: int) -> void:
	var w: int = map.width
	var reg: PackedInt32Array = job["reg"]
	var out: PackedInt32Array = job["out"]
	job["out"] = null  # забрать на время записи (без копии)
	var source: PackedByteArray = job["source"]
	var step_cost := _step_cost
	var off := PackedInt32Array([-w - 1, -w, -w + 1, -1, 1, w - 1, w, w + 1])
	var x0 := maxi(1, box.position.x)
	var x1 := mini(w - 1, box.end.x)
	for y in range(from, to):
		var row := y * w
		for x in range(x0, x1):
			var i := row + x
			var a := reg[i]
			# Внутри области (все 4 соседа те же) менять нечего — быстрый выход для большинства клеток.
			if reg[i - 1] == a and reg[i + 1] == a and reg[i - w] == a and reg[i + w] == a:
				continue
			if step_cost[i] == 0 or source[i] == 1:
				continue
			# Большинство ≥ 5 из 8 может быть только у одного значения: кандидат — голосованием
			# Бойера — Мура, затем подсчёт (без словаря на каждую клетку).
			var cand := 0
			var votes := 0
			for d in 8:
				var j := i + off[d]
				if step_cost[j] == 0:
					continue
				var v := reg[j]
				if votes == 0:
					cand = v
					votes = 1
				elif v == cand:
					votes += 1
				else:
					votes -= 1
			if votes == 0 or cand == a:
				continue
			var n := 0
			for d in 8:
				var j := i + off[d]
				if step_cost[j] != 0 and reg[j] == cand:
					n += 1
			if n >= 5:
				out[i] = cand
	job["out"] = out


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
	_diag_cost.resize(n)
	for i in n:
		_diag_cost[i] = (_step_cost[i] * 3) >> 1


## Клеток у государства s (по последнему пересчёту территории).
func area_of(s) -> int:
	return regions.count(s.id)


## --------------------------------------------------------------- история


## Государства для снимка истории (только простые типы); границы — borders_snapshot().
func snapshot() -> Array:
	var out: Array = []
	for s in alive_states():
		out.append(s.snapshot(population(s)))
	return out


## Границы для снимка истории: территория в рамке занятых клеток, сжатая по строкам —
## {version, width, height, box: [x, y, w, h], runs: PackedInt32Array [начало в рамке, длина, id государства, …]}.
## Пока территория не пересчитана, снимки получают один и тот же словарь (память не растёт).
func borders_snapshot() -> Dictionary:
	if _borders_version == version and not _borders.is_empty():
		return _borders
	var runs := PackedInt32Array()
	var b := _box
	var w: int = map.width
	for y in range(b.position.y, b.end.y):
		var row := y * w
		var k0 := (y - b.position.y) * b.size.x
		var x := b.position.x
		while x < b.end.x:
			var v := regions[row + x]
			if v == NONE:
				x += 1
				continue
			var start := x
			while x < b.end.x and regions[row + x] == v:
				x += 1
			runs.append(k0 + start - b.position.x)
			runs.append(x - start)
			runs.append(v)
	_borders = {
		"version": version,
		"width": w,
		"height": map.height,
		"box": [b.position.x, b.position.y, b.size.x, b.size.y],
		"runs": runs,
	}
	_borders_version = version
	return _borders


## Территория из снимка границ: клетка → id государства (NONE — ничья).
static func decode_borders(snap: Dictionary) -> PackedInt32Array:
	var out := PackedInt32Array()
	var w: int = snap.get("width", 0)
	out.resize(w * int(snap.get("height", 0)))
	out.fill(NONE)
	var box: Array = snap.get("box", [0, 0, 0, 0])
	var runs: PackedInt32Array = snap.get("runs", PackedInt32Array())
	var bw: int = box[2]
	if bw <= 0:
		return out
	for r in range(0, runs.size(), 3):
		var k: int = runs[r]
		var x: int = box[0] + k % bw
		var i: int = (box[1] + k / bw) * w + x
		for n in runs[r + 1]:
			out[i + n] = runs[r + 2]
	return out

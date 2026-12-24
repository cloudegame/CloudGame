extends RefCounted
## Катаклизмы 0.1 (этап G2, docs/roadmap.md): засуха и холодная зима — случайные по годам и региональные.
## Отдельный модуль событий с вероятностями и последствиями (docs/vision.md «система событий»).
##
## В начале каждого года (январский шаг, через планировщик) бросаются события: до MAX_DROUGHTS засух
## и до MAX_COLD холодных зим, каждая — с вероятностью *_CHANCE. У события центр (участок суши), радиус
## в участках и сила 0…1. Сила в участке убывает от центра к краю. Холодная зима бывает только там,
## где есть зима (средняя температура участка ниже COLD_MAX_T), — не в тропиках.
## Последствия (их читают люди и звери):
## - засуха весь год: собирательство × (1 − сила × DROUGHT_GATHER), дичь — ёмкость года × (1 − сила × DROUGHT_GAME);
## - холодная зима в зимние месяцы: собирательство × (1 − сила × COLD_GATHER), людям нужно больше еды
##   (× (1 + сила × COLD_NEED)), дичь — ёмкость года × (1 − сила × COLD_GAME).
## Засуха уменьшит и наполненность бессточных озёр (#55): озёра прочтут drought_at(), когда их модель
## будет в main.
## Все события хранятся в events (основа летописи, этап G4). Случайность — только world.rng.
##
## Только RefCounted и массивы: без узлов Godot.

const DROUGHT := "drought"
const COLD_WINTER := "cold_winter"

const Climate = preload("res://scripts/sim/climate.gd")

## Названия по-русски (для карты и летописи).
const TITLES := {DROUGHT: "Засуха", COLD_WINTER: "Холодная зима"}

const MAX_DROUGHTS := 2  # засух в год не больше
const DROUGHT_CHANCE := 0.3  # вероятность каждой из них
const MAX_COLD := 2
const COLD_CHANCE := 0.25
const RADIUS := Vector2i(1, 3)  # радиус события в участках (от и до)
const SEVERITY := Vector2(0.35, 0.85)  # сила события в центре (от и до)
## Сила на краю события — такая доля силы в центре (дальше края — ничего).
const EDGE_SHARE := 0.4
## Холодная зима — только в участках со средней температурой ниже этой, °C (в тропиках зимы нет).
const COLD_MAX_T := 16.0
## Средняя температура участка считается по клеткам через TEMP_STEP (быстрее, точности хватает).
const TEMP_STEP := 4

## Последствия (доли при силе 1).
const DROUGHT_GATHER := 0.7
const DROUGHT_GAME := 0.35
const COLD_GATHER := 0.6
const COLD_NEED := 0.3
const COLD_GAME := 0.25

## Зимние месяцы северного полушария (номера 1…12): холодная зима действует в них. В южном полушарии
## (по середине участка) месяц сдвинут на полгода (Climate.season_month): там она бьёт в мае–сентябре.
const WINTER_MONTHS := [1, 2, 3, 11, 12]

var map
var rng: RandomNumberGenerator
var animals  # звери (может быть null): засуха и холодная зима уменьшают ёмкость года
var chunk_count := 0
var year := 0  # год, для которого брошены события
var month := 1
## Сила засухи и холодной зимы по участкам в этом году (0…1).
var drought := PackedFloat32Array()
var cold := PackedFloat32Array()
## Все события: {kind, year, x, y (центр, клетка), radius (клетки), severity}. Текущие — current().
var events: Array = []
var _current: Array = []  # события этого года (current() — каждый кадр, без обхода всей истории)
var _land_chunks := PackedInt32Array()  # участки с сушей (центры событий)
var _chunk_t := PackedFloat32Array()  # средняя температура участка
var _south := PackedByteArray()  # участок в южном полушарии (1)


func _init(world_map = null, world_rng: RandomNumberGenerator = null, world_animals = null) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if world_map == null:
		return
	map = world_map
	rng = world_rng
	animals = world_animals
	chunk_count = map.chunk_count()
	drought.resize(chunk_count)
	cold.resize(chunk_count)
	_measure_chunks()


## Шаг месяца (подписка на планировщик, после зверей): в январе — события нового года.
func step_month(cal) -> void:
	month = cal.month()
	if month == 1:
		roll_year(cal.year())


## События года y: сбросить прошлые, бросить новые, передать зверям.
func roll_year(y: int) -> void:
	year = y
	_current = []
	drought.fill(0.0)
	cold.fill(0.0)
	if _land_chunks.is_empty():
		return
	for k in MAX_DROUGHTS:
		if rng.randf() < DROUGHT_CHANCE:
			_add_event(DROUGHT, drought)
	for k in MAX_COLD:
		if rng.randf() < COLD_CHANCE:
			_add_event(COLD_WINTER, cold)
	if animals != null:
		for c in chunk_count:
			var k := (1.0 - drought[c] * DROUGHT_GAME) * (1.0 - cold[c] * COLD_GAME)
			if k < 1.0:
				animals.scale_year_quality(c, k)


## События этого года.
func current() -> Array:
	return _current


## События года y (летопись, метрики прошедшего года).
func events_of(y: int) -> Array:
	if y == year:
		return _current
	var list: Array = []
	for e in events:
		if e["year"] == y:
			list.append(e)
	return list


## Месяц m календаря «по сезону» для участка: на юге — со сдвигом на полгода.
func season_month(chunk: int, m: int) -> int:
	return Climate.season_month(m, 1.0) if _south[chunk] else m


## Сила засухи в участке (0…1) в этом году.
func drought_at(chunk: int) -> float:
	return drought[chunk]


## Сила холодной зимы в участке в месяц m календаря (0 вне зимних месяцев полушария участка).
func cold_at(chunk: int, m: int = -1) -> float:
	if m < 0:
		m = month
	return cold[chunk] if season_month(chunk, m) in WINTER_MONTHS else 0.0


## Какая доля обычного собирательства остаётся в участке в месяц m.
func gather_factor(chunk: int, m: int = -1) -> float:
	return (1.0 - drought[chunk] * DROUGHT_GATHER) * (1.0 - cold_at(chunk, m) * COLD_GATHER)


## Во сколько раз больше еды нужно людям в участке в месяц m (холодная зима).
func need_factor(chunk: int, m: int = -1) -> float:
	return 1.0 + cold_at(chunk, m) * COLD_NEED


## --------------------------------------------------------------- внутреннее


## Участки суши и их средние температуры.
func _measure_chunks() -> void:
	_chunk_t.resize(chunk_count)
	_south.resize(chunk_count)
	var cs: int = map.chunk_size
	for c in chunk_count:
		var cx: int = (c % map.chunks_x) * cs
		var cy: int = (c / map.chunks_x) * cs
		_south[c] = 1 if Climate.latitude(cy + cs / 2, map.height) > 0.0 else 0
		var sum := 0.0
		var n := 0
		for y in range(cy, mini(cy + cs, map.height), TEMP_STEP):
			for x in range(cx, mini(cx + cs, map.width), TEMP_STEP):
				var i: int = map.index(x, y)
				if map.biome[i] == map.BIOME_NONE:
					continue
				sum += map.temperature[i]
				n += 1
		if n > 0:
			_land_chunks.append(c)
			_chunk_t[c] = sum / n
		else:
			_chunk_t[c] = INF


## Новое событие вида kind: центр — случайный участок суши (для холодной зимы — с зимой).
func _add_event(kind: String, field: PackedFloat32Array) -> void:
	var center: int = _land_chunks[rng.randi_range(0, _land_chunks.size() - 1)]
	var r := rng.randi_range(RADIUS.x, RADIUS.y)
	var sev := rng.randf_range(SEVERITY.x, SEVERITY.y)
	if kind == COLD_WINTER and _chunk_t[center] >= COLD_MAX_T:
		return  # в тропиках холодной зимы не бывает (бросок rng уже сделан — порядок вызовов постоянный)
	var ccx: int = center % map.chunks_x
	var ccy: int = center / map.chunks_x
	var hit := false
	for cy in range(maxi(0, ccy - r), mini(map.chunks_y, ccy + r + 1)):
		for cx in range(maxi(0, ccx - r), mini(map.chunks_x, ccx + r + 1)):
			var d := Vector2(cx - ccx, cy - ccy).length()
			if d > r + 0.5:
				continue
			var c: int = cy * map.chunks_x + cx
			if kind == COLD_WINTER and _chunk_t[c] >= COLD_MAX_T:
				continue
			var s: float = sev * lerpf(1.0, EDGE_SHARE, d / (r + 0.5))
			field[c] = maxf(field[c], s)
			hit = true
	if not hit:
		return
	var half: int = map.chunk_size / 2
	var e := {
		"kind": kind,
		"year": year,
		"x": ccx * map.chunk_size + half,
		"y": ccy * map.chunk_size + half,
		"radius": (r + 0.5) * map.chunk_size,
		"severity": sev,
	}
	events.append(e)
	_current.append(e)

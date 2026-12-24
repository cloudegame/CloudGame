extends RefCounted
## Наполненность солёных (бессточных) озёр по годам (#55).
## У каждого озера в map.lakes есть "fullness" 0…1. Пресное озеро проточное — всегда полное.
## Солёное в сухой год мелеет, во влажный — наполняется; в 0 пересыхает (вода и берега пока не меняются).
## Засуха (этап G2, scripts/sim/disasters.gd) делает год суше в своём районе: влажность года озера
## умножается на 1 − сила засухи в участке озера × DROUGHT_WETNESS.
## Без узлов Godot; случайность — через world.rng.

const YEAR_SPREAD := 0.35  # влажность обычного года: 1 ± это (1 — средний год)
const FULLNESS_PER_WETNESS := 0.5  # на сколько меняется наполненность от отклонения влажности года на 1
const RECOVERY := 0.1  # доля пути к полному озеру, которую озеро проходит за год (средний климат)
const DROUGHT_WETNESS := 0.6  # засуха силы 1 отнимает эту долю влажности года (сила 0,5 — 30 %)
# На заметку для этапа G: возврат к полному озеру (RECOVERY) уравновешивает слегка сухой год.
# Например, при наполненности 0,5 год с влажностью 0,9 уровень не меняет (−0,05 + 0,05);
# мелеет озеро только в годы суше 1 − RECOVERY × (1 − f) / FULLNESS_PER_WETNESS.

var map
var rng: RandomNumberGenerator
var disasters  # катаклизмы (засуха); null — без засух
var _chunk := PackedInt32Array()  # участок озера (по средней клетке воды); -1 — пресное


func _init(world_map = null, world_rng: RandomNumberGenerator = null, world_disasters = null) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if world_map == null:
		return
	map = world_map
	rng = world_rng
	disasters = world_disasters
	_chunk.resize(map.lakes.size())
	for id in map.lakes.size():
		_chunk[id] = lake_chunk(id) if map.lakes[id]["salt"] else -1


## Участок озера id: тот, где лежит средняя точка его клеток воды.
func lake_chunk(id: int) -> int:
	var cells: PackedInt32Array = map.lakes[id]["cells"]
	var sum := Vector2.ZERO
	for c in cells:
		sum += Vector2(c % map.width, c / map.width)
	var mid := Vector2i((sum / float(maxi(1, cells.size()))).round())
	var ch: Vector2i = map.chunk_of(mid.x, mid.y)
	return ch.y * map.chunks_x + ch.x


## Шаг года (подписан на ежегодный шаг планировщика): у каждого солёного озера своя влажность года.
## Планировщик зовёт его 1 января после месячного шага, где катаклизмы уже бросили засухи нового года:
## засуха этого года сразу видна и кругом на карте, и обмелевшим озером.
func step_year(_calendar = null) -> void:
	for id in map.lakes.size():
		if map.lakes[id]["salt"]:
			# Бросок rng — всегда, с засухой или без: порядок случайных чисел не зависит от засух.
			var wetness := 1.0 + rng.randf_range(-YEAR_SPREAD, YEAR_SPREAD)
			apply_year(id, wetness * (1.0 - drought_at(id) * DROUGHT_WETNESS))


## Сила засухи этого года (0…1) у озера id; 0 — без катаклизмов или у пресного озера.
func drought_at(id: int) -> float:
	if disasters == null or _chunk[id] < 0:
		return 0.0
	return disasters.drought_at(_chunk[id])


## Год с влажностью wetness (1 — средний, меньше — суше) для озера id. Пресное озеро не меняется.
func apply_year(id: int, wetness: float) -> void:
	var lake: Dictionary = map.lakes[id]
	if not lake["salt"]:
		return
	var f: float = lake["fullness"]
	f += (wetness - 1.0) * FULLNESS_PER_WETNESS + (1.0 - f) * RECOVERY
	lake["fullness"] = clampf(f, 0.0, 1.0)


## Озеро пересохло (наполненность 0).
func is_dry(id: int) -> bool:
	return map.lakes[id]["fullness"] <= 0.0

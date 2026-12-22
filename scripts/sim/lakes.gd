extends RefCounted
## Наполненность солёных (бессточных) озёр по годам (#55) — заготовка для засух этапа G.
## У каждого озера в map.lakes есть "fullness" 0…1. Пресное озеро проточное — всегда полное.
## Солёное в сухой год мелеет, во влажный — наполняется; в 0 пересыхает (вода и берега пока не меняются —
## это сделает этап G). Катаклизм «засуха» вызывает apply_year() с низкой влажностью года.
## Без узлов Godot; случайность — через world.rng.

const YEAR_SPREAD := 0.35  # влажность обычного года: 1 ± это (1 — средний год)
const FULLNESS_PER_WETNESS := 0.5  # на сколько меняется наполненность от отклонения влажности года на 1
const RECOVERY := 0.1  # доля пути к полному озеру, которую озеро проходит за год (средний климат)
# На заметку для этапа G: возврат к полному озеру (RECOVERY) уравновешивает слегка сухой год.
# Например, при наполненности 0,5 год с влажностью 0,9 уровень не меняет (−0,05 + 0,05);
# мелеет озеро только в годы суше 1 − RECOVERY × (1 − f) / FULLNESS_PER_WETNESS.

var map
var rng: RandomNumberGenerator


func _init(world_map, world_rng: RandomNumberGenerator) -> void:
	map = world_map
	rng = world_rng


## Шаг года (подписан на ежегодный шаг планировщика): у каждого солёного озера своя влажность года.
func step_year(_calendar = null) -> void:
	for id in map.lakes.size():
		if map.lakes[id]["salt"]:
			apply_year(id, 1.0 + rng.randf_range(-YEAR_SPREAD, YEAR_SPREAD))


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

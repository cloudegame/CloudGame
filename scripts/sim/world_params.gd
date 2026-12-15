extends RefCounted
## Параметры мира: из них мир создаётся детерминированно (один и тот же набор → один и тот же мир).
## Без узлов Godot. Можно собрать из словаря (например, из настроек новой игры) и сохранить обратно.

const DEFAULT_WIDTH := 512        # клеток по горизонтали
const DEFAULT_HEIGHT := 256       # клеток по вертикали
const DEFAULT_CHUNK_SIZE := 32    # сторона участка в клетках
const DEFAULT_CONTINENTS := 1     # стандартный мир 0.1: один большой континент и острова
const DEFAULT_SEA_LEVEL := 0.0    # высота уровня моря (высоты клеток примерно от -1 до 1)

var seed_value: int = 1
var width: int = DEFAULT_WIDTH
var height: int = DEFAULT_HEIGHT
var chunk_size: int = DEFAULT_CHUNK_SIZE
var continents: int = DEFAULT_CONTINENTS
var sea_level: float = DEFAULT_SEA_LEVEL


## Собрать параметры из словаря. Отсутствующие ключи берутся по умолчанию.
static func from_dict(d: Dictionary) -> RefCounted:
	var p = load("res://scripts/sim/world_params.gd").new()
	p.seed_value = int(d.get("seed", p.seed_value))
	p.width = int(d.get("width", p.width))
	p.height = int(d.get("height", p.height))
	p.chunk_size = int(d.get("chunk_size", p.chunk_size))
	p.continents = int(d.get("continents", p.continents))
	p.sea_level = float(d.get("sea_level", p.sea_level))
	return p


func to_dict() -> Dictionary:
	return {
		"seed": seed_value,
		"width": width,
		"height": height,
		"chunk_size": chunk_size,
		"continents": continents,
		"sea_level": sea_level,
	}

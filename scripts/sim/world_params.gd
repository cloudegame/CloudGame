extends RefCounted
## Параметры мира: из них мир создаётся детерминированно (один и тот же набор → один и тот же мир).
## Без узлов Godot. Можно собрать из словаря (например, из настроек новой игры) и сохранить обратно.

const DEFAULT_WIDTH := 512        # клеток по горизонтали
const DEFAULT_HEIGHT := 256       # клеток по вертикали
const DEFAULT_CHUNK_SIZE := 32    # сторона участка в клетках
const DEFAULT_CONTINENTS := 1     # стандартный мир 0.1: один большой континент и острова
const DEFAULT_SEA_LEVEL := 0.0    # высота уровня моря (высоты клеток примерно от -1 до 1)

# Допустимые пределы: из меню новой игры или сохранения могут прийти любые числа,
# а нулевой размер или участок ломают карту (деление на ноль, пустой мир).
const MIN_SIZE := 16              # наименьшая ширина и высота мира в клетках
const MAX_SIZE := 8192            # наибольшая ширина и высота мира в клетках
const MIN_CHUNK_SIZE := 4         # наименьшая сторона участка
const MAX_CHUNK_SIZE := 256       # наибольшая сторона участка
const MIN_CONTINENTS := 1
const MAX_CONTINENTS := 16
const MIN_SEA_LEVEL := -1.0
const MAX_SEA_LEVEL := 1.0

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
	p.clamp_values()
	return p


## Привести значения к допустимым пределам.
func clamp_values() -> void:
	width = clampi(width, MIN_SIZE, MAX_SIZE)
	height = clampi(height, MIN_SIZE, MAX_SIZE)
	chunk_size = clampi(chunk_size, MIN_CHUNK_SIZE, MAX_CHUNK_SIZE)
	continents = clampi(continents, MIN_CONTINENTS, MAX_CONTINENTS)
	if is_nan(sea_level):
		sea_level = DEFAULT_SEA_LEVEL
	sea_level = clampf(sea_level, MIN_SEA_LEVEL, MAX_SEA_LEVEL)


func to_dict() -> Dictionary:
	return {
		"seed": seed_value,
		"width": width,
		"height": height,
		"chunk_size": chunk_size,
		"continents": continents,
		"sea_level": sea_level,
	}

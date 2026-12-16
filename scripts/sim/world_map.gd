extends RefCounted
## Карта мира: прямоугольная сетка клеток, разбитая на участки (чанки).
## Данные клеток лежат в плоских массивах (индекс клетки = y * width + x) — это быстро и экономно,
## даже когда клеток сотни тысяч. Без узлов Godot.

## Признаки воды в клетке (битовые флаги, можно сочетать).
const WATER_NONE := 0
const WATER_SEA := 1
const WATER_RIVER := 2
const WATER_LAKE := 4

## Биом пока не задан (генератор биомов появится на этапе B).
const BIOME_NONE := 0

var width: int
var height: int
var chunk_size: int
var chunks_x: int   # участков по горизонтали
var chunks_y: int   # участков по вертикали

var heights := PackedFloat32Array()       # высота: < уровня моря — вода, примерно от -1 до 1
var temperature := PackedFloat32Array()   # температура, °C
var moisture := PackedFloat32Array()      # влажность, от 0 до 1
var biome := PackedByteArray()            # номер биома
var water := PackedByteArray()            # флаги WATER_*


func _init(w: int, h: int, chunk: int) -> void:
	width = w
	height = h
	chunk_size = chunk
	# Последний участок может быть неполным, если размер мира не делится на размер участка.
	chunks_x = (w + chunk - 1) / chunk
	chunks_y = (h + chunk - 1) / chunk
	var n := w * h
	heights.resize(n)
	temperature.resize(n)
	moisture.resize(n)
	biome.resize(n)
	water.resize(n)


func cell_count() -> int:
	return width * height


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


func index(x: int, y: int) -> int:
	return y * width + x


func get_height(x: int, y: int) -> float:
	return heights[y * width + x]


func set_height(x: int, y: int, value: float) -> void:
	heights[y * width + x] = value


func is_water(x: int, y: int) -> bool:
	return water[y * width + x] != WATER_NONE


func is_sea(x: int, y: int) -> bool:
	return (water[y * width + x] & WATER_SEA) != 0


## Участок, в котором лежит клетка.
func chunk_of(x: int, y: int) -> Vector2i:
	return Vector2i(x / chunk_size, y / chunk_size)


## Клетки участка (cx, cy): прямоугольник в координатах клеток, обрезанный по краю мира.
func chunk_rect(cx: int, cy: int) -> Rect2i:
	var pos := Vector2i(cx * chunk_size, cy * chunk_size)
	var end := Vector2i(mini(pos.x + chunk_size, width), mini(pos.y + chunk_size, height))
	return Rect2i(pos, end - pos)


func chunk_count() -> int:
	return chunks_x * chunks_y


## Доля суши среди всех клеток (для проверок генератора).
func land_fraction() -> float:
	var land := 0
	for i in water.size():
		if water[i] == WATER_NONE:
			land += 1
	return float(land) / maxf(1.0, float(water.size()))

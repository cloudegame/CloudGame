extends RefCounted
## Карта мира: прямоугольная сетка клеток, разбитая на участки (чанки).
## Данные клеток лежат в плоских массивах (индекс клетки = y * width + x) — это быстро и экономно,
## даже когда клеток сотни тысяч. Без узлов Godot.
## Мир — вся планета: верх карты — северный полюс, низ — южный, экватор посередине (см. climate.gd).

## Признаки воды в клетке (битовые флаги, можно сочетать).
const WATER_NONE := 0
const WATER_SEA := 1
const WATER_RIVER := 2
const WATER_LAKE := 4

## Биомы суши. У воды (море, озеро) биом BIOME_NONE.
const BIOME_NONE := 0
const BIOME_TUNDRA := 1
const BIOME_TAIGA := 2
const BIOME_MIXED_FOREST := 3  # смешанный лес
const BIOME_BROADLEAF_FOREST := 4  # широколиственный лес
const BIOME_STEPPE := 5
const BIOME_DESERT := 6  # холодная пустыня и полупустыня (умеренные широты)
const BIOME_SWAMP := 7
const BIOME_MOUNTAIN := 8
const BIOME_SNOW := 9  # снега и ледники высоко в горах и на крайнем севере
const BIOME_COAST := 10  # побережье: пляжи и низкие берега у моря
const BIOME_JUNGLE := 11  # тропический лес (джунгли)
const BIOME_SAVANNA := 12
const BIOME_HOT_DESERT := 13  # жаркая пустыня (тропики и сухие пояса)
const BIOME_COUNT := 14

const BIOME_NAMES := [
	"вода",
	"тундра",
	"тайга",
	"смешанный лес",
	"широколиственный лес",
	"степь",
	"холодная пустыня",
	"болото",
	"горы",
	"снега",
	"побережье",
	"джунгли",
	"саванна",
	"жаркая пустыня",
]

## Номер континента в клетке: 0 — вода, 1…N — континенты, ISLAND — острова.
const CONTINENT_NONE := 0
const ISLAND := 255

## Нет клетки ниже по течению (море или край карты).
const NO_CELL := -1

## Ширина реки (в клетках) от расхода воды: самая тонкая река — RIVER_MIN_WIDTH,
## каждое удвоение расхода добавляет RIVER_WIDTH_PER_DOUBLING, но не больше RIVER_MAX_WIDTH.
const RIVER_MIN_WIDTH := 0.25
const RIVER_WIDTH_PER_DOUBLING := 0.22
const RIVER_MAX_WIDTH := 1.6
## Идентификатор древнего языка мира в languages.
const LANGUAGE_ANCIENT := "ancient"

var width: int
var height: int
var chunk_size: int
var chunks_x: int  # участков по горизонтали
var chunks_y: int  # участков по вертикали

var heights := PackedFloat32Array()  # высота: < уровня моря — вода, примерно от -1 до 1
var temperature := PackedFloat32Array()  # средняя температура, °C
var moisture := PackedFloat32Array()  # влажность, от 0 до 1
var biome := PackedByteArray()  # номер биома BIOME_*
var water := PackedByteArray()  # флаги WATER_*

## Изменяемые свойства природы (их потом будут менять люди и катаклизмы).
var forest := PackedFloat32Array()  # лесистость, от 0 до 1
var fertility := PackedFloat32Array()  # плодородие почвы, от 0 до 1

var continent := PackedByteArray()  # номер континента (CONTINENT_NONE, 1…N, ISLAND)
var flow_to := PackedInt32Array()  # куда стекает вода из клетки (индекс клетки или NO_CELL)
var river_flow := PackedFloat32Array()  # расход воды через клетку (сумма дождя со всего бассейна выше)
var river_min_flow := 1.0  # с какого расхода начинается река (задаёт генератор)

## Озёра (#55): номер озера в клетке (индекс в lakes) или -1. Озеро — словарь:
## "cells" (PackedInt32Array клеток воды), "basin" (клеток во всей котловине), "salt" (бессточное, солёное),
## "balance" (приток / испарение; ниже 1 — бессточное), "fullness" (наполненность 0…1, меняется по годам — lakes.gd).
var lake_id := PackedInt32Array()
var lakes: Array = []
## Солончак (#55): 1 — сухое солёное дно котловины бессточного озера (суша без леса, плодородие 0).
var salt_flat := PackedByteArray()

## Географические объекты: словари с ключом "kind" ("continent", "ocean", "sea", "bay", "island",
## "range", "peak", "river", "lake", "forest", "desert"). У каждого: "name" и "title" (подпись целиком),
## "language" (язык происхождения названия), "year" (год, когда дано), "label" (точка подписи
## в координатах клеток) и "label_angle" (поворот подписи, радианы). Заполняет geo_names.gd.
var features: Array = []

## Номер морской области у каждой клетки моря (поле "region" у объекта ocean/sea/bay), -1 у остальных.
var sea_region := PackedInt32Array()

## Языки, на которых даны названия: идентификатор → Language. Древний язык мира — LANGUAGE_ANCIENT.
var languages := {}


func _init(w: int = 0, h: int = 0, chunk: int = 0) -> void:
	# Пустой конструктор (без аргументов) — для загрузки сохранения: переменные поставит SaveCodec.
	if chunk <= 0:
		return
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
	forest.resize(n)
	fertility.resize(n)
	continent.resize(n)
	flow_to.resize(n)
	flow_to.fill(NO_CELL)
	river_flow.resize(n)
	lake_id.resize(n)
	lake_id.fill(-1)
	salt_flat.resize(n)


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


func is_lake(x: int, y: int) -> bool:
	return (water[y * width + x] & WATER_LAKE) != 0


## Солёное (бессточное) ли озеро в клетке i.
func is_salt_lake(i: int) -> bool:
	return lake_id[i] >= 0 and lakes[lake_id[i]]["salt"]


## Пресная вода в клетке i: река или озеро, кроме солёного бессточного (#124). Из неё пьют и в ней рыба.
func is_fresh_water(i: int) -> bool:
	var w: int = water[i]
	return (w & WATER_RIVER) != 0 or ((w & WATER_LAKE) != 0 and not is_salt_lake(i))


func is_river(x: int, y: int) -> bool:
	return (water[y * width + x] & WATER_RIVER) != 0


## Ширина реки в клетке (в долях клетки); 0 — реки нет.
func river_width(i: int) -> float:
	if (water[i] & WATER_RIVER) == 0:
		return 0.0
	var doublings := log(maxf(river_flow[i], river_min_flow) / river_min_flow) / log(2.0)
	return minf(RIVER_MIN_WIDTH + doublings * RIVER_WIDTH_PER_DOUBLING, RIVER_MAX_WIDTH)


func biome_name(i: int) -> String:
	return BIOME_NAMES[biome[i]]


## Географические объекты одного вида ("continent", "range", "river", "lake").
func features_of(kind: String) -> Array:
	var out := []
	for f in features:
		if f["kind"] == kind:
			out.append(f)
	return out


## Морская область (объект ocean/sea/bay), в которую входит клетка, или пустой словарь.
func sea_at(x: int, y: int) -> Dictionary:
	if sea_region.is_empty():
		return {}
	var r := sea_region[y * width + x]
	if r < 0:
		return {}
	for f in features:
		if f.get("region", -1) == r and (f["kind"] == "ocean" or f["kind"] == "sea" or f["kind"] == "bay"):
			return f
	return {}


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


## Доля суши среди всех клеток (реки считаются сушей: это земля с рекой).
func land_fraction() -> float:
	var land := 0
	for i in water.size():
		if (water[i] & (WATER_SEA | WATER_LAKE)) == 0:
			land += 1
	return float(land) / maxf(1.0, float(water.size()))

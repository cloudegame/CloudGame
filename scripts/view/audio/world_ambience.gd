extends RefCounted
## Фон природы на карте мира (#65): какой звук биома играть и насколько громко.
## Только читает мир. Сам звук играет микшер NatureAmbience (scripts/view/audio/nature_ambience.gd).
##
## 1. Звук — по месту в центре экрана: открытое море, берег моря, озеро, река или биом суши вокруг (sound_at).
## 2. Без «дребезга»: новый звук включается, только если он держится под камерой HOLD_SECONDS
##    (update); на границе биомов камера может качаться туда-сюда, а звук не переключается каждый кадр.
## 3. Громкость — по масштабу камеры (zoom_gain): на всей карте тихо, вблизи — в полную силу.

const WorldMap = preload("res://scripts/sim/world_map.gd")

## Масштаб камеры: ниже ZOOM_SILENT природы не слышно, к ZOOM_FULL — полная громкость.
## Карта целиком — около 0,4, сетка участков видна с 0,9, местность проступает с 2.
const ZOOM_SILENT := 0.9
const ZOOM_FULL := 2.5
## События природы (крик птицы, плеск, треск — #222) — детали: слышны только вблизи.
const ZOOM_DETAIL_SILENT := 1.5
const ZOOM_DETAIL_FULL := 4.0
const HOLD_SECONDS := 2.0  # сколько секунд новый звук должен держаться под камерой, чтобы включиться
const SAMPLE_RADIUS := 2  # клеток вокруг центра экрана, по которым выбирается звук (квадрат 5×5)
const RIVER_RADIUS := 1  # река слышна, если она не дальше стольких клеток от центра
const COAST_SHARE := 0.2  # доля моря вокруг, с которой слышен прибой
const LAKE_SHARE := 0.3  # доля озера вокруг, с которой слышно озеро
## Открытое море (#105): суши нет ближе стольких клеток — слышно море и ветер, а не прибой.
const OPEN_SEA_CELLS := 6
## Час суток для слоя времени суток даёт декоративный цикл дня и ночи карты (scripts/view/day_cycle.gd).

## Звук суши по биому генератора (#222: свои фоны у джунглей, саванны, пустынь и гор).
## Снега звучат как тундра (холодный ветер).
const LAND_SOUND := {
	WorldMap.BIOME_TUNDRA: "tundra",
	WorldMap.BIOME_TAIGA: "taiga",
	WorldMap.BIOME_MIXED_FOREST: "forest",
	WorldMap.BIOME_BROADLEAF_FOREST: "forest",
	WorldMap.BIOME_STEPPE: "steppe",
	WorldMap.BIOME_DESERT: "desert",
	WorldMap.BIOME_SWAMP: "swamp",
	WorldMap.BIOME_MOUNTAIN: "mountain",
	WorldMap.BIOME_SNOW: "tundra",
	WorldMap.BIOME_COAST: "coast",
	WorldMap.BIOME_JUNGLE: "jungle",
	WorldMap.BIOME_SAVANNA: "savanna",
	WorldMap.BIOME_HOT_DESERT: "desert",
}
const DEFAULT_SOUND := "steppe"  # биом без своего звука (новые биомы, пока для них не подобран звук)

var current := ""  # звук, который играет
var _candidate := ""  # звук под камерой, который ждёт включения
var _held := 0.0  # сколько секунд кандидат держится


## Звук места вокруг клетки c карты map: "ocean", "coast", "lake", "river" или звук биома суши.
static func sound_at(map, c: Vector2i) -> String:
	var sea := 0
	var lake := 0
	var total := 0
	var river := false
	var land := {}  # звук суши → клеток
	for dy in range(-SAMPLE_RADIUS, SAMPLE_RADIUS + 1):
		for dx in range(-SAMPLE_RADIUS, SAMPLE_RADIUS + 1):
			var x := c.x + dx
			var y := c.y + dy
			if not map.in_bounds(x, y):
				continue
			var i: int = map.index(x, y)
			var water: int = map.water[i]
			total += 1
			if water & map.WATER_SEA:
				sea += 1
			elif water & map.WATER_LAKE:
				lake += 1
			else:
				if water & map.WATER_RIVER and absi(dx) <= RIVER_RADIUS and absi(dy) <= RIVER_RADIUS:
					river = true
				var s: String = LAND_SOUND.get(int(map.biome[i]), DEFAULT_SOUND)
				land[s] = land.get(s, 0) + 1
	if total == 0:
		return "coast"
	if sea == total and _open_sea(map, c):
		return "ocean"
	if sea >= COAST_SHARE * total:
		return "coast"
	if lake >= LAKE_SHARE * total:
		return "lake"
	if river:
		return "river"
	# Больше всего клеток; при равенстве — по имени (одинаково на любой машине).
	var best := ""
	for s in land:
		if best == "" or land[s] > land[best] or (land[s] == land[best] and s < best):
			best = s
	return best if best != "" else "coast"


## Вокруг клетки c (квадрат OPEN_SEA_CELLS) только море: берега не слышно.
## Край карты — тоже море (за ним суши нет).
static func _open_sea(map, c: Vector2i) -> bool:
	for y in range(c.y - OPEN_SEA_CELLS, c.y + OPEN_SEA_CELLS + 1):
		for x in range(c.x - OPEN_SEA_CELLS, c.x + OPEN_SEA_CELLS + 1):
			if map.in_bounds(x, y) and not (map.water[map.index(x, y)] & map.WATER_SEA):
				return false
	return true


## Громкость природы на масштабе камеры z: 0 — не слышно, 1 — полная.
static func zoom_gain(z: float) -> float:
	return smoothstep(ZOOM_SILENT, ZOOM_FULL, z)


## Громкость событий природы (деталей) на масштабе камеры z: 0 — не слышно, 1 — полная.
static func detail_gain(z: float) -> float:
	return smoothstep(ZOOM_DETAIL_SILENT, ZOOM_DETAIL_FULL, z)


## Под камерой сейчас звук wanted, прошло delta секунд. Возвращает звук, который должен играть:
## первый звук включается сразу, новый — только если держится HOLD_SECONDS подряд.
func update(wanted: String, delta: float) -> String:
	if current == "":
		current = wanted
	if wanted == current:
		_candidate = ""
		_held = 0.0
		return current
	if wanted != _candidate:
		_candidate = wanted
		_held = 0.0
	_held += delta
	if _held >= HOLD_SECONDS:
		current = wanted
		_candidate = ""
		_held = 0.0
	return current

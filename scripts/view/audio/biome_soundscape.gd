extends RefCounted
## Фон биома слоями (#222): база — бесшовный цикл (NatureAmbience, assets/audio/nature/<биом>.ogg),
## поверх неё — случайные события из наборов (крик птицы, треск ветки, плеск рыбы, вой волка...).
## У каждого биома свой набор событий, днём и ночью — свои частоты; дождь и сильный ветер живность приглушают,
## в дождь изредка гремит далёкий гром (задел на сезоны 0.2).
##
## Расписание — пуассоновский поток: время до следующего события каждого набора — случайное
## (экспоненциальное, среднее 60 / частота в минуту), но не меньше MIN_GAP_SECONDS. Для каждого события —
## случайная сторона (pan -1..1) и даль (distance 0..1: 0 — рядом, 1 — у горизонта).
## Только логика, без узлов и звука: tick() возвращает события, играет их NatureEvents (nature_events.gd).

## Время суток — как в NatureAmbience.PHASES; вечер — среднее дня и ночи, утро — как день, но птиц больше.
const MORNING_BIRDS := 1.6  # утром птицы поют чаще во столько раз
const BIRD_SETS := ["bird_song", "bird_tropic"]
const MIN_GAP_SECONDS := 1.2  # события одного набора не чаще этого
const MAX_EVENTS_PER_TICK := 3  # за один кадр не больше стольких событий (после паузы или рывка кадра)
## Погода: частоты событий умножаются (под дождём живность притихает, ветер заглушает).
const WEATHER_RATE := {"clear": 1.0, "rain": 0.35, "wind_strong": 0.5}
const RAIN_THUNDER_PER_MIN := 0.6  # гром в дождь (в минуту)

## Биом → события: набор → [в минуту днём, в минуту ночью]. Биомы — как NatureAmbience.BIOMES.
const EVENTS := {
	"forest":
	{"bird_song": [6.0, 0.0], "branch_crack": [0.5, 0.8], "raven": [0.3, 0.0], "wolf": [0.0, 0.3], "owl": [0.0, 1.2]},
	"taiga":
	{"bird_song": [2.0, 0.0], "raven": [1.0, 0.0], "branch_crack": [0.6, 0.8], "wolf": [0.2, 0.6], "owl": [0.0, 0.8]},
	"steppe": {"eagle": [0.6, 0.0], "bird_song": [1.0, 0.0], "insect": [1.5, 0.5], "wolf": [0.0, 0.3]},
	"tundra": {"raven": [0.4, 0.0], "wolf": [0.2, 0.5]},
	"swamp": {"frog": [4.0, 6.0], "bird_song": [1.0, 0.0], "fish_splash": [0.5, 0.5], "owl": [0.0, 0.5]},
	"coast": {"gull": [3.0, 0.3], "fish_splash": [0.5, 0.3]},
	"river": {"fish_splash": [1.5, 1.0], "bird_song": [2.0, 0.0], "frog": [0.5, 2.0]},
	"lake": {"fish_splash": [1.5, 1.0], "frog": [1.0, 3.0], "gull": [0.5, 0.0], "bird_song": [1.5, 0.0]},
	"ocean": {"gull": [0.3, 0.0]},
	"jungle":
	{
		"bird_tropic": [6.0, 1.0],
		"insect": [2.0, 3.0],
		"water_drip": [2.0, 2.0],
		"branch_crack": [0.5, 0.8],
		"frog": [0.5, 3.0],
	},
	"savanna": {"bird_tropic": [1.5, 0.0], "insect": [2.0, 2.0], "eagle": [0.4, 0.0], "branch_crack": [0.2, 0.3]},
	"desert": {"sand_gust": [2.0, 1.5], "eagle": [0.2, 0.0], "insect": [0.0, 0.8]},
	"mountain": {"eagle": [1.0, 0.0], "raven": [0.6, 0.0], "pebbles": [0.8, 0.5], "wolf": [0.0, 0.3]},
}

## Жизнь поселения вблизи (для 3D, задача 3D-4): те же правила, наборы людей и работы.
const SETTLEMENT_EVENTS := {
	"fire_pop": [6.0, 10.0],
	"voice": [4.0, 1.0],
	"footstep": [3.0, 0.5],
	"axe": [1.5, 0.0],
	"herd": [1.0, 0.3],
}

## Где слышно эхо: события этих биомов идут на шину с отражениями (AudioBuses.ECHO_*).
const ECHO_FOREST_BIOMES := ["forest", "taiga", "jungle", "swamp"]
const ECHO_MOUNTAIN_BIOMES := ["mountain", "tundra"]
## Даль события: громкость тише на столько дБ у горизонта (distance = 1).
const DISTANCE_DB := 14.0
const NEAR_MIN := 0.15  # ближе этой дали события не бывают (зверь не кричит над ухом)

var biome := "forest"
var phase := "day"
var weather := "clear"
var events := {}  # набор -> [день, ночь] для текущего места
var _wait := {}  # набор -> секунд до следующего события


func _init(p_events := {}) -> void:
	events = p_events if not p_events.is_empty() else EVENTS[biome]


## Сменить место (биом), время суток или погоду. Расписание наборов, которых больше нет, сбрасывается.
func set_place(p_biome: String, p_phase: String, p_weather: String, rng: RandomNumberGenerator) -> void:
	var changed := p_biome != biome
	biome = p_biome
	phase = p_phase
	weather = p_weather
	if changed:
		events = EVENTS.get(biome, {})
		_wait.clear()
	for set_name in active_sets():
		if not _wait.has(set_name):
			_wait[set_name] = _draw_wait(set_name, rng)


## Расписание поселения вместо биома (витрина, 3D-поселение).
func use_settlement(rng: RandomNumberGenerator) -> void:
	biome = "settlement"
	events = SETTLEMENT_EVENTS
	_wait.clear()
	for set_name in active_sets():
		_wait[set_name] = _draw_wait(set_name, rng)


## Частота набора (в минуту) сейчас: время суток, погода.
func rate_of(set_name: String) -> float:
	var pair: Array = events.get(set_name, [0.0, 0.0])
	var r: float = pair[0]
	if phase == "night":
		r = pair[1]
	elif phase == "evening":
		r = (pair[0] + pair[1]) * 0.5
	elif phase == "morning" and set_name in BIRD_SETS:
		r *= MORNING_BIRDS
	if set_name == "thunder":
		return RAIN_THUNDER_PER_MIN if weather == "rain" else 0.0
	return r * float(WEATHER_RATE.get(weather, 1.0))


## Наборы, которые могут звучать здесь (с громом в дождь).
func active_sets() -> Array:
	var result: Array = events.keys()
	if weather == "rain" and not "thunder" in result:
		result.append("thunder")
	return result


## Прошло delta секунд: события, которым пора звучать. Каждое — {set, pan, distance, volume_db}.
func tick(delta: float, rng: RandomNumberGenerator) -> Array:
	var fired: Array = []
	for set_name in active_sets():
		var rate := rate_of(set_name)
		if rate <= 0.0:
			_wait.erase(set_name)
			continue
		if not _wait.has(set_name):
			_wait[set_name] = _draw_wait(set_name, rng)
			continue
		_wait[set_name] -= delta
		if _wait[set_name] > 0.0:
			continue
		_wait[set_name] = _draw_wait(set_name, rng)
		if fired.size() >= MAX_EVENTS_PER_TICK:
			continue
		var distance := rng.randf_range(NEAR_MIN, 1.0)
		if set_name == "thunder":
			distance = 1.0  # гром всегда далеко
		(
			fired
			. append(
				{
					"set": set_name,
					"pan": rng.randf_range(-1.0, 1.0),
					"distance": distance,
					"volume_db": distance_db(distance),
				}
			)
		)
	return fired


## Шина для событий биома: эхо леса, гор или просто природа.
static func echo_kind(p_biome: String) -> String:
	if p_biome in ECHO_MOUNTAIN_BIOMES:
		return "mountain"
	if p_biome in ECHO_FOREST_BIOMES:
		return "forest"
	return ""


## Громкость (дБ) события на дали distance (0 — рядом, 1 — у горизонта).
static func distance_db(distance: float) -> float:
	return -DISTANCE_DB * clampf(distance, 0.0, 1.0)


func _draw_wait(set_name: String, rng: RandomNumberGenerator) -> float:
	var rate := rate_of(set_name)
	if rate <= 0.0:
		return INF
	var mean := 60.0 / rate
	# Экспоненциальное время ожидания (пуассоновский поток), но не чаще MIN_GAP_SECONDS.
	return maxf(MIN_GAP_SECONDS, -mean * log(maxf(rng.randf(), 1e-6)))

extends RefCounted
## Декоративный цикл дня и ночи на карте мира (#105, решение владельца 22.12, вариант «б»).
## Только отображение: с игровыми сутками не связан (на 1x игровые сутки — секунда, день и ночь мелькали бы).
## Полный круг — CYCLE_SECONDS реального времени, идёт и на паузе (это фон, как шум ветра).
##
## Что даёт:
##   hour      — час цикла 0..24, по нему микшер природы выбирает утро, день, вечер и ночь;
##   darkness  — темнота 0..1: днём 0, глубокой ночью 1, в сумерках и на рассвете плавно меняется;
##   is_night  — ночь для стоянок (люди у огня, костры светятся): темнота не меньше NIGHT_AT.
## Темнота меняется плавно, а время суток и ночь стоянок переключаются по одному разу за круг — без дребезга.

const CYCLE_SECONDS := 600.0  # полный круг дня и ночи, секунды реального времени (~10 минут)
const START_HOUR := 8.0  # с какого часа начинается круг при запуске игры (утро)
const NOON := 12.0  # клавиша N днём — к полуночи, ночью — к полудню
const MIDNIGHT := 0.0
## Сумерки: темнеет с DUSK_FROM до DUSK_TO, светает с DAWN_FROM до DAWN_TO (часы).
## Вечерние птицы (18–22 ч в микшере природы) поют, пока темнеет; сверчки и совы — с 22 ч.
const DUSK_FROM := 18.5
const DUSK_TO := 21.5
const DAWN_FROM := 4.5
const DAWN_TO := 7.0
const NIGHT_AT := 0.5  # с такой темноты на стоянках ночь

var hour := START_HOUR


## Прошло delta секунд реального времени.
func advance(delta: float) -> void:
	hour = fposmod(hour + delta * 24.0 / CYCLE_SECONDS, 24.0)


## Перейти в противоположную половину суток (клавиша N): днём — в полночь, ночью — в полдень.
func toggle() -> void:
	hour = NOON if is_night() else MIDNIGHT


func darkness() -> float:
	return darkness_at(hour)


func is_night() -> bool:
	return darkness() >= NIGHT_AT


## Темнота в час h: 0 — день, 1 — ночь, между ними — плавные сумерки и рассвет.
static func darkness_at(h: float) -> float:
	h = fposmod(h, 24.0)
	if h >= DUSK_TO or h < DAWN_FROM:
		return 1.0
	if h >= DUSK_FROM:
		return smoothstep(DUSK_FROM, DUSK_TO, h)
	if h < DAWN_TO:
		return 1.0 - smoothstep(DAWN_FROM, DAWN_TO, h)
	return 0.0

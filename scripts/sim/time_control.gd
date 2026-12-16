extends RefCounted
## Скорость течения времени: пауза и скорости 1x, 2x, 5x.
## Переводит реальные секунды в число игровых дней, которые надо просчитать.
## Сама системное время не читает: секунды ей передаёт отображение.

const SPEEDS := [1, 2, 5]
const DAYS_PER_SECOND_1X := 1.0      # на 1x — один игровой день за секунду
const MAX_DAYS_PER_CALL := 20        # защита от «снежного кома», если кадр сильно затянулся

var speed_index: int = 0
var paused: bool = false
var _accumulator: float = 0.0


func speed() -> int:
	return SPEEDS[speed_index]


func set_speed_index(i: int) -> void:
	speed_index = clampi(i, 0, SPEEDS.size() - 1)


func toggle_pause() -> void:
	paused = not paused


## Прошло real_seconds реального времени. Возвращает, сколько игровых дней надо сделать сейчас.
func advance(real_seconds: float) -> int:
	if paused:
		return 0
	_accumulator += real_seconds * DAYS_PER_SECOND_1X * speed()
	# Маленький допуск: сумма многих долей секунды может дать 0.99999 вместо 1.
	var days := int(floor(_accumulator + 1e-6))
	if days > MAX_DAYS_PER_CALL:
		days = MAX_DAYS_PER_CALL
		_accumulator = 0.0
	else:
		_accumulator = maxf(_accumulator - days, 0.0)
	return days


## Доля до следующего дня (от 0 до 1) — для плавной анимации между днями.
func day_progress() -> float:
	return clampf(_accumulator, 0.0, 1.0)

extends RefCounted
## Игровые часы. Один тик симуляции = MINUTES_PER_TICK игровых минут.

const MINUTES_PER_TICK := 10
const MINUTES_PER_DAY := 24 * 60
const TICKS_PER_DAY := MINUTES_PER_DAY / MINUTES_PER_TICK

var total_minutes: int = 6 * 60  # старт: 06:00 первого дня


func advance() -> void:
	total_minutes += MINUTES_PER_TICK


func day() -> int:
	return total_minutes / MINUTES_PER_DAY + 1


func hour() -> int:
	return (total_minutes % MINUTES_PER_DAY) / 60


func minute() -> int:
	return total_minutes % 60


## Доля суток от 0.0 до 1.0 (нужна для смены дня и ночи на экране).
func day_fraction() -> float:
	return float(total_minutes % MINUTES_PER_DAY) / MINUTES_PER_DAY


func time_string() -> String:
	return "День %d, %02d:%02d" % [day(), hour(), minute()]

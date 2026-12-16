extends RefCounted
## Календарь мира: день, месяц, год. Один шаг = один игровой день.
## В году 12 месяцев по 30 дней (360 дней): так на скорости 1x год идёт ровно 6 минут.

const DAYS_PER_MONTH := 30
const MONTHS_PER_YEAR := 12
const DAYS_PER_YEAR := DAYS_PER_MONTH * MONTHS_PER_YEAR

const MONTH_NAMES := [
	"января",
	"февраля",
	"марта",
	"апреля",
	"мая",
	"июня",
	"июля",
	"августа",
	"сентября",
	"октября",
	"ноября",
	"декабря",
]

## Номер дня от начала мира, начиная с 0 (день 1 месяца 1 года 1).
var total_days: int = 0


func day() -> int:
	return total_days % DAYS_PER_MONTH + 1


func month() -> int:
	return (total_days / DAYS_PER_MONTH) % MONTHS_PER_YEAR + 1


func year() -> int:
	return total_days / DAYS_PER_YEAR + 1


## Перейти на следующий день.
func advance_day() -> void:
	total_days += 1


## Сегодня первый день месяца (значит, месяц только что сменился).
func is_month_start() -> bool:
	return total_days % DAYS_PER_MONTH == 0


## Сегодня первый день года.
func is_year_start() -> bool:
	return total_days % DAYS_PER_YEAR == 0


func date_string() -> String:
	return "%d %s, год %d" % [day(), MONTH_NAMES[month() - 1], year()]

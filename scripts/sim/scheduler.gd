extends RefCounted
## Планировщик симуляции. Системы мира (природа, животные, поселения…) подписываются
## на ежедневный, ежемесячный или ежегодный шаг. Планировщик ведёт календарь и вызывает их.
## Порядок вызова в одном дне: сначала ежедневные, затем ежемесячные (если начался месяц),
## затем ежегодные (если начался год). Внутри одного периода — в порядке подписки.

const Calendar = preload("res://scripts/sim/calendar.gd")

enum Period { DAILY, MONTHLY, YEARLY }

var calendar
var _subscribers := {
	Period.DAILY: [],
	Period.MONTHLY: [],
	Period.YEARLY: [],
}


func _init(cal = null) -> void:
	calendar = cal if cal != null else Calendar.new()


## Подписать систему. callback получает один аргумент — календарь.
func subscribe(period: Period, callback: Callable) -> void:
	_subscribers[period].append(callback)


func unsubscribe(period: Period, callback: Callable) -> void:
	_subscribers[period].erase(callback)


func subscriber_count(period: Period) -> int:
	return _subscribers[period].size()


## Прожить один игровой день: сдвинуть календарь и вызвать подписчиков.
## Подписчики перебираются по копии списка: система может отписаться (или подписать другую)
## прямо во время своего вызова, и это не должно сбивать обход остальных.
func step_day() -> void:
	calendar.advance_day()
	_call_all(Period.DAILY)
	if calendar.is_month_start():
		_call_all(Period.MONTHLY)
	if calendar.is_year_start():
		_call_all(Period.YEARLY)


func _call_all(period: Period) -> void:
	var list: Array = _subscribers[period]
	if list.is_empty():
		return
	for cb in list.duplicate():
		# Отписанный раньше в этом же шаге (другим подписчиком) уже не вызываем.
		if cb.is_valid() and list.has(cb):
			cb.call(calendar)

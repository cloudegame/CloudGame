extends RefCounted
## Лента важных событий (#190): из летописи мира отбирает важное — основание, распад и слияние государств,
## смерть правителя, новые эпохи, засухи и холодные зимы — и держит последние FEED_MAX событий (новые сверху).
## Только чтение мира: курсор по летописи (Chronicle.count / since), сама летопись не меняется.
## Логика без узлов — её проверяют тесты; панель на экране — scripts/view/ui/event_feed_panel.gd.

const Chronicle = preload("res://scripts/sim/chronicle.gd")

## Сколько событий держит лента (старые уходят вниз и отбрасываются).
const FEED_MAX := 40
## Какие события летописи важные (попадают в ленту).
const FEED_KINDS := [
	Chronicle.STATE_FOUNDED,
	Chronicle.STATE_RISE,
	Chronicle.STATE_BROKE,
	Chronicle.STATE_MERGED,
	Chronicle.STATE_FELL,
	Chronicle.RULER_CHANGED,
	Chronicle.STATE_ERA,
	Chronicle.ERA_FIRST,
	Chronicle.DROUGHT,
	Chronicle.COLD_WINTER,
]
## На каких событиях встаёт пауза (если включена «пауза на важных событиях»): засухи и холодные зимы
## случаются почти каждый год — на них игру не останавливаем.
const PAUSE_KINDS := [
	Chronicle.STATE_FOUNDED,
	Chronicle.STATE_RISE,
	Chronicle.STATE_BROKE,
	Chronicle.STATE_MERGED,
	Chronicle.STATE_FELL,
	Chronicle.RULER_CHANGED,
	Chronicle.STATE_ERA,
	Chronicle.ERA_FIRST,
]
## Засуха и холодная зима попадают в ленту, только если задели хотя бы столько родов (иначе лента — одни засухи).
const DISASTER_MIN_CLANS := 2
## Сколько последних событий летописи просматривать, чтобы заполнить ленту при открытии мира.
const BACKFILL_SCAN := 4000

var items: Array = []  # важные события, новые первыми (не больше FEED_MAX)
var _cursor := 0  # Chronicle.count() при прошлой проверке


## Важное ли событие (попадает в ленту).
static func is_important(e: Dictionary) -> bool:
	var kind: String = e.get("kind", "")
	if kind == Chronicle.DROUGHT or kind == Chronicle.COLD_WINTER:
		return e.get("names", []).size() >= DISASTER_MIN_CLANS
	return FEED_KINDS.has(kind)


## Ставит ли событие игру на паузу (при включённой «паузе на важных событиях»).
static func pauses(e: Dictionary) -> bool:
	return PAUSE_KINDS.has(e.get("kind", ""))


## Клетка мира, где случилось событие.
static func cell_of(e: Dictionary) -> Vector2i:
	return Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))


## Начать ленту заново по миру w: последние важные события из летописи (мир из сохранения — с его историей).
func reset(w) -> void:
	items.clear()
	var ch = w.chronicle
	_cursor = ch.count()
	var events: Array = ch.events
	var stop := maxi(0, events.size() - BACKFILL_SCAN)
	for k in range(events.size() - 1, stop - 1, -1):
		if is_important(events[k]):
			items.append(events[k])
			if items.size() >= FEED_MAX:
				break


## Новые важные события с прошлой проверки (по порядку, старые первыми); они же добавлены в начало ленты.
func poll(w) -> Array:
	var ch = w.chronicle
	if ch.count() == _cursor:
		return []
	var fresh: Array = []
	for e in ch.since(_cursor):
		if is_important(e):
			fresh.append(e)
	_cursor = ch.count()
	for e in fresh:
		items.push_front(e)
	if items.size() > FEED_MAX:
		items.resize(FEED_MAX)
	return fresh


## Есть ли среди событий такое, на котором встаёт пауза. Возвращает первое такое или пустой словарь.
static func pause_event(list: Array) -> Dictionary:
	for e in list:
		if pauses(e):
			return e
	return {}

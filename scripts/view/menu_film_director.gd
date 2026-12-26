extends RefCounted
## «Режиссёр» фильма главного меню (#226): по живому миру выбирает, что показать следующим кадром.
## Сначала — свежие важные события летописи (основание поселения, первое государство, новая эпоха…),
## если их нет — то, что уже есть в мире: самое большое поселение, столица самого населённого государства,
## самая большая стоянка, красивое место природы (гора, река, залив). Одно и то же подряд не показывает.
## Только чтение мира, без узлов: логику проверяют тесты (tests/test_menu.gd).

const Chronicle = preload("res://scripts/sim/chronicle.gd")

## События летописи, ради которых камера летит на место (по важности: чем выше в списке, тем важнее).
const EVENT_KINDS := [
	Chronicle.STATE_RISE,
	Chronicle.STATE_FOUNDED,
	Chronicle.ERA_FIRST,
	Chronicle.STATE_ERA,
	Chronicle.STATE_MERGED,
	Chronicle.STATE_BROKE,
	Chronicle.SETTLED,
	Chronicle.SPLIT,
]
## Расстояние камеры (единицы рельефа 3D-карты) по виду кадра: поселение — поближе, природа — шире.
const DISTANCE := {"settlement": 170.0, "capital": 210.0, "camp": 150.0, "nature": 240.0, "event": 180.0}
const REPEAT_MEMORY := 4  # сколько последних кадров не повторять
## Природа для кадров без людей: вид объекта карты → слово подписи.
const NATURE_WORDS := {
	"bay": "Залив",
	"peak": "Гора",
	"river": "Река",
	"lake": "Озеро",
	"range": "Горы",
	"island": "Остров",
}
const NATURE_ORDER := ["bay", "peak", "river", "lake", "range", "island"]

var recent: Array = []  # ключи последних показанных кадров
var _cursor := 0  # Chronicle.count() при прошлом просмотре летописи
var _pending: Array = []  # важные события, ещё не показанные (новые в конце)
var _nature_turn := 0


## Просмотреть новые события летописи; true — появилось важное событие (можно прервать текущий кадр).
func scan(world) -> bool:
	var fresh := false
	for e in world.chronicle.since(_cursor):
		if EVENT_KINDS.has(e.get("kind", "")):
			_pending.append(e)
			fresh = true
	_cursor = world.chronicle.count()
	# держим только несколько самых свежих: фильм не догоняет старое
	if _pending.size() > REPEAT_MEMORY:
		_pending = _pending.slice(_pending.size() - REPEAT_MEMORY)
	return fresh


## Следующий кадр: {key, kind, cell, title, sub, event, distance}. Пустой словарь — показать нечего.
func next_shot(world) -> Dictionary:
	var shot := _from_events(world)
	if shot.is_empty():
		for kind in ["capital", "settlement", "camp", "nature"]:
			var s := _standing(world, kind)
			if not s.is_empty() and not recent.has(s["key"]):
				shot = s
				break
	if shot.is_empty():
		recent.clear()  # всё уже показали — по кругу
		for kind in ["capital", "settlement", "camp", "nature"]:
			shot = _standing(world, kind)
			if not shot.is_empty():
				break
	if not shot.is_empty():
		_remember(shot["key"])
	return shot


func _remember(key: String) -> void:
	recent.append(key)
	if recent.size() > REPEAT_MEMORY:
		recent.pop_front()


## Самое важное из свежих событий (при равной важности — последнее).
func _from_events(world) -> Dictionary:
	var best := -1
	for i in _pending.size():
		var e: Dictionary = _pending[i]
		if best < 0 or EVENT_KINDS.find(e["kind"]) <= EVENT_KINDS.find(_pending[best]["kind"]):
			best = i
	if best < 0:
		return {}
	var e: Dictionary = _pending[best]
	_pending.clear()
	var c = world.people.community_by_id(int(e.get("community", -1)))
	var cell := Vector2i(int(e.get("x", 0)), int(e.get("y", 0)))
	if c != null and c.alive:
		cell = c.cell
	var title: String = e.get("place", "")
	if title == "":
		title = e.get("state_name", "")
	if title == "":
		title = e.get("name", "")
	return {
		"key": "e%s:%s" % [e["kind"], str(e.get("community", ""))],
		"kind": "event",
		"cell": cell,
		"title": title,
		"sub": _people_of(world, c),
		"event": event_line(e),
		"distance": DISTANCE["event"],
	}


## То, что уже есть в мире, без события: capital, settlement, camp, nature.
func _standing(world, kind: String) -> Dictionary:
	match kind:
		"capital":
			var s = _most_populous_state(world)
			if s == null:
				return {}
			var cap = world.people.community_by_id(s.capital_id)
			if cap == null:
				return {}
			return _shot("s%d" % s.id, kind, cap.cell, s.name, _people_of(world, cap))
		"settlement":
			var c = _largest_settled(world)
			if c == null:
				return {}
			return _shot("c%d" % c.id, kind, c.cell, c.settlement.name, _people_of(world, c))
		"camp":
			var best = null
			for c in world.people.alive_communities():
				if c.settlement == null and (best == null or c.size() > best.size()):
					best = c
			if best == null:
				return {}
			return _shot("c%d" % best.id, kind, best.cell, best.name, _people_of(world, best))
		"nature":
			return _nature(world)
	return {}


## Красивое место природы: по очереди залив, гора, река, озеро… (самое крупное своего вида, с названием).
func _nature(world) -> Dictionary:
	var m = world.map
	for k in NATURE_ORDER.size():
		var kind: String = NATURE_ORDER[(_nature_turn + k) % NATURE_ORDER.size()]
		var best: Dictionary = {}
		for f in m.features_of(kind):
			if String(f.get("name", "")) == "" or not f.has("label"):
				continue
			if best.is_empty() or _feature_size(f) > _feature_size(best):
				best = f
		if best.is_empty():
			continue
		_nature_turn = (_nature_turn + k + 1) % NATURE_ORDER.size()
		var p: Vector2 = Vector2(best["label"])
		var cell := Vector2i(clampi(int(p.x), 0, m.width - 1), clampi(int(p.y), 0, m.height - 1))
		var title := "%s %s" % [NATURE_WORDS[kind], best["name"]]
		return _shot("n%s%s" % [kind, best["name"]], "nature", cell, title, "")
	return {}


static func _feature_size(f: Dictionary) -> float:
	for key in ["length", "elevation", "area", "cells", "size"]:
		if f.has(key):
			return float(f[key])
	return 0.0


static func _shot(key: String, kind: String, cell: Vector2i, title: String, sub: String) -> Dictionary:
	return {"key": key, "kind": kind, "cell": cell, "title": title, "sub": sub, "event": "", "distance": DISTANCE[kind]}


static func _people_of(world, c) -> String:
	if c == null:
		return ""
	return String(world.people.people_name(c))


static func _largest_settled(world):
	var best = null
	for s in world.people.alive_settlements():
		var c = world.people.community_by_id(s.community_id)
		if c != null and (best == null or c.size() > best.size()):
			best = c
	return best


static func _most_populous_state(world):
	var best = null
	for s in world.states.alive_states():
		if best == null or world.states.population(s) > world.states.population(best):
			best = s
	return best


## Подпись события внизу экрана: «год 212 — род Ведомир осел и основал поселение Ривохаваи».
static func event_line(e: Dictionary) -> String:
	return "год %d — %s" % [int(e.get("year", 0)), Chronicle.what(e)]

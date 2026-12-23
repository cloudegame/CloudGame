extends RefCounted
## Технологии и эпохи первых общин (этап G3, #102). Сами технологии — данные: data/tech/techs.json
## (условия, шансы, что дают), здесь — только чтение и правила.
##
## Технология открывается, когда есть и потребность, и возможность:
## - нужные технологии уже есть (requires);
## - рядом со стоянкой есть нужное (near: вода, глина, руда, степь, лес) и земля плодородна (min_fertility);
## - община чувствует потребность (need: голод, теснота, холод, излишки; none — всегда).
## Шанс за год = chance × сила потребности (0…1). Бросок — в People (через world.rng).
## Эпоха общины — по набору технологий: последняя эпоха из списка, условия которой выполнены.
##
## Только статические функции и кэш данных: без узлов Godot.

const DATA_PATH := "res://data/tech/techs.json"
## Неизвестная технология (нет в данных): без эффектов.
const _NO_TECH := {"effects": {}}

static var _data := {}
static var _index := {}


## Все технологии (в порядке файла).
static func techs() -> Array:
	_load()
	return _data["techs"]


## Все эпохи (от ранней к поздней).
static func eras() -> Array:
	_load()
	return _data["eras"]


## Технология по id (пустой словарь, если такой нет).
static func by_id(id: String) -> Dictionary:
	_load()
	return _index.get(id, {})


## Название технологии по-русски.
static func title(id: String) -> String:
	return by_id(id).get("title", id)


## Название технологии в винительном падеже: «освоил обработку меди» (по умолчанию — как title).
static func title_acc(id: String) -> String:
	var t: Dictionary = by_id(id)
	return t.get("title_acc", t.get("title", id))


## Технологии, которые есть у общин с начала мира.
static func start_techs() -> Array:
	var out: Array = []
	for t in techs():
		if t.get("start", false):
			out.append(t["id"])
	return out


## Эпоха по набору технологий: {id, title}.
static func era_of(have: Array) -> Dictionary:
	var best: Dictionary = eras()[0]
	for e in eras():
		var ok := have.size() >= int(e.get("min_techs", 0))
		for r in e.get("requires", []):
			if not have.has(r):
				ok = false
		if ok:
			best = e
	return best


## Числовой множитель от технологий (произведение; 1, если ни одна его не даёт).
static func mult(have: Array, key: String) -> float:
	var m := 1.0
	for id in have:
		var fx: Dictionary = by_id(id).get("effects", {})
		if fx.has(key):
			m *= float(fx[key])
	return m


## Наибольшее значение от технологий (0, если ни одна не даёт). Для долей вроде store.
static func best(have: Array, key: String) -> float:
	var v := 0.0
	for id in have:
		var fx: Dictionary = by_id(id).get("effects", {})
		if fx.has(key):
			v = maxf(v, float(fx[key]))
	return v


## Даёт ли какая-нибудь технология флаг (farm, herd, settle).
static func has_flag(have: Array, key: String) -> bool:
	_load()
	for id in have:
		var t: Dictionary = _index.get(id, _NO_TECH)
		if t["effects"].get(key, false) == true:
			return true
	return false


## Шанс открыть технологию t за год (0 — нельзя): have — технологии общины,
## env — что рядом ({water: true, …, fertility: 0.6}), needs — силы потребностей ({hunger: 0.3, …}).
static func chance(t: Dictionary, have: Array, env: Dictionary, needs: Dictionary) -> float:
	if not possible(t, have, env):
		return 0.0
	return t["chance"] * push(t, needs)


## Может ли технология t открыться при этих технологиях и том, что рядом (без учёта потребности).
static func possible(t: Dictionary, have: Array, env: Dictionary) -> bool:
	return reachable(t, have) and near_ok(t, env)


## Технология t ещё не открыта, и все нужные для неё технологии есть.
static func reachable(t: Dictionary, have: Array) -> bool:
	if t["start"] or have.has(t["id"]):
		return false
	for r in t["requires"]:
		if not have.has(r):
			return false
	return true


## Рядом со стоянкой есть всё, что нужно технологии t, и земля достаточно плодородна.
static func near_ok(t: Dictionary, env: Dictionary) -> bool:
	for n in t["near"]:
		if not env.get(n, false):
			return false
	return float(env.get("fertility", 0.0)) >= t["min_fertility"]


## Сила потребности, которая подталкивает к технологии t (0…1).
static func push(t: Dictionary, needs: Dictionary) -> float:
	var v := 0.0
	for n in t["need"]:
		v = maxf(v, 1.0 if n == "none" else float(needs.get(n, 0.0)))
	return clampf(v, 0.0, 1.0)


## Технологии, до которых община доросла (reachable), в порядке файла.
static func reachable_list(have: Array) -> Array:
	var out: Array = []
	for t in techs():
		if reachable(t, have):
			out.append(t)
	return out


static func _load() -> void:
	if not _data.is_empty():
		return
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var parsed = JSON.parse_string(text)
	if not parsed is Dictionary:
		push_error("Не прочитать технологии: " + DATA_PATH)
		parsed = {"techs": [], "eras": [{"id": "clan", "title": "родовая община"}]}
	_data = parsed
	for t in _data["techs"]:
		# Пустые поля — сразу значениями по умолчанию: chance() зовётся каждый год для каждой общины
		# и не должен создавать массивы на каждом вызове.
		for key in ["requires", "near"]:
			if not t.has(key):
				t[key] = []
		if not t.has("effects"):
			t["effects"] = {}
		if not t.has("need"):
			t["need"] = ["none"]
		t["start"] = bool(t.get("start", false))
		t["chance"] = float(t.get("chance", 0.0))
		t["min_fertility"] = float(t.get("min_fertility", 0.0))
		_index[t["id"]] = t

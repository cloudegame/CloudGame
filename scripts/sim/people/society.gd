extends RefCounted
## Общество групп людей (этап G4, #103): профессии, товары натурального обмена, черты культуры и веры.
## Сами профессии и черты — данные: data/people/society.json; здесь — только чтение и правила.
##
## Профессии в групповой модели (docs/vision.md, раздел 13): у общины — доли взрослых по занятиям.
## Ремёсла (source = craft) занимают постоянную долю, если есть нужная технология; остальные взрослые
## делятся по тому, откуда община взяла еду за год (собрано, добыто охотой, с полей, от скота).
## Каждая профессия даёт свой товар для обмена (goods).
##
## Только статические функции и кэш данных: без узлов Godot. Случайность — только через переданный rng.

const DATA_PATH := "res://data/people/society.json"
## Профессия, которой достаются все люди, если еды за год не было (новая община).
const DEFAULT_PROFESSION := "gatherer"

static var _data := {}
static var _titles := {}  # id черты, духа или обряда → название


## Все профессии (в порядке файла).
static func professions() -> Array:
	_load()
	return _data["professions"]


## Профессия по id (пустой словарь, если такой нет).
static func profession(id: String) -> Dictionary:
	for p in professions():
		if p["id"] == id:
			return p
	return {}


## Черты культуры (обычаи) и сколько их у культуры.
static func culture_traits() -> Array:
	_load()
	return _data["culture"]["traits"]


static func custom_count() -> int:
	_load()
	return int(_data["culture"].get("custom_count", 2))


## Духи и обряды веры; сколько обрядов у веры.
static func spirits() -> Array:
	_load()
	return _data["faith"]["spirits"]


static func rites() -> Array:
	_load()
	return _data["faith"]["rites"]


static func rite_count() -> int:
	_load()
	return int(_data["faith"].get("rite_count", 1))


## Название черты, духа или обряда по id.
static func title(id: String) -> String:
	_load()
	return _titles.get(id, id)


## Профессия доступна: нужной технологии нет в требованиях или она у общины есть.
static func available(p: Dictionary, techs: Array) -> bool:
	return p["requires"].is_empty() or techs.has(p["requires"])


## Доли взрослых по профессиям: food — еда за год по источникам {gathered, hunted, farmed, herded},
## techs — технологии общины. Ремёсла берут свою долю, остальные делятся по еде. Сумма долей — 1.
static func profession_shares(food: Dictionary, techs: Array) -> Dictionary:
	var out := {}
	var craft := 0.0
	var total := 0.0
	for p in professions():
		if not available(p, techs):
			continue
		if p["source"] == "craft":
			out[p["id"]] = p["share"]
			craft += p["share"]
		else:
			total += food.get(p["source"], 0.0)
	var rest := maxf(0.0, 1.0 - craft)
	if total <= 0.0:
		out[DEFAULT_PROFESSION] = out.get(DEFAULT_PROFESSION, 0.0) + rest
		return out
	for p in professions():
		if p["source"] == "craft" or not available(p, techs):
			continue
		var share: float = rest * food.get(p["source"], 0.0) / total
		if share > 0.0:
			out[p["id"]] = share
	return out


## Главное занятие общины (больше всего людей) — id профессии.
static func main_profession(shares: Dictionary) -> String:
	var best := DEFAULT_PROFESSION
	var best_share := -1.0
	for p in professions():
		var s: float = shares.get(p["id"], 0.0)
		if s > best_share:
			best_share = s
			best = p["id"]
	return best


## Товар, который община отдаёт в обмен: товар её главного занятия, кроме товаров из except.
static func goods_of(shares: Dictionary, except: Array = []) -> String:
	var best := ""
	var best_share := -1.0
	for p in professions():
		var s: float = shares.get(p["id"], 0.0)
		if s > best_share and not except.has(p["goods"]):
			best_share = s
			best = p["goods"]
	return best


## Черта подходит месту: всё из near есть рядом (env — People.environment()).
static func near_ok(t: Dictionary, env: Dictionary) -> bool:
	for key in t["near"]:
		if not env.get(key, false):
			return false
	return true


## Выбрать count черт из pool, подходящих месту env; порядок — по rng. Если подходящих меньше,
## берутся все подходящие. Возвращает id черт.
static func pick(pool: Array, count: int, env: Dictionary, rng: RandomNumberGenerator) -> Array:
	var fit: Array = []
	for t in pool:
		if near_ok(t, env):
			fit.append(t["id"])
	var out: Array = []
	while out.size() < count and not fit.is_empty():
		var k := rng.randi_range(0, fit.size() - 1)
		out.append(fit[k])
		fit.remove_at(k)
	return out


## Главный дух веры: среди духов, подходящих месту, у которых есть near (особенность места),
## если такие есть; иначе — среди всех подходящих.
static func pick_spirit(env: Dictionary, rng: RandomNumberGenerator) -> String:
	var local: Array = []
	var any: Array = []
	for t in spirits():
		if not near_ok(t, env):
			continue
		any.append(t)
		if not t["near"].is_empty():
			local.append(t)
	var list := local if not local.is_empty() else any
	return pick(list, 1, env, rng)[0]


static func _load() -> void:
	if not _data.is_empty():
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not parsed is Dictionary:
		push_error("Не прочитать данные общества: " + DATA_PATH)
		parsed = {
			"professions": [{"id": DEFAULT_PROFESSION, "title": "собиратели", "source": "gathered", "goods": "еда"}],
			"culture": {"traits": []},
			"faith": {"spirits": [{"id": "ancestors", "title": "духи предков"}], "rites": []},
		}
	_data = parsed
	for p in _data["professions"]:
		p["requires"] = str(p.get("requires", ""))
		p["share"] = float(p.get("share", 0.0))
		_titles[p["id"]] = p["title"]
	for list in [_data["culture"]["traits"], _data["faith"]["spirits"], _data["faith"]["rites"]]:
		for t in list:
			if not t.has("near"):
				t["near"] = []
			_titles[t["id"]] = t["title"]

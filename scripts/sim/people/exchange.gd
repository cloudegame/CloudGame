extends RefCounted
## Натуральный обмен между соседями (этап G4, #103): излишки еды → нехватки, товар за товар, без денег.
##
## Раз в месяц, после того как общины добыли еду (People.step_month): у кого урожай или скот дали больше
## нужды или угодья могут дать ещё (surplus, People.SPARE_SHARE), отдают до SHARE излишков соседям,
## которым еды не хватило (shortage), — ближним первыми, не дальше RADIUS клеток и только по суше
## своего континента. Взамен получают товар главного занятия соседа (шкуры, горшки, коренья —
## Society.goods_of). Сколько еды ушло и пришло за год и с кем менялись —
## в общине (Community.trade_*), первый обмен двух родов — событие летописи.
##
## Раз в год (barter) соседи, у которых главные товары разные (шкуры и зерно, горшки и коренья), меняются
## товарами: BARTER_PER_PERSON единиц на человека меньшей общины, хотя бы одна из двух — осевшая.
## Еды это не добавляет — это связи и товары в карточке, основа будущей торговли и мирного объединения (H).
##
## Экономика расширяемая (docs/design.md): форма обмена — свойство (form); монеты, цены и запасы рынка
## добавятся следующими формами, не ломая натуральный обмен.
##
## Только RefCounted и массивы: без узлов Godot. Случайности нет: порядок — по списку общин и расстоянию.

const Society = preload("res://scripts/sim/people/society.gd")

const FORM_BARTER := "barter"  # натуральный обмен: товар за товар
const RADIUS := 40.0  # соседи — не дальше стольких клеток (стоянки обычно в 25–35 клетках друг от друга)
const SHARE := 0.6  # такую долю излишков месяца община готова отдать
const MIN_AMOUNT := 0.05  # меньше этого (человеко-месяцы) не меняются
const BARTER_PER_PERSON := 0.05  # годовой обмен товарами: единиц на человека меньшей из двух общин

var form := FORM_BARTER
var map
var _pairs := {}  # пара родов (меньший id × 2^20 + больший) → уже менялись


func _init(world_map = null) -> void:
	map = world_map


## Обмен месяца среди общин list (живые, еда месяца уже посчитана: surplus, shortage).
## Возвращает новые пары [даёт, получает] — первые обмены этих родов (для летописи).
func step(list: Array) -> Array:
	var fresh: Array = []
	var r2 := RADIUS * RADIUS
	for g in list:
		if g.surplus <= MIN_AMOUNT:
			continue
		var cont: int = map.continent[map.index(g.cell.x, g.cell.y)]
		# Соседи с нехваткой — по расстоянию (ровные — по порядку в списке).
		var near: Array = []
		for t in list:
			if t == g or t.shortage <= MIN_AMOUNT:
				continue
			var d2: float = Vector2(t.cell - g.cell).length_squared()
			if d2 > r2 or map.continent[map.index(t.cell.x, t.cell.y)] != cont:
				continue
			near.append([d2, t])
		if near.is_empty():
			continue
		near.sort_custom(func(a, b): return a[0] < b[0])
		var offer: float = g.surplus * SHARE
		var give_goods := _food_goods(g)
		for pair in near:
			if offer <= MIN_AMOUNT:
				break
			var t = pair[1]
			var amount: float = minf(offer, t.shortage)
			if amount <= MIN_AMOUNT:
				continue
			offer -= amount
			g.surplus -= amount
			g.given += amount
			t.shortage -= amount
			t.food_received += amount
			t.trade_in += amount
			g.trade_out += amount
			g.trade_partners[t.id] = t.name
			t.trade_partners[g.id] = g.name
			var pay := Society.goods_of(t.professions, [give_goods])
			_add(g.trade_goods, pay, amount)
			_add(t.trade_goods, give_goods, amount)
			if _first(g, t):
				fresh.append([g, t])
	return fresh


## Годовой обмен товарами среди общин list (живые): пары соседей с разными главными товарами.
## Возвращает новые пары [a, b] — первые обмены этих родов (для летописи).
func barter(list: Array) -> Array:
	var fresh: Array = []
	var r2 := RADIUS * RADIUS
	var goods: Array = []
	for c in list:
		goods.append(goods_for(c))
	for i in list.size():
		var a = list[i]
		var cont: int = map.continent[map.index(a.cell.x, a.cell.y)]
		for j in range(i + 1, list.size()):
			var b = list[j]
			if goods[i] == goods[j] or (a.settlement == null and b.settlement == null):
				continue
			if Vector2(b.cell - a.cell).length_squared() > r2:
				continue
			if map.continent[map.index(b.cell.x, b.cell.y)] != cont:
				continue
			var amount: float = BARTER_PER_PERSON * minf(a.size(), b.size())
			_add(a.trade_goods, goods[j], amount)
			_add(b.trade_goods, goods[i], amount)
			a.trade_partners[b.id] = b.name
			b.trade_partners[a.id] = a.name
			if _first(a, b):
				fresh.append([a, b])
	return fresh


## Главный товар общины для обмена: зерно у осевших земледельцев, скот у скотоводов, изделия ремесла
## (горшки), иначе — товар главного занятия.
static func goods_for(c) -> String:
	for id in ["farmer", "herder"]:
		if c.professions.has(id) and (id != "farmer" or c.settlement != null):
			return Society.profession(id)["goods"]
	for p in Society.professions():
		if p["source"] == "craft" and c.professions.has(p["id"]):
			return p["goods"]
	return Society.goods_of(c.professions)


## Первый обмен родов a и b (запоминает пару).
func _first(a, b) -> bool:
	var key: int = mini(a.id, b.id) * 1048576 + maxi(a.id, b.id)
	if _pairs.has(key):
		return false
	_pairs[key] = true
	return true


## Что даёт община с излишками: зерно (поля), скот или собранное в угодьях.
static func _food_goods(g) -> String:
	var id := "gatherer"
	if g.surplus > g.spare + MIN_AMOUNT:
		id = "farmer" if g.farms and g.settlement != null else "herder"
	return Society.profession(id).get("goods", "еда")


static func _add(d: Dictionary, key: String, amount: float) -> void:
	if key.is_empty():
		return
	d[key] = d.get(key, 0.0) + amount

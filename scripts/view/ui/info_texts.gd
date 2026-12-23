extends RefCounted
## Тексты карточек общины, поселения и государства (этап I1, #150): строки по-русски из данных мира.
## Только статические функции, без узлов: их проверяют тесты.

const Tech = preload("res://scripts/sim/people/tech.gd")
const Society = preload("res://scripts/sim/people/society.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")


## «1 человек», «3 человека», «25 человек».
static func people_text(n: int) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return "%d человека" % n
	return "%d человек" % n


## «1 поселение», «3 поселения», «11 поселений».
static func plural(n: int, one: String, few: String, many: String) -> String:
	var m10 := n % 10
	var m100 := n % 100
	if m10 == 1 and m100 != 11:
		return "%d %s" % [n, one]
	if m10 >= 2 and m10 <= 4 and (m100 < 12 or m100 > 14):
		return "%d %s" % [n, few]
	return "%d %s" % [n, many]


## «сбор 30, охота 8 из 40»: еда прошлого месяца в человеко-месяцах (сколько собрано, добыто, нужно).
## Осевшие (G3) — ещё и «поля 20» (урожай и скот).
static func food_text(c) -> String:
	var t := "сбор %d, охота %d" % [round(c.food_gathered), round(c.food_hunted)]
	if c.farms or c.herds:
		t += ", поля %d" % round(c.food_farmed)
	return t + " из %d" % round(c.food_need)


## Технологии общины через запятую, в порядке открытия: «огонь, собирательство, охота, гончарство».
static func tech_text(have: Array) -> String:
	var names: PackedStringArray = []
	for id in have:
		names.append(Tech.title(id))
	return ", ".join(names)


## «собиратели 70%, охотники 24%, гончары 6%»: занятия взрослых по убыванию доли.
static func professions_text(shares: Dictionary) -> String:
	var list: Array = []
	for id in shares:
		if round(shares[id] * 100.0) >= 1.0:
			list.append([shares[id], id])
	list.sort_custom(func(a, b): return a[0] > b[0])
	var parts: PackedStringArray = []
	for e in list:
		parts.append("%s %d%%" % [Society.title(e[1]), round(e[0] * 100.0)])
	return ", ".join(parts) if not parts.is_empty() else "—"


## «культура Арвата (сказители у костра, песни на закате)».
static func culture_text(cu) -> String:
	if cu == null:
		return "—"
	return "%s (%s)" % [cu.name, titles(cu.traits)]


## «вера в Ораму — дух реки; жертвы огню».
static func faith_text(fa) -> String:
	if fa == null:
		return "—"
	var t: String = "%s — %s" % [fa.name, Society.title(fa.spirit)]
	if not fa.rites.is_empty():
		t += "; " + titles(fa.rites)
	return t


static func titles(ids: Array) -> String:
	var parts: PackedStringArray = []
	for id in ids:
		parts.append(Society.title(id))
	return ", ".join(parts)


## «еды получили 12, отдали 3; получили шкуры, горшки; соседи: род Ведомир, род Хадир» или «не было».
static func trade_text(t: Dictionary) -> String:
	var parts: PackedStringArray = []
	var got: float = t.get("in", 0.0)
	var gave: float = t.get("out", 0.0)
	if got >= 0.5 or gave >= 0.5:
		parts.append("еды получили %d, отдали %d" % [round(got), round(gave)])
	var goods: Dictionary = t.get("goods", {})
	if not goods.is_empty():
		parts.append("получили " + ", ".join(PackedStringArray(goods.keys())))
	var partners: Array = t.get("partners", [])
	if not partners.is_empty():
		parts.append("соседи: " + ", ".join(PackedStringArray(partners)))
	return "; ".join(parts) if not parts.is_empty() else "не было"


## Последние n событий летописи (новые снизу), каждое — строкой «Год 41: …».
static func chronicle_text(events: Array, n: int) -> String:
	if events.is_empty():
		return "—"
	var lines: PackedStringArray = []
	for e in events.slice(maxi(0, events.size() - n)):
		lines.append(Chronicle.text(e))
	return "\n".join(lines)


## «Ривохаваи, с 41 года, поля 66%»: поселение осевшей общины и состояние его полей.
static func settlement_text(s) -> String:
	return "%s, с %d года, поля %d%%" % [s.name, s.founded_year, round(s.soil * 100.0)]

extends RefCounted
## Государство (этап H1, #148): только данные. Жизнь государств (основание, присоединение, правители,
## территория; H2, #149 — слияние, распад, династии, сводка технологий, культуры и веры, указы) считает
## States (states.gd).
## Поля лидера, культуры, веры и технологий заложены с начала (docs/vision.md, раздел 1): культура и вера —
## доли по родам (взвешены по численности), их раз в год пересчитывает States.

const KIND_CHIEFDOM := "chiefdom"  # союз племён (вождество)
const KIND_EARLY := "early_state"  # раннее государство
const KIND_TITLES := {KIND_CHIEFDOM: "союз племён", KIND_EARLY: "раннее государство"}

var id := 0
var name := ""  # название на языке ведущего народа
var kind := KIND_CHIEFDOM
var kind_year := 0  # год, когда стало ранним государством (0 — ещё союз)
var people_id := 0  # ведущий народ (народ рода столицы при основании)
var language_id := ""
var capital_id := 0  # род (Community.id), чьё поселение или стоянка — столица
var members: Array = []  # id родов государства
var color := 0  # номер цвета на политической карте (0…States.COLORS − 1)
## Правитель: {name, female, born (год рождения), clan (id рода), clan_name}.
var ruler := {}
var ruler_since := 0  # год, с которого правит
var dynasty := 0  # род (id), из которого правители правят подряд
var dynasty_name := ""  # династия по имени её основателя («династия Ведомир»)
var dynasty_since := 0  # год начала династии
var dynasty_clan := ""  # род династии по имени («род Ципатль») — как в летописи о новой династии
var dynasty_female := false  # основатель династии — женщина
var rulers := 1  # сколько правителей было
## Прошлые правления (летопись правителей, последние States.REIGNS_KEPT):
## {name, female, clan_name, dynasty, from, to} — годы начала и конца правления.
var reigns: Array = []
var unrest_until := 0  # до этого года (включительно) — смута: правитель умер без наследника
var founded_year := 1
var alive := true
var fell_year := 0  # год, когда государство исчезло (0 — живо)
var merged_into := 0  # государство (id), в которое это мирно вошло (0 — нет)
var parent_id := 0  # государство (id), от которого это отделилось (0 — основано само)
## Сводка по родам (H2): технологии — освоенные хоть одним родом; эпоха — по этому набору (Tech.era_of).
var techs: Array = []
var era := "clan"
var era_title := ""
## Доли культур и вер (id → доля 0…1, по численности родов) и преобладающие (−1 — нет).
var culture := {}
var faith := {}
var main_culture := -1
var main_faith := -1
## Указы правителей (заготовка на будущее, docs/vision.md): {kind, year, ruler, value, title}.
## В 0.1 указ записывается в летопись, но на жизнь людей не влияет.
var decrees: Array = []


## «союз племён», «раннее государство».
func kind_title() -> String:
	return KIND_TITLES.get(kind, kind)


## Данные для снимка истории (только простые типы). pop — людей в государстве.
func snapshot(pop: float) -> Dictionary:
	return {
		"id": id,
		"name": name,
		"kind": kind,
		"capital": capital_id,
		"members": members.duplicate(),
		"ruler": ruler.get("name", ""),
		"dynasty": dynasty_name,
		"founded": founded_year,
		"population": int(round(pop)),
		"color": color,
		"parent": parent_id,
		"era": era,
		"techs": techs.duplicate(),
		"culture": main_culture,
		"faith": main_faith,
		"decrees": decrees.size(),
	}


## Есть ли указ вида kind.
func has_decree(kind: String) -> bool:
	for d in decrees:
		if d["kind"] == kind:
			return true
	return false

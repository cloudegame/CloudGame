extends RefCounted
## Государство (этап H1, #148): только данные. Жизнь государств (основание, присоединение, правители,
## территория) считает States (states.gd).
## Поля лидера, культуры, веры и технологий заложены с начала (docs/vision.md, раздел 1): культура и вера —
## доли по родам, их считает States (сводка по родам — этап H2).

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
var rulers := 1  # сколько правителей было
var founded_year := 1
var alive := true
var fell_year := 0  # год, когда государство исчезло (0 — живо)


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
		"founded": founded_year,
		"population": int(round(pop)),
	}

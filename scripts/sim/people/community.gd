extends RefCounted
## Родовая община (этап G1): группа людей, а не отдельные жители (решение 16.12 «люди — группами»).
## Только данные: численность по возрастам, сытость, здоровье, заготовки культуры и веры, язык, технологии
## и место на карте. Жизнь общины (рождения, смерти, взросление) считает People (people.gd).

var id := 0
var name := ""  # имя рода на языке его народа («род Ведомир»)
var people_id := 0  # номер народа в People.peoples (народ даёт язык)
var language_id := ""  # ключ языка в map.languages

## Численность по возрастам (дробная: так считает модель; на экране — округлённая сумма).
var children := 0.0  # до 15 лет
var adults := 0.0  # 15–49 лет
var elders := 0.0  # 50 лет и старше

var satiety := 1.0  # сытость 0…1 (еда и голод — этап G2; пока всегда сыты)
var health := 1.0  # здоровье 0…1 (болезни — позже)
var culture := {}  # заготовка культуры: обычаи, ремёсла (этап G4)
var faith := {}  # заготовка веры: духи, обряды (этап G4)
var techs: Array = []  # технологии (идентификаторы; эпохи — этап G3)

var cell := Vector2i.ZERO  # клетка мира, где стоит стоянка
var chunk := 0  # участок мира (cy * chunks_x + cx)
var capacity := 0.0  # сколько людей прокормит округа (пока без расчёта еды — этап G2)
var founded_year := 1
var alive := true


func size() -> float:
	return children + adults + elders


## Численность целым числом людей.
func headcount() -> int:
	return int(round(size()))


## Данные для снимка истории (только простые типы: снимок не должен меняться вместе с общиной).
func snapshot() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"people": people_id,
		"x": cell.x,
		"y": cell.y,
		"size": headcount(),
		"children": int(round(children)),
		"adults": int(round(adults)),
		"elders": int(round(elders)),
	}

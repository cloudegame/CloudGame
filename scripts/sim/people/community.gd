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

var satiety := 1.0  # сытость прошлого месяца 0…1: еда / нужда (этап G2)
var strength := 1.0  # силы 0…1: падают от голода раньше, чем люди начинают умирать (этап G2)
var health := 1.0  # здоровье 0…1 (болезни — позже)
## Доли культур и вер (этап G4): id культуры (People.cultures) / веры (People.faiths) → доля 0…1.
## В 0.1 у общины одна культура и одна вера её народа; доли — на будущее смешение (0.2).
## При разделении общины доли наследуются.
var culture := {}
var faith := {}
## Занятия взрослых (этап G4): id профессии (data/people/society.json) → доля 0…1, по еде прошлого года.
var professions := {}
var techs: Array = []  # технологии (id из data/tech/techs.json, этап G3)
var tech_years := {}  # id технологии → год открытия (у стартовых — год основания)
var era := "clan"  # эпоха по набору технологий (Tech.era_of)
## Что дают технологии (пересчитывает People.apply_techs): множители сбора, охоты, нужды в еде,
## доля урожая на зиму, урожай и истощение полей, земледелие и скот.
var gather_mult := 1.0
var hunt_mult := 1.0
var need_mult := 1.0
var store := 0.0
var farm_yield := 1.0
var field_wear := 1.0
var farms := false
var herds := false
var settlement = null  # поселение (Settlement), если община осела

var cell := Vector2i.ZERO  # клетка мира, где стоит стоянка
var chunk := 0  # участок мира (cy * chunks_x + cx)
var capacity := 0.0  # сколько людей угодья кормят устойчиво (собирательство, без охоты)
var founded_year := 1
var alive := true

## Еда прошлого месяца (человеко-месяцы): нужно, собрано (растения и рыба), добыто охотой.
var food_need := 0.0
var food_gathered := 0.0
var food_hunted := 0.0
var food_farmed := 0.0  # с полей и от скота (этап G3)
var food_herded := 0.0  # из них от скота (этап G4: доля скотоводов)
var starved := 0.0  # умерло от голода с основания
## Еда месяца для натурального обмена (G4, exchange.gd): излишки урожая и скота сверх нужды, нехватка,
## получено от соседей.
var surplus := 0.0
var shortage := 0.0
var food_received := 0.0
var spare := 0.0  # часть излишков, которую ещё надо собрать в угодьях (а не взять с полей)
var given := 0.0  # отдано соседям в этом месяце
## Обмен этого года: отдано и получено еды, партнёры (id → имя рода), полученные товары (товар → сколько).
var trade_in := 0.0
var trade_out := 0.0
var trade_partners := {}
var trade_goods := {}
## Обмен прошлого года (для карточки и связей государств, H1): {in, out, partners: [имена], partner_ids: [id],
## goods: {товар: сколько}}.
var last_trade := {}
## Еда этого года по источникам (для профессий): gathered, hunted, farmed, herded.
var year_food := {"gathered": 0.0, "hunted": 0.0, "farmed": 0.0, "herded": 0.0}
var hungry_years := 0  # сколько лет подряд сытость года ниже People.ABANDON_SATIETY (осевшие уходят)
var starved_mark := 0.0  # starved на начало года (сколько умерло от голода за год — для летописи)
## Кочевание: сколько раз переходила, откуда пришла в последний раз, когда (месяц модели и год).
var moves := 0
var prev_cell := Vector2i(-1, -1)
var moved_month := -1000
var moved_year := 0
## Средние сытость и силы за прошлый год (считаются в январе, до еды нового года): рождения и метрики.
var last_year_satiety := 1.0
var last_year_strength := 1.0
var _sat_sum := 0.0  # сумма сытости за месяцы этого года
var _str_sum := 0.0  # сумма сил за месяцы этого года
var _sat_n := 0


func size() -> float:
	return children + adults + elders


## Численность целым числом людей.
func headcount() -> int:
	return int(round(size()))


## Учесть сытость и силы месяца в средних за год.
func add_month(sat: float, str_now: float) -> void:
	_sat_sum += sat
	_str_sum += str_now
	_sat_n += 1


## Средняя сытость за месяцы этого года (1, если месяцев ещё не было).
func year_satiety() -> float:
	return _sat_sum / _sat_n if _sat_n > 0 else 1.0


## Средние силы за месяцы этого года (нынешние, если месяцев ещё не было).
func year_strength() -> float:
	return _str_sum / _sat_n if _sat_n > 0 else strength


## Закрыть год: запомнить средние сытость и силы прошлого года и начать новые суммы;
## обмен года переходит в «прошлый год», еда по источникам начинается заново.
func close_year() -> void:
	last_year_satiety = year_satiety()
	last_year_strength = year_strength()
	_sat_sum = 0.0
	_str_sum = 0.0
	_sat_n = 0
	last_trade = {
		"in": trade_in,
		"out": trade_out,
		"partners": trade_partners.values(),
		"partner_ids": trade_partners.keys(),
		"goods": trade_goods,
	}
	trade_in = 0.0
	trade_out = 0.0
	trade_partners = {}
	trade_goods = {}
	for k in year_food:
		year_food[k] = 0.0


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
		"satiety": snappedf(satiety, 0.01),
		"starved": int(round(starved)),
		"moves": moves,
		"era": era,
		"techs": techs.size(),
		"settled": settlement != null,
		"culture": culture.duplicate(),
		"faith": faith.duplicate(),
		"professions": _rounded(professions),
		"trade_in": snappedf(last_trade.get("in", 0.0), 0.1),
		"trade_out": snappedf(last_trade.get("out", 0.0), 0.1),
	}


static func _rounded(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[k] = snappedf(d[k], 0.01)
	return out

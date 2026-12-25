extends PanelContainer
## Окно со всеми клавишами (#189): открывается кнопкой «Клавиши» в настройках или клавишей F1 на карте.

signal closed

## [клавиша, что делает]
const THEME := preload("res://assets/ui/observer_theme.tres")
const KEYS := [
	["Пробел", "пауза / продолжить"],
	["1, 2, 3", "скорость: 1, 2 или 5 дней в секунду"],
	["F", "перемотать до эпохи или первого государства"],
	["Колесо мыши", "приблизить / отдалить"],
	["Правая кнопка мыши, стрелки", "двигать карту"],
	["Левая кнопка мыши", "карточка общины, поселения или государства"],
	["M", "природная / политическая карта"],
	["L", "легенда карты"],
	["E", "лента событий: свернуть / развернуть"],
	["O", "списки государств, поселений, народов"],
	["N", "ночь / день"],
	["G", "графики истории"],
	["V", "карта 2D / 3D"],
	["Q, R; средняя кнопка мыши", "3D-карта: повернуть"],
	["F5", "быстрое сохранение"],
	["F9", "загрузить быстрое сохранение"],
	["F1", "это окно"],
	["F10", "настройки"],
	["Esc", "закрыть окно"],
]
const WIDTH := 460.0

var close_button: Button


func _init() -> void:
	theme = THEME  # поверх карты окно не внутри HUD — тема своя
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(WIDTH, 0)
	box.add_theme_constant_override("separation", 10)
	add_child(box)
	var title := Label.new()
	title.theme_type_variation = "CardTitle"
	title.text = "Клавиши"
	box.add_child(title)
	box.add_child(HSeparator.new())
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	for k in KEYS:
		var key := Label.new()
		key.theme_type_variation = "FactKey"
		key.text = k[0]
		grid.add_child(key)
		var what := Label.new()
		what.theme_type_variation = "Caption"
		what.text = k[1]
		grid.add_child(what)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(actions)
	close_button = Button.new()
	close_button.text = "Закрыть"
	close_button.pressed.connect(func() -> void: closed.emit())
	actions.add_child(close_button)

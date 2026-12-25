extends Control
## Лаборатория интерфейса наблюдателя (задача #33, художник): макеты карточек и панелей на фиктивных данных.
## Только отображение: ядро мира не создаётся и не читается. Данные ниже ПРИДУМАНЫ для показа стиля —
## когда в ядре появятся государства и летопись (этапы C, H, I), программист подаёт настоящие в те же макеты.
##
## Запуск:   godot --path . -- --ui-lab [--view=overview]
## Скриншот: godot --path . -- --ui-lab --screenshot=res://shots/ui_overview.png [--view=state]
## Виды (--view, клавиши 1–7): overview — всё сразу, state — карточка государства, settlement — поселения,
## nature — природного объекта, icons — все иконки, arms — гербы и флаги, arms_early — знаки рода ранних эпох
## (тотемы на шкурах, знамёна) и значки столиц и поселений карты. Клавиша M — природа/политика.
## menu_a, menu_b, menu_c — варианты главного меню, menu_new — лист «Новый мир» (#225, menu_mockups.gd;
## для превью карты menu_new создаёт малую карту мира по seed — только рельеф и биомы).
##
## Тема: assets/ui/observer_theme.tres (собирается из scripts/view/ui/ui_theme.gd). Стиль — docs/art-style.md.

const UI_THEME := preload("res://assets/ui/observer_theme.tres")
const CoatOfArms = preload("res://scripts/view/ui/coat_of_arms.gd")
const ShareBar = preload("res://scripts/view/ui/share_bar.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const MenuMockups = preload("res://scripts/view/ui/menu_mockups.gd")

const VIEWS := [
	"overview", "state", "settlement", "nature", "icons", "arms", "arms_early", "menu_a", "menu_b", "menu_c", "menu_new"
]
const ICON_DIR := "res://assets/ui/icons/%s/%s.svg"
const ANIMAL_SPRITE := "res://assets/sprites/animals/%s_stand.svg"

# Раскладка (px при масштабе интерфейса 1).
const MARGIN := 16.0
const TOP_BAR_Y := 12.0
const CARD_TOP := 74.0
const CARD_WIDTH := 400.0
const STAT_ICON := 20.0
const TECH_ICON := 30.0
const ERA_ICON := 26.0
const EVENT_ICON := 22.0
const ARMS_SIZE := Vector2(58, 68)
const ARMS_SMALL := Vector2(26, 31)
const TOTEM_NAMES := ["волк", "медведь", "олень", "птица", "рыба", "змея", "солнце", "спираль", "ладонь", "вода"]
## Цвета государств политической карты (docs/art-style.md) — полотнища знамён.
const STATE_PALETTE := [
	Color("c8553d"),
	Color("3f7cac"),
	Color("8e6bb0"),
	Color("d39b2a"),
	Color("3c9a6e"),
	Color("b8487a"),
	Color("5c6fc2"),
	Color("9c7a4a"),
]
const MARK_CELL := Vector2(72, 44)
const MARK_SHEET_SCALE := 2.0  # значки карты на листе — вдвое крупнее, чем на карте
const CONTROL_ICON := 24
const BACKDROP_SIZE := Vector2i(640, 360)  # картинка «карты» под интерфейсом, растягивается на экран
const BACKDROP_SEED := 7
const BACKDROP_UPSCALE := 2

# ---------------------------------------------------------------- фиктивные данные (только для показа)
const DATE_TEXT := "14 мая, год 312"
const SEASON_TEXT := "весна"
const STATE := {
	"name": "Заречье",
	"seed": 4,
	"color": Color("a8322a"),
	"kind": "Княжество",
	"founded": "основано в 112 году",
	"capital": "Велеград",
	"leader": "князь Ратибор Смелый",
	"population": "12 480",
	"population_note": "+3% за год",
	"era": ["first_farmers", "Первые земледельцы"],
	"culture": [["заречане", 0.72, Color("a8322a")], ["ковыльники", 0.21, Color("d9a948")]],
	"religion": [["Почитание Солнца", 0.64, Color("e0a33a")], ["Духи предков", 0.30, Color("5d7f8f")]],
}
## Технологии государства: [иконка, название, освоена].
const STATE_TECHS := [
	["fire", "Огонь", true],
	["gathering", "Собирательство", true],
	["hunting", "Охота", true],
	["farming", "Земледелие", true],
	["pottery", "Гончарство", true],
	["copper", "Медь", false],
]
## Летопись: [дата, текст, иконка события «группа/имя»]. Свежие события сверху.
const CHRONICLE := [
	["312, весна", "Гончары Велеграда научились обжигать горшки для зерна.", "tech/pottery"],
	["309, зима", "Холодная зима: замёрзли верховья Велесны, погибла треть скота.", "disaster/cold_winter"],
	["301, лето", "Князем стал Ратибор Смелый, сын Добрыни.", "stat/leader"],
	["288, лето", "Засуха в степи. Ковыльники пришли на земли Заречья и осели у реки.", "disaster/drought"],
	["240, осень", "Основан город Ковыльск на южной границе.", "stat/settlement"],
	["205, весна", "Первые поля на левом берегу Велесны.", "tech/farming"],
	["112, лето", "Роды заречан объединились вокруг Велеграда. Начало княжества.", "stat/founded"],
]
const SETTLEMENT := {
	"name": "Ковыльск",
	"kind": "Город Заречья",
	"founded": "основан в 240 году",
	"population": "1 960",
	"biome": "лесостепь",
	"river": "на левом берегу Велесны",
	"crafts": [["farming", "Земледелие"], ["pottery", "Гончарство"], ["hunting", "Охота"]],
	"culture": [["ковыльники", 0.58, Color("d9a948")], ["заречане", 0.39, Color("a8322a")]],
	"religion": [["Духи предков", 0.61, Color("5d7f8f")], ["Почитание Солнца", 0.35, Color("e0a33a")]],
}
const SETTLEMENT_CHRONICLE := [
	["310, осень", "Богатый урожай: амбары полны, на торг пришли степняки.", "tech/farming"],
	["288, лето", "Засуха. Жители ушли к реке, полдеревни опустело.", "disaster/drought"],
	["240, осень", "Ковыльники основали поселение у брода.", "stat/founded"],
]
const NATURE := {
	"name": "Велесна",
	"kind": "Река",
	"size": "длина 412 вёрст",
	"name_origin": "Имя дали вельхи — народ, которого давно нет. На их языке — «светлая вода».",
	"source": "Белые горы",
	"mouth": "Студёное море",
	"biomes": [["Тайга", Color("3d6334")], ["Лесостепь", Color("8fa24e")], ["Степь", Color("c9ad62")]],
}
## Животные у реки: [спрайт, название, сколько].
const NATURE_ANIMALS := [
	["deer", "олени", "12 стад"],
	["hare", "зайцы", "много"],
	["wolf", "волки", "3 стаи"],
	["bear", "медведи", "2"],
]
const NATURE_CHRONICLE := [
	["309, зима", "Река замёрзла до дна в верховьях.", "disaster/cold_winter"],
	["271, весна", "Великий разлив: вода дошла до стен Велеграда.", "stat/river"],
]
const TECH_ICONS := [
	"fire",
	"gathering",
	"hunting",
	"fishing",
	"shelters",
	"hides",
	"pottery",
	"farming",
	"herding",
	"copper",
]
const ERA_ICONS := ["clan", "tribe", "first_farmers", "copper_age"]
const DISASTER_ICONS := ["drought", "cold_winter"]
const STAT_ICONS := [
	"capital",
	"leader",
	"population",
	"culture",
	"religion",
	"settlement",
	"founded",
	"chronicle",
	"river",
	"lake",
	"mountain",
	"forest",
	"biome",
	"animals",
	"name_origin",
]
## Кнопки скорости: [иконка, надпись, подсказка]. 1x = 1 игровой день в секунду (docs/decisions.md).
const SPEEDS := [
	["pause", "", "Пауза"],
	["speed1", "1×", "1 день в секунду"],
	["speed2", "2×", "2 дня в секунду"],
	["speed5", "5×", "5 дней в секунду"],
]
const CONTROL_ICONS := ["pause", "speed1", "speed2", "speed5", "map_nature", "map_politics", "close"]
const ICON_GROUPS := [
	["Технологии первых эпох", "tech", TECH_ICONS],
	["Эпохи", "era", ERA_ICONS],
	["Катаклизмы", "disaster", DISASTER_ICONS],
	["Строки карточек", "stat", STAT_ICONS],
]
const ICON_CAPTIONS := {
	"fire": "огонь",
	"gathering": "собирательство",
	"hunting": "охота",
	"farming": "земледелие",
	"fishing": "рыболовство",
	"shelters": "шалаши",
	"hides": "обработка шкур",
	"herding": "скотоводство",
	"pottery": "гончарство",
	"copper": "медь",
	"clan": "родовая община",
	"tribe": "племя",
	"first_farmers": "первые земледельцы",
	"copper_age": "медный век",
	"drought": "засуха",
	"cold_winter": "холодная зима",
	"capital": "столица",
	"leader": "лидер",
	"population": "население",
	"culture": "культура",
	"religion": "вера",
	"settlement": "поселение",
	"founded": "основание",
	"chronicle": "летопись",
	"river": "река",
	"lake": "озеро",
	"mountain": "гора",
	"forest": "лес",
	"biome": "природа",
	"animals": "животные",
	"name_origin": "имя",
}

var view := "overview"
var political := false
var _root: Control
var _mode_buttons: Array[Button] = []


func _ready() -> void:
	theme = UI_THEME
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Иконки нарисованы вдвое крупнее экрана: уменьшаем с mipmaps, без ряби.
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var shot_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
	if not VIEWS.has(view):
		view = "overview"
	_build_backdrop()
	_set_view(view)
	if shot_path != "":
		_take_screenshot(shot_path)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.keycode
		if k >= KEY_1 and k < KEY_1 + VIEWS.size():
			_set_view(VIEWS[k - KEY_1])
		elif k == KEY_M:
			_set_political(not political)


func _set_view(v: String) -> void:
	view = v
	if _root:
		_root.queue_free()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	match view:
		"overview":
			_add_top_bars()
			_place_card(_state_card(true), 0)
			_place_card(_settlement_card(), 1)
			_place_card(_nature_card(), 2)
		"state":
			_add_top_bars()
			_place_card(_state_card(false), 0)
			_add_fake_tooltip()
		"settlement":
			_add_top_bars()
			_place_card(_settlement_card(), 0)
		"nature":
			_add_top_bars()
			_place_card(_nature_card(), 0)
		"icons":
			_icon_sheet()
		"arms":
			_arms_sheet()
		"arms_early":
			_arms_early_sheet()
		"menu_a", "menu_b", "menu_c", "menu_new":
			# макеты главного меню (#225): фон, шрифты и состояния — menu_mockups.gd, docs/ui-style.md
			_root.add_child(MenuMockups.new(view.trim_prefix("menu_")))


func _screen() -> Vector2:
	return get_viewport_rect().size


func _take_screenshot(path: String) -> void:
	# Ждём пару кадров: контейнеры раскладывают содержимое не сразу.
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()


# ---------------------------------------------------------------- фон: условная карта


## Под интерфейсом — условная карта (море, берег, луга, лес, горы), чтобы проверять читаемость панелей
## на настоящих цветах мира. Рисуется шумом, мира не создаёт.
func _build_backdrop() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = BACKDROP_SEED
	noise.frequency = 0.006
	noise.fractal_octaves = 5
	var detail := FastNoiseLite.new()
	detail.seed = BACKDROP_SEED + 1
	detail.frequency = 0.03
	var img := Image.create(BACKDROP_SIZE.x, BACKDROP_SIZE.y, false, Image.FORMAT_RGB8)
	for y in BACKDROP_SIZE.y:
		for x in BACKDROP_SIZE.x:
			# Суша справа и в центре, море слева-внизу.
			var h := noise.get_noise_2d(x, y) * 0.9 + 0.08 + (x - BACKDROP_SIZE.x * 0.35) * 0.0005
			var d := detail.get_noise_2d(x, y) * 0.5 + 0.5
			img.set_pixel(x, y, _backdrop_color(h, d))
	# Увеличиваем с кубической интерполяцией: края зон мягкие, без «пикселей» (как карта мира).
	img.resize(BACKDROP_SIZE.x * BACKDROP_UPSCALE, BACKDROP_SIZE.y * BACKDROP_UPSCALE, Image.INTERPOLATE_CUBIC)
	var tex := TextureRect.new()
	tex.texture = ImageTexture.create_from_image(img)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_SCALE
	tex.set_anchors_preset(Control.PRESET_FULL_RECT)
	tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tex)


static func _backdrop_color(h: float, d: float) -> Color:
	if h < -0.05:
		return Color("1d4560").lerp(Color("2f6f86"), clampf((h + 0.4) / 0.35, 0, 1))
	if h < 0.0:
		return Color("4d8c95")
	if h < 0.03:
		return Color("cdbb86")
	if h < 0.22:
		return Color("6e9446").lerp(Color("4a6b2f"), d)
	if h < 0.42:
		return Color("2f4f2a").lerp(Color("3d6334"), d)
	if h < 0.62:
		return Color("7d7468").lerp(Color("948a7c"), d)
	return Color("e4e6e2")


# ---------------------------------------------------------------- верхние панели: время и режим карты


func _add_top_bars() -> void:
	# Панель времени — по центру сверху.
	var time_panel := PanelContainer.new()
	time_panel.theme_type_variation = "WoodPanel"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	time_panel.add_child(row)
	var date_box := VBoxContainer.new()
	date_box.add_theme_constant_override("separation", -4)
	date_box.add_child(_label(DATE_TEXT, "DateLabel"))
	date_box.add_child(_label(SEASON_TEXT, "WoodLabel"))
	date_box.custom_minimum_size.x = 170
	row.add_child(date_box)
	var group := ButtonGroup.new()
	for i in SPEEDS.size():
		var b := _icon_button(SPEEDS[i][0], SPEEDS[i][1], SPEEDS[i][2])
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 1
		row.add_child(b)
	_root.add_child(time_panel)
	time_panel.position = Vector2((_screen().x - time_panel.get_combined_minimum_size().x) * 0.5, TOP_BAR_Y)

	# Переключатель режимов карты — справа сверху.
	var mode_panel := PanelContainer.new()
	mode_panel.theme_type_variation = "WoodPanel"
	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 6)
	mode_panel.add_child(mrow)
	var mgroup := ButtonGroup.new()
	_mode_buttons.clear()
	for m in [["map_nature", "Природа"], ["map_politics", "Политика"]]:
		var b := _icon_button(m[0], m[1], "Режим карты (M)")
		b.toggle_mode = true
		b.button_group = mgroup
		b.custom_minimum_size.y = 40
		mrow.add_child(b)
		_mode_buttons.append(b)
	_mode_buttons[0].button_pressed = not political
	_mode_buttons[1].button_pressed = political
	_root.add_child(mode_panel)
	mode_panel.position = Vector2(_screen().x - mode_panel.get_combined_minimum_size().x - MARGIN, TOP_BAR_Y)


func _set_political(on: bool) -> void:
	political = on
	if _mode_buttons.size() == 2 and is_instance_valid(_mode_buttons[0]):
		_mode_buttons[1 if on else 0].button_pressed = true


func _icon_button(icon_name: String, text: String, tip: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "Button" if text != "" else "IconButton"
	b.icon = load(ICON_DIR % ["control", icon_name])
	b.text = text
	b.tooltip_text = tip
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", CONTROL_ICON)
	b.custom_minimum_size = Vector2(40, 40)
	b.focus_mode = Control.FOCUS_NONE
	return b


# ---------------------------------------------------------------- карточки


func _place_card(card: Control, slot: int) -> void:
	card.position = Vector2(MARGIN + slot * (CARD_WIDTH + MARGIN), CARD_TOP)
	card.size = Vector2(CARD_WIDTH, _screen().y - CARD_TOP - MARGIN)
	_root.add_child(card)


## Каркас карточки: шапка (герб или значок, название, подзаголовок, крестик), черта, тело.
func _card(title: String, subtitle: String, emblem: Control) -> Array:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = CARD_WIDTH
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	card.add_child(body)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	body.add_child(head)
	head.add_child(emblem)
	var names := VBoxContainer.new()
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	names.alignment = BoxContainer.ALIGNMENT_CENTER
	names.add_theme_constant_override("separation", -2)
	names.add_child(_label(title, "CardTitle"))
	var sub := _label(subtitle, "CardSubtitle")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	names.add_child(sub)
	head.add_child(names)
	var close := _icon_button("close", "", "Закрыть")
	close.custom_minimum_size = Vector2(32, 32)
	close.add_theme_constant_override("icon_max_width", 14)
	close.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(close)
	body.add_child(HSeparator.new())
	return [card, body]


func _state_card(compact: bool) -> Control:
	var arms := CoatOfArms.new()
	arms.setup(STATE.seed, STATE.color)
	arms.custom_minimum_size = ARMS_SIZE
	var parts := _card(STATE.name, "%s · %s" % [STATE.kind, STATE.founded], arms)
	var body: VBoxContainer = parts[1]
	body.add_child(_fact("capital", "Столица", STATE.capital))
	body.add_child(_fact("leader", "Лидер", STATE.leader))
	body.add_child(_fact("population", "Население", STATE.population, STATE.population_note))
	body.add_child(_fact_era())
	body.add_child(_section("culture", "Культура"))
	body.add_child(_shares(STATE.culture))
	body.add_child(_section("religion", "Вера"))
	body.add_child(_shares(STATE.religion))
	body.add_child(_section("", "Технологии"))
	body.add_child(_tech_row(STATE_TECHS, compact))
	body.add_child(_section("chronicle", "Летопись"))
	body.add_child(_chronicle(CHRONICLE))
	return parts[0]


func _settlement_card() -> Control:
	var arms := CoatOfArms.new()
	arms.setup(STATE.seed, STATE.color)
	arms.custom_minimum_size = ARMS_SIZE
	var parts := _card(SETTLEMENT.name, "%s · %s" % [SETTLEMENT.kind, SETTLEMENT.founded], arms)
	var body: VBoxContainer = parts[1]
	body.add_child(_fact("population", "Жителей", SETTLEMENT.population))
	body.add_child(_fact("biome", "Природа", SETTLEMENT.biome))
	body.add_child(_fact("river", "Вода", SETTLEMENT.river))
	body.add_child(_section("", "Чем живут"))
	var crafts := HBoxContainer.new()
	crafts.add_theme_constant_override("separation", 10)
	for c in SETTLEMENT.crafts:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		item.add_child(_icon("tech", c[0], 28))
		item.add_child(_label(c[1], "FactValue"))
		crafts.add_child(item)
	body.add_child(crafts)
	body.add_child(_section("culture", "Культура"))
	body.add_child(_shares(SETTLEMENT.culture))
	body.add_child(_section("religion", "Вера"))
	body.add_child(_shares(SETTLEMENT.religion))
	body.add_child(_section("chronicle", "Летопись"))
	body.add_child(_chronicle(SETTLEMENT_CHRONICLE))
	return parts[0]


func _nature_card() -> Control:
	var emblem := _icon("stat", "river", 44)
	emblem.custom_minimum_size = Vector2(ARMS_SIZE.x, 48)
	var parts := _card(NATURE.name, "%s · %s" % [NATURE.kind, NATURE.size], emblem)
	var body: VBoxContainer = parts[1]
	# Происхождение названия — «рукописная» приписка курсивом.
	var origin := HBoxContainer.new()
	origin.add_theme_constant_override("separation", 8)
	var quill := _icon("stat", "name_origin", STAT_ICON)
	quill.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	origin.add_child(quill)
	var origin_text := _label(NATURE.name_origin, "CardSubtitle")
	origin_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	origin_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	origin.add_child(origin_text)
	body.add_child(origin)
	body.add_child(_fact("mountain", "Исток", NATURE.source))
	body.add_child(_fact("lake", "Устье", NATURE.mouth))
	body.add_child(_section("biome", "Течёт через"))
	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 6)
	for i in NATURE.biomes.size():
		chips.add_child(_chip(NATURE.biomes[i][0], NATURE.biomes[i][1]))
		if i < NATURE.biomes.size() - 1:
			chips.add_child(_label("→", "FactKey"))
	body.add_child(chips)
	body.add_child(_section("animals", "Животные"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 2)
	for a in NATURE_ANIMALS:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var pic := TextureRect.new()
		pic.texture = load(ANIMAL_SPRITE % a[0])
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(44, 34)
		item.add_child(pic)
		var txt := VBoxContainer.new()
		txt.alignment = BoxContainer.ALIGNMENT_CENTER
		txt.add_theme_constant_override("separation", -3)
		txt.add_child(_label(a[1], "FactValue"))
		txt.add_child(_label(a[2], "Caption"))
		item.add_child(txt)
		grid.add_child(item)
	body.add_child(grid)
	body.add_child(_section("chronicle", "Летопись"))
	body.add_child(_chronicle(NATURE_CHRONICLE))
	return parts[0]


# ---------------------------------------------------------------- части карточек


func _label(text: String, variation: String) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	return l


func _icon(group: String, icon_name: String, px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = load(ICON_DIR % [group, icon_name])
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(px, px)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return r


## Строка «значок · ключ … значение (примечание)».
func _fact(icon_name: String, key: String, value: String, note := "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_icon("stat", icon_name, STAT_ICON))
	var k := _label(key, "FactKey")
	k.custom_minimum_size.x = 92
	row.add_child(k)
	var v := _label(value, "FactValue")
	v.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if note != "":
		# Примечание — мелким курсивом в той же строке (переносится вместе со значением).
		v.text = "%s  ·  %s" % [value, note]
	row.add_child(v)
	return row


func _fact_era() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_icon("stat", "founded", STAT_ICON))
	var k := _label("Эпоха", "FactKey")
	k.custom_minimum_size.x = 92
	row.add_child(k)
	row.add_child(_icon("era", STATE.era[0], ERA_ICON))
	row.add_child(_label(STATE.era[1], "FactValue"))
	return row


## Заголовок раздела: курсив бурыми чернилами и тонкая черта до края.
func _section(icon_name: String, text: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if icon_name != "":
		var ic := _icon("stat", icon_name, 16)
		ic.modulate = Color("7a4a1c")
		row.add_child(ic)
	row.add_child(_label(text, "SectionHeader"))
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(line)
	return row


func _shares(list: Array) -> Control:
	var bar := ShareBar.new()
	bar.set_shares(list)
	return bar


## Технологии: медальон и название в две колонки; ещё не освоенная — бледная, с пометкой «ищут».
func _tech_row(techs: Array, compact: bool) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 0 if compact else 2)
	for t in techs:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(_icon("tech", t[0], TECH_ICON))
		cell.add_child(_label(t[1], "FactValue"))
		if not t[2]:
			cell.add_child(_label("ищут", "Caption"))
			cell.modulate = Color(1, 1, 1, 0.55)
		grid.add_child(cell)
	return grid


## Цветная плашка природной зоны.
func _chip(text: String, color: Color) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.border_color = Color("3b2a1a")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(9)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var l := _label(text, "FactValue")
	l.add_theme_font_size_override("font_size", 13)
	# На тёмной плашке — светлый текст, на светлой — чернила.
	var dark := color.get_luminance() < 0.35
	l.add_theme_color_override("font_color", Color("f4e8c8") if dark else Color("3b2a1a"))
	p.add_child(l)
	return p


## Летопись: углублённое поле с прокруткой; свежие события сверху. Дата — киноварью, рядом значок события.
func _chronicle(entries: Array) -> Control:
	var inset := PanelContainer.new()
	inset.theme_type_variation = "InsetPanel"
	inset.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = 44
	inset.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 7)
	scroll.add_child(list)
	for e in entries:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var parts: PackedStringArray = String(e[2]).split("/")
		var ic := _icon(parts[0], parts[1], EVENT_ICON)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(ic)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", -2)
		col.add_child(_label(e[0], "ChronicleDate"))
		var txt := _label(e[1], "ChronicleText")
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(txt)
		row.add_child(col)
		list.add_child(row)
	return inset


## Подсказка над медальоном «Гончарство» (в игре появляется при наведении; здесь — для кадра).
func _add_fake_tooltip() -> void:
	var tip := PanelContainer.new()
	tip.add_theme_stylebox_override("panel", UI_THEME.get_stylebox("panel", "TooltipPanel"))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.add_child(_label("Гончарство", "FactValue"))
	var l := _label("Освоено в 312 году. Горшки для зерна и воды:\nзапасы не портятся до весны.", "ChronicleText")
	col.add_child(l)
	tip.add_child(col)
	_root.add_child(tip)
	tip.position = Vector2(MARGIN + CARD_WIDTH - 12, 512)


# ---------------------------------------------------------------- листы иконок и гербов


func _sheet(title: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(MARGIN, MARGIN)
	panel.size = _screen() - Vector2(MARGIN, MARGIN) * 2
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	col.add_child(_label(title, "CardTitle"))
	col.add_child(HSeparator.new())
	return col


func _icon_sheet() -> void:
	var col := _sheet("Иконки интерфейса")
	for g in ICON_GROUPS:
		col.add_child(_section("", g[0]))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 2)
		for n in g[2]:
			var cell := VBoxContainer.new()
			cell.custom_minimum_size.x = 92 if g[1] != "stat" else 66
			cell.add_theme_constant_override("separation", 0)
			var px := 48.0 if g[1] != "stat" else 30.0
			var big := _icon(g[1], n, px)
			big.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			cell.add_child(big)
			var cap := _label(ICON_CAPTIONS.get(n, n), "Caption")
			cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			cell.add_child(cap)
			flow.add_child(cell)
		col.add_child(flow)
	# Кнопки на дереве и мелкий размер (20 px) — проверка читаемости.
	col.add_child(_section("", "Кнопки и мелкий размер"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for c in CONTROL_ICONS:
		row.add_child(_icon_button(c, "", ""))
	var spacer := Control.new()
	spacer.custom_minimum_size.x = 18
	row.add_child(spacer)
	for g in ICON_GROUPS:
		for n in g[2]:
			row.add_child(_icon(g[1], n, 20))
	col.add_child(row)


func _arms_sheet() -> void:
	var col := _sheet("Гербы и флаги государств (генерируются по номеру)")
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 46)
	grid.add_theme_constant_override("v_separation", 4)
	for i in 16:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var a := CoatOfArms.new()
		a.setup(i + 1)
		a.custom_minimum_size = Vector2(96, 114)
		cell.add_child(a)
		var cap := _label("№ %d" % (i + 1), "Caption")
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(cap)
		grid.add_child(cell)
	col.add_child(grid)
	col.add_child(_section("", "Флаги и мелкий размер (рядом с названием на карте)"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 38)
	for i in 8:
		var f := CoatOfArms.new()
		f.setup(i + 1)
		f.shape = CoatOfArms.Shape.FLAG
		f.custom_minimum_size = Vector2(104, 68)
		row.add_child(f)
	col.add_child(row)
	var small := HBoxContainer.new()
	small.add_theme_constant_override("separation", 12)
	for i in 16:
		var s := CoatOfArms.new()
		s.setup(i + 1)
		s.custom_minimum_size = ARMS_SMALL
		small.add_child(s)
	col.add_child(small)


## Знаки рода ранних эпох: тотем на шкуре для каждого из десяти знаков, знамёна в цветах государств, мелкий размер,
## значки столиц и поселений карты.
func _arms_early_sheet() -> void:
	var col := _sheet("Знаки рода ранних эпох: союз племён и первые государства")
	col.add_child(_section("", "Тотем охрой и сажей на шкуре (по номеру государства — свой знак и узор)"))
	var hides := HBoxContainer.new()
	hides.add_theme_constant_override("separation", 14)
	for i in TOTEM_NAMES.size():
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var a := CoatOfArms.new()
		a.setup_early(i * 5 + 2)
		a.arms.totem = i
		a.custom_minimum_size = Vector2(98, 92)
		cell.add_child(a)
		var cap := _label(TOTEM_NAMES[i], "Caption")
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(cap)
		hides.add_child(cell)
	col.add_child(hides)
	col.add_child(_section("", "Знамя на древке: полотнище цвета государства, знак мелом или сажей"))
	var banners := HBoxContainer.new()
	banners.add_theme_constant_override("separation", 40)
	for i in STATE_PALETTE.size():
		var f := CoatOfArms.new()
		f.shape = CoatOfArms.Shape.STANDARD
		f.setup_early(i * 3 + 11, STATE_PALETTE[i])
		f.custom_minimum_size = Vector2(84, 118)
		banners.add_child(f)
	col.add_child(banners)
	col.add_child(_section("", "Мелкий размер (рядом с названием) и значки карты (×2)"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	for i in 8:
		var s := CoatOfArms.new()
		if i % 2 == 1:
			s.shape = CoatOfArms.Shape.STANDARD
		s.setup_early(i + 40, STATE_PALETTE[i])
		s.custom_minimum_size = ARMS_SMALL + Vector2(4, 4)
		row.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size.x = 30
	row.add_child(gap)
	# Значки карты: столица государства, ставка вождя, поселения от стоянки до города.
	var marks := [["state", STATE_PALETTE[0]], ["chiefdom", STATE_PALETTE[1]], [0], [1], [2], [3]]
	var mark_names := ["столица", "ставка вождя", "стоянка", "деревня", "село", "город"]
	for i in marks.size():
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 0)
		var m := Control.new()
		m.custom_minimum_size = MARK_CELL
		var spec: Array = marks[i]
		m.draw.connect(_draw_mark.bind(m, spec))
		cell.add_child(m)
		var cap := _label(mark_names[i], "Caption")
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(cap)
		row.add_child(cell)
	col.add_child(row)


## Значок карты в середине ячейки (MapMarks): spec — ["state"|"chiefdom", цвет] или [размер поселения].
func _draw_mark(m: Control, spec: Array) -> void:
	m.draw_set_transform(m.size * 0.5, 0.0, Vector2.ONE * MARK_SHEET_SCALE)
	if spec[0] is String:
		var kind := MapMarks.Capital.STATE if spec[0] == "state" else MapMarks.Capital.CHIEFDOM
		MapMarks.draw_capital(m, spec[1], kind)
	else:
		MapMarks.draw_settlement(m, spec[0])

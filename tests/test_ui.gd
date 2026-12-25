extends RefCounted
## Тесты стиля интерфейса (задача #33): тема, шрифты, иконки, гербы, полоса долей. Только отображение, без окна.
## Подключены в run_tests.gd (test_ui).

const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")
const CoatOfArms = preload("res://scripts/view/ui/coat_of_arms.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const ShareBar = preload("res://scripts/view/ui/share_bar.gd")
const UiLab = preload("res://scripts/view/ui_lab.gd")
const WorldHud = preload("res://scripts/view/ui/world_hud.gd")
const TimeControl = preload("res://scripts/sim/time_control.gd")
const WorldView = preload("res://scripts/view/world_view.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const THEME_PATH := "res://assets/ui/observer_theme.tres"
const VARIATIONS := {
	"WoodPanel": "PanelContainer",
	"InsetPanel": "PanelContainer",
	"CardTitle": "Label",
	"CardSubtitle": "Label",
	"SectionHeader": "Label",
	"FactKey": "Label",
	"FactValue": "Label",
	"ChronicleDate": "Label",
	"ChronicleText": "Label",
	"Caption": "Label",
	"WoodLabel": "Label",
	"DateLabel": "Label",
	"IconButton": "Button",
}

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_theme_file()
	test_fonts_cyrillic()
	test_icons_exist()
	test_arms_deterministic_and_varied()
	test_arms_tincture_rule()
	test_arms_early()
	test_map_marks_tiers()
	test_share_bar_rest()
	test_world_hud_time_buttons()
	test_card_frames_selection()


## Сохранённая тема загружается, в ней все вариации и она совпадает со сборщиком (не забыли пересобрать).
func test_theme_file() -> void:
	var t: Theme = load(THEME_PATH)
	runner._check(t != null, "тема %s загружается" % THEME_PATH)
	if t == null:
		return
	for v in VARIATIONS:
		runner._check(t.get_type_variation_base(v) == VARIATIONS[v], "в теме есть вариация %s" % v)
	var built := UiTheme.build()
	for v in ["CardTitle", "ChronicleDate", "FactKey", "WoodLabel"]:
		var same: bool = t.get_color("font_color", v).is_equal_approx(built.get_color("font_color", v))
		runner._check(same, "цвет %s в .tres совпадает со сборщиком (пересобрать: tools/build_ui_theme.gd)" % v)
		runner._check(t.get_font_size("font_size", v) == built.get_font_size("font_size", v), "размер шрифта %s" % v)
	var sb := t.get_stylebox("panel", "PanelContainer") as StyleBoxTexture
	runner._check(sb != null and sb.texture != null, "пергамент панели — текстура")
	if sb:
		runner._check(sb.texture_margin_left == UiTheme.PARCHMENT_MARGIN, "поле пергамента = PARCHMENT_MARGIN")


## Шрифт Lora (OFL) пишет по-русски: все буквы, «ё», кавычки-ёлочки, тире, знак ×.
func test_fonts_cyrillic() -> void:
	for f in [UiTheme.FONT_REGULAR, UiTheme.FONT_ITALIC]:
		for ch in "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯабвгдеёжзийклмнопрстуфхцчшщъыьэюя«»—×№":
			if not f.has_char(ch.unicode_at(0)):
				runner._check(false, "в шрифте %s нет символа %s" % [f.resource_path, ch])
	runner._check(FileAccess.file_exists("res://assets/ui/fonts/OFL.txt"), "лицензия шрифта рядом со шрифтом")


## Все иконки, которые использует макет, существуют и грузятся.
func test_icons_exist() -> void:
	var paths := []
	for g in UiLab.ICON_GROUPS:
		for n in g[2]:
			paths.append(UiLab.ICON_DIR % [g[1], n])
	for n in UiLab.CONTROL_ICONS:
		paths.append(UiLab.ICON_DIR % ["control", n])
	for e in UiLab.CHRONICLE:
		var p: PackedStringArray = String(e[2]).split("/")
		paths.append(UiLab.ICON_DIR % [p[0], p[1]])
	for p in paths:
		runner._check(load(p) is Texture2D, "иконка %s грузится" % p)


## Герб от одного seed всегда одинаков, а 16 государств получают разные гербы.
func test_arms_deterministic_and_varied() -> void:
	var seen := {}
	for i in 16:
		var a := CoatOfArms.generate(i + 1)
		runner._check(a == CoatOfArms.generate(i + 1), "герб №%d повторяется при том же seed" % (i + 1))
		seen[str(a)] = true
	runner._check(seen.size() >= 14, "гербы разные (%d из 16)" % seen.size())


## Правило геральдики: фигура и поле — металл на цвете или цвет на металле; цвет государства узнаётся.
func test_arms_tincture_rule() -> void:
	for i in 40:
		var a := CoatOfArms.generate(i * 7 + 3)
		var field_metal: bool = CoatOfArms.METALS.has(a.field)
		var charge_metal: bool = CoatOfArms.METALS.has(a.charge_color)
		runner._check(field_metal != charge_metal, "герб %d: металл на цвете" % i)
	var red := CoatOfArms.generate(5, Color(0.7, 0.2, 0.15))
	var red_used: bool = red.field == CoatOfArms.TINCTURES[0] or red.charge_color == CoatOfArms.TINCTURES[0]
	runner._check(red_used, "красное государство — червлёный герб")


## Знаки рода ранних эпох: повторяются при том же seed, встречаются все тотемы; знак на знамени виден
## (мел на тёмном полотнище, сажа на светлом); без заданного вида — шкура.
func test_arms_early() -> void:
	var totems := {}
	for i in 200:
		var a := CoatOfArms.generate_early(i)
		runner._check(a == CoatOfArms.generate_early(i), "знак рода №%d повторяется при том же seed" % i)
		totems[a.totem] = true
	runner._check(totems.size() == CoatOfArms.Totem.size(), "все %d тотемов встречаются" % CoatOfArms.Totem.size())
	var dark := CoatOfArms.generate_early(3, Color("3f7cac"))
	runner._check(dark.cloth == Color("3f7cac") and dark.sign == CoatOfArms.CHALK, "синее знамя — знак мелом")
	var light := CoatOfArms.generate_early(3, Color("e8d090"))
	runner._check(light.sign == CoatOfArms.SOOT, "светлое знамя — знак сажей")
	var arms := CoatOfArms.new()
	arms.setup_early(7)
	runner._check(arms.shape == CoatOfArms.Shape.HIDE, "ранний знак по умолчанию — на шкуре")
	arms.size = Vector2(96, 96)
	for shape in [CoatOfArms.Shape.HIDE, CoatOfArms.Shape.STANDARD]:
		arms.shape = shape
		runner._check(arms._outline(arms.size).size() >= 3, "контур вида %d построен" % shape)
	arms.free()


## Значок поселения растёт с численностью: стоянка → деревня → село → город.
func test_map_marks_tiers() -> void:
	runner._check(MapMarks.settlement_tier(10) == 0, "10 человек — стоянка")
	runner._check(MapMarks.settlement_tier(MapMarks.SETTLEMENT_TIERS[0]) == 1, "порог деревни")
	runner._check(MapMarks.settlement_tier(MapMarks.SETTLEMENT_TIERS[2] + 1) == 3, "больше порога города — город")
	var last := 0
	for n in range(0, 2000, 50):
		var t := MapMarks.settlement_tier(n)
		runner._check(t >= last, "размер значка не уменьшается с ростом (%d)" % n)
		last = t


## Полоса долей дополняет остаток до 100% строкой «прочие».
func test_share_bar_rest() -> void:
	var bar := ShareBar.new()
	bar.set_shares([["а", 0.5, Color.RED], ["б", 0.3, Color.BLUE]])
	runner._check(bar.shares.size() == 3, "добавлены «прочие»")
	var total := 0.0
	for s in bar.shares:
		total += float(s[1])
	runner._check(absf(total - 1.0) < 0.001, "доли в сумме 100%")
	bar.free()


## Интерфейс карты мира (#62): кнопки времени управляют TimeControl так же, как клавиши,
## а после клавиш кнопки показывают текущее состояние; «Политика» видна, но неактивна.
func test_world_hud_time_buttons() -> void:
	var time = TimeControl.new()
	var hud = WorldHud.new(time)
	runner._check(hud.theme == load(THEME_PATH), "у интерфейса карты мира тема наблюдателя")
	runner._check(hud.time_buttons.size() == 4, "кнопки: пауза, 1×, 2×, 5×")
	runner._check(hud.time_buttons[1].button_pressed, "в начале нажата 1×")
	hud.time_buttons[3].pressed.emit()
	runner._check(time.speed() == 5 and not time.paused, "кнопка 5× ставит скорость 5 (%d)" % time.speed())
	hud.time_buttons[0].pressed.emit()
	runner._check(time.paused, "кнопка паузы ставит паузу")
	hud.time_buttons[2].pressed.emit()
	runner._check(time.speed() == 2 and not time.paused, "кнопка 2× снимает паузу и ставит 2")
	# Клавиши (Пробел, 1/2/3) меняют TimeControl напрямую — кнопки догоняют.
	time.toggle_pause()
	hud.refresh_time()
	runner._check(
		hud.time_buttons[0].button_pressed and not hud.time_buttons[2].button_pressed, "после Пробела нажата пауза"
	)
	runner._check(hud.speed_label.text == WorldHud.PAUSE_TEXT, "под датой написано «пауза»")
	time.toggle_pause()
	time.set_speed_index(0)
	hud.refresh_time()
	runner._check(hud.time_buttons[1].button_pressed, "после клавиши 1 нажата 1×")
	runner._check(hud.nature_button.button_pressed, "режим «Природа» включён")
	runner._check(hud.politics_button.visible and not hud.politics_button.disabled, "«Политика» видна и работает (H1)")
	runner._check(hud.politics_button.tooltip_text.contains("государств"), "подсказка про государства")
	var modes: Array = []
	hud.map_mode_changed.connect(func(v): modes.append(v))
	hud.politics_button.pressed.emit()
	hud.nature_button.pressed.emit()
	runner._check(modes == [true, false], "кнопки режима сообщают «политика», затем «природа»: %s" % [modes])
	hud.set_political(true)
	runner._check(
		hud.politics_button.button_pressed and not hud.nature_button.button_pressed, "клавиша M — кнопки догоняют"
	)
	# 3D-карта (#217): своя подсказка клавиш (поворот, V), при возврате к 2D — прежняя
	hud.set_view_3d(true)
	runner._check(
		hud.controls_label.text.contains("Q/R") and hud.controls_label.text.contains("V — 2D"),
		"в 3D подсказка клавиш — поворот и V"
	)
	hud.set_view_3d(false)
	runner._check(hud.controls_label.text == WorldHud.CONTROLS_TEXT, "в 2D — подсказка 2D-карты")
	hud.set_date("1 января, год 1")
	runner._check(hud.date_label.text == "1 января, год 1", "дата в панели времени")
	hud.free()


## #139: выбранная вблизи община встаёт в середину свободной части экрана правее карточки.
func test_card_frames_selection() -> void:
	var screen := Vector2(1280, 720)
	var card := Rect2(Vector2(12, 80), Vector2(440, 620))
	var target := Vector2(3000, 1500)
	for z in [4.0, 8.0]:
		var cam := WorldView.framed_camera_pos(target, card, screen, z)
		var free_center := Vector2(card.end.x + (screen.x - card.end.x) * 0.5, screen.y * 0.5)
		var at := CameraController.screen_to_world_at(free_center, cam, z, screen)
		runner._check(at.distance_to(target) < 0.01, "масштаб %.0f: община в середине свободной части экрана" % z)
	var none := WorldView.framed_camera_pos(target, Rect2(), screen, 8.0)
	runner._check(none == target, "без карточки камера смотрит прямо на общину")

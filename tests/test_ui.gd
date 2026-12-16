extends RefCounted
## Тесты стиля интерфейса (задача #33): тема, шрифты, иконки, гербы, полоса долей. Только отображение, без окна.
## Подключены в run_tests.gd (test_ui).

const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")
const CoatOfArms = preload("res://scripts/view/ui/coat_of_arms.gd")
const ShareBar = preload("res://scripts/view/ui/share_bar.gd")
const UiLab = preload("res://scripts/view/ui_lab.gd")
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
	test_share_bar_rest()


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

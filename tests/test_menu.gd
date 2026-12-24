extends RefCounted
## Тесты главного меню и создания мира (#187): seed из поля, строка «поделиться», параметры мира, кнопки меню.
## Только интерфейс, без окна. Подключены в run_tests.gd (test_menu).

const Setup = preload("res://scripts/view/ui/new_world_setup.gd")
const MainMenu = preload("res://scripts/view/ui/main_menu.gd")
const WorldParams = preload("res://scripts/sim/world_params.gd")

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_parse_seed()
	test_params()
	test_share_round_trip()
	test_menu_emits_params()


## Число — как есть, слово — одно и то же для одного слова, пусто — «случайный».
func test_parse_seed() -> void:
	runner._check(Setup.parse_seed("123") == 123, "seed «123» — 123")
	runner._check(Setup.parse_seed("  42 ") == 42, "пробелы вокруг seed не мешают")
	runner._check(Setup.parse_seed("") == -1, "пустое поле — случайный seed")
	runner._check(Setup.parse_seed("   ") == -1, "поле из пробелов — случайный seed")
	var word := Setup.parse_seed("Атлантида")
	runner._check(word >= 0 and word <= Setup.MAX_SEED, "слово — seed в пределах (%d)" % word)
	runner._check(word == Setup.parse_seed("атлантида"), "слово без учёта регистра — тот же seed")
	runner._check(word != Setup.parse_seed("Гиперборея"), "разные слова — разные seed")
	var big := Setup.parse_seed("99999999999")
	runner._check(big >= 0 and big <= Setup.MAX_SEED, "слишком большое число приводится в пределы")
	runner._check(Setup.parse_seed("-5") >= 0, "отрицательное число — не отрицательный seed")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 20:
		var r := Setup.random_seed(rng)
		runner._check(r >= 0 and r <= Setup.MAX_SEED, "случайный seed в пределах")


## Размеры и континенты из меню — допустимые параметры мира; «Обычный» совпадает с миром без меню.
func test_params() -> void:
	var p := Setup.params(7, 3, Setup.DEFAULT_SIZE)
	runner._check(p["seed"] == 7 and p["continents"] == 3, "seed и континенты в параметрах")
	runner._check(
		p["width"] == WorldParams.DEFAULT_WIDTH and p["height"] == WorldParams.DEFAULT_HEIGHT, "обычный размер"
	)
	runner._check(Setup.params(1, 99, 99)["continents"] == Setup.CONTINENTS_MAX, "континентов не больше предела")
	runner._check(Setup.params(1, 1, 99)["width"] == Setup.SIZES[-1][1], "номер размера за пределом — последний")
	for s in Setup.SIZES:
		var wp = WorldParams.from_dict({"width": s[1], "height": s[2]})
		runner._check(wp.width == s[1] and wp.height == s[2], "размер %s допустим для мира" % s[0])
		runner._check(s[1] == s[2] * 2, "размер %s: ширина вдвое больше высоты (вся планета)" % s[0])
	runner._check(Setup.CONTINENTS_MAX <= WorldParams.MAX_CONTINENTS, "предел континентов меню — в пределах мира")


## Строка «поделиться» разбирается обратно в те же seed, континенты и размер.
func test_share_round_trip() -> void:
	for size_index in Setup.SIZES.size():
		var p := Setup.params(424242, 4, size_index)
		var text := Setup.share_text(p)
		runner._check(text.contains("424242"), "в строке «поделиться» есть seed: %s" % text)
		var back := Setup.parse_share(text)
		runner._check(back.get("seed") == 424242, "seed из строки «поделиться»")
		runner._check(back.get("continents") == 4, "континенты из строки «поделиться»")
		runner._check(back.get("size") == size_index, "размер из строки «поделиться»: %s" % text)
	runner._check(Setup.parse_share("12345").is_empty(), "просто число — не строка «поделиться»")
	runner._check(Setup.parse_share("Атлантида").is_empty(), "слово — не строка «поделиться»")


## Меню: «Создать мир» отдаёт параметры полей; вставленная строка друга раскладывается по полям.
func test_menu_emits_params() -> void:
	var menu := MainMenu.new()
	runner._check(menu.main_page.visible and not menu.new_page.visible, "меню открывается на главной странице")
	menu.show_page("new")
	runner._check(menu.new_page.visible and not menu.main_page.visible, "«Новый мир» открывает страницу создания")
	runner._check(Setup.parse_seed(menu.seed_edit.text) >= 0, "в поле seed сразу случайный seed")
	menu.seed_edit.text = "777"
	menu.continents_option.selected = menu.continents_option.get_item_index(2)
	menu.size_option.selected = 0
	var got := []
	menu.new_world.connect(func(p: Dictionary) -> void: got.append(p))
	menu.create_button.pressed.emit()
	runner._check(got.size() == 1, "«Создать мир» посылает сигнал new_world")
	if got.size() == 1:
		runner._check(got[0] == Setup.params(777, 2, 0), "параметры мира из полей: %s" % str(got[0]))
	# Строка от друга, вставленная в поле seed.
	menu.seed_edit.text = Setup.share_text(Setup.params(31337, 5, 2))
	menu.seed_edit.text_changed.emit(menu.seed_edit.text)
	runner._check(menu.seed_edit.text == "31337", "из строки «поделиться» в поле остаётся seed")
	runner._check(menu.continents_option.get_selected_id() == 5, "из строки «поделиться» — континенты")
	runner._check(menu.size_option.selected == 2, "из строки «поделиться» — размер")
	menu.seed_edit.text = ""
	var p := menu.current_params()
	runner._check(int(p["seed"]) >= 0 and menu.seed_edit.text == str(p["seed"]), "пустое поле — случайный seed в поле")
	runner._check(not menu.load_button.disabled, "«Загрузить» включена (#188)")
	runner._check(not menu.settings_button.disabled, "«Настройки» включена (#189)")
	menu.load_button.pressed.emit()
	runner._check(menu.load_page.visible and not menu.main_page.visible, "«Загрузить» открывает список сохранений")
	menu.save_list.close_button.pressed.emit()
	runner._check(menu.main_page.visible, "«Назад» из списка — в главное меню")
	menu.free()

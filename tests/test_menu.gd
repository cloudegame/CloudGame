extends RefCounted
## Тесты главного меню и создания мира (#187): seed из поля, строка «поделиться», параметры мира, кнопки меню.
## Только интерфейс, без окна. Подключены в run_tests.gd (test_menu).

const Setup = preload("res://scripts/view/ui/new_world_setup.gd")
const MainMenu = preload("res://scripts/view/ui/main_menu.gd")
const WorldParams = preload("res://scripts/sim/world_params.gd")
const GameWorld = preload("res://scripts/sim/game_world.gd")
const Director = preload("res://scripts/view/menu_film_director.gd")
const MenuFilm = preload("res://scripts/view/menu_film.gd")

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_parse_seed()
	test_params()
	test_share_round_trip()
	test_menu_emits_params()
	test_film_director()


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
	menu.new_button.pressed.emit()
	runner._check(menu.new_page.visible and menu.page == "new", "«Новый мир» открывает лист создания")
	runner._check(menu.new_button.selected, "открытая страница отмечена в меню")
	runner._check(Setup.parse_seed(menu.seed_edit.text) >= 0, "в поле seed сразу случайный seed")
	menu.seed_edit.text = "777"
	menu.continents_toggles.select_value(2)
	menu.size_toggles.items[0].pressed.emit()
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
	runner._check(menu.continents_toggles.value() == 5, "из строки «поделиться» — континенты")
	runner._check(menu.size_toggles.selected == 2, "из строки «поделиться» — размер")
	runner._check(menu.size_toggles.items[2].selected, "выбранный размер отмечен линией")
	menu.seed_edit.text = ""
	var p := menu.current_params()
	runner._check(int(p["seed"]) >= 0 and menu.seed_edit.text == str(p["seed"]), "пустое поле — случайный seed в поле")
	runner._check(not menu.load_button.disabled, "«Загрузить» включена (#188)")
	runner._check(not menu.settings_button.disabled, "«Настройки» включена (#189)")
	menu.load_button.pressed.emit()
	runner._check(menu.load_page.visible and not menu.new_page.visible, "«Загрузить» открывает список сохранений")
	menu.save_list.close_button.pressed.emit()
	runner._check(menu.page == "main" and not menu.load_page.visible, "«Назад» из списка — в главное меню")
	menu.free()


## Фильм меню (#226): режиссёр выбирает кадр по живому миру — сначала свежее событие, потом то, что есть;
## подряд одно и то же не показывает; подпись — название места и народ.
func test_film_director() -> void:
	runner._check(MainMenu.years_text(1) == "1 год" and MainMenu.years_text(200) == "200 лет", "годы истории")
	var w = GameWorld.new(Setup.params(MenuFilm.SEEDS[0], Setup.DEFAULT_CONTINENTS, MenuFilm.SIZE_INDEX))
	var d := Director.new()
	d.scan(w)
	var first := d.next_shot(w)
	runner._check(not first.is_empty(), "в новом мире есть что показать (стоянка или природа)")
	if first.is_empty():
		return
	runner._check(first["kind"] in ["camp", "nature"], "в начале — стоянка или природа: %s" % first["kind"])
	runner._check(String(first["title"]) != "", "у кадра есть подпись места")
	runner._check(w.map.in_bounds(first["cell"].x, first["cell"].y), "место кадра — в пределах мира")
	w.step_days(360 * 200)
	runner._check(d.scan(w), "за 200 лет в летописи есть важные события")
	var ev := d.next_shot(w)
	runner._check(ev.get("kind") == "event" and String(ev.get("event", "")).begins_with("год "), "сначала — событие")
	var keys := [ev["key"]]
	for i in 3:
		var s := d.next_shot(w)
		runner._check(not s.is_empty() and not keys.has(s["key"]), "кадры не повторяются подряд: %s" % s.get("key"))
		keys.append(s.get("key"))
	runner._check(w.people.alive_settlements().size() > 0, "в мире фильма за 200 лет появились поселения")

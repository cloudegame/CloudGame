extends RefCounted
## Тесты генератора названий (scripts/sim/names). Подключены в run_tests.gd (test_names).
## Каждый тест получает runner и сообщает результаты через runner._check().

const Language = preload("res://scripts/sim/names/language.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const NameRules = preload("res://scripts/sim/names/name_rules.gd")

const BIG_COUNT := 10000
const CYRILLIC := "абвгдежзийклмнопрстуфхцчшщъыьэюяё"

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_unique_10000()
	test_deterministic()
	test_rules()
	test_languages_differ()


func _make(seed_value: int):
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return NameGenerator.new(Language.generate_slavic(rng), rng)


## 10 000 названий всех видов: без пустых, без повторов и без отличий в одну букву;
## каждое читаемо, нужной длины, только кириллица, с заглавной буквы.
func test_unique_10000() -> void:
	var gen = _make(42)
	var names: Array = []
	var started := Time.get_ticks_msec()
	for i in BIG_COUNT:
		names.append(gen.generate(Language.KINDS[i % Language.KINDS.size()]))
	print("  10 000 названий за %d мс" % (Time.get_ticks_msec() - started))

	var empty := 0
	var bad_letters := 0
	var bad_length := 0
	var unreadable := 0
	var forbidden := 0
	var not_capital := 0
	for n in names:
		if n.is_empty():
			empty += 1
			continue
		var w: String = n.to_lower()
		for c in w:
			if not CYRILLIC.contains(c):
				bad_letters += 1
				break
		if w.length() < NameRules.MIN_LENGTH or w.length() > NameRules.MAX_LENGTH:
			bad_length += 1
		if not NameRules.is_readable(w):
			unreadable += 1
		for bad in NameRules.FORBIDDEN_PAIRS + NameRules.FORBIDDEN_SUBSTRINGS:
			if w.contains(bad):
				forbidden += 1
				break
		if n[0] != n[0].to_upper():
			not_capital += 1
	runner._check(empty == 0, "пустых названий: %d" % empty)
	runner._check(bad_letters == 0, "названий не на кириллице: %d" % bad_letters)
	runner._check(bad_length == 0, "названий вне пределов длины: %d" % bad_length)
	runner._check(unreadable == 0, "нечитаемых названий: %d" % unreadable)
	runner._check(forbidden == 0, "названий с запрещёнными сочетаниями: %d" % forbidden)
	runner._check(not_capital == 0, "названий не с заглавной: %d" % not_capital)

	# Повторы и «отличие в одну букву» — проверка независимо от реестра генератора:
	# два слова на расстоянии правки 1 дают общую строку при удалении одной буквы
	# (или одно слово — это другое без одной буквы).
	var seen := {}
	var dups := 0
	for n in names:
		var w: String = n.to_lower()
		if seen.has(w):
			dups += 1
		seen[w] = true
	runner._check(dups == 0, "повторов среди %d названий: %d" % [BIG_COUNT, dups])
	var owner := {}  # удалённая форма → индекс слова
	var similar := 0
	for i in names.size():
		var w: String = names[i].to_lower()
		var keys := {w: true}
		for k in w.length():
			keys[w.substr(0, k) + w.substr(k + 1)] = true
		for key in keys:
			if owner.has(key) and owner[key] != i:
				similar += 1
				if similar <= 3:
					print("  похожие: %s ~ %s" % [names[owner[key]], names[i]])
				break
		for key in keys:
			owner[key] = i
	runner._check(similar == 0, "названий, похожих на другое в одну букву: %d" % similar)


## Одинаковый seed — одинаковые названия; другой seed — другие.
func test_deterministic() -> void:
	var a = _make(7)
	var b = _make(7)
	var c = _make(8)
	var same := true
	var differs := false
	for i in 500:
		var kind: String = Language.KINDS[i % Language.KINDS.size()]
		var na: String = a.generate(kind)
		if na != b.generate(kind):
			same = false
		if na != c.generate(kind):
			differs = true
	runner._check(same, "один seed должен давать одинаковые названия")
	runner._check(differs, "разные seed должны давать разные названия")


## Правила читаемости, орфографии и похожести на отдельных примерах.
func test_rules() -> void:
	runner._check(NameRules.is_readable("ларск"), "«Ларск» читаемо")
	runner._check(NameRules.is_readable("здела"), "«Здела» читаемо")
	runner._check(not NameRules.is_readable("рское"), "три согласные в начале — нечитаемо")
	runner._check(not NameRules.is_readable("ладвсткa"), "четыре согласные подряд и латиница — нечитаемо")
	runner._check(not NameRules.is_readable("лололир"), "повтор слога — нечитаемо")
	runner._check(not NameRules.is_readable("ьлад"), "начало с мягкого знака — нечитаемо")
	runner._check(not NameRules.is_readable("ла"), "слишком короткое")
	runner._check(not NameRules.is_readable("ладомирославичи"), "слишком длинное")
	for bad in [
		"пукино", "сисава", "гихрена", "белохер", "педибор", "староблево", "писава", "трупина", "сопличье", "задавонье"
	]:
		runner._check(
			NameRules.readability_problem(bad) == "нежелательное слово", "«%s» отсеивается как нежелательное" % bad
		)
	runner._check(NameRules.is_readable("белогов"), "«Белогов» не отсеивается")
	runner._check(NameRules.is_readable("хублай"), "«Хублай» не отсеивается")
	runner._check(NameRules.fix_spelling("жыла") == "жила", "жи-ши пишем с и")
	runner._check(NameRules.fix_spelling("чяща") == "чаща", "ча-ща пишем с а")
	runner._check(NameRules.fix_spelling("кюв") == "кув", "после к нет ю")

	var gen = _make(1)
	gen.reserve("Ладва")
	runner._check(gen.is_too_similar("ладва"), "повтор (без учёта регистра)")
	runner._check(gen.is_too_similar("Ладна"), "замена одной буквы — похоже")
	runner._check(gen.is_too_similar("Ладв"), "удаление одной буквы — похоже")
	runner._check(gen.is_too_similar("Ладвая"), "вставка одной буквы — похоже")
	runner._check(not gen.is_too_similar("Ладвины"), "отличие в три буквы — не похоже")
	runner._check(not gen.is_too_similar("Мирград"), "совсем другое — не похоже")
	runner._check(Language.title(Language.RIVER, "Ладва") == "река Ладва", "подпись реки")
	runner._check(Language.title(Language.SETTLEMENT, "Ларск") == "Ларск", "поселение без приписки")


## Языки разных культур (разных seed) звучат по-разному: отличаются звуки или окончания.
func test_languages_differ() -> void:
	var r1 := RandomNumberGenerator.new()
	r1.seed = 1
	var r2 := RandomNumberGenerator.new()
	r2.seed = 2
	var l1 = Language.generate_slavic(r1)
	var l2 = Language.generate_slavic(r2)
	runner._check(l1.onsets != l2.onsets or l1.endings != l2.endings, "языки разных seed отличаются")
	for kind in Language.KINDS:
		runner._check(l1.endings[kind].size() >= Language.MIN_ENDINGS, "у вида %s хватает окончаний" % kind)

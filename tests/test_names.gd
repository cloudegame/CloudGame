extends RefCounted
## Тесты генератора названий (scripts/sim/names). Подключены в run_tests.gd (test_names).
## Каждый тест получает runner и сообщает результаты через runner._check().

const Language = preload("res://scripts/sim/names/language.gd")
const NameGenerator = preload("res://scripts/sim/names/name_generator.gd")
const NameRules = preload("res://scripts/sim/names/name_rules.gd")
const Families = preload("res://scripts/sim/names/families.gd")

const BIG_COUNT := 10000
## Сколько названий проверять в каждой семье.
const FAMILY_COUNT := 1500
## Минимум языковых семей (#37).
const MIN_FAMILIES := 8
## Пачка названий для угадывания семьи по звучанию и доля пачек, которые должны угадываться.
const GUESS_BATCH := 10
const GUESS_BATCHES := 6
const GUESS_MIN_SHARE := 0.9
const CYRILLIC := "абвгдежзийклмнопрстуфхцчшщъыьэюяё"

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_unique_10000()
	test_deterministic()
	test_rules()
	test_languages_differ()
	test_families_data()
	test_families_names()
	test_families_deterministic()
	test_families_sound_different()
	test_peoples_of_one_family()
	test_euphony()
	test_language_evolution()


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


## Семей не меньше MIN_FAMILIES; у каждой есть звуки и окончания всех видов, только кириллица.
func test_families_data() -> void:
	runner._check(
		Families.IDS.size() >= MIN_FAMILIES, "языковых семей %d (нужно ≥ %d)" % [Families.IDS.size(), MIN_FAMILIES]
	)
	runner._check(Families.IDS.size() == Families.SCRIPTS.size(), "порядок семей совпадает с реестром")
	for family in Families.IDS:
		var d: Dictionary = Families.data(family)
		runner._check(d.get("title", "") != "", "у семьи %s есть название" % family)
		var ph: String = d.get("phrase", "")
		runner._check(
			ph.contains(d.get("title", "?")) and ph.contains("семья"),
			"у семьи %s есть словосочетание со словом «семья»: %s" % [family, ph]
		)
		# Название-существительное («банту») идёт после слова: «семья банту», не «банту семья»
		if not d.get("title", "").ends_with("ая"):
			runner._check(ph.begins_with("семья "), "семья %s: «%s» — слово «семья» впереди" % [family, ph])
		runner._check(d["onsets"].size() >= Language.MIN_ONSETS, "у семьи %s хватает согласных" % family)
		runner._check(d["vowels"].size() >= 4, "у семьи %s хватает гласных" % family)
		var letters: Array = d["onsets"].keys() + d["clusters"] + d["vowels"].keys() + d["codas"]
		for kind in Language.KINDS:
			var list: Array = d["endings"].get(kind, [])
			runner._check(list.size() >= 2, "у семьи %s есть окончания вида %s" % [family, kind])
			letters += list
		var bad := 0
		for item in letters:
			for c in item:
				if not CYRILLIC.contains(c):
					bad += 1
		runner._check(bad == 0, "данные семьи %s только на кириллице" % family)


## Для каждой семьи: FAMILY_COUNT названий всех видов без пустых и повторов, только кириллица,
## каждое проходит проверки языка; личные имена не короче MIN_PERSON_LENGTH и не длиннее по слогам.
func test_families_names() -> void:
	var started := Time.get_ticks_msec()
	for family in Families.IDS:
		var rng := RandomNumberGenerator.new()
		rng.seed = 100
		var gen = NameGenerator.new(Language.generate(family, rng), rng)
		var seen := {}
		var empty := 0
		var dups := 0
		var bad_letters := 0
		var problems := 0
		var short_names := 0
		var example := ""
		for i in FAMILY_COUNT:
			var kind: String = Language.KINDS[i % Language.KINDS.size()]
			var n: String = gen.generate(kind)
			if n.is_empty():
				empty += 1
				continue
			var w := n.to_lower()
			if seen.has(w):
				dups += 1
			seen[w] = true
			for c in w:
				if not CYRILLIC.contains(c):
					bad_letters += 1
					break
			var p: String = gen.problem(w, kind)
			if p != "":
				problems += 1
				example = "%s (%s)" % [n, p]
			if Language.PERSON_KINDS.has(kind) and w.length() < NameGenerator.MIN_PERSON_LENGTH:
				short_names += 1
		runner._check(empty == 0, "%s: пустых названий %d" % [family, empty])
		runner._check(dups == 0, "%s: повторов %d" % [family, dups])
		runner._check(bad_letters == 0, "%s: названий не на кириллице %d" % [family, bad_letters])
		runner._check(problems == 0, "%s: названий с нарушением правил %d, например %s" % [family, problems, example])
		runner._check(short_names == 0, "%s: коротких имён %d" % [family, short_names])
	print("  %d семей × %d названий за %d мс" % [Families.IDS.size(), FAMILY_COUNT, Time.get_ticks_msec() - started])


## Один seed — один и тот же язык и одни и те же названия в каждой семье.
func test_families_deterministic() -> void:
	for family in Families.IDS:
		var a := _family_names(family, 11, Language.SETTLEMENT, 30)
		var b := _family_names(family, 11, Language.SETTLEMENT, 30)
		runner._check(a == b, "%s: один seed — одинаковые названия" % family)


## Семьи звучат узнаваемо по-разному: по пачке из GUESS_BATCH названий семья угадывается
## сравнением частот пар букв с «портретом» каждой семьи (портрет — по другим seed).
func test_families_sound_different() -> void:
	var portraits := {}
	for family in Families.IDS:
		var names: Array = []
		for s in 3:
			for kind in [Language.MALE, Language.FEMALE, Language.SETTLEMENT, Language.RIVER, Language.STATE]:
				names += _family_names(family, 1000 + s, kind, 40)
		portraits[family] = _bigram_profile(names)
	var right := 0
	var total := 0
	var misses: Array = []
	for family in Families.IDS:
		for b in GUESS_BATCHES:
			var kind: String = [Language.MALE, Language.FEMALE, Language.SETTLEMENT, Language.RIVER, Language.STATE][
				b % 5
			]
			var batch := _bigram_profile(_family_names(family, 2000 + b, kind, GUESS_BATCH))
			var best := ""
			var best_score := -1.0
			for other in Families.IDS:
				var score := _similarity(batch, portraits[other])
				if score > best_score:
					best_score = score
					best = other
			total += 1
			if best == family:
				right += 1
			else:
				misses.append("%s→%s" % [family, best])
	var share := float(right) / total
	print("  семья угадана по %d названиям: %d из %d %s" % [GUESS_BATCH, right, total, misses])
	runner._check(
		share >= GUESS_MIN_SHARE, "семьи различимы по звучанию: %.2f (нужно ≥ %.2f)" % [share, GUESS_MIN_SHARE]
	)


## Языки разных народов одной семьи отличаются, но друг на друга похожи больше, чем на другие семьи.
func test_peoples_of_one_family() -> void:
	var kinds := [Language.MALE, Language.SETTLEMENT, Language.RIVER]
	for family in ["slavic", "turkic", "japanese"]:
		var r1 := RandomNumberGenerator.new()
		r1.seed = 21
		var r2 := RandomNumberGenerator.new()
		r2.seed = 22
		var l1 = Language.generate(family, r1)
		var l2 = Language.generate(family, r2)
		runner._check(l1.onsets != l2.onsets or l1.endings != l2.endings, "%s: народы одной семьи различаются" % family)
		var p1: Array = []
		var p2: Array = []
		for kind in kinds:
			p1 += _family_names(family, 21, kind, 60)
			p2 += _family_names(family, 22, kind, 60)
		var same := _similarity(_bigram_profile(p1), _bigram_profile(p2))
		for other in Families.IDS:
			if other == family:
				continue
			var po: Array = []
			for kind in kinds:
				po += _family_names(other, 22, kind, 60)
			var cross := _similarity(_bigram_profile(p1), _bigram_profile(po))
			runner._check(same > cross, "%s ближе к своей семье, чем к %s (%.2f > %.2f)" % [family, other, same, cross])


## Благозвучие: примеры из #8 и слишком короткие имена не проходят.
func test_euphony() -> void:
	for bad in ["хрярируш", "бябалуга", "белоляжуга", "яйное", "квапальаль"]:
		runner._check(not NameRules.is_readable(bad), "«%s» отсеивается" % bad)
	var gen = _make(3)
	runner._check(gen.problem("ланютогост", Language.MALE) != "", "имя в 4 слога отсеивается")
	runner._check(gen.problem("нан", Language.MALE) != "", "«Нан» — слишком короткое имя")
	runner._check(gen.problem("лец", Language.MALE) != "", "«Лец» — слишком короткое имя")
	runner._check(gen.problem("ладомир", Language.MALE) == "", "«Ладомир» проходит")
	runner._check(gen.problem("ладога", Language.RIVER) == "", "«Ладога» проходит")
	runner._check(NameRules.syllable_count("хуаньлин") == 2, "сочетание гласных — один слог")
	# Разрешения и запреты языка
	runner._check(not NameRules.is_readable("каарина"), "«аа» в общем случае запрещено")
	runner._check(NameRules.is_readable("каарина", ["аа"]), "«аа» можно, если язык разрешает")
	runner._check(not NameRules.is_readable("тусима", [], ["ту"]), "запрет языка работает")


## Заготовка развития языка: дочерний язык, сдвиги звуков, заимствования; всё детерминировано.
func test_language_evolution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var parent = Language.generate("slavic", rng)
	parent.id = "предки"
	var child = parent.derive(rng, "потомки")
	runner._check(child.parent_id == "предки" and child.generation == 1, "у дочернего языка есть предок и поколение")
	runner._check(child.family == parent.family, "дочерний язык той же семьи")
	runner._check(child.sound_changes.size() == 1, "у дочернего языка есть сдвиг звука")
	runner._check(parent.sound_changes.is_empty(), "предок не меняется при делении")
	var shared := 0
	var total := 0
	for kind in Language.KINDS:
		for e in child.endings[kind]:
			total += 1
			if parent.endings[kind].has(e):
				shared += 1
	runner._check(
		shared < total and shared >= total * 0.7,
		"дочерний язык родственный: общих окончаний %d из %d" % [shared, total]
	)
	# Сдвиг звука меняет слова
	var lang = Language.generate("slavic", rng)
	lang.sound_changes.append(["ки", "чи"])
	runner._check(lang.apply_sound_rules("кира") == "чира", "сдвиг «ки → чи» применяется")
	var shifts: int = Families.data("slavic")["shifts"].size()
	var applied := 0
	while lang.evolve(rng):
		applied += 1
	runner._check(lang.sound_changes.size() == shifts, "язык проходит все сдвиги семьи по одному разу")
	# Заимствования
	var donor = Language.generate("turkic", rng)
	donor.id = "соседи"
	var before := _endings_total(lang)
	var got: int = lang.borrow_from(donor, rng, 5)
	runner._check(got == 5 and lang.loans.size() == 5, "заимствовано 5 окончаний")
	var after := _endings_total(lang)
	runner._check(after == before + 5, "окончаний после заимствования на 5 больше (%d → %d)" % [before, after])
	var loans_in_endings := 0
	for loan in lang.loans:
		if lang.endings[loan[1]].has(loan[2]):
			loans_in_endings += 1
	runner._check(loans_in_endings == 5, "заимствованные окончания есть среди окончаний своего вида")
	runner._check(lang.loans[0][0] == "соседи", "заимствование помнит донора")
	# Детерминированность деления
	var ra := RandomNumberGenerator.new()
	ra.seed = 9
	var rb := RandomNumberGenerator.new()
	rb.seed = 9
	var ca = Language.generate("germanic", ra).derive(ra, "a")
	var cb = Language.generate("germanic", rb).derive(rb, "a")
	runner._check(ca.endings == cb.endings and ca.sound_changes == cb.sound_changes, "деление языка детерминировано")


func _family_names(family: String, seed_value: int, kind: String, count: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var gen = NameGenerator.new(Language.generate(family, rng), rng)
	var out: Array = []
	for i in count:
		out.append(gen.generate(kind).to_lower())
	return out


## Частоты пар букв (с границами слова «^», «$»), нормированные к длине вектора 1.
func _bigram_profile(names: Array) -> Dictionary:
	var counts := {}
	for n in names:
		var w: String = "^" + n + "$"
		for i in w.length() - 1:
			var key := w.substr(i, 2)
			counts[key] = counts.get(key, 0.0) + 1.0
	var norm := 0.0
	for k in counts:
		norm += counts[k] * counts[k]
	norm = sqrt(norm)
	for k in counts:
		counts[k] /= norm
	return counts


## Косинусная близость двух профилей (1 — одинаковые, 0 — ничего общего).
func _similarity(a: Dictionary, b: Dictionary) -> float:
	var s := 0.0
	for k in a:
		if b.has(k):
			s += a[k] * b[k]
	return s


## Сколько окончаний у языка по всем видам названий.
func _endings_total(lang) -> int:
	var n := 0
	for kind in Language.KINDS:
		n += lang.endings[kind].size()
	return n

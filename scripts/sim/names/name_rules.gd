extends RefCounted
## Правила русской орфографии и читаемости для генератора названий.
## Только статические функции, без узлов Godot.

const VOWELS := "аеёиоуыэюя"
const CONSONANTS := "бвгджзйклмнпрстфхцчшщ"
const SIGNS := "ьъ"

## Длина названия (в буквах, без пробелов).
const MIN_LENGTH := 3
const MAX_LENGTH := 12
## Сколько согласных подряд допустимо (как в «Курск»).
const MAX_CONSONANT_RUN := 3
## Сколько гласных подряд допустимо.
const MAX_VOWEL_RUN := 2
## Сколько согласных подряд допустимо в начале слова («Здела», но не «Рское»).
const MAX_START_CONSONANTS := 2

## Неудобные или некрасивые сочетания букв: такие названия не выдаются.
const FORBIDDEN_PAIRS := [
	"аа",
	"ее",
	"ии",
	"оо",
	"уу",
	"ыы",
	"яя",
	"юю",
	"эе",
	"йй",
	"ьь",
	"ъъ",
	"ьй",
	"йь",
	"ьъ",
	"ъь",
	"жш",
	"шж",
	"чш",
	"шч",
	"щш",
	"шщ",
	"цч",
	"чц",
	"жщ",
	"щж",
	"чщ",
	"щч",
	"зс",
	"сз",
	"бп",
	"пб",
	"дт",
	"тд",
	"гк",
	"кг",
	"вф",
	"фв",
	"жз",
	"зж",
	"хк",
	"кх",
	"гх",
	"хг",
	"цс",
	"сц",
	"тц",
	"дц",
	"чж",
	"жч",
	"зщ",
	"щз",
	"сщ",
	"щс",
	"тщ",
	"дщ",
	"бб",
	"вв",
	"гг",
	"дд",
	"жж",
	"зз",
	"кк",
	"лл",
	"мм",
	"пп",
	"рр",
	"сс",
	"тт",
	"хх",
	"цц",
	"чч",
	"шш",
	"щщ",
	"йа",
	"йо",
	"йу",
	"йэ",
	"йы",
	"йе",
	"йи",
	"йю",
	"йя",
	"ыа",
	"ыо",
	"ыу",
	"ыэ",
	"ыы",
	"ыя",
	"ыю",
	"ыи",
	"ые",
	"уы",
	"аы",
	"оы",
	"еы",
	"иы",
	"яы",
	"юы",
	# мягкий знак перед гласной, кроме «я», «е», «ю», «и» («Квапальаль»)
	"ьа",
	"ьо",
	"ьу",
	"ьэ",
	"ьы",
]
## Подстроки, дающие грубые или нелепые слова.
const FORBIDDEN_SUBSTRINGS := [
	"хуй",
	"хуе",
	"хуя",
	"хуи",
	"пизд",
	"бля",
	"еба",
	"ебл",
	"ебу",
	"ебн",
	"жоп",
	"срак",
	"сран",
	"сра",
	"говн",
	"дерьм",
	"муд",
	"пидо",
	"пидр",
	"залуп",
	"сук",
	"сучк",
	"гнид",
	"дрист",
	"манд",
	"пердун",
	"перд",
	"еб",
	"трах",
	"шлюх",
	"блуд",
	"писю",
	"кака",
	"како",
	"дура",
	"дебил",
	"урод",
	# смешные и грубые корни, найденные тестировщиком (#41)
	"пук",
	"сис",
	"хрен",
	"хер",
	"педи",
	"блев",
	"писа",
	"труп",
	"сопл",
	"вонь",
]
## Буквы, с которых название не начинается.
const BAD_FIRST := "ьъйы"
## Сколько раз одна согласная может встретиться в слове («Хрярируш» — три «р»).
const MAX_SAME_CONSONANT := 2
## Йотированные гласные, после которых не ставится «й» («Яйное»).
const IOTATED := "яюё"
## Йотированные гласные, которые не идут сразу после сочетания согласных в начале слова («Хрярируш»).
const IOTATED_AFTER_CLUSTER := "яюё"


static func is_vowel(c: String) -> bool:
	return VOWELS.contains(c)


static func is_consonant(c: String) -> bool:
	return CONSONANTS.contains(c)


## Исправить написание по правилам: жи-ши, ча-ща, чу-щу, «ы» после г/к/х и т.п.
static func fix_spelling(word: String) -> String:
	var out := ""
	for i in word.length():
		var c := word[i]
		var prev := out[out.length() - 1] if out.length() > 0 else ""
		if prev != "":
			if "жшчщгкх".contains(prev):
				if c == "ы":
					c = "и"
				elif c == "я":
					c = "а"
				elif c == "ю":
					c = "у"
			elif prev == "ц":
				if c == "я":
					c = "а"
				elif c == "ю":
					c = "у"
			if c == "ь" and not is_consonant(prev):
				continue  # мягкий знак только после согласной
			if c == "й" and not is_vowel(prev):
				c = "и"
		out += c
	return out


## Проверить, что название (в нижнем регистре, без пробелов) читается без запинки и благозвучно.
## allowed — пары, которые этот язык разрешает вопреки FORBIDDEN_PAIRS; extra_forbidden — запреты языка.
## Возвращает пустую строку, если всё хорошо, или описание проблемы.
static func readability_problem(word: String, allowed: Array = [], extra_forbidden: Array = []) -> String:
	var w := word.to_lower()
	if w.length() < MIN_LENGTH:
		return "слишком короткое"
	if w.length() > MAX_LENGTH:
		return "слишком длинное"
	if BAD_FIRST.contains(w[0]):
		return "плохая первая буква"
	var problem := _letters_problem(w)
	if problem == "":
		problem = _pattern_problem(w, allowed, extra_forbidden)
	if problem == "":
		problem = euphony_problem(w, allowed)
	return problem


## Проверка букв по порядку: чужие буквы, знаки, длинные цепочки согласных и гласных.
static func _letters_problem(w: String) -> String:
	var cons_run := 0
	var vow_run := 0
	var at_start := true  # пока не встретилась гласная
	for i in w.length():
		var c := w[i]
		if c == "й":
			vow_run = 0  # «й» стоит после гласной и не утяжеляет стык согласных
		elif is_consonant(c):
			cons_run += 1
			vow_run = 0
		elif is_vowel(c):
			vow_run += 1
			cons_run = 0
			at_start = false
		elif SIGNS.contains(c):
			if i == 0 or not is_consonant(w[i - 1]):
				return "знак не после согласной"
		else:
			return "чужая буква «%s»" % c
		if cons_run > MAX_CONSONANT_RUN or (at_start and cons_run > MAX_START_CONSONANTS):
			return "много согласных подряд"
		if vow_run > MAX_VOWEL_RUN:
			return "много гласных подряд"
	return ""


## Проверка сочетаний: повтор слога, запрещённые пары и нежелательные слова.
static func _pattern_problem(w: String, allowed: Array, extra_forbidden: Array) -> String:
	for i in range(w.length() - 3):
		if w.substr(i, 2) == w.substr(i + 2, 2):
			return "повтор слога «%s»" % w.substr(i, 2)
	for pair in FORBIDDEN_PAIRS:
		if w.contains(pair) and not allowed.has(pair):
			return "сочетание «%s»" % pair
	for bad in extra_forbidden:
		if w.contains(bad):
			return "сочетание «%s» чуждо языку" % bad
	for bad in FORBIDDEN_SUBSTRINGS:
		if w.contains(bad):
			return "нежелательное слово"
	return ""


## Благозвучие (#37): слова вроде «Бябалуга», «Белоляжуга», «Хрярируш», «Яйное» не выдаются.
static func euphony_problem(w: String, allowed: Array = []) -> String:
	# Одна согласная по обе стороны гласной: «бяб», «лол», «нан».
	for i in range(w.length() - 2):
		if is_consonant(w[i]) and w[i] != "й" and is_vowel(w[i + 1]) and w[i + 2] == w[i]:
			return "заикание «%s»" % w.substr(i, 3)
	# Одна согласная слишком часто.
	var counts := {}
	for c in w:
		if is_consonant(c):
			counts[c] = counts.get(c, 0) + 1
			if counts[c] > MAX_SAME_CONSONANT:
				return "много «%s»" % c
	# «яй», «юй» — если язык их не разрешает.
	for i in range(w.length() - 1):
		if IOTATED.contains(w[i]) and w[i + 1] == "й" and not allowed.has(w.substr(i, 2)):
			return "сочетание «%s»" % w.substr(i, 2)
	# Сочетание согласных и сразу «я»/«ю» в начале слова: «хря», «бля».
	if w.length() > 2 and is_consonant(w[0]) and is_consonant(w[1]) and IOTATED_AFTER_CLUSTER.contains(w[2]):
		return "тяжёлое начало «%s»" % w.substr(0, 3)
	return ""


## Сколько слогов в слове: группы подряд идущих гласных («Хуаньлин» — 2: «уа» считается одним).
static func syllable_count(word: String) -> int:
	var n := 0
	var in_vowels := false
	for c in word.to_lower():
		if is_vowel(c):
			if not in_vowels:
				n += 1
			in_vowels = true
		else:
			in_vowels = false
	return n


static func is_readable(word: String, allowed: Array = [], extra_forbidden: Array = []) -> bool:
	return readability_problem(word, allowed, extra_forbidden) == ""


## Первая буква заглавная, остальные как есть.
static func capitalize_first(word: String) -> String:
	if word.is_empty():
		return word
	return word[0].to_upper() + word.substr(1)

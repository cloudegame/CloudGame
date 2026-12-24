extends RefCounted
## Генератор уникальных названий на языке народа (language.gd).
## Слово = [приставка] + основа из слогов + окончание вида. Затем правила транскрипции
## и сдвиги звуков языка, правка орфографии и проверка читаемости и благозвучия (name_rules.gd).
## Реестр не выдаёт повторы и названия,
## отличающиеся от уже выданных на одну букву (вставка, удаление или замена).
## Вся случайность — через переданный rng (обычно world.rng). Без узлов Godot.

const Language = preload("res://scripts/sim/names/language.gd")
const NameRules = preload("res://scripts/sim/names/name_rules.gd")

## Сколько попыток на одно название, прежде чем сдаться.
const MAX_ATTEMPTS := 400
## Через сколько неудачных попыток добавлять основе ещё один слог (когда простые названия кончились).
const ATTEMPTS_PER_EXTRA_SYLLABLE := 60
## Соединительная гласная между согласными основы и окончания.
const LINK_VOWEL := "о"
const LINK_VOWEL_SOFT := "е"  # после ж, ш, ч, щ, ц, й
## Сколько согласных подряд допустимо на стыке основы и окончания.
const MAX_JOIN_CONSONANTS := 2
## Наименьшая длина личного имени (без «Нан», «Лец»).
const MIN_PERSON_LENGTH := 4

var language
var rng: RandomNumberGenerator
## Выданные названия (нижний регистр) → true.
var _taken := {}
## Названия без одной буквы → true. Нужно, чтобы быстро находить «похожие на одну букву».
var _deletions := {}


func _init(p_language = null, p_rng: RandomNumberGenerator = null) -> void:
	language = p_language
	rng = p_rng


## Новое уникальное название вида kind (см. Language.KINDS), с заглавной буквы.
## Пустая строка — если за MAX_ATTEMPTS попыток не нашлось свободного (на практике не бывает).
func generate(kind: String) -> String:
	assert(Language.KINDS.has(kind), "неизвестный вид названия: %s" % kind)
	for attempt in MAX_ATTEMPTS:
		var extra := attempt / ATTEMPTS_PER_EXTRA_SYLLABLE
		var word := _make_word(kind, extra)
		if problem(word, kind) != "":
			continue
		if is_too_similar(word):
			continue
		reserve(word)
		return NameRules.capitalize_first(word)
	return ""


## Чем название не подходит этому языку и виду ("" — подходит): читаемость, благозвучие,
## запреты языка, длина и число слогов личного имени.
func problem(word: String, kind: String) -> String:
	var w := word.to_lower()
	var p := NameRules.readability_problem(w, language.allowed, language.forbidden)
	if p != "":
		return p
	if Language.PERSON_KINDS.has(kind):
		if w.length() < MIN_PERSON_LENGTH:
			return "короткое имя"
		if NameRules.syllable_count(w) > language.max_name_syllables:
			return "много слогов в имени"
	return ""


## Занести название в реестр (например, загруженное из сохранения).
func reserve(name: String) -> void:
	var w := name.to_lower()
	_taken[w] = true
	for d in _deletions_of(w):
		_deletions[d] = true


## Название уже выдано или отличается от выданного на одну букву.
func is_too_similar(name: String) -> bool:
	var w := name.to_lower()
	if _taken.has(w) or _deletions.has(w):  # совпадение или выданное длиннее на одну букву
		return true
	for d in _deletions_of(w):
		if _taken.has(d) or _deletions.has(d):  # выданное короче на одну букву или замена буквы
			return true
	return false


func count() -> int:
	return _taken.size()


# --- Сборка слова ---


func _make_word(kind: String, extra_syllables: int) -> String:
	var syllable_range: Array = language.syllables
	var syllables := rng.randi_range(syllable_range[0], syllable_range[1]) + extra_syllables
	# Гармония гласных: все гласные слова из одной группы (если язык её знает).
	var group := ""
	if not language.harmony.is_empty():
		group = language.harmony[rng.randi_range(0, language.harmony.size() - 1)]
	var stem := _make_stem(syllables, group)
	var ending := _pick_ending(language.endings[kind], group)
	var word := _join(stem, ending)
	if language.prefixes.has(kind) and NameRules.is_consonant(stem[0]) and rng.randf() < language.prefix_chance:
		var prefixes: Array = language.prefixes[kind]
		word = prefixes[rng.randi_range(0, prefixes.size() - 1)] + word
	return NameRules.fix_spelling(language.apply_sound_rules(word))


func _make_stem(syllables: int, group: String) -> String:
	var stem := ""
	for i in syllables:
		if i > 0 and language.inner_coda_chance > 0.0 and rng.randf() < language.inner_coda_chance:
			stem += language.inner_codas[rng.randi_range(0, language.inner_codas.size() - 1)]
		if i == 0 and rng.randf() < language.vowel_start_chance:
			stem += _pick_vowel(group)
			continue
		if rng.randf() < language.cluster_chance:
			stem += language.clusters[rng.randi_range(0, language.clusters.size() - 1)]
		else:
			stem += _pick_weighted(language.onsets, language.onset_weights)
		stem += _pick_vowel(group)
	if rng.randf() < language.coda_chance:
		stem += language.codas[rng.randi_range(0, language.codas.size() - 1)]
	return stem


## Гласная с учётом гармонии: только из группы group (и нейтральных), если группа задана.
func _pick_vowel(group: String) -> String:
	if group == "":
		return _pick_weighted(language.vowels, language.vowel_weights)
	var items: Array = []
	var weights: Array = []
	for i in language.vowels.size():
		if _fits_harmony(language.vowels[i], group):
			items.append(language.vowels[i])
			weights.append(language.vowel_weights[i])
	if items.is_empty():
		return _pick_weighted(language.vowels, language.vowel_weights)
	return _pick_weighted(items, weights)


## Окончание вида; при гармонии — из подходящих к группе гласных (если такие есть).
func _pick_ending(list: Array, group: String) -> String:
	if group != "":
		var fit: Array = []
		for e in list:
			if _fits_harmony(e, group):
				fit.append(e)
		if not fit.is_empty():
			return fit[rng.randi_range(0, fit.size() - 1)]
	return list[rng.randi_range(0, list.size() - 1)]


## Все гласные текста — из группы или нейтральные.
func _fits_harmony(text: String, group: String) -> bool:
	for c in text:
		if NameRules.is_vowel(c) and not group.contains(c) and not language.harmony_neutral.contains(c):
			return false
	return true


## Соединить основу с окончанием, сгладив стык.
func _join(stem: String, ending: String) -> String:
	var last := stem[stem.length() - 1]
	var first := ending[0]
	if not language.fuse and not ending.begins_with("ск"):
		return stem + ending  # слоги не сливаются (китайская семья); неудачный стык отсеет проверка
	for start in Language.CONSONANT_JOIN_STARTS:
		if ending.begins_with(start):
			if NameRules.is_vowel(last) and stem.length() > 1:
				return stem.substr(0, stem.length() - 1) + ending
			return stem + ending
	if NameRules.is_vowel(last) and NameRules.is_vowel(first):
		return stem.substr(0, stem.length() - 1) + ending  # «лада» + «ина» → «ладина»
	if NameRules.is_consonant(last) and NameRules.is_consonant(first):
		var run := _trailing_consonants(stem) + _leading_consonants(ending)
		var ending_only_consonants := _leading_consonants(ending) == ending.length()
		if run > MAX_JOIN_CONSONANTS and not (ending_only_consonants and _trailing_consonants(stem) == 1):
			var link := LINK_VOWEL_SOFT if "жшчщцй".contains(last) else LINK_VOWEL
			return stem + link + ending
	return stem + ending


static func _trailing_consonants(word: String) -> int:
	var n := 0
	var i := word.length() - 1
	while i >= 0 and NameRules.is_consonant(word[i]) and word[i] != "й":
		n += 1
		i -= 1
	return n


static func _leading_consonants(word: String) -> int:
	var n := 0
	while n < word.length() and NameRules.is_consonant(word[n]):
		n += 1
	return n


func _pick_weighted(items: Array, weights: Array) -> String:
	var total := 0
	for w in weights:
		total += w
	var roll := rng.randi_range(1, total)
	for i in items.size():
		roll -= weights[i]
		if roll <= 0:
			return items[i]
	return items[items.size() - 1]


static func _deletions_of(word: String) -> Array:
	var out: Array = []
	for i in word.length():
		out.append(word.substr(0, i) + word.substr(i + 1))
	return out

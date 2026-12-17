extends RefCounted
## «Язык народа» для генератора названий: звуки, слоги, окончания и правила благозвучия.
## Язык собирается из языковой семьи (families.gd, данные в families/<id>.gd): generate(семья, rng)
## берёт часть звуков и окончаний семьи со своими весами, поэтому языки одной семьи звучат
## родственно, но отличимо. Заготовка развития (0.2): дочерние языки (derive), сдвиги звуков
## (evolve) и заимствования (borrow_from). Без узлов Godot.

const Families = preload("res://scripts/sim/names/families.gd")

# --- Виды названий ---
const MALE := "male"  # мужское личное имя
const FEMALE := "female"  # женское личное имя
const SETTLEMENT := "settlement"
const STATE := "state"
const RIVER := "river"
const LAKE := "lake"
const MOUNTAIN := "mountain"  # отдельная гора
const RANGE := "range"  # горный хребет
const SEA := "sea"
const FOREST := "forest"
const CONTINENT := "continent"
const ISLAND := "island"
const BAY := "bay"  # залив
const OCEAN := "ocean"
const DESERT := "desert"
const KINDS := [
	MALE, FEMALE, SETTLEMENT, STATE, RIVER, LAKE, MOUNTAIN, RANGE, SEA, FOREST, CONTINENT, ISLAND, BAY, OCEAN, DESERT
]
## Личные имена: для них строже длина и число слогов.
const PERSON_KINDS := [MALE, FEMALE]

## Шаблоны полного названия (для подписи на карте). %s — само название.
const TITLES := {
	RIVER: "река %s",
	LAKE: "озеро %s",
	MOUNTAIN: "гора %s",
	RANGE: "%s горы",
	SEA: "%s море",
	ISLAND: "остров %s",
	BAY: "%s залив",
	OCEAN: "%s океан",
	DESERT: "пустыня %s",
}

## Начала окончаний, перед которыми гласная основы выпадает и соединительная гласная
## не вставляется («Сюну» + «ские» → «Сюнские», «Сило» + «ье» → «Силье»).
const CONSONANT_JOIN_STARTS := ["ск", "цк", "ьск", "ь"]

# --- Настройки сборки языка из семьи ---
const KEEP_ONSET_CHANCE := 0.8
const KEEP_CLUSTER_CHANCE := 0.6
const KEEP_ENDING_CHANCE := 0.7
const MIN_ONSETS := 8
const MIN_CLUSTERS := 4
const MIN_ENDINGS := 4
## Вес звука в языке = вес в семье × случайный множитель 1..ONSET_WEIGHT_SPREAD.
const ONSET_WEIGHT_SPREAD := 3
## Вес гласной в языке = вес в семье × случайный множитель из диапазона.
const VOWEL_WEIGHT_SPREAD := [0.6, 1.4]
## Слогов в основе, если семья не задала.
const DEFAULT_SYLLABLES := [1, 2]
## Слогов в личном имени, если семья не задала.
const DEFAULT_MAX_NAME_SYLLABLES := 3

# --- Развитие языка (заготовка для 0.2) ---
## Сколько звуков может потерять дочерний язык.
const DERIVE_DROP_ONSETS := 1
## Сколько видов названий меняют одно окончание у дочернего языка.
const DERIVE_ENDING_CHANGES := 3

# --- Данные языка ---
var id := ""  # идентификатор языка (народа)
var family := ""  # языковая семья (Families.IDS)
var parent_id := ""  # язык-предок ("" — язык собран прямо из семьи)
var generation := 0  # сколько раз язык делился от исходного
var onsets: Array = []  # одиночные согласные
var onset_weights: Array = []
var clusters: Array = []
var vowels: Array = []  # гласные или сочетания гласных («ао», «эй»)
var vowel_weights: Array = []
var codas: Array = []  # согласные в конце основы
var inner_codas: Array = []  # согласные в конце слога внутри основы
var endings: Dictionary = {}  # вид → массив окончаний
var prefixes: Dictionary = {}  # вид → массив приставок
var cluster_chance := 0.0  # доля слогов, начинающихся с сочетания согласных
var coda_chance := 0.0  # шанс закрыть последний слог основы согласной
var inner_coda_chance := 0.0  # шанс закрыть слог внутри основы
var vowel_start_chance := 0.0  # шанс начать слово с гласной
var prefix_chance := 0.0  # шанс приставки (если у вида они есть)
var syllables: Array = [1, 2]  # слогов в основе [мин, макс]
var max_name_syllables := DEFAULT_MAX_NAME_SYLLABLES
var harmony: Array = []  # группы гласных, которые не смешиваются в одном слове
var harmony_neutral := ""  # гласные, подходящие к любой группе
var forbidden: Array = []  # сочетания, которых нет в этом языке
var allowed: Array = []  # пары, разрешённые здесь вопреки общим запретам (NameRules.FORBIDDEN_PAIRS)
var respell: Array = []  # правила транскрипции [было, стало]
var fuse := true  # сливать гласные на стыке основы и окончания
var sound_changes: Array = []  # сдвиги звуков, накопленные при развитии [было, стало]
var loans: Array = []  # заимствования: [язык-донор, вид, окончание]


## Собрать язык народа из языковой семьи. Один и тот же rng (seed) — один и тот же язык.
static func generate(family_id: String, rng: RandomNumberGenerator):
	assert(Families.has(family_id), "неизвестная языковая семья: %s" % family_id)
	var d: Dictionary = Families.data(family_id)
	var lang = _new_language()
	lang.family = family_id
	lang.id = family_id
	var base_onsets: Dictionary = d["onsets"]
	for c in base_onsets:
		if rng.randf() < KEEP_ONSET_CHANCE:
			lang.onsets.append(c)
			lang.onset_weights.append(base_onsets[c] * rng.randi_range(1, ONSET_WEIGHT_SPREAD))
	_fill_min(lang.onsets, base_onsets.keys(), MIN_ONSETS, lang.onset_weights, base_onsets, rng)
	var base_clusters: Array = d["clusters"]
	for c in base_clusters:
		if rng.randf() < KEEP_CLUSTER_CHANCE:
			lang.clusters.append(c)
	_fill_min(lang.clusters, base_clusters, MIN_CLUSTERS, null, {}, rng)
	var base_vowels: Dictionary = d["vowels"]
	for v in base_vowels:
		lang.vowels.append(v)
		var w: float = base_vowels[v] * rng.randf_range(VOWEL_WEIGHT_SPREAD[0], VOWEL_WEIGHT_SPREAD[1])
		lang.vowel_weights.append(maxi(1, roundi(w)))
	lang.codas = d["codas"].duplicate()
	lang.inner_codas = d.get("inner_codas", []).duplicate()
	for kind in KINDS:
		var pool: Array = d["endings"][kind]
		var picked: Array = []
		for e in pool:
			if rng.randf() < KEEP_ENDING_CHANCE and not picked.has(e):
				picked.append(e)
		_fill_min(picked, pool, MIN_ENDINGS, null, {}, rng)
		lang.endings[kind] = picked
	var base_prefixes: Dictionary = d.get("prefixes", {})
	for kind in base_prefixes:
		lang.prefixes[kind] = base_prefixes[kind].duplicate()
	lang.cluster_chance = 0.0 if lang.clusters.is_empty() else _from_range(d, "cluster_chance", rng)
	lang.coda_chance = 0.0 if lang.codas.is_empty() else _from_range(d, "coda_chance", rng)
	lang.inner_coda_chance = 0.0 if lang.inner_codas.is_empty() else _from_range(d, "inner_coda_chance", rng)
	lang.vowel_start_chance = _from_range(d, "vowel_start_chance", rng)
	lang.prefix_chance = _from_range(d, "prefix_chance", rng)
	lang.syllables = d.get("syllables", DEFAULT_SYLLABLES).duplicate()
	lang.max_name_syllables = d.get("max_name_syllables", DEFAULT_MAX_NAME_SYLLABLES)
	lang.harmony = d.get("harmony", []).duplicate()
	lang.harmony_neutral = d.get("harmony_neutral", "")
	lang.forbidden = d.get("forbidden", []).duplicate()
	lang.allowed = d.get("allowed", []).duplicate()
	lang.respell = d.get("respell", []).duplicate(true)
	lang.fuse = d.get("fuse", true)
	return lang


## Пустой язык (скрипт не может сослаться на себя через preload).
static func _new_language():
	return load("res://scripts/sim/names/language.gd").new()


## Язык в духе раннего славянского Средневековья (древний язык мира).
static func generate_slavic(rng: RandomNumberGenerator):
	return generate(Families.SLAVIC, rng)


## Случайное число из диапазона [мин, макс] поля семьи; 0, если поля нет.
static func _from_range(d: Dictionary, key: String, rng: RandomNumberGenerator) -> float:
	if not d.has(key):
		return 0.0
	var r: Array = d[key]
	return rng.randf_range(r[0], r[1])


## Дополнить список до минимума элементами заготовки (по порядку, начиная со случайного места).
static func _fill_min(
	list: Array, pool: Array, min_count: int, weights, base_weights: Dictionary, rng: RandomNumberGenerator
) -> void:
	if pool.is_empty():
		return
	var start := rng.randi_range(0, pool.size() - 1)
	var i := 0
	while list.size() < min(min_count, pool.size()) and i < pool.size():
		var item = pool[(start + i) % pool.size()]
		if not list.has(item):
			list.append(item)
			if weights != null:
				weights.append(base_weights.get(item, 1) * rng.randi_range(1, ONSET_WEIGHT_SPREAD))
		i += 1


## Полное название для подписи («река Ладва», «Варяжское море»).
static func title(kind: String, name: String) -> String:
	if TITLES.has(kind):
		return TITLES[kind] % name
	return name


# --- Развитие языка (заготовка: само развитие во времени — версия 0.2) ---


## Полная копия языка.
func copy():
	var c = _new_language()
	for prop in [
		"id",
		"family",
		"parent_id",
		"generation",
		"cluster_chance",
		"coda_chance",
		"inner_coda_chance",
		"vowel_start_chance",
		"prefix_chance",
		"max_name_syllables",
		"harmony_neutral",
		"fuse"
	]:
		c.set(prop, get(prop))
	for prop in [
		"onsets",
		"onset_weights",
		"clusters",
		"vowels",
		"vowel_weights",
		"codas",
		"inner_codas",
		"endings",
		"prefixes",
		"syllables",
		"harmony",
		"forbidden",
		"allowed",
		"respell",
		"sound_changes",
		"loans"
	]:
		c.set(prop, get(prop).duplicate(true))
	return c


## Дочерний язык (народ разделился): теряет звук, меняет несколько окончаний и получает сдвиг звука.
## Звучит родственно предку, но отличимо.
func derive(rng: RandomNumberGenerator, child_id: String):
	var child = copy()
	child.id = child_id
	child.parent_id = id
	child.generation = generation + 1
	for i in DERIVE_DROP_ONSETS:
		if child.onsets.size() > MIN_ONSETS:
			var k := rng.randi_range(0, child.onsets.size() - 1)
			child.onsets.remove_at(k)
			child.onset_weights.remove_at(k)
	for i in child.onset_weights.size():
		child.onset_weights[i] = maxi(1, child.onset_weights[i] + rng.randi_range(-1, 1))
	var pools: Dictionary = Families.data(family)["endings"]
	for i in DERIVE_ENDING_CHANGES:
		var kind: String = KINDS[rng.randi_range(0, KINDS.size() - 1)]
		var fresh: Array = []
		for e in pools[kind]:
			if not child.endings[kind].has(e):
				fresh.append(e)
		if fresh.is_empty():
			continue
		var list: Array = child.endings[kind]
		list[rng.randi_range(0, list.size() - 1)] = fresh[rng.randi_range(0, fresh.size() - 1)]
	child.evolve(rng)
	return child


## Сдвиг звука со временем: язык принимает одно из возможных для семьи изменений («ки» → «чи»).
## false — все сдвиги семьи уже случились.
func evolve(rng: RandomNumberGenerator) -> bool:
	var fresh: Array = []
	for shift in Families.data(family).get("shifts", []):
		if not sound_changes.has(shift):
			fresh.append(shift)
	if fresh.is_empty():
		return false
	sound_changes.append(fresh[rng.randi_range(0, fresh.size() - 1)].duplicate())
	return true


## Заимствования у соседнего языка: count окончаний донора добавляются к своим.
## Возвращает, сколько окончаний заимствовано.
func borrow_from(donor, rng: RandomNumberGenerator, count: int) -> int:
	var options: Array = []  # [вид, окончание]
	for kind in KINDS:
		for e in donor.endings[kind]:
			if not endings[kind].has(e):
				options.append([kind, e])
	var taken := 0
	while taken < count and not options.is_empty():
		var k := rng.randi_range(0, options.size() - 1)
		var opt: Array = options[k]
		options.remove_at(k)
		endings[opt[0]].append(opt[1])
		loans.append([donor.id, opt[0], opt[1]])
		taken += 1
	return taken


## Применить к слову правила транскрипции и накопленные сдвиги звуков.
func apply_sound_rules(word: String) -> String:
	for rule in respell:
		word = word.replace(rule[0], rule[1])
	for change in sound_changes:
		word = word.replace(change[0], change[1])
	return word

extends RefCounted
## «Язык культуры» для генератора названий: звуки, слоги и окончания.
## Язык — это данные. Его можно собрать вручную или сгенерировать из rng (generate_slavic),
## поэтому в будущем у каждой культуры будет своё звучание. Без узлов Godot.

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
const BAY := "bay"              # залив
const OCEAN := "ocean"
const DESERT := "desert"
const KINDS := [MALE, FEMALE, SETTLEMENT, STATE, RIVER, LAKE, MOUNTAIN, RANGE, SEA, FOREST, CONTINENT,
	ISLAND, BAY, OCEAN, DESERT]

# --- Заготовка «ранний славянский» (из неё каждый язык берёт своё подмножество) ---
## Одиночные согласные в начале слога.
const BASE_ONSETS := ["б", "в", "г", "д", "ж", "з", "к", "л", "м", "н", "п", "р", "с", "т", "х", "ч", "ш", "ц"]
## Сочетания согласных в начале слога.
const BASE_CLUSTERS := [
	"бр",
	"бл",
	"вл",
	"вр",
	"гл",
	"гр",
	"др",
	"дв",
	"зв",
	"зл",
	"кл",
	"кр",
	"пл",
	"пр",
	"сл",
	"св",
	"ст",
	"ск",
	"см",
	"сн",
	"тр",
	"хв",
	"хр",
	"зд",
]
## Гласные слога (ы реже, ё не используем).
const BASE_VOWELS := ["а", "о", "е", "и", "у", "я", "ы", "ю"]
## Конечные согласные слога (только на стыке с окончанием).
const BASE_CODAS := ["р", "л", "н", "м", "с", "в", "д", "т", "ж", "з", "й"]

## Окончания и приставки по видам названий. Каждый язык выбирает часть из них.
const BASE_ENDINGS := {
	MALE: ["омир", "ослав", "ош", "ило", "ан", "ей", "ята", "ед", "ен", "ар", "огост", "ибор", "ут", "им", "ец"],
	FEMALE: ["ава", "ина", "ена", "яна", "ода", "уша", "ица", "омила", "ослава", "ея", "ана", "уня", "оя", "ада"],
	SETTLEMENT:
	["град", "ск", "ичи", "овичи", "ов", "ево", "ино", "ец", "огощ", "обор", "ополь", "иловка", "ань", "ица"],
	STATE: ["ье", "ия", "ань", "щина", "ина", "овье", "ения", "ичье", "ава"],
	RIVER: ["ва", "на", "ка", "ица", "ья", "ога", "ынь", "уга", "оть", "ела", "ома"],
	LAKE: ["ень", "ье", "ино", "ага", "оя", "ец", "ома", "ер", "ал"],
	MOUNTAIN: ["ун", "ай", "ар", "ей", "уш", "ага", "ор", "ых", "ень", "ак"],
	RANGE: ["ские", "ные", "овые", "ицкие", "инские", "яные"],
	SEA: ["ское", "ное", "ово", "иное", "ецкое", "ажское"],
	FOREST: ["ница", "бор", "щина", "ье", "вина", "уха", "ава", "ея", "ник"],
	CONTINENT: ["ия", "ан", "ора", "ея", "ида", "ань", "ира", "ур", "ода"],
	ISLAND: ["ов", "ин", "ея", "ара", "ос", "ица", "ань", "ура"],
	BAY: ["ский", "ный", "овый", "инский", "ецкий", "ажский"],
	OCEAN: ["ский", "ный", "овый", "инский", "ецкий", "ейский"],
	DESERT: ["ань", "ыш", "ава", "ея", "ур", "ага", "ина", "уть"],
}
## Приставки (иногда ставятся перед основой).
const BASE_PREFIXES := {
	SETTLEMENT: ["за", "под", "при", "старо", "ново", "бело", "верх"],
	STATE: ["за", "по", "при", "под", "велико"],
	FOREST: ["за", "черно", "темно", "глухо"],
	RIVER: ["бело", "черно", "сухо"],
	LAKE: ["бело", "глубо", "свято"],
}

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

## Сколько слогов в основе для разных видов: [мин, макс].
const STEM_SYLLABLES := {
	MALE: [1, 2],
	FEMALE: [1, 2],
	SETTLEMENT: [1, 2],
	STATE: [1, 2],
	RIVER: [1, 2],
	LAKE: [1, 2],
	MOUNTAIN: [1, 2],
	RANGE: [1, 2],
	SEA: [1, 2],
	FOREST: [1, 2],
	CONTINENT: [1, 2],
	ISLAND: [1, 2],
	BAY: [1, 2],
	OCEAN: [1, 2],
	DESERT: [1, 2],
}
## Начала окончаний, перед которыми гласная основы выпадает и соединительная гласная
## не вставляется («Сюну» + «ские» → «Сюнские», «Сило» + «ье» → «Силье»).
const CONSONANT_JOIN_STARTS := ["ск", "цк", "ьск", "ь"]

# --- Настройки генерации языка ---
const KEEP_ONSET_CHANCE := 0.8
const KEEP_CLUSTER_CHANCE := 0.6
const KEEP_ENDING_CHANCE := 0.7
const MIN_ONSETS := 10
const MIN_CLUSTERS := 6
const MIN_ENDINGS := 4
const MAX_WEIGHT := 5
## Веса гласных: частые — случайно в пределах COMMON_VOWEL_WEIGHT, редкие — фиксированно.
const COMMON_VOWEL_WEIGHT := [4, 10]
const RARE_VOWEL_WEIGHTS := {"я": 2, "ю": 1, "ы": 1}
const CLUSTER_CHANCE_RANGE := [0.12, 0.25]
const CODA_CHANCE_RANGE := [0.25, 0.45]
const VOWEL_START_CHANCE_RANGE := [0.05, 0.12]
const PREFIX_CHANCE_RANGE := [0.08, 0.18]

# --- Данные языка ---
var onsets: Array = []  # одиночные согласные
var onset_weights: Array = []
var clusters: Array = []
var vowels: Array = []
var vowel_weights: Array = []
var codas: Array = []
var endings: Dictionary = {}  # вид → массив окончаний
var prefixes: Dictionary = {}  # вид → массив приставок
var cluster_chance := 0.18  # доля слогов, начинающихся с сочетания согласных
var coda_chance := 0.35  # шанс закрыть последний слог основы согласной
var vowel_start_chance := 0.08  # шанс начать слово с гласной
var prefix_chance := 0.12  # шанс приставки (если у вида они есть)


## Сгенерировать язык в духе раннего славянского Средневековья.
## Разные rng дают разные наборы звуков и окончаний; один и тот же seed — один и тот же язык.
static func generate_slavic(rng: RandomNumberGenerator):
	var lang = load("res://scripts/sim/names/language.gd").new()
	for c in BASE_ONSETS:
		if rng.randf() < KEEP_ONSET_CHANCE:
			lang.onsets.append(c)
			lang.onset_weights.append(rng.randi_range(1, MAX_WEIGHT))
	_fill_min(lang.onsets, BASE_ONSETS, MIN_ONSETS, lang.onset_weights, rng)
	for c in BASE_CLUSTERS:
		if rng.randf() < KEEP_CLUSTER_CHANCE:
			lang.clusters.append(c)
	_fill_min(lang.clusters, BASE_CLUSTERS, MIN_CLUSTERS, null, rng)
	for v in BASE_VOWELS:
		lang.vowels.append(v)
		if RARE_VOWEL_WEIGHTS.has(v):
			lang.vowel_weights.append(RARE_VOWEL_WEIGHTS[v])
		else:
			lang.vowel_weights.append(rng.randi_range(COMMON_VOWEL_WEIGHT[0], COMMON_VOWEL_WEIGHT[1]))
	lang.codas = BASE_CODAS.duplicate()
	for kind in KINDS:
		var picked: Array = []
		for e in BASE_ENDINGS[kind]:
			if rng.randf() < KEEP_ENDING_CHANCE and not picked.has(e):
				picked.append(e)
		_fill_min(picked, BASE_ENDINGS[kind], MIN_ENDINGS, null, rng)
		lang.endings[kind] = picked
		if BASE_PREFIXES.has(kind):
			lang.prefixes[kind] = BASE_PREFIXES[kind].duplicate()
	lang.cluster_chance = rng.randf_range(CLUSTER_CHANCE_RANGE[0], CLUSTER_CHANCE_RANGE[1])
	lang.coda_chance = rng.randf_range(CODA_CHANCE_RANGE[0], CODA_CHANCE_RANGE[1])
	lang.vowel_start_chance = rng.randf_range(VOWEL_START_CHANCE_RANGE[0], VOWEL_START_CHANCE_RANGE[1])
	lang.prefix_chance = rng.randf_range(PREFIX_CHANCE_RANGE[0], PREFIX_CHANCE_RANGE[1])
	return lang


## Дополнить список до минимума элементами заготовки (по порядку, начиная со случайного места).
static func _fill_min(list: Array, pool: Array, min_count: int, weights, rng: RandomNumberGenerator) -> void:
	var start := rng.randi_range(0, pool.size() - 1)
	var i := 0
	while list.size() < min(min_count, pool.size()) and i < pool.size():
		var item = pool[(start + i) % pool.size()]
		if not list.has(item):
			list.append(item)
			if weights != null:
				weights.append(rng.randi_range(1, MAX_WEIGHT))
		i += 1


## Полное название для подписи («река Ладва», «Варяжское море»).
static func title(kind: String, name: String) -> String:
	if TITLES.has(kind):
		return TITLES[kind] % name
	return name

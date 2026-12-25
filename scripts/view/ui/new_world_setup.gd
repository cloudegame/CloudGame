extends RefCounted
## Настройки нового мира из главного меню (#187): seed, число континентов, размер мира.
## Только логика без узлов: превращает то, что ввёл игрок, в параметры мира (WorldParams.from_dict).
## Окно меню — main_menu.gd.

const WorldParams = preload("res://scripts/sim/world_params.gd")

## Размеры мира в меню: [название, ширина, высота] в клетках. Карта — вся планета, ширина вдвое больше высоты.
const SIZES := [
	["Малый", 256, 128],
	["Обычный", 512, 256],
	["Большой (медленнее)", 1024, 512],
]
const DEFAULT_SIZE := 1  # «Обычный» — как мир без меню (WorldParams.DEFAULT_WIDTH × DEFAULT_HEIGHT)
const MAX_SEED := 999999  # случайный seed — от 0 до этого числа (как у мира, запущенного без --seed)
const CONTINENTS_MIN := 1
const CONTINENTS_MAX := 8  # в меню не больше: на обычной карте больше восьми материков — уже россыпь островов
const DEFAULT_CONTINENTS := WorldParams.DEFAULT_CONTINENTS


## Seed из поля ввода. Число — как есть; слово или фраза — тоже годится (одно и то же слово — один и тот же мир);
## пустое поле — -1 (выбрать случайный).
static func parse_seed(text: String) -> int:
	var t := text.strip_edges()
	if t.is_empty():
		return -1
	if t.is_valid_int():
		var v := t.to_int()
		if v >= 0 and v <= MAX_SEED:
			return v
	# Слово, отрицательное или слишком большое число: превращаем в seed хешем текста (без учёта регистра).
	return absi(t.to_lower().hash()) % (MAX_SEED + 1)


## Случайный seed для кнопки «Случайный» (rng — у меню свой генератор, симуляцию он не трогает).
static func random_seed(rng: RandomNumberGenerator) -> int:
	return rng.randi_range(0, MAX_SEED)


## Параметры мира для GameWorld: seed, континенты, размер по номеру из SIZES.
static func params(seed_value: int, continents: int, size_index: int) -> Dictionary:
	var size: Array = SIZES[clampi(size_index, 0, SIZES.size() - 1)]
	return {
		"seed": maxi(seed_value, 0),
		"continents": clampi(continents, CONTINENTS_MIN, CONTINENTS_MAX),
		"width": size[1],
		"height": size[2],
	}


## Строка списка «Континентов»: «1 — материк и острова», «2», …
static func continents_text(n: int) -> String:
	return "1 — материк и острова" if n == 1 else str(n)


## Текст, который копирует кнопка «Скопировать seed»: друг вставляет его в поле seed целиком —
## и меню само ставит тот же seed, число континентов и размер (parse_share).
static func share_text(p: Dictionary) -> String:
	var text := "Thousand Ages: seed %d, континентов %d" % [int(p.get("seed", 0)), int(p.get("continents", 1))]
	var w := int(p.get("width", WorldParams.DEFAULT_WIDTH))
	for i in SIZES.size():
		if SIZES[i][1] == w:
			text += ", размер %s" % size_word(i)
	return text


## Короткое имя размера для текста «поделиться»: «малый», «обычный», «большой».
static func size_word(index: int) -> String:
	return String(SIZES[index][0]).get_slice(" (", 0).to_lower()


## Разобрать текст «поделиться» (share_text). Пусто, если это не он (тогда поле — обычный seed).
## Иначе {"seed", "continents", "size"} — только то, что нашлось в тексте.
static func parse_share(text: String) -> Dictionary:
	var re := RegEx.create_from_string("seed\\s+(\\d+)")
	var m := re.search(text.to_lower())
	if m == null:
		return {}
	var out := {"seed": parse_seed(m.get_string(1))}
	m = RegEx.create_from_string("континент\\S*\\s+(\\d+)").search(text.to_lower())
	if m:
		out["continents"] = clampi(m.get_string(1).to_int(), CONTINENTS_MIN, CONTINENTS_MAX)
	var low := text.to_lower()
	for i in SIZES.size():
		if low.contains("размер " + size_word(i)):
			out["size"] = i
	return out

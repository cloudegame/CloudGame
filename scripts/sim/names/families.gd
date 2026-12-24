extends RefCounted
## Реестр языковых семей. Каждая семья — данные в scripts/sim/names/families/<id>.gd (константа DATA).
## Из семьи Language.generate собирает свой язык каждого народа. Без узлов Godot.
##
## Поля DATA (необязательные помечены *):
##   title — название семьи по-русски;
##   onsets — одиночные согласные в начале слога: звук → вес; clusters — сочетания согласных;
##   vowels — гласные (или сочетания гласных) → вес;
##   codas — согласные в конце основы; inner_codas* — в конце слога внутри основы;
##   cluster_chance*, coda_chance*, inner_coda_chance*, vowel_start_chance*, prefix_chance* — [мин, макс];
##   syllables* — слогов в основе [мин, макс]; max_name_syllables* — слогов в личном имени (по умолчанию 3);
##   endings — окончания по видам названий (Language.KINDS); prefixes* — приставки по видам;
##   harmony* — группы гласных, которые не смешиваются в одном слове; harmony_neutral* — гласные для любых групп;
##   forbidden* — сочетания, которых нет в этой семье; allowed* — разрешённые здесь пары из общих запретов;
##   respell* — правила транскрипции [было, стало]; fuse* — сливать гласные на стыке (по умолчанию да);
##   shifts* — возможные сдвиги звуков при развитии языка [было, стало].

const SLAVIC := "slavic"
const SCRIPTS := {
	"slavic": preload("res://scripts/sim/names/families/slavic.gd"),
	"germanic": preload("res://scripts/sim/names/families/germanic.gd"),
	"romance": preload("res://scripts/sim/names/families/romance.gd"),
	"finnic": preload("res://scripts/sim/names/families/finnic.gd"),
	"turkic": preload("res://scripts/sim/names/families/turkic.gd"),
	"semitic": preload("res://scripts/sim/names/families/semitic.gd"),
	"iranian": preload("res://scripts/sim/names/families/iranian.gd"),
	"japanese": preload("res://scripts/sim/names/families/japanese.gd"),
	"chinese": preload("res://scripts/sim/names/families/chinese.gd"),
	"polynesian": preload("res://scripts/sim/names/families/polynesian.gd"),
	"bantu": preload("res://scripts/sim/names/families/bantu.gd"),
	"nahuatl": preload("res://scripts/sim/names/families/nahuatl.gd"),
}
## Порядок семей (для выбора по rng и для отчётов).
const IDS := [
	"slavic",
	"germanic",
	"romance",
	"finnic",
	"turkic",
	"semitic",
	"iranian",
	"japanese",
	"chinese",
	"polynesian",
	"bantu",
	"nahuatl"
]


static func has(id: String) -> bool:
	return SCRIPTS.has(id)


static func data(id: String) -> Dictionary:
	return SCRIPTS[id].DATA


static func title(id: String) -> String:
	return data(id)["title"]


## Название семьи вместе со словом «семья» в правильном порядке:
## «славянская семья», но «семья банту» (название — не прилагательное).
static func phrase(id: String) -> String:
	return data(id)["phrase"]

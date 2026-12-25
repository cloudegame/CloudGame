extends RefCounted
## Наборы коротких звуков-событий (#222): у каждого повторяющегося звука 4–8 вариантов.
## Файлы: res://assets/audio/events/<набор>/<набор>_<N>.ogg (моно, 44,1 кГц), генератор — tools/audio/gen_events.py.
##
## next(набор, rng) выбирает вариант случайно, но никогда не тот же, что прозвучал в этом наборе прошлым,
## и даёт небольшой разброс высоты (pitch_scale) и громкости (volume_db): даже два одинаковых варианта
## подряд через раз звучат чуть по-разному. Выбор — без узлов и звука, его проверяют тесты.
## Только отображение: случайность — свой RandomNumberGenerator слоя звука, не world.rng.

const EVENTS_DIR := "res://assets/audio/events/"

## Набор → число вариантов (count), громкость при полном уровне (db), разброс высоты (pitch: ± доля)
## и громкости (vol: ± дБ). Числа баланса: шаги и треск — тише, крики птиц и вой — громче, но всё
## мягче фонов, чтобы ничего не «выстреливало» (#200).
const SETS := {
	"footstep": {"count": 6, "db": -10.0, "pitch": 0.08, "vol": 2.5},
	"axe": {"count": 6, "db": -8.0, "pitch": 0.06, "vol": 2.0},
	"fire_pop": {"count": 8, "db": -10.0, "pitch": 0.12, "vol": 3.0},
	"branch_crack": {"count": 6, "db": -9.0, "pitch": 0.1, "vol": 3.0},
	"voice": {"count": 8, "db": -9.0, "pitch": 0.05, "vol": 2.0},
	"herd": {"count": 6, "db": -9.0, "pitch": 0.06, "vol": 2.5},
	"bird_song": {"count": 8, "db": -8.0, "pitch": 0.06, "vol": 3.0},
	"bird_tropic": {"count": 8, "db": -8.0, "pitch": 0.06, "vol": 3.0},
	"raven": {"count": 5, "db": -9.0, "pitch": 0.06, "vol": 2.5},
	"eagle": {"count": 5, "db": -9.0, "pitch": 0.05, "vol": 2.5},
	"gull": {"count": 6, "db": -9.0, "pitch": 0.07, "vol": 2.5},
	"owl": {"count": 5, "db": -8.0, "pitch": 0.04, "vol": 2.0},
	"wolf": {"count": 6, "db": -8.0, "pitch": 0.05, "vol": 2.0},
	"frog": {"count": 6, "db": -9.0, "pitch": 0.1, "vol": 3.0},
	"insect": {"count": 5, "db": -12.0, "pitch": 0.08, "vol": 3.0},
	"fish_splash": {"count": 6, "db": -10.0, "pitch": 0.1, "vol": 3.0},
	"water_drip": {"count": 5, "db": -12.0, "pitch": 0.12, "vol": 3.0},
	"pebbles": {"count": 5, "db": -10.0, "pitch": 0.08, "vol": 2.5},
	"sand_gust": {"count": 5, "db": -10.0, "pitch": 0.06, "vol": 2.0},
	"thunder": {"count": 4, "db": -8.0, "pitch": 0.08, "vol": 2.0},
}

var _last := {}  # набор -> номер варианта, прозвучавшего последним
var _streams := {}  # путь -> загруженный AudioStream (или null, если файла нет)


## Путь к файлу варианта index (с нуля) набора set_name.
static func path_of(set_name: String, index: int) -> String:
	return EVENTS_DIR + "%s/%s_%d.ogg" % [set_name, set_name, index + 1]


static func count_of(set_name: String) -> int:
	return int(SETS.get(set_name, {}).get("count", 0))


## Номер следующего варианта: случайный, но не тот, что звучал в наборе прошлым. -1 — набора нет.
func pick(set_name: String, rng: RandomNumberGenerator) -> int:
	var count := count_of(set_name)
	if count <= 0:
		return -1
	var last: int = _last.get(set_name, -1)
	var index := rng.randi_range(0, count - 1)
	if count > 1 and index == last:
		# Сдвиг на 1..count-1 по кругу: все остальные варианты равновероятны.
		index = (last + rng.randi_range(1, count - 1)) % count
	_last[set_name] = index
	return index


## Высота и громкость очередного звука набора: базовая громкость плюс небольшой случайный разброс.
static func variation(set_name: String, rng: RandomNumberGenerator) -> Dictionary:
	var info: Dictionary = SETS.get(set_name, {})
	var spread_pitch: float = info.get("pitch", 0.0)
	var spread_db: float = info.get("vol", 0.0)
	return {
		"pitch_scale": 1.0 + rng.randf_range(-spread_pitch, spread_pitch),
		"volume_db": float(info.get("db", 0.0)) + rng.randf_range(-spread_db, spread_db),
	}


## Следующий звук набора: {index, path, pitch_scale, volume_db}; пустой словарь — набора нет.
func next(set_name: String, rng: RandomNumberGenerator) -> Dictionary:
	var index := pick(set_name, rng)
	if index < 0:
		return {}
	var result := variation(set_name, rng)
	result["index"] = index
	result["path"] = path_of(set_name, index)
	return result


## Загруженный звук по пути (кэш); null, если файла нет.
func stream(path: String) -> AudioStream:
	if not _streams.has(path):
		var s = load(path) if ResourceLoader.exists(path) else null
		if s == null:
			push_warning("Нет звука события: " + path)
		_streams[path] = s
	return _streams[path]

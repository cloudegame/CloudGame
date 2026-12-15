extends RefCounted
## ВРЕМЕННЫЙ генератор карты на шуме (этап A). Даёт сушу и море, чтобы было что показать.
## Настоящий генератор с континентами, хребтами, климатом, реками и биомами — этап B.
## Случайность только из rng мира: одинаковый seed → одинаковая карта.

const FREQUENCY := 3.0             # сколько «пятен» суши примерно укладывается по ширине карты
const OCTAVES := 5
const EDGE_FALLOFF := 0.12         # доля ширины/высоты у краёв, где суша плавно уходит в море
const EDGE_DEPTH := 0.8            # насколько сильно опускаем край карты
const LAND_BIAS := 0.08            # сдвиг высоты вверх, чтобы суши было побольше
const TEMP_NORTH := -18.0          # °C у верхнего (северного) края на уровне моря
const TEMP_SOUTH := 30.0           # °C у нижнего (южного) края
const TEMP_LAPSE := 25.0           # на сколько °C холоднее на максимальной высоте
const MOISTURE_FREQUENCY := 4.0


static func generate(map, params, rng: RandomNumberGenerator) -> void:
	var elevation := FastNoiseLite.new()
	elevation.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	elevation.seed = rng.randi()
	elevation.fractal_type = FastNoiseLite.FRACTAL_FBM
	elevation.fractal_octaves = OCTAVES
	elevation.frequency = FREQUENCY / float(params.width)

	var wet := FastNoiseLite.new()
	wet.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	wet.seed = rng.randi()
	wet.fractal_octaves = 3
	wet.frequency = MOISTURE_FREQUENCY / float(params.width)

	var w: int = map.width
	var h: int = map.height
	for y in h:
		var fy := float(y) / float(h - 1) if h > 1 else 0.0
		var edge_y := _edge_factor(fy)
		var lat_temp := lerpf(TEMP_NORTH, TEMP_SOUTH, fy)
		for x in w:
			var fx := float(x) / float(w - 1) if w > 1 else 0.0
			var i := y * w + x
			var e := elevation.get_noise_2d(x, y) + LAND_BIAS
			e -= (1.0 - minf(_edge_factor(fx), edge_y)) * EDGE_DEPTH
			e = clampf(e, -1.0, 1.0)
			map.heights[i] = e
			var above := maxf(e - params.sea_level, 0.0)
			map.temperature[i] = lat_temp - above * TEMP_LAPSE
			map.moisture[i] = clampf(wet.get_noise_2d(x, y) * 0.5 + 0.5, 0.0, 1.0)
			map.biome[i] = map.BIOME_NONE
			map.water[i] = map.WATER_SEA if e < params.sea_level else map.WATER_NONE


## 0 у самого края карты, 1 — вдали от края.
static func _edge_factor(f: float) -> float:
	var d := minf(f, 1.0 - f)
	return clampf(d / EDGE_FALLOFF, 0.0, 1.0)

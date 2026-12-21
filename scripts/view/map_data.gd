extends RefCounted
## Данные для гладкой природной карты (world_map.gdshader) из настоящего мира генератора.
## Общие для карты мира (world_view.gd) и лаборатории карты (map_lab.gd): номера биомов карты,
## картинка рек (вчетверо подробнее клеток), картинка озёр, гладкая глубина моря.
## Только читает мир (scripts/sim), сам мир не меняет. Случайность (лёгкий сдвиг точек рек) — через
## переданный генератор, поэтому одна и та же карта при одном seed выглядит одинаково.

# Биомы карты (номера в world_map.gdshader).
# 10–13 — тропики (#57): джунгли, саванна, каменистая пустыня, солончак.
enum Biome {
	MEADOW,
	FOREST,
	STEPPE,
	DESERT,
	SNOW,
	TUNDRA,
	SWAMP,
	MOUNTAIN,
	BEACH,
	TAIGA,
	JUNGLE,
	SAVANNA,
	ROCK_DESERT,
	SALT_FLAT,
}

const WATER_SCALE := 4  # картинка рек и озёр вчетверо подробнее карты
const RIVER_MIN_LEN := 6  # клеток: короче — ручей, на карте не рисуем
const RIVER_RADIUS_K := 0.5  # радиус реки в картинке рек = ширина реки в клетках × WATER_SCALE × это
const RIVER_RADIUS_MIN := 0.8  # самая тонкая река (радиус в пикселях картинки рек): тоньше — пропадает
const RIVER_JITTER := 0.45  # насколько точки реки сдвигаются с центра клетки (доля клетки)
const SEA_SHELF_CELLS := 9.0  # клеток: за сколько от берега море заметно темнеет
const SEA_DEPTH_RANGE := 0.5  # перепад высот дна, который считается «глубоко»
const SEA_BLUR := 8  # во сколько раз уменьшать карту глубины для размытия
const DIAG := 1.41421356  # шаг по диагонали в фаске расстояний
const MEADOW_FOREST := 0.4  # лесистость, ниже которой лес рисуется лугом
# Жаркая пустыня выше этой высоты над морем (0…1) — каменистая (хамада), ниже — пески.
# Та же граница, что у местности вблизи: середина Ecotone.HAMADA_ALT (пески в низинах, щебень на плато).
const ROCK_DESERT_ALT := 0.17

var world
var biomes := PackedByteArray()  # номер биома карты в каждой клетке
var river_cells := PackedByteArray()  # 1 — клетка реки
var water_img := PackedByteArray()  # реки 0..255, размер карты × WATER_SCALE
var rivers: Array = []  # PackedVector2Array в координатах клеток (сглаженные)
var river_ends: Array = []  # чем кончается река: sea, join, lake, end
var river_widths: Array = []  # PackedFloat32Array: ширина реки (клетки) в каждой точке rivers
var lakes: Array = []  # Vector2 — центр озера, клетки
var lake_sizes: Array = []  # радиус озера в клетках (по числу его клеток)
var lake_img := PackedByteArray()  # 255 — клетка озера (картинка размером с карту, читается B-сплайном)
var salt_img := PackedByteArray()  # 255 — клетка солёного озера (#55): другой цвет воды на карте
var sea_shape := PackedFloat32Array()  # гладкая глубина моря 0 (берег) … 1 (открытое море)


## Посчитать всё для мира w. rng — генератор для сдвига точек рек.
func build(w, rng: RandomNumberGenerator) -> void:
	world = w
	_build_biomes()
	_build_rivers(rng)
	_build_sea_shape()


## Параметры world_map.gdshader для этого мира.
func map_shader_params() -> Dictionary:
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	var cells := Vector2(w, h)
	return {
		"height_map": height_texture(),
		"biome_map": ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, biomes)),
		"water_map":
		ImageTexture.create_from_image(
			Image.create_from_data(w * WATER_SCALE, h * WATER_SCALE, false, Image.FORMAT_R8, water_img)
		),
		"map_cells": cells,
		"water_size": cells * WATER_SCALE,
		"sea_map": sea_depth_texture(),
		"lake_map": ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, lake_img)),
		"salt_lake_map": ImageTexture.create_from_image(Image.create_from_data(w, h, false, Image.FORMAT_R8, salt_img)),
		"sea_level": world.params.sea_level,
	}


## Высоты клеток (FORMAT_RF).
func height_texture() -> ImageTexture:
	var m = world.map
	return ImageTexture.create_from_image(
		Image.create_from_data(m.width, m.height, false, Image.FORMAT_RF, m.heights.to_byte_array())
	)


## Картинка гладкой глубины моря (FORMAT_RF, линейный фильтр).
func sea_depth_texture() -> ImageTexture:
	var m = world.map
	return ImageTexture.create_from_image(
		Image.create_from_data(m.width, m.height, false, Image.FORMAT_RF, sea_shape.to_byte_array())
	)


## Биомы карты из настоящих биомов генератора (WorldMap.BIOME_*). Номера карты — см. world_map.gdshader.
## Редкий лес (лесистость ниже MEADOW_FOREST) рисуем лугом, чтобы на карте были поляны и опушки.
func _build_biomes() -> void:
	var m = world.map
	var sea_level: float = world.params.sea_level
	biomes.resize(m.cell_count())
	for i in m.cell_count():
		var b: int = m.biome[i]
		var out: int = Biome.BEACH  # вода и побережье: где изрезанный берег заходит в клетку моря, будет песок
		match b:
			m.BIOME_TUNDRA:
				out = Biome.TUNDRA
			m.BIOME_TAIGA:
				out = Biome.TAIGA
			m.BIOME_MIXED_FOREST, m.BIOME_BROADLEAF_FOREST:
				out = Biome.FOREST if m.forest[i] >= MEADOW_FOREST else Biome.MEADOW
			m.BIOME_STEPPE:
				out = Biome.STEPPE
			m.BIOME_DESERT:
				out = Biome.DESERT
			m.BIOME_HOT_DESERT:
				out = Biome.ROCK_DESERT if is_rocky_desert(m.heights[i], sea_level) else Biome.DESERT
			m.BIOME_JUNGLE:
				out = Biome.JUNGLE
			m.BIOME_SAVANNA:
				out = Biome.SAVANNA
			m.BIOME_SWAMP:
				out = Biome.SWAMP
			m.BIOME_MOUNTAIN:
				out = Biome.MOUNTAIN
			m.BIOME_SNOW:
				out = Biome.SNOW
		if (m.water[i] & m.WATER_LAKE) != 0:
			out = Biome.MEADOW  # под озером — луг: у берега озера не должно быть полосы песка
			if m.is_salt_lake(i):
				out = Biome.SALT_FLAT  # у солёного озера берег — соляная корка
		elif m.salt_flat[i] == 1:
			out = Biome.SALT_FLAT  # сухое дно бессточной котловины (#55)
		biomes[i] = out


## Каменистая ли жаркая пустыня на такой высоте: пески — в низинах, щебень (хамада) — на плато.
static func is_rocky_desert(height: float, sea_level: float) -> bool:
	return (height - sea_level) / (1.0 - sea_level) >= ROCK_DESERT_ALT


## Реки и озёра генератора: каждая река — от истока по flow_to до моря, озера или другой реки.
## На карте реки — сглаженные линии, ширина по расходу воды; озёра — мягкие пятна по своим клеткам.
func _build_rivers(rng: RandomNumberGenerator) -> void:
	var m = world.map
	var n: int = m.cell_count()
	var w: int = m.width
	river_cells.resize(n)
	water_img.resize(n * WATER_SCALE * WATER_SCALE)
	# Исток — клетка реки, в которую не втекает другая клетка реки.
	var fed := PackedByteArray()
	fed.resize(n)
	for i in n:
		if (m.water[i] & m.WATER_RIVER) != 0:
			river_cells[i] = 1
			var t: int = m.flow_to[i]
			if t >= 0:
				fed[t] = 1
	var done := PackedByteArray()
	done.resize(n)
	for i in n:
		if river_cells[i] == 0 or fed[i] == 1:
			continue
		var path: Array = []
		var widths := PackedFloat32Array()
		var cur := i
		var ending := ""
		while true:
			path.append(Vector2i(cur % w, cur / w))
			widths.append(m.river_width(cur))
			if done[cur] == 1:
				ending = "join"
				break
			done[cur] = 1
			var t: int = m.flow_to[cur]
			if t < 0:
				ending = "sea"
				break
			if (m.water[t] & m.WATER_SEA) != 0 or (m.water[t] & m.WATER_LAKE) != 0:
				path.append(Vector2i(t % w, t / w))
				widths.append(widths[widths.size() - 1])
				ending = "sea" if (m.water[t] & m.WATER_SEA) != 0 else "lake"
				break
			if river_cells[t] == 0:
				ending = "end"
				break
			cur = t
		if path.size() < RIVER_MIN_LEN:
			continue
		var smooth := smooth_path(path, rng)
		river_ends.append(ending)
		if ending == "sea":
			# Устье немного заходит в море, чтобы река вблизи доходила до воды.
			var last := smooth[smooth.size() - 1]
			smooth.append(last + (last - smooth[maxi(0, smooth.size() - 4)]).normalized() * 1.5)
		rivers.append(smooth)
		var count := smooth.size()
		var point_widths := PackedFloat32Array()
		point_widths.resize(count)
		for k in range(1, count):
			# Ширина в этой точке — по клетке исходного пути (сглаживание вчетверо удлиняет путь).
			var src := clampi(int(float(k) / float(count - 1) * (path.size() - 1) + 0.5), 0, path.size() - 1)
			point_widths[k] = widths[src]
			if k == 1:
				point_widths[0] = widths[0]
			var r := maxf(widths[src] * WATER_SCALE * RIVER_RADIUS_K, RIVER_RADIUS_MIN)
			var a: Vector2 = smooth[k - 1]
			var b: Vector2 = smooth[k]
			var steps := maxi(1, int(a.distance_to(b) * WATER_SCALE))
			for q in steps:
				_stamp_disc(a.lerp(b, float(q) / steps), r)
		river_widths.append(point_widths)
	# Озёра: отдельная картинка клеток; шейдер читает её B-сплайном, и берег озера — плавная кривая.
	lake_img.resize(n)
	salt_img.resize(n)
	for i in n:
		if (m.water[i] & m.WATER_LAKE) != 0:
			lake_img[i] = 255
			if m.is_salt_lake(i):
				salt_img[i] = 255
	for f in m.features_of("lake"):
		lakes.append(Vector2(f["center"]) + Vector2(0.5, 0.5))
		lake_sizes.append(sqrt(float(f["cells"]) / PI) + 0.6)


## Сгладить ломаную по клеткам: лёгкий сдвиг точек и два прохода Чайкина.
static func smooth_path(path: Array, rng: RandomNumberGenerator) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in path.size():
		var p := Vector2(path[i]) + Vector2(0.5, 0.5)
		if i > 0 and i < path.size() - 1:
			p += Vector2(rng.randf_range(-RIVER_JITTER, RIVER_JITTER), rng.randf_range(-RIVER_JITTER, RIVER_JITTER))
		pts.append(p)
	for it in 2:
		var out := PackedVector2Array([pts[0]])
		for i in range(pts.size() - 1):
			out.append(pts[i].lerp(pts[i + 1], 0.25))
			out.append(pts[i].lerp(pts[i + 1], 0.75))
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


## Мягкий круг в картинке рек: середина края (128) ровно на радиусе r, переход шириной 2 пикселя.
## Шейдер рисует воду с середины (0.5), поэтому видимая ширина реки равна 2r.
func _stamp_disc(center_cells: Vector2, r: float) -> void:
	var m = world.map
	var ww: int = m.width * WATER_SCALE
	var wh: int = m.height * WATER_SCALE
	var c := center_cells * WATER_SCALE
	var x0 := maxi(0, int(c.x - r - 1.0))
	var x1 := mini(ww - 1, int(c.x + r + 1.0))
	var y0 := maxi(0, int(c.y - r - 1.0))
	var y1 := mini(wh - 1, int(c.y + r + 1.0))
	for y in range(y0, y1 + 1):
		for x in range(x0, x1 + 1):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			var v := int(clampf(0.5 + (r - d) * 0.5, 0.0, 1.0) * 255.0)
			var idx := y * ww + x
			if v > water_img[idx]:
				water_img[idx] = v


## Гладкая глубина моря 0..1 (0 — берег, 1 — открытое море).
## Высоты дна у генератора местами «квадратные» (ступени по участкам), поэтому цвет моря считается
## по расстоянию до суши (фаска 1 / √2) и сильно размытой настоящей глубине — изолинии получаются круглыми.
func _build_sea_shape() -> void:
	var m = world.map
	var w: int = m.width
	var h: int = m.height
	var sea: float = world.params.sea_level
	var n: int = m.cell_count()
	var dist := PackedFloat32Array()
	dist.resize(n)
	for i in n:
		dist[i] = 0.0 if m.heights[i] >= sea else 1e6
	# Два прохода фаски: сверху-слева и снизу-справа.
	for y in h:
		for x in w:
			var i := y * w + x
			if dist[i] == 0.0:
				continue
			var d := dist[i]
			if x > 0:
				d = minf(d, dist[i - 1] + 1.0)
			if y > 0:
				d = minf(d, dist[i - w] + 1.0)
				if x > 0:
					d = minf(d, dist[i - w - 1] + DIAG)
				if x < w - 1:
					d = minf(d, dist[i - w + 1] + DIAG)
			dist[i] = d
	for y in range(h - 1, -1, -1):
		for x in range(w - 1, -1, -1):
			var i := y * w + x
			if dist[i] == 0.0:
				continue
			var d := dist[i]
			if x < w - 1:
				d = minf(d, dist[i + 1] + 1.0)
			if y < h - 1:
				d = minf(d, dist[i + w] + 1.0)
				if x < w - 1:
					d = minf(d, dist[i + w + 1] + DIAG)
				if x > 0:
					d = minf(d, dist[i + w - 1] + DIAG)
			dist[i] = d
	# Настоящая глубина, размытая уменьшением картинки (дёшево и без ступеней).
	var depth := PackedFloat32Array()
	depth.resize(n)
	for i in n:
		depth[i] = clampf((sea - m.heights[i]) / SEA_DEPTH_RANGE, 0.0, 1.0)
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RF, depth.to_byte_array())
	img.resize(maxi(1, w / SEA_BLUR), maxi(1, h / SEA_BLUR), Image.INTERPOLATE_BILINEAR)
	img.resize(w, h, Image.INTERPOLATE_CUBIC)
	var blurred := img.get_data().to_float32_array()
	sea_shape.resize(n)
	for i in n:
		if dist[i] == 0.0:
			sea_shape[i] = 0.0
			continue
		var shelf := 1.0 - exp(-dist[i] / SEA_SHELF_CELLS)
		sea_shape[i] = clampf(maxf(shelf * 0.85, blurred[i]), 0.0, 1.0)

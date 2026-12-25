extends RefCounted
## Процедурные текстуры из шума для 3D-карты (перенесено из пробы 3D, probe3d/scripts/tex.gd). Делаются сразу
## (не в потоке, как NoiseTexture2D), поэтому готовы к первому кадру и одинаковы при одном seed.


static func _noise(seed_value: int, freq: float, octaves: int) -> FastNoiseLite:
	var fn := FastNoiseLite.new()
	fn.seed = seed_value
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = freq
	fn.fractal_octaves = octaves
	return fn


## Бесшовный шум 0..1 в канале R (и G, B) с mip-уровнями.
static func noise(seed_value: int, size: int, freq: float, octaves: int) -> ImageTexture:
	var img := _noise(seed_value, freq, octaves).get_seamless_image(size, size)
	img.convert(Image.FORMAT_RGBA8)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Бесшовная карта нормалей из шума (как рельеф: светлое — выпуклое).
static func noise_normal(seed_value: int, size: int, freq: float, octaves: int, strength: float) -> ImageTexture:
	var img := _noise(seed_value, freq, octaves).get_seamless_image(size, size)
	img.convert(Image.FORMAT_RGBA8)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

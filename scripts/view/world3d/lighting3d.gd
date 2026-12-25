extends RefCounted
## Свет и атмосфера 3D-карты мира (#217; перенесено из пробы 3D, probe3d/scripts/lighting.gd, настрой «день»):
## низкое солнце, мягкие тени (4 каскада), HDRI-небо (повёрнуто солнцем к нашему свету), дымка, SSAO, свечение.
## Дальность теней и густота дымки зависят от высоты камеры (world3d_view.gd, set_distance).

const HDRI := "res://assets/world3d/hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr"
const PANORAMA_OFFSET := 0.65  # сдвиг панорамы Godot относительно направления на солнце (подобран в пробе)
const SKY_ENERGY := 0.55
const SUN_ELEV := 24.0
const SUN_AZIM := 140.0
const SUN_COLOR := Color(1.0, 0.9, 0.76)
const SUN_ENERGY := 2.2
const FOG_COLOR := Color(0.70, 0.77, 0.85)
const FOG_PER_DISTANCE := 0.2  # густота дымки × расстояние камеры (как в пробе: 0,0011 на 190 единицах)
const FOG_AERIAL := 0.25
const AMBIENT_ENERGY := 0.9
const SHADOW_PER_DISTANCE := 2.4  # дальность теней — столько расстояний камеры
const SHADOW_MAX := 3000.0

var sun: DirectionalLight3D
var env: Environment


## Солнце и окружение — детьми root.
func setup(root: Node3D) -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = SUN_COLOR
	sun.light_energy = SUN_ENERGY
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.2  # мягкие края теней
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.rotation_degrees = Vector3(-SUN_ELEV, SUN_AZIM, 0.0)
	root.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.30, 0.48, 0.74)
	sky_mat.sky_horizon_color = Color(0.72, 0.78, 0.84)
	sky_mat.ground_horizon_color = Color(0.58, 0.60, 0.58)
	sky_mat.ground_bottom_color = Color(0.35, 0.36, 0.35)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var sky_rot := 0.0
	var tex = load(HDRI) if ResourceLoader.exists(HDRI) else null
	if tex is Texture2D:
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = tex
		pano.energy_multiplier = SKY_ENERGY
		sky.sky_material = pano
		sky_rot = _sky_rotation(tex.get_image(), SUN_AZIM)
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3(0.0, sky_rot, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = AMBIENT_ENERGY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = FOG_COLOR
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.1
	env.fog_aerial_perspective = FOG_AERIAL
	env.fog_sky_affect = 0.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)


## Дальность теней и густота дымки по расстоянию камеры до точки взгляда (единицы рельефа).
func set_distance(d: float, view_mul: float) -> void:
	sun.directional_shadow_max_distance = minf(d * SHADOW_PER_DISTANCE * view_mul, SHADOW_MAX)
	env.fog_density = FOG_PER_DISTANCE / maxf(d, 1.0) / view_mul
	env.ssao_radius = clampf(d * 0.008, 1.0, 8.0)


## Поворот панорамы: ищем самый яркий пиксель (солнце) и разворачиваем небо по азимуту к sun_azim.
static func _sky_rotation(img: Image, sun_azim: float) -> float:
	if img == null or img.is_empty():
		return 0.0
	var small := img.duplicate() as Image
	if small.is_compressed():
		small.decompress()
	small.resize(256, 128, Image.INTERPOLATE_BILINEAR)
	var best := -1.0
	var bx := 0
	for y in 64:
		for x in 256:
			var c := small.get_pixel(x, y)
			var l := c.r + c.g + c.b
			if l > best:
				best = l
				bx = x
	var u := (bx + 0.5) / 256.0
	return deg_to_rad(sun_azim) - u * TAU + PANORAMA_OFFSET

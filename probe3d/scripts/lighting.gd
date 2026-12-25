extends RefCounted
## Свет и атмосфера пробы: низкое солнце, мягкие тени, небо, дымка (туман с воздушной перспективой),
## SSAO, свечение. Настрои: день (средний масштаб, как макет региона), вечер (поселение вблизи),
## утро (#220: низкое солнце с востока, туман в низинах) и ночь (#220: луна, звёздное небо, огонь в проёмах).
## Туман по высоте (fog_height) — дымка в долинах и у леса в низинах: высота задаётся отдельно для
## региона и поселения (у них разный масштаб высот), см. setup(..., fog_floor).

const Photo := preload("res://scripts/photo.gd")

## Сдвиг панорамы Godot относительно направления на солнце (подобран по кадру, см. _sky_rotation).
const PANORAMA_OFFSET := 0.65

const DAY := {
	"hdri": "res://assets/hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr",
	"sky_energy": 0.55,
	"sun_elev": 24.0,
	"sun_azim": 140.0,
	"sun_color": Color(1.0, 0.9, 0.76),
	"sun_energy": 2.2,
	"sky_top": Color(0.30, 0.48, 0.74),
	"sky_horizon": Color(0.72, 0.78, 0.84),
	"ground_horizon": Color(0.58, 0.60, 0.58),
	"fog_color": Color(0.70, 0.77, 0.85),
	"fog_density": 0.0011,
	"fog_aerial": 0.25,
	"fog_height_density": 0.04,  # лёгкая дымка в долинах
	"ambient_energy": 0.9,
	"exposure": 1.0,
}

## Утро: солнце только встало на востоке, розово-золотой свет, холодные голубые тени, туман лежит в низинах.
const MORNING := {
	"hdri": "res://assets/hdri/qwantani_sunset_puresky_1k.hdr",
	"sky_energy": 0.4,
	"sun_elev": 9.0,
	"sun_azim": 75.0,
	"sun_color": Color(1.0, 0.78, 0.62),
	"sun_energy": 2.0,
	"ambient_color": Color(0.55, 0.64, 0.80),
	"sky_top": Color(0.36, 0.48, 0.70),
	"sky_horizon": Color(0.95, 0.78, 0.66),
	"ground_horizon": Color(0.55, 0.50, 0.46),
	"fog_color": Color(0.80, 0.80, 0.82),
	"fog_density": 0.0016,
	"fog_aerial": 0.35,
	"fog_height_density": 0.16,  # туман стелется у земли
	"fog_height_extra": 0.9,  # туман выше дна низин на столько (единиц сцены, до масштаба)
	"sun_scatter": 0.35,
	"ambient_energy": 0.75,
	"exposure": 1.05,
}

## Ночь: свет луны (холодный, слабый), звёздное небо, тёплый огонь костра и дверных проёмов.
const NIGHT := {
	"night_sky": true,
	"sun_elev": 32.0,
	"sun_azim": 210.0,
	"sun_color": Color(0.62, 0.72, 1.0),
	"sun_energy": 0.32,
	"ambient_color": Color(0.20, 0.26, 0.42),
	"sky_top": Color(0.02, 0.03, 0.07),
	"sky_horizon": Color(0.07, 0.08, 0.12),
	"ground_horizon": Color(0.02, 0.02, 0.03),
	"fog_color": Color(0.05, 0.07, 0.12),
	"fog_density": 0.0022,
	"fog_aerial": 0.2,
	"fog_height_density": 0.12,
	"ambient_energy": 0.35,
	"exposure": 1.5,
	"glow_intensity": 0.8,
}

const EVENING := {
	"hdri": "res://assets/hdri/qwantani_sunset_puresky_1k.hdr",
	"sky_energy": 0.45,
	"sun_elev": 13.0,
	"sun_azim": 278.0,
	"sun_color": Color(1.0, 0.80, 0.60),
	"sun_energy": 2.3,
	"ambient_color": Color(0.50, 0.58, 0.72),
	"sky_top": Color(0.28, 0.38, 0.60),
	"sky_horizon": Color(0.96, 0.70, 0.48),
	"ground_horizon": Color(0.55, 0.45, 0.38),
	"fog_color": Color(0.86, 0.68, 0.52),
	"fog_density": 0.0018,
	"fog_aerial": 0.3,
	"sun_scatter": 0.25,
	"ambient_energy": 0.7,
	"exposure": 1.05,
}


## Настрой по имени (--light=day|morning|evening|night); неизвестное имя — fallback.
static func preset(name: String, fallback: Dictionary) -> Dictionary:
	return {"day": DAY, "morning": MORNING, "evening": EVENING, "night": NIGHT}.get(name, fallback)


## fog_floor — высота дна низин сцены (туман по высоте лежит до fog_floor + fog_height_extra × scale_y).
static func setup(root: Node3D, preset: Dictionary, shadow_distance: float, fog_floor := 0.5, scale_y := 1.0) -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = preset.sun_color
	sun.light_energy = preset.sun_energy
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.2  # мягкие края теней
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = shadow_distance
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.rotation_degrees = Vector3(-preset.sun_elev, preset.sun_azim, 0.0)
	root.add_child(sun)

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = preset.sky_top
	sky_mat.sky_horizon_color = preset.sky_horizon
	sky_mat.ground_horizon_color = preset.ground_horizon
	sky_mat.ground_bottom_color = preset.ground_horizon.darkened(0.4)
	sky_mat.sky_curve = 0.12
	sky_mat.sun_angle_max = 8.0
	sky_mat.sun_curve = 0.08
	var sky := Sky.new()
	sky.sky_material = sky_mat
	# HDRI-небо Poly Haven (#198): свет и отражения от настоящего неба; поворачиваем так, чтобы солнце
	# панорамы совпало с нашим DirectionalLight. Без файла остаётся процедурное небо.
	var sky_rot := 0.0
	if preset.get("night_sky", false):
		var night_mat := ShaderMaterial.new()
		night_mat.shader = load("res://shaders/night_sky.gdshader")
		sky.sky_material = night_mat
	elif preset.has("hdri"):
		var img := Photo.hdri(preset.hdri)
		if img != null and not img.is_empty():
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = ImageTexture.create_from_image(img)
			pano.energy_multiplier = preset.sky_energy
			sky.sky_material = pano
			sky_rot = _sky_rotation(img, preset.sun_azim)
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.sky_rotation = Vector3(0.0, sky_rot, 0.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = preset.ambient_energy
	if preset.has("ambient_color"):
		# холодные тени при тёплом солнце: половина рассеянного света — от неба, половина — голубоватая
		env.ambient_light_color = preset.ambient_color
		env.ambient_light_sky_contribution = 0.5
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = preset.exposure
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.glow_enabled = true
	env.glow_intensity = preset.get("glow_intensity", 0.35)
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = preset.fog_color
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = preset.get("sun_scatter", 0.1)
	env.fog_density = preset.fog_density
	env.fog_aerial_perspective = preset.fog_aerial
	env.fog_sky_affect = 0.4 if not preset.get("night_sky", false) else 0.1
	# туман по высоте: гуще ниже fog_height (дымка в долинах, туман у земли утром)
	env.fog_height = fog_floor + preset.get("fog_height_extra", 0.6) * scale_y
	env.fog_height_density = preset.get("fog_height_density", 0.0) / scale_y
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	return sun


## Поворот панорамы: ищем самый яркий пиксель (солнце) и разворачиваем небо по азимуту к sun_azim.
static func _sky_rotation(img: Image, sun_azim: float) -> float:
	var small := img.duplicate() as Image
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

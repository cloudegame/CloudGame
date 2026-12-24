extends RefCounted
## Свет и атмосфера пробы: низкое солнце, мягкие тени, небо, дымка (туман с воздушной перспективой),
## SSAO, свечение. Два настроя: день (средний масштаб, как макет региона) и вечер (поселение вблизи).

const DAY := {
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
	"ambient_energy": 0.9,
	"exposure": 1.0,
}

const EVENING := {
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


static func setup(root: Node3D, preset: Dictionary, shadow_distance: float) -> DirectionalLight3D:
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

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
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
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = preset.fog_color
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = preset.get("sun_scatter", 0.1)
	env.fog_density = preset.fog_density
	env.fog_aerial_perspective = preset.fog_aerial
	env.fog_sky_affect = 0.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	return sun

extends RefCounted
## Свет и атмосфера 3D-карты мира (#217, #230; перенесено из пробы 3D, probe3d/scripts/lighting.gd): солнце
## с мягкими тенями (4 каскада), небо, дымка, SSAO, свечение. Смена суток (#230): настрои пробы — ночь, утро,
## день, вечер — плавно смешиваются по часу декоративного цикла карты (day_cycle.gd, set_hour): утром низкое
## солнце с востока и туман в низинах, днём — как раньше, вечером — тёплый закат, ночью — луна, звёзды,
## Млечный Путь (небо — sky_cycle.gdshader: дневная и закатная HDRI-панорамы и ночное небо).
## Дальность теней и густота дымки зависят от высоты камеры (world3d_view.gd, set_distance).

const HDRI_DAY := "res://assets/world3d/hdri/kloofendal_48d_partly_cloudy_puresky_1k.hdr"
const HDRI_DUSK := "res://assets/world3d/hdri/qwantani_sunset_puresky_1k.hdr"
const SKY_SHADER := preload("res://assets/shaders/world3d/sky_cycle.gdshader")
const FOG_PER_DISTANCE := 0.2  # густота дымки днём × расстояние камеры (как в пробе: 0,0011 на 190 единицах)
const SHADOW_PER_DISTANCE := 2.4  # дальность теней — столько расстояний камеры
const SHADOW_MAX := 3000.0
## Туман по высоте (как setup пробы с fog_floor и scale_y региона): дымка лежит до дна низин + extra × FOG_SCALE_Y.
## Дно низин — высота земли под точкой взгляда минус FOG_BELOW_LOOK (в горах туман заполняет долины ниже).
const FOG_FLOOR_MIN := 1.0
const FOG_BELOW_LOOK := 2.0
const FOG_SCALE_Y := 4.0
const HOUR_EPS := 0.02  # свет меняется, когда час сдвинулся хотя бы на столько (небо не пересчитывается каждый кадр)

## Настрои пробы (#220) — числа те же; sky — веса неба: day, dusk (закатная панорама), остальное — ночь.
const DAY := {
	"sky": Vector2(1.0, 0.0),
	"sun_elev": 24.0,
	"sun_azim": 140.0,
	"sun_color": Color(1.0, 0.9, 0.76),
	"sun_energy": 2.2,
	"ambient_color": Color(0.72, 0.78, 0.84),
	"ambient_sky": 1.0,
	"fog_color": Color(0.70, 0.77, 0.85),
	"fog_density": 0.0011,
	"fog_aerial": 0.25,
	"fog_height_density": 0.04,
	"fog_height_extra": 0.6,
	"sun_scatter": 0.1,
	"ambient_energy": 0.9,
	"exposure": 1.0,
	"glow_intensity": 0.35,
	"river_sky": Color(0.62, 0.72, 0.82),
}
const MORNING := {
	"sky": Vector2(0.0, 1.0),
	"sun_elev": 9.0,
	"sun_azim": 75.0,
	"sun_color": Color(1.0, 0.78, 0.62),
	"sun_energy": 2.0,
	"ambient_color": Color(0.55, 0.64, 0.80),
	"ambient_sky": 0.5,
	"fog_color": Color(0.86, 0.80, 0.76),
	"fog_density": 0.0011,
	"fog_aerial": 0.3,
	"fog_height_density": 2.0,  # туман лежит в низинах (Godot: 1 − exp((y − fog_height) × плотность))
	"fog_height_extra": 0.4,
	"sun_scatter": 0.35,
	"ambient_energy": 0.75,
	"exposure": 1.05,
	"glow_intensity": 0.35,
	"river_sky": Color(0.80, 0.72, 0.66),
}
const EVENING := {
	"sky": Vector2(0.0, 1.0),
	"sun_elev": 13.0,
	"sun_azim": 278.0,
	"sun_color": Color(1.0, 0.80, 0.60),
	"sun_energy": 2.3,
	"ambient_color": Color(0.50, 0.58, 0.72),
	"ambient_sky": 0.5,
	"fog_color": Color(0.86, 0.68, 0.52),
	"fog_density": 0.0018,
	"fog_aerial": 0.3,
	"fog_height_density": 0.06,
	"fog_height_extra": 0.6,
	"sun_scatter": 0.25,
	"ambient_energy": 0.7,
	"exposure": 1.05,
	"glow_intensity": 0.35,
	"river_sky": Color(0.86, 0.66, 0.50),
}
const NIGHT := {
	"sky": Vector2(0.0, 0.0),
	"sun_elev": 11.0,  # луна невысоко: видна над горизонтом в кадре world3d_night
	"sun_azim": 210.0,
	"sun_color": Color(0.62, 0.72, 1.0),
	"sun_energy": 0.32,
	"ambient_color": Color(0.20, 0.26, 0.42),
	"ambient_sky": 0.5,
	"fog_color": Color(0.05, 0.07, 0.12),
	"fog_density": 0.0022,
	"fog_aerial": 0.2,
	"fog_height_density": 0.12,
	"fog_height_extra": 0.6,
	"sun_scatter": 0.1,
	"ambient_energy": 0.35,
	"exposure": 1.5,
	"glow_intensity": 0.8,
	"river_sky": Color(0.06, 0.08, 0.13),
}
## Сутки: [час, настрой]. Между соседними — плавный переход (сумерки — как в day_cycle.gd: темнеет 18,5–21,5,
## светает 4,5–7).
const KEYS := [
	[0.0, "night"],
	[4.5, "night"],
	[6.0, "morning"],
	[8.0, "day"],
	[16.5, "day"],
	[19.2, "evening"],
	[21.5, "night"],
	[24.0, "night"],
]
const PRESETS := {"day": DAY, "morning": MORNING, "evening": EVENING, "night": NIGHT}

var sun: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var river_mat: ShaderMaterial  # отражение неба в реках (цвет по часу), задаёт world3d_view.gd
var hour := 12.0
var relief_k := 1.0  # сплющивание рельефа к бумаге: туман по высоте опускается вместе с ним
var fog_floor := FOG_FLOOR_MIN  # дно низин (высота рельефа без сплющивания), задаёт set_ground
var mood := DAY  # текущий смешанный настрой
var _hour_set := -100.0
var _fog_mul := 1.0  # густота дымки по расстоянию камеры (set_distance)


## Солнце и окружение — детьми root.
func setup(root: Node3D) -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.2  # мягкие края теней
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	root.add_child(sun)

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	for pair in [["day", HDRI_DAY], ["dusk", HDRI_DUSK]]:
		var tex = load(pair[1]) if ResourceLoader.exists(pair[1]) else null
		if tex is Texture2D:
			sky_mat.set_shader_parameter(pair[0] + "_pano", tex)
			sky_mat.set_shader_parameter(pair[0] + "_sun_u", sun_u(tex.get_image()))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.2
	env.ssao_power = 1.6
	env.glow_enabled = true
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_energy = 1.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.06
	env.adjustment_contrast = 1.04
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	set_hour(hour, true)


## Настрой часа h: смесь двух соседних настроев KEYS (числа и цвета — линейно, переход плавный по smoothstep).
static func mood_at(h: float) -> Dictionary:
	h = fposmod(h, 24.0)
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= a[0] and h <= b[0]:
			var t := smoothstep(a[0], b[0], h) if b[0] > a[0] else 0.0
			return blend(PRESETS[a[1]], PRESETS[b[1]], t)
	return NIGHT


## Смесь настроев p и q с долей t от q.
static func blend(p: Dictionary, q: Dictionary, t: float) -> Dictionary:
	var res := {}
	for key in p:
		var a = p[key]
		var b = q[key]
		if a is float:
			res[key] = lerpf(a, b, t)
		else:
			res[key] = a.lerp(b, t)  # Color, Vector2
	# азимут солнца — через ближнюю сторону круга
	var da := wrapf(float(q.sun_azim) - float(p.sun_azim), -180.0, 180.0)
	res["sun_azim"] = float(p.sun_azim) + da * t
	return res


## Час цикла дня и ночи (0…24): свет, небо, дымка. force — пересчитать, даже если час почти тот же.
func set_hour(h: float, force := false) -> void:
	hour = fposmod(h, 24.0)
	if not force and absf(wrapf(hour - _hour_set, -12.0, 12.0)) < HOUR_EPS:
		return
	_hour_set = hour
	mood = mood_at(hour)
	sun.light_color = mood.sun_color
	sun.light_energy = mood.sun_energy
	sun.rotation_degrees = Vector3(-mood.sun_elev, mood.sun_azim, 0.0)
	var sky_w: Vector2 = mood.sky
	sky_mat.set_shader_parameter("day_k", sky_w.x)
	sky_mat.set_shader_parameter("dusk_k", sky_w.y)
	sky_mat.set_shader_parameter("sun_dir", sun_direction(mood.sun_elev, mood.sun_azim))
	env.ambient_light_color = mood.ambient_color
	env.ambient_light_sky_contribution = mood.ambient_sky
	env.ambient_light_energy = mood.ambient_energy
	env.tonemap_exposure = mood.exposure
	env.glow_intensity = mood.glow_intensity
	env.fog_light_color = mood.fog_color
	env.fog_sun_scatter = mood.sun_scatter
	env.fog_aerial_perspective = mood.fog_aerial
	env.fog_sky_affect = lerpf(0.1, 0.4, clampf(sky_w.x + sky_w.y, 0.0, 1.0))
	if river_mat != null:
		river_mat.set_shader_parameter("sky_color", mood.river_sky)
	_apply_fog()


## Доля ночи 0…1 (свет — луна, небо — звёзды).
func night_amount() -> float:
	var sky_w: Vector2 = mood.sky
	return clampf(1.0 - sky_w.x - sky_w.y, 0.0, 1.0)


## Направление на солнце (единичный вектор к свету) по высоте и азимуту в градусах (как rotation_degrees солнца).
static func sun_direction(elev: float, azim: float) -> Vector3:
	var b := Basis.from_euler(Vector3(deg_to_rad(-elev), deg_to_rad(azim), 0.0))
	return b.z.normalized()


## Дальность теней и густота дымки по расстоянию камеры до точки взгляда (единицы рельефа).
func set_distance(d: float, view_mul: float) -> void:
	sun.directional_shadow_max_distance = minf(d * SHADOW_PER_DISTANCE * view_mul, SHADOW_MAX)
	_fog_mul = FOG_PER_DISTANCE / maxf(d, 1.0) / view_mul / float(DAY.fog_density)
	env.ssao_radius = clampf(d * 0.008, 1.0, 8.0)
	_apply_fog()


## Высота земли под точкой взгляда (без сплющивания): от неё — дно низин для тумана по высоте.
func set_ground(h: float) -> void:
	fog_floor = maxf(h - FOG_BELOW_LOOK, FOG_FLOOR_MIN)


func _apply_fog() -> void:
	env.fog_density = float(mood.fog_density) * _fog_mul
	var k := maxf(relief_k, 0.05)
	env.fog_height = (fog_floor + float(mood.fog_height_extra) * FOG_SCALE_Y) * k
	env.fog_height_density = float(mood.fog_height_density) / FOG_SCALE_Y / k


## Где на панораме солнце: доля ширины самого яркого пикселя верхней половины.
static func sun_u(img: Image) -> float:
	if img == null or img.is_empty():
		return 0.5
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
	return (bx + 0.5) / 256.0

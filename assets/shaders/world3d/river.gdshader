// Река 3D-карты мира (#217, #230): перенесено из пробы 3D (probe3d/shaders/river.gdshader, после #220).
// Лента вдоль русла. UV.x — поперёк (0…1), UV.y — вдоль (единицы пути от истока, chunk_mesh.gd).
// У берегов мельче и светлее (видно дно), на стремнине темнее и быстрее; полосы пены и ряби вдоль течения;
// отражение неба по углу взгляда (Френель). Вдали (calm_far) рябь, блик и пена гаснут: узкая река карты мира
// под острым углом отражала бы яркое небо белой лентой.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.30, 0.50, 0.46);
uniform vec3 deep_color : source_color = vec3(0.10, 0.27, 0.32);
uniform vec3 sky_color : source_color = vec3(0.62, 0.72, 0.82);  // отражение неба (днём; ночью — темнее)
uniform float flow_speed = 0.35;
uniform vec2 calm_far = vec2(120.0, 450.0);

void fragment() {
	float centre = 1.0 - abs(UV.x - 0.5) * 2.0;  // 1 на стремнине, 0 у берега
	float speed = flow_speed * mix(0.45, 1.2, centre);  // у берегов течение медленнее
	vec2 flow = vec2(UV.x * 0.6, UV.y * 0.18 - TIME * speed);
	vec3 n1 = texture(wave_normal, flow).rgb;
	vec3 n2 = texture(wave_normal, flow * 1.9 + vec2(0.3, -TIME * speed * 0.6)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	float calm = smoothstep(calm_far.x, calm_far.y, -VERTEX.z);
	NORMAL_MAP_DEPTH = mix(0.35, 0.7, centre) * mix(1.0, 0.15, calm);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	view.xyz /= view.w;
	float wd = max(VERTEX.z - view.z, 0.0);
	float k = 1.0 - exp(-wd * 1.4);
	vec3 below = texture(screen_tex, SCREEN_UV + (NORMAL_MAP.xy - 0.5) * 0.01).rgb;
	vec3 water = mix(shallow_color, deep_color, smoothstep(0.2, 1.0, centre) * 0.7 + k * 0.3);
	vec3 col = mix(below * vec3(0.75, 0.85, 0.8), water, smoothstep(0.0, 0.7, k));
	// отражение неба: чем положе взгляд, тем больше; вдали — меньше (белая лента)
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	col = mix(col, sky_color, fres * 0.55 * (1.0 - calm) * smoothstep(0.2, 0.8, k));
	// пена у берегов и полосы ряби вдоль течения (вытянуты по UV.y)
	float edge = 1.0 - smoothstep(0.0, 0.35, wd);
	float fn = texture(foam_noise, flow * 2.0).r;
	float lines = texture(foam_noise, vec2(UV.x * 1.7, UV.y * 0.05 - TIME * speed * 0.25)).r;
	float streak = smoothstep(0.62, 0.78, lines) * smoothstep(0.35, 0.7, fn) * centre * 0.35;
	col = mix(col, vec3(0.85, 0.88, 0.85), max(edge * smoothstep(0.45, 0.7, fn) * 0.5, streak) * (1.0 - calm));
	ALBEDO = col;
	// мелкая (узкая) вода и даль почти не отражают небо
	ROUGHNESS = mix(mix(0.12, 0.05, centre), 0.7, calm);
	SPECULAR = mix(0.5, 0.04, calm) * mix(0.25, 1.0, smoothstep(0.2, 0.8, k));
	float side = 1.0 - smoothstep(0.42, 0.5, abs(UV.x - 0.5));
	ALPHA = smoothstep(0.0, 0.08, wd) * side;
}

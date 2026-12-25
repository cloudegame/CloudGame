// 3D-карта мира (217): перенесено из пробы 3D (probe3d/shaders); пены и блеска меньше — реки карты мира мельче.
// Река: лента вдоль русла. UV.x — поперёк (0..1), UV.y — вдоль (метры). Течение — бегущие нормали.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.30, 0.50, 0.46);
uniform vec3 deep_color : source_color = vec3(0.10, 0.27, 0.32);
// вдали (и под острым углом) узкая река отражала яркое небо — белая лента: рябь, блик и пена гаснут с расстоянием
uniform vec2 calm_far = vec2(120.0, 450.0);

void fragment() {
	vec2 flow = vec2(UV.x * 0.6, UV.y * 0.18 - TIME * 0.35);
	vec3 n1 = texture(wave_normal, flow).rgb;
	vec3 n2 = texture(wave_normal, flow * 1.9 + vec2(0.3, -TIME * 0.2)).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	float calm = smoothstep(calm_far.x, calm_far.y, -VERTEX.z);
	NORMAL_MAP_DEPTH = mix(0.5, 0.1, calm);
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	view.xyz /= view.w;
	float wd = max(VERTEX.z - view.z, 0.0);
	float k = 1.0 - exp(-wd * 1.4);
	vec3 below = texture(screen_tex, SCREEN_UV + (NORMAL_MAP.xy - 0.5) * 0.01).rgb;
	vec3 col = mix(below * 0.8, mix(shallow_color, deep_color, k), smoothstep(0.0, 0.7, k));
	float edge = 1.0 - smoothstep(0.0, 0.35, wd);
	float fn = texture(foam_noise, flow * 2.0).r;
	col = mix(col, vec3(0.85, 0.88, 0.85), edge * smoothstep(0.45, 0.7, fn) * 0.3 * (1.0 - calm));
	ALBEDO = col;
	// мелкая (узкая) вода и даль почти не отражают небо: под острым углом блик давал белую ленту
	ROUGHNESS = mix(0.3, 0.7, calm);
	SPECULAR = mix(0.25, 0.04, calm) * mix(0.25, 1.0, smoothstep(0.2, 0.8, k));
	float side = 1.0 - smoothstep(0.42, 0.5, abs(UV.x - 0.5));
	ALPHA = smoothstep(0.0, 0.08, wd) * side;
}

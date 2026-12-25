// Дымки над поселениями 3D-карты мира (#218): полоса от точки в основании (все 4 вершины в одной точке,
// UV — угол полосы) разворачивается к камере, клонится по ветру; шум поднимается вверх, дым тает к верху.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float height = 7.0;  // высота столба, единицы
uniform float width = 1.3;  // ширина у основания
uniform float spread = 2.2;  // во столько раз шире вверху
uniform vec2 wind = vec2(1.6, 0.6);  // снос верхушки, единицы
uniform float opacity = 0.55;
uniform vec3 smoke_color : source_color = vec3(0.78, 0.77, 0.74);

varying float seed;

void vertex() {
	vec3 base = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	seed = UV2.x;
	float t = 1.0 - UV.y;  // 0 — основание, 1 — верх
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z) + vec3(1e-4, 0.0, 0.0));
	float w = width * mix(1.0, spread, t);
	vec3 wp = base + right * (UV.x - 0.5) * w + vec3(wind.x * t * t, height * t, wind.y * t * t);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wp, 1.0);
}

void fragment() {
	float t = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float n1 = texture(noise_tex, vec2(UV.x * 0.35 + seed * 7.0, t * 0.6 - TIME * 0.05 + seed)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 0.9 + seed * 3.0, t * 1.6 - TIME * 0.11)).r;
	float core = 1.0 - smoothstep(0.15, 0.95, abs(x + (n1 - 0.5) * 0.9));
	float a = core * smoothstep(0.0, 0.1, t) * (1.0 - smoothstep(0.3, 1.0, t)) * (0.45 + n2 * 0.8);
	ALBEDO = smoke_color * mix(0.85, 1.05, t);
	ALPHA = clamp(a * opacity, 0.0, 1.0);
}

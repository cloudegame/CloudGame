// Языки пламени костра: светящиеся билборды с мерцанием.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(noise_tex, vec2(UV.x * 0.6 + seed, UV.y * 0.5 + TIME * 0.6)).r;
	float shape = 1.0 - length(vec2(p.x * (1.2 + (1.0 - UV.y) * 1.2), (p.y - 0.2) * 0.8));
	float k = smoothstep(0.0, 0.5, shape + (n - 0.5) * 0.7 * (1.2 - UV.y));
	vec3 c = mix(vec3(1.0, 0.35, 0.05), vec3(1.0, 0.85, 0.45), smoothstep(0.3, 0.9, k));
	ALBEDO = c * k * 3.0;
}

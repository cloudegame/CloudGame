// 3D-карта мира (217): перенесено из пробы 3D (probe3d/shaders), формулы те же.
// Облако-билборд: мягкое пятно из шума, освещённое сверху, с тенью снизу.
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 lit_color : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 shade_color : source_color = vec3(0.62, 0.68, 0.78);
uniform float opacity = 0.85;
uniform float seed = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0, 0, 0), vec4(0, length(MODEL_MATRIX[1].xyz), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n1 = texture(noise_tex, UV * 0.7 + vec2(seed, TIME * 0.003)).r;
	float n2 = texture(noise_tex, UV * 1.9 + vec2(seed * 2.0, 0.0)).r;
	float shape = 1.0 - length(p * vec2(1.0, 1.7) + vec2(0.0, 0.25));
	float dens = smoothstep(0.0, 0.55, shape + (n1 - 0.5) * 0.9 + (n2 - 0.5) * 0.35);
	vec3 c = mix(shade_color, lit_color, smoothstep(-0.6, 0.5, -p.y + (n2 - 0.5) * 0.8));
	ALBEDO = c;
	ALPHA = dens * opacity;
}

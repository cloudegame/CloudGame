// Вода у поселения вблизи (#219): море, озеро, река — гладь с рябью по шуму нормалей, отражение неба по углу
// взгляда, у берега светлее (мелко). Течение реки — flow (м/с вдоль UV.x ленты; у моря и озера — 0).
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.04, 0.11, 0.12);
uniform vec3 shallow_color : source_color = vec3(0.16, 0.24, 0.20);
uniform float flow = 0.0;
uniform float opacity = 0.88;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 drift = flow > 0.0 ? vec2(-TIME * flow * 0.08, 0.0) : vec2(TIME * 0.01, TIME * 0.006);
	vec2 uv1 = (flow > 0.0 ? UV : wpos.xz * 0.06) + drift;
	vec2 uv2 = wpos.xz * 0.023 - vec2(TIME * 0.004, -TIME * 0.007);
	vec3 n1 = texture(wave_normal, uv1).rgb;
	vec3 n2 = texture(wave_normal, uv2).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	NORMAL_MAP_DEPTH = 0.6;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float edge = flow > 0.0 ? smoothstep(0.0, 0.35, min(UV.y, 1.0 - UV.y)) : 1.0;
	ALBEDO = mix(shallow_color, deep_color, edge);
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
	ALPHA = mix(opacity * 0.75, 1.0, fres) * mix(0.7, 1.0, edge);
}

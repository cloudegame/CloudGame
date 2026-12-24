// Земля поселения: трава, утоптанная земля, колеи и лужи, грядки. Маска — текстура из кода:
// R — утоптанная земля, G — грядки, B — лужи, A — колея/тропа.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float ground_size = 120.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float nz(vec2 p) { return texture(noise_tex, p).r; }

void fragment() {
	vec2 uv = wpos.xz / ground_size + 0.5;
	vec4 m = texture(mask_tex, uv);
	float n_big = nz(wpos.xz * 0.02);
	float n_mid = nz(wpos.xz * 0.13);
	float n_fine = nz(wpos.xz * 1.1);
	float n_grit = nz(wpos.xz * 4.3);
	// трава (под травинками — темнее, с проплешинами)
	vec3 grass = mix(vec3(0.17, 0.24, 0.08), vec3(0.32, 0.34, 0.14), smoothstep(0.3, 0.7, n_big + (n_mid - 0.5) * 0.4));
	grass *= 0.8 + n_fine * 0.35;
	// утоптанная земля: бурая, с камешками и тёмными пятнами
	vec3 dirt = mix(vec3(0.31, 0.24, 0.16), vec3(0.43, 0.34, 0.24), n_mid) * (0.82 + n_grit * 0.3);
	dirt = mix(dirt, vec3(0.24, 0.18, 0.12), smoothstep(0.6, 0.75, n_fine) * 0.5);
	float dirt_k = smoothstep(0.25, 0.65, m.r + (n_fine - 0.5) * 0.45);
	vec3 col = mix(grass, dirt, dirt_k);
	// колеи и тропы — темнее и глаже
	float rut = m.a * smoothstep(0.3, 0.7, n_fine + 0.2);
	col = mix(col, dirt * 0.75, rut * 0.7);
	// грядки: рыхлая тёмная земля рядами
	float rows = sin(wpos.x * 5.0 + wpos.z * 0.6) * 0.5 + 0.5;
	vec3 bed = mix(vec3(0.20, 0.14, 0.09), vec3(0.30, 0.22, 0.14), rows) * (0.85 + n_grit * 0.25);
	col = mix(col, bed, smoothstep(0.4, 0.6, m.g));
	// лужи: тёмная мокрая кайма и гладкая вода, отражающая небо
	float wet = smoothstep(0.2, 0.55, m.b + (n_mid - 0.5) * 0.5);
	float pool = smoothstep(0.55, 0.75, m.b + (n_mid - 0.5) * 0.5);
	col = mix(col, col * 0.55, wet);
	col = mix(col, vec3(0.16, 0.15, 0.13), pool);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.95, 0.85, dirt_k), 0.04, pool);
	SPECULAR = mix(0.3, 0.7, pool);
	NORMAL_MAP = texture(noise_normal, wpos.xz * 0.35).rgb;
	NORMAL_MAP_DEPTH = mix(mix(0.8, 1.6, dirt_k), 0.0, pool);
}

// Земля поселения (#198 — фотоматериалы CC0): трава, утоптанная земля, колеи и лужи, грядки.
// Маска — текстура из кода: R — утоптанная земля, G — грядки, B — лужи, A — колея/тропа.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/photo.gdshaderinc"
#include "res://shaders/life.gdshaderinc"

uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float ground_size = 120.0;
uniform float tile = 0.33;  // плиток на метр (≈3 м на плитку)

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
	vec2 tuv = wpos.xz * tile;
	// трава (под травинками — темнее, с проплешинами)
	vec3 grass = ph_tone(PH_GRASS, ph_col2(PH_GRASS, tuv, n_mid), vec3(0.11, 0.15, 0.05));
	grass *= mix(vec3(0.9, 1.0, 0.9), vec3(1.15, 1.05, 0.85), smoothstep(0.3, 0.7, n_big));
	vec3 nm = ph_nrm2(PH_GRASS, tuv, n_mid);
	// утоптанная земля: фото грязи с камешками
	vec3 dirt = ph_tone(PH_DIRT, ph_col2(PH_DIRT, tuv * 0.8, n_mid), vec3(0.26, 0.20, 0.14));
	float dirt_k = smoothstep(0.25, 0.65, m.r + (n_fine - 0.5) * 0.45);
	vec3 col = mix(grass, dirt, dirt_k);
	nm = mix(nm, ph_nrm2(PH_DIRT, tuv * 0.8, n_mid), dirt_k);
	// колеи и тропы — темнее
	float rut = m.a * smoothstep(0.3, 0.7, n_fine + 0.2);
	col = mix(col, dirt * 0.7, rut * 0.7);
	// грядки: рыхлая тёмная земля рядами
	float rows = sin(wpos.x * 5.0 + wpos.z * 0.6) * 0.5 + 0.5;
	float bed_k = smoothstep(0.4, 0.6, m.g);
	vec3 bed = ph_tone(PH_SOIL, ph_col(PH_SOIL, tuv * 1.3), vec3(0.17, 0.11, 0.07)) * mix(0.7, 1.1, rows);
	col = mix(col, bed, bed_k);
	nm = mix(nm, ph_nrm(PH_SOIL, tuv * 1.3), bed_k);
	// лужи: тёмная мокрая кайма и гладкая вода, отражающая небо
	float wet = smoothstep(0.2, 0.55, m.b + (n_mid - 0.5) * 0.5);
	float pool = smoothstep(0.55, 0.75, m.b + (n_mid - 0.5) * 0.5);
	col = mix(col, col * 0.55, wet);
	col = mix(col, vec3(0.12, 0.11, 0.10), pool);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.95, 0.88, dirt_k) - wet * 0.3, 0.04, pool);
	SPECULAR = mix(0.3, 0.7, pool);
	NORMAL_MAP = mix(nm, vec3(0.5, 0.5, 1.0), pool);
	NORMAL_MAP_DEPTH = mix(1.0, 1.4, dirt_k);
	ALBEDO *= life_cloud((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);  // тень облака (#223)
}

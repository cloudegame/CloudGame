// Материалы построек и предметов поселения (#198): глина, солома, бревна, доски, дёрн, камень — фото CC0
// (Poly Haven, массив photo_albedo); плетень, ткань, кожа — процедурные.
// kind: 0 глина/мазанка, 1 солома, 2 бревна, 3 доски, 4 дёрн, 5 камень, 6 плетень, 7 ткань, 8 кожа/тело.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;

#include "res://shaders/photo.gdshaderinc"

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float nz(vec2 p) { return texture(noise_tex, p).r; }

// трипланарный шум для предметов без хороших UV
float tri(vec3 p, float s) {
	vec3 w = abs(wnrm);
	w /= (w.x + w.y + w.z);
	return nz(p.yz * s) * w.x + nz(p.xz * s) * w.y + nz(p.xy * s) * w.z;
}

void fragment() {
	vec3 col = vec3(0.5);
	float rough = 0.9;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float nmd = 0.0;
	float n1 = tri(wpos, 0.35);
	float n2 = tri(wpos, 2.1);
	if (kind == 0) {
		// мазанка: фото глиняной штукатурки, низ забрызган грязью
		vec2 uv = vec2(UV.x * 0.4, UV.y * 0.7);
		col = ph_tone(PH_CLAY, ph_col(PH_CLAY, uv), vec3(0.36, 0.27, 0.18)) * (0.9 + n1 * 0.2);
		vec3 mud = ph_tone(PH_MUD, ph_col(PH_MUD, uv * 1.7), vec3(0.15, 0.11, 0.07));
		col = mix(mud, col, smoothstep(0.0, 0.5, UV.y + (n1 - 0.5) * 0.3));
		nm = ph_nrm(PH_CLAY, uv);
		nmd = 1.5;
	} else if (kind == 1) {
		// солома: фото соломенной кровли, волокна вдоль ската (UV.y), тёмный нижний срез, пятна мха
		vec2 uv = vec2(UV.x * 0.6, UV.y * 2.0);
		col = ph_tone(PH_THATCH, ph_col(PH_THATCH, uv), vec3(0.30, 0.23, 0.13));
		col = mix(col, col * vec3(0.75, 0.75, 0.8), smoothstep(0.4, 0.8, n1) * 0.6);  // серая старая солома
		col = mix(col, vec3(0.13, 0.16, 0.07), smoothstep(0.62, 0.8, nz(wpos.xz * 0.5)) * 0.45);  // мох
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.08, UV.y));
		rough = 1.0;
		nm = ph_nrm(PH_THATCH, uv);
		nmd = 1.4;
	} else if (kind == 2) {
		// бревенчатый сруб: фото брёвен (по UV.y — ряды), без зелени: тонируем в серо-бурое старое дерево
		vec2 uv = vec2(UV.x * 0.5, UV.y * 0.9);
		// яркость — от фото, цвет — свой (у фото зелёный мох, его убираем)
		float l = ph_luma(ph_col(PH_LOGS, uv)) / ph_luma(ph_avg(PH_LOGS));
		col = vec3(0.24, 0.19, 0.14) * l;
		nm = ph_nrm(PH_LOGS, uv);
		nmd = 1.3;
	} else if (kind == 3) {
		// доски: фото серых досок
		vec2 uv = UV.yx * 0.5;
		col = ph_tone(PH_PLANKS, ph_col(PH_PLANKS, uv), vec3(0.22, 0.18, 0.13));
		nm = ph_nrm(PH_PLANKS, uv);
		nmd = 1.0;
	} else if (kind == 4) {
		// дёрн на землянке: фото травы с землёй
		vec2 uv = vec2(UV.x * 0.5, UV.y * 1.2);
		col = ph_tone(PH_GRASS, ph_col(PH_GRASS, uv), vec3(0.10, 0.13, 0.05));
		col = mix(col, ph_tone(PH_DIRT, ph_col(PH_DIRT, uv), vec3(0.22, 0.17, 0.12)), smoothstep(0.55, 0.7, n2) * 0.6);
		nm = ph_nrm(PH_GRASS, uv);
		nmd = 1.5;
	} else if (kind == 5) {
		vec2 uv = wpos.xz * 0.6 + vec2(wpos.y * 0.4);
		col = ph_tone(PH_STONE, ph_col(PH_STONE, uv), vec3(0.30, 0.29, 0.27));
		rough = 0.85;
		nm = ph_nrm(PH_STONE, uv);
		nmd = 1.5;
	} else if (kind == 6) {
		// плетень: прутья волной вокруг кольев
		float rods = fract(UV.y * 9.0);
		float weave = sin(UV.x * 12.0 + floor(UV.y * 9.0) * 3.14159) * 0.5 + 0.5;
		col = mix(vec3(0.30, 0.23, 0.15), vec3(0.48, 0.40, 0.28), n2) * mix(0.5, 1.0, sin(rods * 3.14159)) * (0.8 + weave * 0.3);
		nm = vec3(0.5, 0.5 + cos(rods * 3.14159) * 0.4, 1.0);
		nmd = 1.0;
	} else if (kind == 7) {
		// домотканая одежда: тон из tint, лёгкая фактура
		col = tint * (0.85 + n2 * 0.25);
	} else if (kind == 8) {
		col = tint * (0.9 + n2 * 0.15);
		rough = 0.7;
	}
	if (kind < 7) {
		col *= tint;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nmd;
}

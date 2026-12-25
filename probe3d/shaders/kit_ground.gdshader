// Земля витрины модульных построек (#236): одна плоскость на все участки. У каждого участка — своя природа
// (фото-слой и его средний цвет, пятна второго слоя) и вытоптанная площадь в центре; между участками природа
// плавно перетекает (два ближайших центра, граница изрезана шумом). Номера слоёв — из photo.gdshaderinc.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/photo.gdshaderinc"

const int MAX_PLOTS = 8;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform int count = 1;
uniform vec3 centers[MAX_PLOTS];
uniform int layer_a[MAX_PLOTS];
uniform vec3 tone_a[MAX_PLOTS];
uniform int layer_b[MAX_PLOTS];
uniform vec3 tone_b[MAX_PLOTS];
uniform float dirt_r = 12.0;
uniform float blend = 14.0;  // ширина перехода между природами, м

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float nz(vec2 p) { return texture(noise_tex, p).r; }

vec3 nature_col(int i, vec2 tuv, float n_mid, float n_big, float n_fine, out vec3 nm) {
	vec3 a = ph_tone(layer_a[i], ph_col2(layer_a[i], tuv, n_mid), tone_a[i]) * mix(0.88, 1.12, n_big);
	nm = ph_nrm2(layer_a[i], tuv, n_mid);
	float bk = smoothstep(0.58, 0.8, n_big * 0.6 + n_mid * 0.4 + (n_fine - 0.5) * 0.15) * 0.8;
	vec3 b = ph_tone(layer_b[i], ph_col2(layer_b[i], tuv * 0.8, n_mid), tone_b[i]);
	nm = mix(nm, ph_nrm2(layer_b[i], tuv * 0.8, n_mid), bk);
	return mix(a, b, bk);
}

void fragment() {
	vec2 tuv = wpos.xz * 0.33;
	float n_big = nz(wpos.xz * 0.02);
	float n_mid = nz(wpos.xz * 0.11);
	float n_fine = nz(wpos.xz * 0.9);
	// два ближайших участка (расстояние искажено шумом — граница природ неровная)
	float warp = (nz(wpos.xz * 0.013 + 3.7) - 0.5) * 30.0;
	int i1 = 0;
	int i2 = 0;
	float d1 = 1e9;
	float d2 = 1e9;
	for (int i = 0; i < count; i++) {
		float d = distance(wpos.xz, centers[i].xz) + warp * float(i % 2 == 0 ? 1 : -1);
		if (d < d1) {
			d2 = d1;
			i2 = i1;
			d1 = d;
			i1 = i;
		} else if (d < d2) {
			d2 = d;
			i2 = i;
		}
	}
	vec3 nm1;
	vec3 col = nature_col(i1, tuv, n_mid, n_big, n_fine, nm1);
	vec3 nm = nm1;
	float k = count > 1 ? 1.0 - smoothstep(0.0, blend, d2 - d1) : 0.0;
	k *= 0.5;
	if (k > 0.01) {
		vec3 nm2;
		vec3 c2 = nature_col(i2, tuv, n_mid, n_big, n_fine, nm2);
		col = mix(col, c2, k);
		nm = mix(nm, nm2, k);
	}
	// вытоптанная земля у очага и между домами
	float dc = distance(wpos.xz, centers[i1].xz);
	float dirt_k = smoothstep(dirt_r + 3.0, dirt_r - 6.0, dc + (n_mid - 0.5) * 12.0 + (n_fine - 0.5) * 4.0) * 0.9;
	vec3 dirt = ph_tone(PH_DIRT, ph_col2(PH_DIRT, tuv * 0.8, n_mid), mix(tone_a[i1], vec3(0.24, 0.19, 0.13), 0.6));
	col = mix(col, dirt, dirt_k);
	nm = mix(nm, ph_nrm2(PH_DIRT, tuv * 0.8, n_mid), dirt_k);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.25;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 1.2;
}

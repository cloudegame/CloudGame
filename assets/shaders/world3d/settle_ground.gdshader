// Земля поселения вблизи (#219, scripts/view/world3d/settlement_close.gd; по образцу probe3d/shaders/ground.gdshader):
// трава вблизи, утоптанная земля у костра, жилищ и на тропах, делянки (пашня, всходы, колосья), песок у воды.
// Маска — текстура из кода: R — утоптанная земля, G — делянка, B — что на делянке (0 — пашня, 0,5 — всходы,
// 1 — колосья), A — тропа (колея темнее). Степь и пустыня — суше и желтее, тайга и тундра — холоднее.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2DArray close_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray close_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mask_tex : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float mask_size = 160.0;  // маска укладывается на столько метров вокруг середины
uniform float tile = 0.33;  // плиток на метр
uniform float dry = 0.0;  // сухость места 0…1
uniform float cold = 0.0;  // холод места 0…1
uniform float water_y = -100.0;  // уровень воды (м): ниже и чуть выше — песок и мокрый берег

const int L_GRASS = 0;
const int L_DIRT = 1;
const int L_SOIL = 2;
const int L_SAND = 3;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec3 col_of(int layer, vec2 uv) {
	return texture(close_albedo, vec3(uv, float(layer))).rgb;
}

vec3 nrm_of(int layer, vec2 uv) {
	return texture(close_normal, vec3(uv, float(layer))).rgb;
}

vec3 avg_of(int layer) {
	return textureLod(close_albedo, vec3(0.5, 0.5, float(layer)), 11.0).rgb;
}

// Привести фото к нужному среднему цвету, сохранив его детали.
vec3 tone(int layer, vec3 c, vec3 target) {
	return c / max(avg_of(layer), vec3(0.003)) * target;
}

// Против повторения: тот же материал крупнее и повернутым, по шуму k.
vec3 col2(int layer, vec2 uv, float k) {
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.43 + 0.31;
	return mix(col_of(layer, uv), col_of(layer, uv2), smoothstep(0.3, 0.7, k));
}

float nz(vec2 p) {
	return texture(noise_tex, p).r;
}

void fragment() {
	vec2 muv = wpos.xz / mask_size + 0.5;
	vec4 m = texture(mask_tex, muv);
	float n_big = nz(wpos.xz * 0.012);
	float n_mid = nz(wpos.xz * 0.11);
	float n_fine = nz(wpos.xz * 0.9);
	vec2 tuv = wpos.xz * tile;
	// трава: зелёная — в степи желтее и суше, в тайге — темнее и холоднее; пятнами
	vec3 green = mix(vec3(0.10, 0.15, 0.05), vec3(0.26, 0.23, 0.11), dry);
	green = mix(green, vec3(0.10, 0.12, 0.07), cold * 0.6);
	vec3 grass = tone(L_GRASS, col2(L_GRASS, tuv, n_mid), green);
	grass *= mix(vec3(0.88, 1.0, 0.9), vec3(1.15, 1.06, 0.85), smoothstep(0.3, 0.7, n_big));
	vec3 nm = nrm_of(L_GRASS, tuv);
	// утоптанная земля
	vec3 dirt = tone(L_DIRT, col_of(L_DIRT, tuv * 0.8), mix(vec3(0.25, 0.19, 0.13), vec3(0.36, 0.29, 0.19), dry));
	float dirt_k = smoothstep(0.25, 0.65, m.r + (n_fine - 0.5) * 0.45);
	vec3 col = mix(grass, dirt, dirt_k);
	nm = mix(nm, nrm_of(L_DIRT, tuv * 0.8), dirt_k);
	// тропы — темнее, с неровным краем
	float rut = m.a * smoothstep(0.25, 0.7, n_fine + 0.2);
	col = mix(col, dirt * 0.72, rut * 0.65);
	// делянки: пашня рядами; всходы — зелёные ряды, колосья — золотые
	float bed_k = smoothstep(0.4, 0.6, m.g);
	float rows = sin(wpos.x * 4.2 + wpos.z * 0.5) * 0.5 + 0.5;
	vec3 soil = tone(L_SOIL, col_of(L_SOIL, tuv * 1.2), vec3(0.17, 0.11, 0.07)) * mix(0.72, 1.1, rows);
	vec3 sprout = mix(soil, vec3(0.12, 0.2, 0.05), smoothstep(0.35, 0.8, rows) * 0.85);
	vec3 ripe = mix(soil * 0.8, vec3(0.55, 0.42, 0.16) * (0.85 + n_fine * 0.3), smoothstep(0.15, 0.6, rows));
	vec3 bed = mix(soil, sprout, smoothstep(0.2, 0.45, m.b));
	bed = mix(bed, ripe, smoothstep(0.7, 0.9, m.b));
	col = mix(col, bed, bed_k);
	nm = mix(nm, nrm_of(L_SOIL, tuv * 1.2), bed_k);
	// у воды — песок и мокрая кайма
	float shore = 1.0 - smoothstep(water_y + 0.3, water_y + 1.2 + n_mid * 0.6, wpos.y);
	vec3 sand = tone(L_SAND, col_of(L_SAND, tuv * 0.7), vec3(0.42, 0.37, 0.27));
	col = mix(col, sand, shore);
	nm = mix(nm, nrm_of(L_SAND, tuv * 0.7), shore);
	float wet = 1.0 - smoothstep(water_y - 0.1, water_y + 0.35, wpos.y);
	col *= mix(1.0, 0.55, wet);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.95, 0.88, dirt_k), 0.5, wet);
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(1.0, 1.4, dirt_k);
}

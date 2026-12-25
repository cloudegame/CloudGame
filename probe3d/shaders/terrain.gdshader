// Рельеф пробы 3D: фотоматериалы CC0 (Poly Haven) смешиваются по высоте, уклону и маскам
// (лес, сырость у реки, тропы, поля, промоины и осыпи после эрозии). Скалы — трипланарно (без растяжки на склонах).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/photo.gdshaderinc"

uniform sampler2D mask_tex : filter_linear, repeat_disable;   // R лес, G сырость, B тропа, A поле
uniform sampler2D field_tex : filter_linear, repeat_disable;  // цвет поля
uniform sampler2D erosion_tex : filter_linear, repeat_disable;  // R промоины (сток воды), G осыпи (нанос)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;      // бесшовный шум (пятна)
uniform float terrain_size = 256.0;
uniform float snow_line = 32.0;
uniform float relief = 1.0;  // 1 — настоящий рельеф, к 0 — сплющен в бумажную карту (#181)
uniform float tile = 0.16;  // плиток фотоматериала на единицу рельефа
uniform float rock_tile = 0.07;
// средние цвета (линейные) — фото приводятся к ним, детали остаются от фото
uniform vec3 grass_color = vec3(0.22, 0.31, 0.105);
uniform vec3 rock_color = vec3(0.21, 0.195, 0.175);

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(NORMAL);  // нормаль модели: уклон и материалы не меняются при сплющивании
}

float n(vec2 p) { return texture(noise_tex, p).r; }

// Трипланарная скала: три проекции, веса по нормали.
vec3 rock_tri(vec3 p, vec3 nrm, out vec3 nm) {
	vec3 w = pow(abs(nrm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 cx = ph_col(PH_ROCK, p.zy * rock_tile);
	vec3 cy = ph_col(PH_ROCK, p.xz * rock_tile);
	vec3 cz = ph_col(PH_ROCK, p.xy * rock_tile);
	nm = ph_nrm(PH_ROCK, p.zy * rock_tile) * w.x + ph_nrm(PH_ROCK, p.xz * rock_tile) * w.y + ph_nrm(PH_ROCK, p.xy * rock_tile) * w.z;
	return cx * w.x + cy * w.y + cz * w.z;
}

void fragment() {
	vec2 uvm = world_pos.xz / terrain_size;
	vec4 m = texture(mask_tex, uvm);
	vec2 ero = texture(erosion_tex, uvm).rg;
	vec3 fcol = texture(field_tex, uvm).rgb;
	float h = world_pos.y / relief;
	float slope = 1.0 - world_nrm.y;
	float n_big = n(world_pos.xz * 0.006);
	float n_mid = n(world_pos.xz * 0.045);
	vec2 uv = world_pos.xz * tile;

	// трава: фото сверху, крупные пятна сочнее/суше (оттенок по шуму), у реки темнее
	vec3 grass = ph_tone(PH_GRASS_AERIAL, ph_col2(PH_GRASS_AERIAL, uv, n_mid), grass_color);
	vec3 nm = ph_nrm2(PH_GRASS_AERIAL, uv, n_mid);
	float dry = smoothstep(0.3, 0.75, n_big + (n_mid - 0.5) * 0.35);
	grass *= mix(vec3(0.82, 0.95, 0.72), vec3(1.12, 1.05, 0.80), dry);
	grass = mix(grass, grass * vec3(0.75, 0.9, 0.7), m.g * 0.8);
	// подлесок
	vec3 floor_c = ph_tone(PH_FOREST_FLOOR, ph_col(PH_FOREST_FLOOR, uv * 1.4), vec3(0.11, 0.14, 0.06));
	float fk = smoothstep(0.1, 0.6, m.r);
	vec3 col = mix(grass, floor_c, fk);
	nm = mix(nm, ph_nrm(PH_FOREST_FLOOR, uv * 1.4), fk);
	// альпийские луга выше 16–26
	float ak = smoothstep(16.0, 26.0, h + (n_mid - 0.5) * 8.0);
	vec3 alpine = ph_tone(PH_ALPINE, ph_col2(PH_ALPINE, uv * 0.8, n_mid), vec3(0.33, 0.31, 0.18));
	col = mix(col, alpine, ak);
	nm = mix(nm, ph_nrm(PH_ALPINE, uv * 0.8), ak);
	// скалы на уклонах и вверху; в промоинах (ero.r) — темнее
	vec3 rnm;
	vec3 rock = rock_tri(vec3(world_pos.x, h, world_pos.z), world_nrm, rnm);
	rock = ph_tone(PH_ROCK, mix(rock, vec3(ph_luma(rock)), 0.35), rock_color);  // ближе к серому камню гор
	float rock_k = smoothstep(0.28, 0.5, slope + (n_mid - 0.5) * 0.22 + ero.r * 0.15);
	rock_k = max(rock_k, smoothstep(30.0, 42.0, h) * 0.6);
	// осыпи: светлый каменный нанос у подножий склонов
	float scree = smoothstep(0.15, 0.6, ero.g) * smoothstep(5.0, 12.0, h) * (1.0 - m.a);
	vec3 scree_c = mix(rock, ph_tone(PH_STONE, ph_col(PH_STONE, uv * 2.0), rock_color), 0.4) * 1.25;
	col = mix(col, scree_c, scree * 0.75);
	col = mix(col, rock, rock_k);
	col *= 1.0 - smoothstep(0.2, 0.8, ero.r) * 0.25 * smoothstep(4.0, 10.0, h);
	nm = mix(nm, rnm, max(rock_k, scree * 0.75));
	// поля: пашня, тонированная цветом лоскута; борозды
	float furrow = sin(dot(world_pos.xz, vec2(0.6, 0.8)) * 7.0) * 0.5 + 0.5;
	vec3 soil = ph_col(PH_SOIL, uv * 1.5);
	vec3 field = fcol * (ph_luma(soil) / ph_luma(ph_avg(PH_SOIL))) * (0.85 + furrow * 0.2);
	col = mix(col, field, m.a);
	nm = mix(nm, ph_nrm(PH_SOIL, uv * 1.5), m.a);
	// тропы
	vec3 dirt = ph_tone(PH_DIRT, ph_col(PH_DIRT, uv * 2.0), vec3(0.40, 0.32, 0.22));
	col = mix(col, dirt, m.b * 0.85);
	// песок у моря и мокрый песок у кромки
	float beach = smoothstep(1.05, 0.45, h + (n_mid - 0.5) * 0.6) * (1.0 - m.g * 0.7);
	vec3 sand = ph_tone(PH_SAND, ph_col2(PH_SAND, uv * 1.5, n_mid), vec3(0.70, 0.62, 0.45));
	sand = mix(sand * 0.7, sand, smoothstep(0.05, 0.5, h));
	col = mix(col, sand, beach);
	nm = mix(nm, ph_nrm(PH_SAND, uv * 1.5), beach);
	// дно моря и реки
	vec3 seabed = mix(sand * 0.9, sand * vec3(0.45, 0.5, 0.45), smoothstep(-0.5, -5.0, h));
	col = mix(col, seabed, smoothstep(0.05, -0.4, h));
	// снег: ниже держится только на пологих местах и в промоинах
	float snow = smoothstep(snow_line - 4.0, snow_line + 3.0, h + (n_mid - 0.5) * 10.0 + ero.r * 3.0);
	snow *= 1.0 - smoothstep(0.5, 0.8, slope) * 0.7;
	vec3 snow_c = ph_tone(PH_SNOW, ph_col(PH_SNOW, uv * 0.7), vec3(0.86, 0.89, 0.95));
	col = mix(col, snow_c, snow);
	nm = mix(nm, ph_nrm(PH_SNOW, uv * 0.7), snow);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.6, snow) - smoothstep(0.3, -0.2, h) * 0.3;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(1.0, 1.6, rock_k) * (1.0 - snow * 0.5);
}

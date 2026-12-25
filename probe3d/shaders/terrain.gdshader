// Рельеф пробы 3D: фотоматериалы CC0 (Poly Haven) смешиваются по высоте, уклону и маскам
// (лес, сырость у реки, тропы, поля, промоины и осыпи после эрозии). Скалы — трипланарно (без растяжки на склонах).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/photo.gdshaderinc"

uniform sampler2D mask_tex : filter_linear, repeat_disable;   // R лес, G сырость, B тропа, A поле
uniform sampler2D field_tex : filter_linear, repeat_disable;  // цвет поля
uniform sampler2D erosion_tex : filter_linear, repeat_disable;  // R промоины (сток воды), G осыпи (нанос), B кривизна (0,5 — ровно)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;      // бесшовный шум (пятна)
uniform float terrain_size = 256.0;
uniform float snow_line = 32.0;
uniform float relief = 1.0;  // 1 — настоящий рельеф, к 0 — сплющен в бумажную карту (#181)
uniform float tile = 0.16;  // плиток фотоматериала на единицу рельефа
uniform float rock_tile = 0.07;
// средние цвета (линейные) — фото приводятся к ним, детали остаются от фото
uniform vec3 grass_color = vec3(0.22, 0.31, 0.105);
uniform vec3 rock_color = vec3(0.17, 0.158, 0.142);
// слои горных пород (#220): тёплые бурые и холодные серые пласты, наклонённые и изогнутые шумом
uniform vec3 strata_warm = vec3(0.21, 0.165, 0.125);
uniform vec3 strata_cool = vec3(0.135, 0.14, 0.145);
uniform float strata_step = 2.2;  // толщина пласта, единиц высоты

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
	vec3 ero3 = texture(erosion_tex, uvm).rgb;
	vec2 ero = ero3.rg;
	float curv = (ero3.b - 0.5) * 2.0;  // > 0 — ложбина, < 0 — гребень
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
	// (#220) альпийский луг: ниже — сочнее и темнее, выше — бурый, каменистый; на гребнях выгорает
	vec3 alpine_c = mix(vec3(0.17, 0.2, 0.085), vec3(0.24, 0.21, 0.13), smoothstep(20.0, 30.0, h) + clamp(-curv, 0.0, 1.0) * 0.4);
	vec3 alpine = ph_tone(PH_ALPINE, ph_col2(PH_ALPINE, uv * 0.8, n_mid), alpine_c);
	col = mix(col, alpine, ak);
	nm = mix(nm, ph_nrm(PH_ALPINE, uv * 0.8), ak);
	// скалы на уклонах и вверху; в промоинах (ero.r) — темнее
	vec3 rnm;
	vec3 rock = rock_tri(vec3(world_pos.x, h, world_pos.z), world_nrm, rnm);
	// цвет породы: пласты по высоте (наклонены и изогнуты шумом), между ними — тёплые и холодные
	float layer = (h + n_big * 9.0 + world_pos.x * 0.04) / strata_step;
	float band = fract(layer);
	float band_id = fract(sin(floor(layer) * 12.9898) * 43758.55);
	vec3 strata = mix(strata_cool, strata_warm, smoothstep(0.25, 0.75, band_id));
	strata *= 0.7 + 0.45 * smoothstep(0.0, 0.2, band) * smoothstep(1.0, 0.75, band);  // тёмные швы между пластами
	rock = ph_tone(PH_ROCK, mix(rock, vec3(ph_luma(rock)), 0.35), mix(rock_color, strata, 0.85));
	// гребни светлее (выветрены, на солнце), ложбины и промоины темнее и влажнее
	rock *= 1.0 + clamp(-curv, 0.0, 1.0) * 0.35 - clamp(curv, 0.0, 1.0) * 0.3;
	rock = mix(rock, rock * vec3(0.8, 0.78, 0.74), smoothstep(0.3, 0.8, ero.r));
	float rock_k = smoothstep(0.28, 0.5, slope + (n_mid - 0.5) * 0.22 + ero.r * 0.15 - curv * 0.08);
	rock_k = max(rock_k, smoothstep(26.0, 36.0, h + (n_mid - 0.5) * 6.0 - curv * 4.0) * 0.85);
	// осыпи: светлый каменный нанос у подножий склонов
	// (#220) только заметный нанос у подножий скал, пятнами по шуму, не на гребнях
	float scree = smoothstep(0.45, 0.9, ero.g + (n_mid - 0.5) * 0.3) * smoothstep(8.0, 14.0, h) * (1.0 - m.a);
	scree *= smoothstep(0.4, -0.1, -curv) * (1.0 - m.r);
	vec3 scree_c = mix(rock, ph_tone(PH_STONE, ph_col(PH_STONE, uv * 2.0), rock_color), 0.5) * 1.05;
	col = mix(col, scree_c, scree * 0.6);
	col = mix(col, rock, rock_k);
	col *= 1.0 - smoothstep(0.2, 0.8, ero.r) * 0.25 * smoothstep(4.0, 10.0, h);
	nm = mix(nm, rnm, max(rock_k, scree * 0.6));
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
	// (#220) снег копится в ложбинах и карах, сдувается с гребней; на крутых стенах — только полосами
	// в промоинах (кулуары), граница — неровная, языками вниз по ложбинам
	float snow_h = h + (n_mid - 0.5) * 10.0 + ero.r * 4.0 + curv * 6.0;
	float snow = smoothstep(snow_line - 3.0, snow_line + 2.0, snow_h);
	float steep = smoothstep(0.45, 0.75, slope);
	snow *= 1.0 - steep * (1.0 - smoothstep(0.35, 0.7, ero.r + curv * 0.5)) * 0.85;
	snow = smoothstep(0.15, 0.6, snow);  // чёткий край снежника
	vec3 snow_c = ph_tone(PH_SNOW, ph_col(PH_SNOW, uv * 0.7), vec3(0.88, 0.91, 0.97));
	snow_c *= mix(vec3(0.82, 0.88, 1.0), vec3(1.0), smoothstep(0.6, -0.2, curv));  // в ложбинах снег голубее (тень)
	col = mix(col, snow_c, snow);
	nm = mix(nm, ph_nrm(PH_SNOW, uv * 0.7), snow);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.6, snow) - smoothstep(0.3, -0.2, h) * 0.3;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(1.0, 1.6, rock_k) * (1.0 - snow * 0.5);
}

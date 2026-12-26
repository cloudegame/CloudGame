// Рельеф 3D-карты мира (#217; перенесено из пробы 3D probe3d/shaders/terrain.gdshader): фотоматериалы CC0
// смешиваются по высоте, уклону и данным клеток мира (cell_tex: R лес, G сырость, B сухость, A холод —
// scripts/view/world3d/relief.gd). Лес — та же формула, что у расстановки деревьев (relief.gd, forest_mask):
// под деревьями подстилка; у дальних кусков без деревьев (canopy = 1) лес — тёмная крона сверху.
// Поселения (#218, settlements3d.gd): settle_tex — R поле, G двор (утоптанная земля), B время года поля; на них
// леса нет. Политический режим (political > 0): полупрозрачная заливка государств (region_map, palette — как
// у бумажной карты и 2D), у границы гуще, граница светится (EMISSION выше порога свечения окружения).
// Горы (#230, из пробы 3D после #220): цвет вершин — маски эрозии (erosion3d.gd: R промоины, G осыпи, B кривизна;
// 0,5 — ровно, больше — ложбины и кары, меньше — гребни); пласты пород (strata_*: тёплые по сухости, холодные
// по холоду), гребни светлее, в ложбинах темнее; осыпи у подножий; снег копится в ложбинах и кулуарах, сдувается
// с гребней. Граница леса и снеговая линия — по холоду места (холод биома или широта; как relief.gd treeline,
// snow_line).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/world3d/photo.gdshaderinc"
#include "res://assets/shaders/map_smooth.gdshaderinc"
#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D cell_tex : filter_linear, repeat_disable;  // данные клеток мира (см. выше)
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float cell_units = 8.0;
uniform sampler2D forest_noise : filter_linear_mipmap, repeat_enable;  // шум леса (relief.gd)
uniform float forest_noise_units = 160.0;
uniform vec2 forest_edge = vec2(0.47, 0.6);
uniform float forest_shift = 0.6;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // бесшовный шум (пятна)
uniform vec2 snow_line = vec2(54.0, 36.0);  // снеговая линия: тепло, холод (relief.gd SNOW_WARM, SNOW_COLD)
uniform vec2 treeline = vec2(34.0, 20.0);  // граница леса: тепло, холод (relief.gd TREELINE_*)
uniform float treeline_spread = 6.0;
uniform float relief = 1.0;  // 1 — настоящий рельеф, к 0 — сплющен в бумажную карту
uniform float tile = 0.16;  // плиток фотоматериала на единицу рельефа
uniform float rock_tile = 0.07;
// средние цвета (линейные) — фото приводятся к ним, детали остаются от фото
uniform vec3 grass_color = vec3(0.22, 0.31, 0.105);
uniform vec3 dry_grass_color = vec3(0.42, 0.38, 0.17);
uniform vec3 rock_color = vec3(0.21, 0.195, 0.175);
// слои горных пород (#220): тёплые бурые и холодные серые пласты, наклонённые и изогнутые шумом
uniform vec3 strata_warm = vec3(0.21, 0.165, 0.125);
uniform vec3 strata_cool = vec3(0.135, 0.14, 0.145);
uniform vec3 strata_desert = vec3(0.30, 0.19, 0.12);  // в сухих землях пласты рыжее
uniform float strata_step = 2.2;  // толщина пласта, единиц высоты
uniform vec3 canopy_color = vec3(0.06, 0.10, 0.04);
uniform vec3 canopy_cold_color = vec3(0.04, 0.07, 0.04);
instance uniform float canopy = 0.0;  // 1 — у куска нет деревьев: лес рисуется кроной
uniform vec2 canopy_range = vec2(330.0, 400.0);  // дальше от камеры деревья не рисуются — лес кроной (плавно)
uniform sampler2D settle_tex : filter_linear, repeat_disable;  // R поле, G двор, B время года поля (по клеткам)
uniform vec2 clear_edge = vec2(0.2, 0.35);  // расчистка (поле или двор): леса нет выше (деревья — с 0,3)
uniform vec2 field_size = vec2(4.2, 7.5);  // лоскут поля, единицы
uniform float field_angle = 0.42;  // поворот лоскутов, радианы
uniform vec3 field_ripe : source_color = vec3(0.80, 0.68, 0.38);
uniform vec3 field_sown : source_color = vec3(0.50, 0.58, 0.27);
uniform vec3 field_plough : source_color = vec3(0.50, 0.38, 0.25);
uniform vec3 field_stubble : source_color = vec3(0.70, 0.60, 0.40);
uniform vec3 yard_color = vec3(0.23, 0.17, 0.10);
uniform float political = 0.0;  // 0 — природа, 1 — политический режим
uniform sampler2D region_map : filter_nearest, repeat_disable;  // 0 море, 1 ничья земля, 2+ — государство
uniform sampler2D palette : filter_nearest, repeat_disable;  // цвета государств (16×1)
uniform float state_fill = 0.36;  // заливка государства (оттенок цвета государства при яркости рельефа)
uniform float state_pool = 0.3;  // у границы гуще
uniform float border_glow = 1.6;  // яркость светящейся границы (свечение окружения — от 1,2)

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec3 ero3;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	ero3 = COLOR.rgb;
	world_nrm = normalize(NORMAL);  // нормаль модели: уклон и материалы не меняются при сплющивании
}

float n(vec2 p) { return texture(noise_tex, p).r; }

vec3 state_color(int id) {
	return texture(palette, vec2((float(id - 2) + 0.5) / 16.0, 0.5)).rgb;
}

// Государство под точкой (клетки q) и граница: доли областей — веса B-сплайна, как у бумажной карты
// (paper.gdshader) и political_map.gdshader. Возвращает id (−1 — нет), border — расстояние до границы в пикселях.
int state_at(vec2 q, out float border_px, out float near_border) {
	vec2 warp = (vec2(nz_fbm3(q * 0.25 + 40.0), nz_fbm3(q * 0.25 + 71.0)) - 0.5) * 1.1;
	vec2 st = q + warp - 0.5;
	vec2 ci = floor(st);
	vec2 w0;
	vec2 w1;
	vec2 w2;
	vec2 w3;
	map_bspline_weights(st - ci, w0, w1, w2, w3);
	vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);
	vec4 wy = vec4(w0.y, w1.y, w2.y, w3.y);
	int ids[6];
	float ws[6];
	for (int k = 0; k < 6; k++) {
		ids[k] = -1;
		ws[k] = 0.0;
	}
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			int id = map_id_at(region_map, ci + vec2(float(i - 1), float(j - 1)), map_cells);
			if (id == 0) {
				continue;
			}
			float w = wx[i] * wy[j];
			for (int k = 0; k < 6; k++) {
				if (ids[k] == id || ids[k] < 0) {
					ids[k] = id;
					ws[k] += w;
					break;
				}
			}
		}
	}
	int a = 0;
	for (int k = 1; k < 6; k++) {
		if (ws[k] > ws[a]) {
			a = k;
		}
	}
	int b = -1;
	for (int k = 0; k < 6; k++) {
		if (k != a && ids[k] >= 0 && (b < 0 || ws[k] > ws[b])) {
			b = k;
		}
	}
	float wb = b >= 0 ? ws[b] : 0.0;
	float s = (ws[a] - wb) / max(ws[a] + wb, 1e-4);
	border_px = b >= 0 ? s / max(fwidth(s), 1e-5) : 1e4;
	near_border = b >= 0 ? 1.0 - smoothstep(0.0, 0.6, s) : 0.0;
	return ids[a];
}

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
	vec4 cd = map_bspline(cell_tex, world_pos.xz / (map_cells * cell_units), map_cells);
	float h = world_pos.y / relief;
	float slope = 1.0 - world_nrm.y;
	float n_big = n(world_pos.xz * 0.006);
	float n_mid = n(world_pos.xz * 0.045);
	vec2 uv = world_pos.xz * tile;
	float wet = cd.g;
	float dry = cd.b;
	float cold = cd.a;
	// холод места: холод биома или широта (как relief.gd coldness)
	float lat = abs(world_pos.z / (map_cells.y * cell_units) - 0.5) * 2.0;
	float coldness = max(cold, smoothstep(0.45, 0.95, lat));
	vec2 ero = ero3.rg;
	float curv = (ero3.b - 0.5) * 2.0;  // > 0 — ложбина, < 0 — гребень

	// лес (как relief.gd forest_mask)
	float fm = texture(forest_noise, world_pos.xz / forest_noise_units).r + (cd.r - 0.5) * forest_shift;
	fm = smoothstep(forest_edge.x, forest_edge.y, fm);
	float wobble = (texture(forest_noise, (world_pos.xz * 0.37 + vec2(53.0, 17.0)) / forest_noise_units).r - 0.5) * 2.0;
	float tl = mix(treeline.x, treeline.y, coldness) + wobble * treeline_spread;
	fm *= smoothstep(0.6, 1.6, h) * smoothstep(tl + 3.0, tl - 3.0, h) * smoothstep(0.55, 0.35, slope);
	// поселения: на полях и дворах леса нет (деревья — settlements3d.gd clear_at)
	vec4 se = texture(settle_tex, world_pos.xz / (map_cells * cell_units));
	fm *= 1.0 - smoothstep(clear_edge.x, clear_edge.y, max(se.r, se.g));

	// трава: фото сверху, пятна сочнее/суше; сухие земли — жёлтая трава; сырые — темнее
	vec3 grass = ph_tone(PH_GRASS_AERIAL, ph_col2(PH_GRASS_AERIAL, uv, n_mid), mix(grass_color, dry_grass_color, smoothstep(0.2, 0.7, dry)));
	vec3 nm = ph_nrm2(PH_GRASS_AERIAL, uv, n_mid);
	float patchy = smoothstep(0.3, 0.75, n_big + (n_mid - 0.5) * 0.35);
	grass *= mix(vec3(0.82, 0.95, 0.72), vec3(1.12, 1.05, 0.80), patchy);
	grass = mix(grass, grass * vec3(0.75, 0.9, 0.7), wet * 0.6);
	// холодные земли (тундра): ближе к альпийскому лугу, бурее
	vec3 tundra = ph_tone(PH_ALPINE, ph_col2(PH_ALPINE, uv * 0.8, n_mid), vec3(0.30, 0.28, 0.18));
	float tk = smoothstep(0.35, 0.6, cold + (n_mid - 0.5) * 0.15);
	vec3 col = mix(grass, tundra, tk);
	nm = mix(nm, ph_nrm(PH_ALPINE, uv * 0.8), tk);
	// болото: грязь и тёмная трава
	float sw = smoothstep(0.6, 0.9, wet + (n_mid - 0.5) * 0.3);
	vec3 mud = ph_tone(PH_MUD, ph_col(PH_MUD, uv * 1.3), vec3(0.12, 0.13, 0.07));
	col = mix(col, mud, sw * 0.7);
	nm = mix(nm, ph_nrm(PH_MUD, uv * 1.3), sw * 0.7);
	// пустыня: песок
	float dk = smoothstep(0.6, 1.0, dry + (n_mid - 0.5) * 0.3);  // полупустыня — пятнами, жаркая — песок
	vec3 desert = ph_tone(PH_SAND, ph_col2(PH_SAND, uv * 1.2, n_mid), vec3(0.62, 0.50, 0.32));
	col = mix(col, desert, dk);
	nm = mix(nm, ph_nrm(PH_SAND, uv * 1.2), dk);
	// лес: подстилка под деревьями, у дальних кусков — крона
	vec3 floor_c = ph_tone(PH_FOREST_FLOOR, ph_col(PH_FOREST_FLOOR, uv * 1.4), vec3(0.11, 0.14, 0.06));
	float fk = smoothstep(0.1, 0.6, fm);
	float can = max(canopy, smoothstep(canopy_range.x, canopy_range.y, length(world_pos - CAMERA_POSITION_WORLD)));
	vec3 crown = mix(canopy_color, canopy_cold_color, smoothstep(0.2, 0.5, cold + smoothstep(9.0, 20.0, h) * 0.4));
	crown *= 0.75 + n(world_pos.xz * 0.35) * 0.5;
	col = mix(col, mix(floor_c, crown, can), fk);
	nm = mix(nm, ph_nrm(PH_FOREST_FLOOR, uv * 1.4), fk * (1.0 - can));
	// поля лоскутами: ряды лоскутов разной ширины, межи — трава, борозды вдоль лоскута; часть — под паром;
	// край полей — по целым лоскутам (поле там, где под серединой лоскута доля поля выше порога лоскута)
	float fk2 = smoothstep(0.05, 0.25, se.r) * (1.0 - smoothstep(0.2, 0.4, slope)) * (1.0 - smoothstep(0.25, 0.55, se.g));
	if (fk2 > 0.001) {
		vec2 dir = vec2(cos(field_angle), sin(field_angle));
		vec2 side = vec2(-dir.y, dir.x);
		vec2 fq = vec2(dot(world_pos.xz, dir), dot(world_pos.xz, side)) / field_size;
		float row = floor(fq.y);
		float fx = fq.x + nz_hash12(vec2(row, 7.0)) * 3.0;
		fx += (nz_value(vec2(fx * 0.7, row * 3.1)) - 0.5) * 1.3;  // ширина лоскутов гуляет
		vec2 fid = vec2(floor(fx), row);
		vec2 ff = vec2(fract(fx), fract(fq.y));
		vec2 pc = dir * (fq.x - ff.x + 0.5) * field_size.x + side * (row + 0.5) * field_size.y;  // середина лоскута
		float here = texture(settle_tex, pc / (map_cells * cell_units)).r;
		float hv = nz_hash12(fid + 13.0);
		float own = step(0.35 + nz_hash12(fid + 3.0) * 0.4, here) * step(0.2, hv);  // 20% — под паром
		// время года (B): 1 — колосья, 0,5 — всходы, 0 — пашня и жнивьё (часть лоскутов светлее — стерня)
		vec3 bare = mix(field_plough, field_stubble, step(0.55, nz_hash12(fid + 9.0)));
		vec3 crop = se.b > 0.75 ? field_ripe : (se.b > 0.25 ? field_sown : bare);
		crop *= 0.86 + nz_hash12(fid + 5.0) * 0.28;
		crop = mix(crop, field_plough, step(0.85, hv) * 0.8);
		float furrow = sin(ff.y * 6.2832 * 7.0) * 0.5 + 0.5;
		vec3 soil = ph_col(PH_MUD, uv * 1.5);
		vec3 field = crop * (0.84 + furrow * 0.2) * (ph_luma(soil) / max(ph_luma(ph_avg(PH_MUD)), 0.01) * 0.3 + 0.7);
		float edge = min(min(ff.x, 1.0 - ff.x) * field_size.x, min(ff.y, 1.0 - ff.y) * field_size.y);
		float balk = smoothstep(0.15, 0.4, edge);
		col = mix(col, field, fk2 * balk * own);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), fk2 * balk * own * 0.5);
	}
	// дворы: утоптанная земля у жилищ
	float yk = smoothstep(0.25, 0.7, se.g + (n_mid - 0.5) * 0.3);
	vec3 dirt = ph_tone(PH_MUD, ph_col(PH_MUD, uv * 1.7), yard_color);
	col = mix(col, dirt, yk * 0.8);
	nm = mix(nm, ph_nrm(PH_MUD, uv * 1.7), yk * 0.8);
	// альпийские луга выше 16–26
	float ak = smoothstep(16.0, 26.0, h + (n_mid - 0.5) * 8.0);
	// (#220) альпийский луг: ниже — сочнее и темнее, выше — бурый, каменистый; на гребнях выгорает
	vec3 alpine_c = mix(vec3(0.30, 0.30, 0.16), vec3(0.33, 0.29, 0.19), smoothstep(20.0, 30.0, h) + clamp(-curv, 0.0, 1.0) * 0.4);
	vec3 alpine = ph_tone(PH_ALPINE, ph_col2(PH_ALPINE, uv * 0.8, n_mid), alpine_c);
	col = mix(col, alpine, ak);
	nm = mix(nm, ph_nrm(PH_ALPINE, uv * 0.8), ak);
	// скалы на уклонах и вверху
	vec3 rnm;
	vec3 rock = rock_tri(vec3(world_pos.x, h, world_pos.z), world_nrm, rnm);
	// цвет породы: пласты по высоте (наклонены и изогнуты шумом), между ними — тёплые и холодные
	float layer = (h + n_big * 9.0 + world_pos.x * 0.04) / strata_step;
	float band = fract(layer);
	float band_id = fract(sin(floor(layer) * 12.9898) * 43758.55);
	vec3 warm = mix(strata_warm, strata_desert, smoothstep(0.3, 0.8, dry));
	vec3 strata = mix(strata_cool, warm, smoothstep(0.25, 0.75, band_id) * (1.0 - coldness * 0.6));
	strata *= 0.7 + 0.45 * smoothstep(0.0, 0.2, band) * smoothstep(1.0, 0.75, band);  // тёмные швы между пластами
	rock = ph_tone(PH_ROCK, mix(rock, vec3(ph_luma(rock)), 0.35), mix(rock_color, strata, 0.85));
	// гребни светлее (выветрены, на солнце), ложбины и промоины темнее и влажнее
	rock *= 1.0 + clamp(-curv, 0.0, 1.0) * 0.35 - clamp(curv, 0.0, 1.0) * 0.3;
	rock = mix(rock, rock * vec3(0.8, 0.78, 0.74), smoothstep(0.3, 0.8, ero.r));
	float rock_k = smoothstep(0.28, 0.5, slope + (n_mid - 0.5) * 0.22 + ero.r * 0.15 - curv * 0.08);
	rock_k = max(rock_k, smoothstep(tl + 4.0, tl + 14.0, h + (n_mid - 0.5) * 6.0 - curv * 4.0) * 0.85);
	// осыпи: светлый каменный нанос у подножий скал, пятнами по шуму, не на гребнях и не на полях
	float scree = smoothstep(0.45, 0.9, ero.g + (n_mid - 0.5) * 0.3) * (1.0 - fk2) * (1.0 - fm);
	scree *= smoothstep(0.4, -0.1, -curv);
	vec3 scree_c = mix(rock, ph_tone(PH_ROCK, ph_col(PH_ROCK, uv * 2.0), rock_color * 1.3), 0.5) * 1.05;
	col = mix(col, scree_c, scree * 0.6);
	col = mix(col, rock, rock_k);
	col *= 1.0 - smoothstep(0.2, 0.8, ero.r) * 0.25 * smoothstep(4.0, 10.0, h);
	nm = mix(nm, rnm, max(rock_k, scree * 0.6));
	// песок у моря и мокрый песок у кромки
	float beach = smoothstep(1.05, 0.45, h + (n_mid - 0.5) * 0.6) * (1.0 - wet * 0.5);
	vec3 sand = ph_tone(PH_SAND, ph_col2(PH_SAND, uv * 1.5, n_mid), vec3(0.70, 0.62, 0.45));
	sand = mix(sand * 0.7, sand, smoothstep(0.05, 0.5, h));
	col = mix(col, sand, beach);
	nm = mix(nm, ph_nrm(PH_SAND, uv * 1.5), beach);
	// дно моря, рек и озёр
	vec3 seabed = mix(sand * 0.9, sand * vec3(0.45, 0.5, 0.45), smoothstep(-0.5, -5.0, h));
	col = mix(col, seabed, smoothstep(0.05, -0.4, h));
	// снег (#220): копится в ложбинах и карах, сдувается с гребней; на крутых стенах — только полосами
	// в промоинах (кулуары), граница неровная, языками вниз по ложбинам; в холодных землях — и ниже
	float sl = mix(snow_line.x, snow_line.y, coldness);
	float snow_h = h + (n_mid - 0.5) * 10.0 + ero.r * 4.0 + curv * 6.0;
	float snow = smoothstep(sl - 3.0, sl + 2.0, snow_h);
	float steep = smoothstep(0.45, 0.75, slope);
	snow *= 1.0 - steep * (1.0 - smoothstep(0.35, 0.7, ero.r + curv * 0.5)) * 0.85;
	snow = smoothstep(0.15, 0.6, snow);  // чёткий край снежника
	snow = max(snow, smoothstep(0.8, 0.95, cold + (n_mid - 0.5) * 0.1) * (1.0 - smoothstep(0.5, 0.8, slope) * 0.7));
	vec3 snow_c = ph_tone(PH_SNOW, ph_col(PH_SNOW, uv * 0.7), vec3(0.86, 0.89, 0.95));
	snow_c *= mix(vec3(0.82, 0.88, 1.0), vec3(1.0), smoothstep(0.6, -0.2, curv));  // в ложбинах снег голубее (тень)
	col = mix(col, snow_c, snow);
	nm = mix(nm, ph_nrm(PH_SNOW, uv * 0.7), snow);

	// политический режим: заливка государства, у границы гуще, граница светится
	vec3 glow = vec3(0.0);
	if (political > 0.001 && h > -0.3) {
		float border_px;
		float near_b;
		int sid = state_at(world_pos.xz / cell_units, border_px, near_b);
		if (sid >= 2) {
			vec3 sc = pow(state_color(sid), vec3(2.2));  // палитра — sRGB
			vec3 hue = sc / max(max(sc.r, max(sc.g, sc.b)), 1e-3);
			vec3 tinted = sc * clamp(ph_luma(col) / max(ph_luma(sc), 1e-3), 0.6, 1.6);
			col = mix(col, tinted, (state_fill + state_pool * near_b) * political);
			float line = 1.0 - smoothstep(1.2, 3.0, border_px);
			float halo = 1.0 - smoothstep(2.0, 12.0, border_px);
			glow = hue * (line * border_glow + halo * halo * 0.5) * political;
			col = mix(col, sc, line * political);
		}
	}

	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = mix(0.95, 0.6, snow) - smoothstep(0.3, -0.2, h) * 0.3;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = mix(1.0, 1.6, rock_k) * (1.0 - snow * 0.5);
}

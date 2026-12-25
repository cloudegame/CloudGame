// Рельеф 3D-карты мира (#217; перенесено из пробы 3D probe3d/shaders/terrain.gdshader): фотоматериалы CC0
// смешиваются по высоте, уклону и данным клеток мира (cell_tex: R лес, G сырость, B сухость, A холод —
// scripts/view/world3d/relief.gd). Лес — та же формула, что у расстановки деревьев (relief.gd, forest_mask):
// под деревьями подстилка; у дальних кусков без деревьев (canopy = 1) лес — тёмная крона сверху.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/world3d/photo.gdshaderinc"
#include "res://assets/shaders/map_smooth.gdshaderinc"

uniform sampler2D cell_tex : filter_linear, repeat_disable;  // данные клеток мира (см. выше)
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float cell_units = 8.0;
uniform sampler2D forest_noise : filter_linear_mipmap, repeat_enable;  // шум леса (relief.gd)
uniform float forest_noise_units = 160.0;
uniform vec2 forest_edge = vec2(0.47, 0.6);
uniform float forest_shift = 0.6;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;  // бесшовный шум (пятна)
uniform float snow_line = 40.0;
uniform float relief = 1.0;  // 1 — настоящий рельеф, к 0 — сплющен в бумажную карту
uniform float tile = 0.16;  // плиток фотоматериала на единицу рельефа
uniform float rock_tile = 0.07;
// средние цвета (линейные) — фото приводятся к ним, детали остаются от фото
uniform vec3 grass_color = vec3(0.22, 0.31, 0.105);
uniform vec3 dry_grass_color = vec3(0.42, 0.38, 0.17);
uniform vec3 rock_color = vec3(0.21, 0.195, 0.175);
uniform vec3 canopy_color = vec3(0.06, 0.10, 0.04);
uniform vec3 canopy_cold_color = vec3(0.04, 0.07, 0.04);
instance uniform float canopy = 0.0;  // 1 — у куска нет деревьев: лес рисуется кроной
uniform vec2 canopy_range = vec2(330.0, 400.0);  // дальше от камеры деревья не рисуются — лес кроной (плавно)

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize(NORMAL);  // нормаль модели: уклон и материалы не меняются при сплющивании
}

float n(vec2 p) { return texture(noise_tex, p).r; }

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

	// лес (как relief.gd forest_mask)
	float fm = texture(forest_noise, world_pos.xz / forest_noise_units).r + (cd.r - 0.5) * forest_shift;
	fm = smoothstep(forest_edge.x, forest_edge.y, fm);
	fm *= smoothstep(0.6, 1.6, h) * smoothstep(38.0, 30.0, h) * smoothstep(0.55, 0.35, slope);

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
	// альпийские луга выше 16–26
	float ak = smoothstep(16.0, 26.0, h + (n_mid - 0.5) * 8.0);
	vec3 alpine = ph_tone(PH_ALPINE, ph_col2(PH_ALPINE, uv * 0.8, n_mid), vec3(0.33, 0.31, 0.18));
	col = mix(col, alpine, ak);
	nm = mix(nm, ph_nrm(PH_ALPINE, uv * 0.8), ak);
	// скалы на уклонах и вверху
	vec3 rnm;
	vec3 rock = rock_tri(vec3(world_pos.x, h, world_pos.z), world_nrm, rnm);
	rock = ph_tone(PH_ROCK, mix(rock, vec3(ph_luma(rock)), 0.35), mix(rock_color, vec3(0.36, 0.27, 0.18), dk));
	float rock_k = smoothstep(0.28, 0.5, slope + (n_mid - 0.5) * 0.22);
	rock_k = max(rock_k, smoothstep(30.0, 42.0, h) * 0.6);
	col = mix(col, rock, rock_k);
	nm = mix(nm, rnm, rock_k);
	// песок у моря и мокрый песок у кромки
	float beach = smoothstep(1.05, 0.45, h + (n_mid - 0.5) * 0.6) * (1.0 - wet * 0.5);
	vec3 sand = ph_tone(PH_SAND, ph_col2(PH_SAND, uv * 1.5, n_mid), vec3(0.70, 0.62, 0.45));
	sand = mix(sand * 0.7, sand, smoothstep(0.05, 0.5, h));
	col = mix(col, sand, beach);
	nm = mix(nm, ph_nrm(PH_SAND, uv * 1.5), beach);
	// дно моря, рек и озёр
	vec3 seabed = mix(sand * 0.9, sand * vec3(0.45, 0.5, 0.45), smoothstep(-0.5, -5.0, h));
	col = mix(col, seabed, smoothstep(0.05, -0.4, h));
	// снег: в горах выше snow_line, в холодных землях (снега, ледники) — и ниже
	float snow = smoothstep(snow_line - 4.0, snow_line + 3.0, h + (n_mid - 0.5) * 10.0);
	snow = max(snow, smoothstep(0.8, 0.95, cold + (n_mid - 0.5) * 0.1));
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

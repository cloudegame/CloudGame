// Земля по природным параметрам: реалистичные переходы между биомами (экотоны).
//
// Вместо карты биомов на вход идёт поле параметров клеток field (RGBA: влажность, температура,
// высота, плодородие; 0..1, одна клетка = один тексель, см. scripts/view/terrain_field.gd).
// Поле сглаживается кубическим B-сплайном — ни на каком масштабе нет «ступенек» клеток.
// Из параметров считаются веса материалов (scripts/view/ecotone.gd, те же формулы), а смешиваются
// материалы по «весу и высоте»: где у материала выше рельеф (пучок травы, плита камня, сугроб),
// он проступает раньше. Поэтому песок появляется между пучками травы, камень — сквозь траву на склонах.
// Рельеф освещён сверху-слева (тени склонов).
//
// Как подключить: прямоугольник размером field_cells * cell_px, материал с этим шейдером,
// field = TerrainField.to_texture(), пороги — Ecotone.shader_params() (задаются только в ecotone.gd).
// Стоимость: 3 бикубические выборки поля (12 выборок текстуры), общие шумы, затем цвет только
// тех материалов, что видны в пикселе (обычно 1–3). Мелкие детали считаются только вблизи.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/ground_materials.gdshaderinc"

uniform sampler2D field : filter_linear, repeat_disable;
uniform vec2 field_cells = vec2(40.0, 10.0);
uniform float cell_px = 32.0;
// Где лежит левый верхний угол поля в координатах пикселя (VERTEX). 0 — поле начинается в углу прямоугольника.
// Карта мира рисует участки в общих координатах местности: шум (рощи, трава) сплошной через границы участков,
// а поле участка сдвинуто на field_origin.
uniform vec2 field_origin = vec2(0.0);
// Пороги экотонов — значения по умолчанию те же, что в ecotone.gd (оттуда и передаются).
uniform float sea_level = 0.3;
uniform float lapse = 0.6;
uniform vec2 snow_te = vec2(0.02, 0.09);
uniform vec2 snow_slope = vec2(0.45, 0.8);
uniform vec2 rock_slope = vec2(0.5, 0.9);
uniform vec2 rock_cold = vec2(0.06, 0.14);
uniform vec2 rock_alt = vec2(0.45, 0.75);
uniform vec2 forest_m = vec2(0.42, 0.66);
uniform vec2 forest_te = vec2(0.13, 0.28);
uniform vec2 forest_slope = vec2(0.35, 0.65);
uniform vec2 grass_m = vec2(0.08, 0.3);
uniform vec2 green_m = vec2(0.3, 0.6);
uniform vec2 warm_te = vec2(0.1, 0.24);
uniform vec2 tundra_te = vec2(0.12, 0.26);
uniform vec2 sand_m = vec2(0.04, 0.16);
uniform vec2 earth_rise = vec2(0.05, 0.14);
uniform vec2 earth_fall = vec2(0.18, 0.32);
uniform float earth_max = 0.7;
uniform vec2 swamp_m = vec2(0.72, 0.88);
uniform vec2 swamp_alt = vec2(0.04, 0.12);
uniform vec2 swamp_slope = vec2(0.08, 0.2);
uniform float beach_flat = 0.03;
uniform float beach_steep = 0.008;
uniform vec2 beach_slope = vec2(0.1, 0.5);
uniform vec2 tropic_te = vec2(0.74, 0.86);
uniform vec2 jungle_m = vec2(0.5, 0.84);
uniform float savanna_open = 0.9;
uniform vec2 hamada_te = vec2(0.68, 0.8);
uniform vec2 hamada_m = vec2(0.1, 0.3);
uniform vec2 hamada_alt = vec2(0.08, 0.26);
uniform vec2 salt_fert = vec2(0.003, 0.012);
uniform vec2 salt_m = vec2(0.12, 0.28);
uniform vec2 salt_slope = vec2(0.04, 0.14);
uniform float clump_px = 90.0;
uniform float clump_edge = 0.07;
uniform float clump_stretch = 1.8;
uniform float slope_step_px = 8.0;
uniform float slope_k = 10.0;
// Смешивание по высоте: насколько рельеф материала важнее его веса и мягкость стыка.
uniform float blend_height : hint_range(0.0, 1.5) = 0.8;
uniform float blend_depth : hint_range(0.01, 0.3) = 0.1;
// Тени рельефа: сила и «преувеличение» высоты.
uniform float hillshade : hint_range(0.0, 2.0) = 1.0;
// Ветер: светлые волны, бегущие по траве.
uniform vec2 wind_dir = vec2(1.0, 0.35);
uniform float wind_speed = 40.0;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.6;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

float ss(vec2 e, float x) {
	return smoothstep(e.x, e.y, x);
}

// Кубический B-сплайн по 4 билинейным выборкам (без «ромбов» билинейной интерполяции).
vec4 field_at(vec2 p) {
	vec2 st = (p - field_origin) / cell_px - 0.5;
	vec2 i = floor(st);
	vec2 f = st - i;
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 u = 1.0 - f;
	vec2 w0 = u * u * u / 6.0;
	vec2 w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	vec2 w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0;
	vec2 w3 = f3 / 6.0;
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 h0 = (i - 0.5 + w1 / g0) / field_cells;
	vec2 h1 = (i + 1.5 + w3 / g1) / field_cells;
	vec4 t00 = texture(field, vec2(h0.x, h0.y));
	vec4 t10 = texture(field, vec2(h1.x, h0.y));
	vec4 t01 = texture(field, vec2(h0.x, h1.y));
	vec4 t11 = texture(field, vec2(h1.x, h1.y));
	return g0.y * (g0.x * t00 + g1.x * t10) + g1.y * (g0.x * t01 + g1.x * t11);
}

void fragment() {
	vec2 p = local_px;
	vec4 v = field_at(p);
	float m = v.x;
	// Крутизна — по разности высот (так же в TerrainField.slope_at).
	vec2 grad = vec2(field_at(p + vec2(slope_step_px, 0.0)).z - v.z, field_at(p + vec2(0.0, slope_step_px)).z - v.z)
		/ slope_step_px;
	float s = length(grad) * cell_px * slope_k;

	// ---- Веса покрытия (как Ecotone.describe) ----
	float alt = clamp((v.z - sea_level) / (1.0 - sea_level), 0.0, 1.0);
	float te = v.y - alt * lapse;
	float snow = (1.0 - ss(snow_te, te)) * (1.0 - ss(snow_slope, s));
	float rock = max(ss(rock_slope, s), (1.0 - ss(rock_cold, te)) * ss(rock_alt, alt));
	float beach_w = mix(beach_flat, beach_steep, ss(beach_slope, s));
	float warm = ss(warm_te, te);
	float tropic = ss(tropic_te, te);
	float jungle = tropic * ss(jungle_m, m);
	float savanna = tropic * (1.0 - ss(jungle_m, m));
	float swamp = ss(swamp_m, m) * (1.0 - ss(swamp_alt, alt)) * (1.0 - ss(swamp_slope, s)) * warm;
	float beach = (1.0 - smoothstep(beach_w * 0.5, beach_w, alt)) * (1.0 - snow) * (1.0 - swamp);
	float salt = (1.0 - ss(salt_fert, v.w)) * (1.0 - ss(salt_m, m)) * (1.0 - ss(salt_slope, s)) * warm * (1.0 - beach);
	float hamada = (1.0 - ss(hamada_m, m)) * ss(hamada_te, te) * ss(hamada_alt, alt) * (1.0 - salt) * (1.0 - beach);
	// Влага даёт рощи и перелески (пятна), холод — редкий низкий лес; в тропиках саванна разрежает рощи,
	// джунгли — сплошной лес.
	float woods = max(ss(forest_m, m) * (1.0 - savanna * savanna_open), jungle) * (1.0 - ss(forest_slope, s))
		* (1.0 - beach) * (1.0 - swamp * 0.85) * (1.0 - snow) * mix(0.85, 1.0, v.w);
	float density = ss(forest_te, te);
	float canopy = 0.0;
	if (woods > 0.02) {
		float clump = clamp((nz_fbm4(p / clump_px + 71.3) - 0.5) * clump_stretch + 0.5, 0.0, 1.0);
		canopy = smoothstep(1.0 - woods - clump_edge, 1.0 - woods + clump_edge, clump) * density;
	}
	float grass = ss(grass_m, m) * warm * (1.0 - swamp * 0.7) * (1.0 - beach) * (1.0 - salt);
	float dryness = 1.0 - ss(green_m, m);
	float tundra = (1.0 - ss(tundra_te, te)) * (1.0 - beach);
	float sand = (1.0 - ss(sand_m, m)) * warm * (1.0 - hamada) * (1.0 - salt);
	float earth = ss(earth_rise, m) * (1.0 - ss(earth_fall, m)) * warm * earth_max * (1.0 - beach) * (1.0 - hamada)
		* (1.0 - salt);

	// ---- Шумы пикселя ----
	float detail = 1.0 - smoothstep(1.2, 3.0, length(fwidth(p)));
	Ground g = make_ground(p, detail, wind_dir, wind_speed, wind_strength, TIME);
	// Пучки сухой травы: круглые кочки на ячейках, чем суше — тем реже и мельче.
	// Вдали пучки мельче пикселя — вместо них ровный средний покров.
	float tuft = 0.45;
	if (detail > 0.0 && dryness > 0.02) {
		vec2 tq = p / 5.0 + (vec2(nz_value(p / 9.0), nz_value(p / 9.0 + 3.1)) - 0.5) * 1.2;
		float tv = nz_voronoi(tq).x;
		float size = nz_value(p / 6.0 + 19.0);
		tuft = mix(0.45, (1.0 - smoothstep(0.1, 0.25 + 0.35 * size, tv)) * (0.5 + 0.5 * size), detail);
	}

	// ---- Смешивание по весу и высоте материала ----
	// Порядок: трава, лесная подстилка, песок, сухая земля, тундра, камень, снег, пляж, болото,
	// каменистая пустыня, солончак.
	float w[11];
	float ht[11];
	w[0] = grass * (1.0 - canopy);
	w[1] = canopy;
	w[2] = sand;
	w[3] = earth;
	w[4] = tundra * (1.0 - canopy);
	w[5] = rock;
	w[6] = snow;
	w[7] = beach;
	w[8] = swamp * (1.0 - canopy);
	w[9] = hamada;
	w[10] = clamp(salt * (0.7 + 0.6 * g.mid), 0.0, 1.0);  // край солончака лопастями
	ht[0] = mix(g.blades, tuft, dryness);
	ht[1] = 0.5 + 0.3 * g.mid;
	ht[2] = 0.15 + 0.5 * g.big;
	ht[3] = 0.3 + 0.35 * g.mid;
	ht[4] = 0.35 + 0.45 * g.mid;
	ht[5] = 0.2 + 0.8 * smoothstep(0.35, 0.65, g.big + (g.mid - 0.5) * 0.6);
	ht[6] = 0.45 + 0.55 * g.big;
	ht[7] = 0.3;
	ht[8] = 0.15 + 0.6 * g.mid;
	ht[9] = 0.25 + 0.5 * g.mid;
	ht[10] = 0.1 + 0.55 * g.mid;
	float top = 0.0;
	for (int k = 0; k < 11; k++) {
		ht[k] = w[k] + ht[k] * blend_height;
		top = max(top, w[k] > 0.001 ? ht[k] : 0.0);
	}
	vec3 col = vec3(0.0);
	float total = 0.0;
	for (int k = 0; k < 11; k++) {
		float b = w[k] > 0.001 ? max(ht[k] - top + blend_depth, 0.0) : 0.0;
		if (b <= 0.0) {
			continue;
		}
		vec3 c;
		if (k == 0) {
			// Трава: от сочной зелени к выгоревшей степной, у холода — серо-оливковая.
			c = dryness < 0.02 ? biome_color(0, g) : (dryness > 0.98 ? biome_color(2, g)
				: mix(biome_color(0, g), biome_color(2, g), dryness));
			c = mix(c, c * vec3(0.92, 0.95, 0.9) + vec3(0.03), tundra * 0.6);
			// В тропиках вместо степной травы — высокая золотистая трава саванны (сочная зелень остаётся у джунглей).
			if (savanna > 0.02) {
				c = mix(c, biome_color(11, g), savanna * smoothstep(0.0, 0.35, dryness));
			}
		} else if (k == 1) {
			// Под кронами: лесная подстилка, в тропиках — сырая красная почва джунглей.
			c = tropic < 0.02 ? biome_color(1, g) : (tropic > 0.98 ? biome_color(10, g)
				: mix(biome_color(1, g), biome_color(10, g), tropic));
		} else if (k == 2) {
			// Пески: барханы — пологий светлый наветренный склон и резкая тень подветренного.
			float dn = fract(dot(p, vec2(0.011, 0.006)) + g.big * 1.4 + g.mid * 0.3);
			float lee = smoothstep(0.72, 0.86, dn) * (1.0 - smoothstep(0.9, 1.0, dn));
			c = biome_color(3, g) * (mix(0.95, 1.06, smoothstep(0.0, 0.8, dn)) - lee * 0.1);
		} else if (k == 3) {
			// Сухая земля; в тропиках краснее (латерит).
			c = biome_color(9, g);
			c = mix(c, c * vec3(1.1, 0.86, 0.74), tropic * 0.8);
		} else if (k == 4) {
			c = biome_color(5, g);
		} else if (k == 5) {
			c = biome_color(7, g);
		} else if (k == 6) {
			c = biome_color(4, g);
		} else if (k == 7) {
			// Пляж: ниже уровня моря песок мокрый и темнее.
			c = biome_color(8, g) * mix(1.0, 0.82, smoothstep(0.0, -0.01, v.z - sea_level));
		} else if (k == 8) {
			c = biome_color(6, g);
		} else if (k == 9) {
			c = biome_color(12, g);
		} else {
			// Солончак: к краю корка тоньше — сквозь соль проступает песок.
			c = mix(biome_color(3, g), biome_color(13, g), smoothstep(0.2, 0.85, w[10]));
		}
		col += c * b;
		total += b;
	}
	col /= max(total, 0.0001);

	// Тени рельефа: свет сверху-слева.
	vec3 n = normalize(vec3(-grad * cell_px * slope_k, 1.0));
	float light = dot(n, normalize(vec3(-1.0, -1.0, 1.4))) - 1.4 / length(vec3(-1.0, -1.0, 1.4));
	col *= 1.0 + light * hillshade;
	COLOR = vec4(col, 1.0);
}

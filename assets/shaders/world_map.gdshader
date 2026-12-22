// Природная карта мира для дальнего масштаба: «рисованная» карта в стиле игры.
//
// Как подключить: прямоугольник (ColorRect или Sprite2D) на всю карту мира, материал с этим шейдером и три картинки
// размером с карту (или кратно больше):
//   height_map — FORMAT_RF, высота клетки как в WorldMap.heights (примерно -1..1), фильтр линейный;
//                читается кубическим B-сплайном — берег и рельеф гладкие, клеток не видно;
//   biome_map  — FORMAT_R8, номер биома карты / 255 (номера ниже); цвета биомов смешиваются по весам
//                16 соседних клеток (B-сплайн), граница биома — плавная кривая;
//                клеткам моря ставьте 8 (пляж): там, где изрезанный берег заходит в клетку моря, будет песок;
//   water_map  — FORMAT_R8, реки и озёра 0..1 (удобно рисовать вчетверо крупнее карты, с мягким краем).
// Номера биомов карты (0–8 и 10–13 совпадают с ground.gdshader, 9 — только на карте):
//   0 луг, 1 смешанный лес, 2 степь, 3 пустыня (пески), 4 снег, 5 тундра, 6 болото, 7 горы, 8 пляж, 9 тайга,
//   10 джунгли, 11 саванна, 12 каменистая пустыня, 13 солончак (тропики, задача #57).
// Палитра — docs/art-style.md, раздел «Карта мира».
//
// Что рисуется: море с глубиной и береговыми линиями-«волнами», тёмная обводка берега, отмывка рельефа
// (свет сверху-слева), у каждого биома свой цвет и узор (кроны леса, штрихи степи, барханы, кочки болота…),
// реки и озёра, лёгкая зернистость бумаги. Толщина линий постоянна в пикселях экрана при любом масштабе.
// fade — общая прозрачность: при приближении карта плавно уступает место детальной местности.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/map_smooth.gdshaderinc"

uniform sampler2D height_map : filter_linear, repeat_disable;
uniform sampler2D biome_map : filter_nearest, repeat_disable;
uniform sampler2D sea_map : filter_linear, repeat_disable;    // гладкая глубина моря 0 (берег) … 1 (открытое море)
uniform sampler2D lake_map : filter_linear, repeat_disable;   // FORMAT_R8 размером с карту: 1 — клетка озера
// FORMAT_R8 размером с карту: 1 — клетка солёного (бессточного) озера, #55. Не задана — все озёра пресные.
uniform sampler2D salt_lake_map : filter_linear, repeat_disable, hint_default_black;
uniform vec2 water_size = vec2(2048.0, 1024.0);   // размер картинки рек (обычно map_cells × 4)
uniform sampler2D water_map : filter_linear, repeat_disable;
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float sea_level = 0.0;
// Сила отмывки рельефа и узоров биомов.
uniform float relief_strength : hint_range(0.0, 3.0) = 1.0;
uniform float pattern_strength : hint_range(0.0, 1.0) = 1.0;
// Изрезанность берега (в долях высоты): берег не повторяет «лесенку» клеток.
uniform float coast_wobble : hint_range(0.0, 0.08) = 0.035;
// Толщина обводки берега в пикселях экрана.
uniform float coast_ink_px : hint_range(0.0, 4.0) = 1.3;
uniform float fade : hint_range(0.0, 1.0) = 1.0;

const vec3 SEA_SHALLOW = vec3(0.553, 0.757, 0.769);  // #8dc1c4
const vec3 SEA_MID = vec3(0.333, 0.565, 0.667);      // #5590aa
const vec3 SEA_DEEP = vec3(0.157, 0.341, 0.494);     // #28577e
const vec3 SEA_ABYSS = vec3(0.110, 0.243, 0.380);    // #1c3e61
const vec3 SEA_LINE = vec3(0.886, 0.937, 0.925);     // #e2efec — береговые «волны»
const vec3 INK = vec3(0.235, 0.271, 0.255);          // #3c4541 — обводка берега
const vec3 RIVER = vec3(0.290, 0.506, 0.643);        // #4a81a4
const vec3 RIVER_EDGE = vec3(0.208, 0.322, 0.345);   // #355258
const vec3 SALT_WATER = vec3(0.533, 0.776, 0.757);   // #88c6c1 — молочно-бирюзовая вода солёного озера
const vec3 SHADOW_TINT = vec3(0.30, 0.34, 0.48);     // холодная тень рельефа
const vec3 LIGHT_TINT = vec3(1.0, 0.96, 0.86);       // тёплый свет

vec3 hex3(int c) {
	return vec3(float((c >> 16) & 255), float((c >> 8) & 255), float(c & 255)) / 255.0;
}

// Основной цвет биома на карте.
vec3 biome_base(int id) {
	if (id == 0) return hex3(0x93b062);   // луг
	if (id == 1) return hex3(0x6a944c);   // смешанный лес
	if (id == 2) return hex3(0xc6b673);   // степь
	if (id == 3) return hex3(0xe2c98c);   // пустыня
	if (id == 4) return hex3(0xeef1f2);   // снег
	if (id == 5) return hex3(0xa9aa86);   // тундра
	if (id == 6) return hex3(0x768c64);   // болото
	if (id == 7) return hex3(0xa39784);   // горы
	if (id == 8) return hex3(0xe6d7a3);   // пляж
	if (id == 10) return hex3(0x3f7a3c);  // джунгли
	if (id == 11) return hex3(0xcfab58);  // саванна
	if (id == 12) return hex3(0xbb8c60);  // каменистая пустыня
	if (id == 13) return hex3(0xe2d8c4);  // солончак: теплее и серее снега
	return hex3(0x527650);                // тайга
}

const int BIOME_COUNT = 14;

float height_at(vec2 uv) {
	return map_bspline(height_map, uv, map_cells).r;
}

// Пятно-«крона»: ячеистый шум, тёмная крона и тень, сдвинутая вправо-вниз (свет сверху-слева).
// Возвращает x — крона, y — тень. aa — ширина сглаживания в единицах ячейки.
vec2 blobs(vec2 q, float radius, float aa) {
	float d = sqrt(nz_voronoi(q).x);
	float ds = sqrt(nz_voronoi(q - vec2(0.18, 0.22)).x);
	float crown = 1.0 - smoothstep(radius - aa, radius + aa, d);
	float shadow = (1.0 - smoothstep(radius - aa, radius + aa, ds)) * (1.0 - crown);
	return vec2(crown, shadow);
}

// Узор биома поверх основного цвета. q — координаты в клетках карты, px — размер пикселя экрана в клетках.
// shade — освещённость с мелкими «скалами», shade_soft — только по рельефу клеток (гладкая).
vec3 biome_pattern(int id, vec3 col, vec2 q, float px, float shade, float shade_soft) {
	float aa = clamp(px * 0.9, 0.02, 0.4);
	if (id == 1 || id == 9) {
		// Лес: кроны деревьев. Тайга — мельче, гуще и темнее.
		bool taiga = id == 9;
		float density = smoothstep(0.25, 0.6, nz_fbm3(q * 0.21 + 3.1));
		vec2 b = blobs(q * (taiga ? 0.95 : 0.7), taiga ? 0.34 : 0.40, aa * 1.2);
		vec3 crown_col = taiga ? hex3(0x34553a) : hex3(0x46743a);
		vec3 hl = taiga ? hex3(0x5f8559) : hex3(0x86ad5e);
		float k = mix(0.55, 1.0, density);
		col = mix(col, col * 0.62, b.y * 0.7 * k);
		col = mix(col, crown_col, b.x * 0.85 * k);
		// Светлый блик на кроне со стороны света.
		vec2 bh = blobs(q * (taiga ? 0.95 : 0.7) + vec2(0.1, 0.12), taiga ? 0.17 : 0.22, aa);
		col = mix(col, hl, bh.x * b.x * 0.55 * k);
	} else if (id == 0) {
		// Луг: мягкие пятна и редкие кустики.
		col *= 0.95 + 0.1 * nz_fbm3(q * 0.35);
		vec2 b = blobs(q * 0.5 + 9.0, 0.16, aa);
		float some = step(0.72, nz_hash12(floor(q * 0.5 + 9.0)));
		col = mix(col, hex3(0x5f8a43), b.x * some * 0.8);
		col = mix(col, col * 0.75, b.y * some * 0.6);
	} else if (id == 2) {
		// Степь: короткие горизонтальные штрихи ковыля.
		col *= 0.96 + 0.08 * nz_fbm3(q * 0.3 + 5.0);
		vec2 g = q * vec2(0.9, 2.6);
		vec2 gi = floor(g);
		vec2 gf = fract(g);
		float h = nz_hash12(gi);
		float off = nz_hash12(gi + 3.3) * 0.5;
		float dash = (1.0 - smoothstep(0.04, 0.04 + aa * 2.6, abs(gf.y - 0.5)))
			* step(off, gf.x) * step(gf.x, off + 0.45) * step(0.45, h);
		col = mix(col, hex3(0x9c8d4e), dash * 0.65);
	} else if (id == 3) {
		// Пустыня: барханы — светлый наветренный склон, тень и тонкий гребень.
		float wob = nz_fbm3(q * 0.18) * 5.0;
		float s = sin(q.x * 1.25 + q.y * 0.55 + wob);
		col *= 0.96 + 0.07 * s;
		float crest = 1.0 - smoothstep(0.0, 0.08 + aa, abs(s - 0.92));
		col = mix(col, hex3(0xb58f55), crest * 0.55);
	} else if (id == 4) {
		// Снег: голубоватая тень на склонах. Берём гладкую освещённость: мелкий шум «скал» на белом
		// при приближении распадается на чёрно-белые точки («соль с перцем»).
		col = mix(col, hex3(0xaebfd2), smoothstep(0.0, 0.45, 1.0 - shade_soft) * 0.85);
	} else if (id == 5) {
		// Тундра: лишайник пятнами и мелкие кочки.
		col = mix(col, hex3(0x8f9572), smoothstep(0.45, 0.7, nz_fbm3(q * 0.4 + 2.0)) * 0.6);
		vec2 b = blobs(q * 1.1, 0.12, aa);
		col = mix(col, hex3(0x7a7f60), b.x * step(0.55, nz_hash12(floor(q * 1.1))) * 0.8);
	} else if (id == 6) {
		// Болото: окна воды и пучки осоки.
		float pools = smoothstep(0.58, 0.62 + aa, nz_fbm3(q * 0.55 + 7.0));
		col = mix(col, hex3(0x6e9a9a), pools * 0.75);
		vec2 g = q * vec2(1.3, 1.9);
		vec2 gf = fract(g) - 0.5;
		float tuft = (1.0 - smoothstep(0.03, 0.03 + aa * 2.0, abs(gf.y)))
			* (1.0 - smoothstep(0.18, 0.2 + aa, abs(gf.x))) * step(0.5, nz_hash12(floor(g)));
		col = mix(col, hex3(0x48613f), tuft * 0.7 * (1.0 - pools));
	} else if (id == 7) {
		// Горы: каменные гряды (ridged-шум) и осыпи.
		float r = 1.0 - abs(nz_fbm4(q * 0.33) * 2.0 - 1.0);
		col = mix(col, hex3(0x7d7262), smoothstep(0.75, 0.95, r) * 0.6);
		col *= 0.97 + 0.05 * nz_value(q * 1.3);
	} else if (id == 8) {
		col *= 0.97 + 0.05 * nz_value(q * 1.7);
	} else if (id == 10) {
		// Джунгли: сплошной полог крупных крон разного оттенка, глубокие тени между ними.
		vec2 b = blobs(q * 0.62 + 4.0, 0.46, aa * 1.2);
		col = mix(col, col * 0.55, b.y * 0.8);
		float tone = nz_hash12(floor(q * 0.62 + 4.0));
		col = mix(col, mix(hex3(0x2c5e33), hex3(0x4f8c45), tone), b.x * 0.9);
		vec2 bh = blobs(q * 0.62 + 4.1, 0.24, aa);
		col = mix(col, hex3(0x7cb457), bh.x * b.x * 0.5);
	} else if (id == 11) {
		// Саванна: пятна красной земли и редкие зонтики акаций с тенью вправо-вниз.
		col = mix(col, hex3(0xb47a48), smoothstep(0.55, 0.75, nz_fbm3(q * 0.3 + 11.0)) * 0.45);
		vec2 g = q * 0.55 + 21.0;
		vec2 b = blobs(g * vec2(1.0, 1.6), 0.2, aa);
		float some = step(0.68, nz_hash12(floor(g * vec2(1.0, 1.6))));
		col = mix(col, col * 0.7, b.y * some * 0.7);
		col = mix(col, hex3(0x6f7436), b.x * some * 0.85);
	} else if (id == 12) {
		// Каменистая пустыня: тёмные пятна щебня и мелкие камни.
		col = mix(col, hex3(0x8f6444), smoothstep(0.5, 0.75, nz_fbm3(q * 0.4 + 6.0)) * 0.5);
		vec2 b = blobs(q * 1.4 + 2.0, 0.1, aa);
		col = mix(col, hex3(0x6e4a34), b.x * step(0.5, nz_hash12(floor(q * 1.4 + 2.0))) * 0.7);
	} else if (id == 13) {
		// Солончак: светлая корка, сеть соляных многоугольников.
		vec2 v = nz_voronoi(q * 0.9);
		col = mix(col, hex3(0xc9b89a), smoothstep(0.5, 0.75, nz_fbm3(q * 0.35 + 3.0)) * 0.4);
		col = mix(col, hex3(0xb8a68a), (1.0 - smoothstep(0.0, 0.06 + aa, v.y)) * 0.7);
	}
	return col;
}

void fragment() {
	vec2 q = UV * map_cells;                  // координаты в клетках карты
	float px = max(fwidth(q.x), 1e-4);        // сколько клеток в одном пикселе экрана

	// Высота с изрезанным берегом: шум немного двигает уровень, поэтому берег не повторяет клетки.
	float h = height_at(UV);
	float wob = (nz_fbm4(q * 0.45) - 0.5) * 2.0 * coast_wobble;
	float hn = h + wob;
	float d_sea = sea_level - hn;             // > 0 — море

	vec3 col;
	if (d_sea > 0.0) {
		// ---------- Море ----------
		// Глубина для цвета — гладкое поле (расстояние до суши и размытое дно): изолинии круглые, без ступеней.
		float sd = map_bspline(sea_map, UV, map_cells).r;
		col = mix(SEA_SHALLOW, SEA_MID, smoothstep(0.02, 0.2, sd));
		col = mix(col, SEA_DEEP, smoothstep(0.2, 0.55, sd));
		col = mix(col, SEA_ABYSS, smoothstep(0.6, 0.95, sd));
		// Мазки краски на воде.
		col *= 0.96 + 0.07 * nz_fbm3(q * vec2(0.08, 0.16) + 4.0);
		// Береговые линии-«волны» на мелководье: две-три тонкие линии вдоль берега, дальше бледнее.
		// Линии идут по гладкому полю глубины (смесь настоящего берега и поля расстояния).
		float wl = min(d_sea * 6.0, sd * 0.5 + d_sea * 2.0);
		float fw = max(fwidth(wl), 1e-5);
		for (int i = 0; i < 3; i++) {
			float level = 0.05 + float(i) * 0.06;
			float line = 1.0 - smoothstep(0.2, 0.9, abs(wl - level) / fw);
			col = mix(col, SEA_LINE, line * (0.38 - float(i) * 0.11));
		}
	} else {
		// ---------- Суша ----------
		// Биом: доли биомов под точкой по 16 соседним клеткам (веса B-сплайна) — граница плавная, без клеток.
		// Координаты чуть сдвинуты шумом, чтобы граница была живой, а не повторяла сетку.
		vec2 warp = (vec2(nz_fbm3(q * 0.16), nz_fbm3(q * 0.16 + 17.3)) - 0.5) * 4.0
			+ (vec2(nz_fbm3(q * 0.6 + 5.1), nz_fbm3(q * 0.6 + 41.7)) - 0.5) * 0.7;
		vec2 st = q + warp - 0.5;
		vec2 ci = floor(st);
		vec2 w0;
		vec2 w1;
		vec2 w2;
		vec2 w3;
		map_bspline_weights(st - ci, w0, w1, w2, w3);
		vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);
		vec4 wy = vec4(w0.y, w1.y, w2.y, w3.y);
		float bw[BIOME_COUNT];
		for (int k = 0; k < BIOME_COUNT; k++) {
			bw[k] = 0.0;
		}
		for (int j = 0; j < 4; j++) {
			for (int i = 0; i < 4; i++) {
				int id = clamp(map_id_at(biome_map, ci + vec2(float(i - 1), float(j - 1)), map_cells), 0, BIOME_COUNT - 1);
				bw[id] += wx[i] * wy[j];
			}
		}
		// Основной цвет — смесь по долям; узор — двух главных биомов, у границы плавно меняется один на другой.
		col = vec3(0.0);
		int dom = 0;
		int sec = 0;
		for (int k = 0; k < BIOME_COUNT; k++) {
			col += biome_base(k) * bw[k];
			if (bw[k] > bw[dom]) {
				sec = dom;
				dom = k;
			} else if (k != dom && (bw[k] > bw[sec] || sec == dom)) {
				sec = k;
			}
		}
		float snow_k = bw[4];

		// Отмывка рельефа: наклон по соседним клеткам и мелкий шум для «скал».
		vec2 e = 1.0 / map_cells;
		float gx = height_at(UV + vec2(e.x, 0.0)) - height_at(UV - vec2(e.x, 0.0));
		float gy = height_at(UV + vec2(0.0, e.y)) - height_at(UV - vec2(0.0, e.y));
		vec3 L = normalize(vec3(-1.0, -1.0, 1.4));
		vec3 n_soft = normalize(vec3(-gx * 14.0 * relief_strength, -gy * 14.0 * relief_strength, 1.0));
		float shade_soft = clamp(dot(n_soft, L) / L.z, 0.45, 1.35);
		float above = max(h - sea_level, 0.0);
		float rough = 0.01 + 0.035 * smoothstep(0.3, 0.7, above);
		// На снегу «скалы» почти не рисуем (snow_k — доля снега под точкой).
		rough *= 1.0 - 0.8 * snow_k;
		float n0 = nz_fbm3(q * 0.45);
		gx += (nz_fbm3(q * 0.45 + vec2(0.3, 0.0)) - n0) * rough * 6.0;
		gy += (nz_fbm3(q * 0.45 + vec2(0.0, 0.3)) - n0) * rough * 6.0;
		vec3 n = normalize(vec3(-gx * 14.0 * relief_strength, -gy * 14.0 * relief_strength, 1.0));
		float shade = clamp(dot(n, L) / L.z, 0.45, 1.35);
		// На белом снеге мелкий шум превращается в рябь: там свет только по рельефу клеток (гладкий).
		shade = mix(shade, mix(shade_soft, 1.0, 0.25), snow_k);

		vec3 pat = biome_pattern(dom, col, q, px, shade, shade_soft);
		if (sec != dom && bw[sec] > 0.05) {
			float k2 = 0.5 - 0.5 * smoothstep(0.0, 0.35, bw[dom] - bw[sec]);
			pat = mix(pat, biome_pattern(sec, col, q, px, shade, shade_soft), k2);
		}
		col = pat;
		// Свет тёплый, тень холодная.
		vec3 lit = col * mix(SHADOW_TINT * 1.4, LIGHT_TINT, smoothstep(0.45, 1.0, shade));
		col = mix(col * shade, lit * max(shade, 0.85), 0.5);
		// Высокие места чуть светлее, как на физической карте.
		col *= 0.96 + 0.1 * smoothstep(0.2, 0.75, above);

		// Реки и озёра.
		float wv = max(map_bspline(water_map, UV, water_size).r,
			smoothstep(0.25, 0.75, map_bspline(lake_map, UV, map_cells).r));
		float river = smoothstep(0.42, 0.58, wv);
		float edge = smoothstep(0.18, 0.4, wv) * (1.0 - river);
		col = mix(col, RIVER_EDGE, edge * 0.55);
		float salt_water = smoothstep(0.25, 0.75, map_bspline(salt_lake_map, UV, map_cells).r);
		col = mix(col, mix(RIVER, SALT_WATER, salt_water), river);
		// Обводка берега: тёмная линия постоянной толщины в пикселях экрана.
		float fw = max(fwidth(hn), 1e-5);
		float ink = 1.0 - smoothstep(coast_ink_px * 0.5, coast_ink_px * 0.5 + 1.0, abs(d_sea) / fw);
		col = mix(col, INK, ink * 0.85);
		// Светлая кайма песка у самой воды.
		col = mix(col, hex3(0xf0e4bc), (1.0 - smoothstep(0.0, 0.012, -d_sea)) * (1.0 - ink) * 0.35);
	}

	// Бумага: лёгкая зернистость и затемнение у края карты.
	col *= 0.965 + 0.05 * nz_value(q * 3.1 + 2.0);
	vec2 edge_d = min(UV, 1.0 - UV) * map_cells;
	col *= mix(0.78, 1.0, smoothstep(0.0, 14.0, min(edge_d.x, edge_d.y)));
	COLOR = vec4(col, fade);
}

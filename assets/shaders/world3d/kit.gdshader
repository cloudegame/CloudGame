// Материалы модульных построек 3D-карты (#246; перенесено из пробы 3D, probe3d/shaders/props.gdshader после #236).
// Фото CC0 Poly Haven — массив bld_albedo/bld_normal (scripts/view/world3d/photo.gd, BUILD_LAYERS), номера слоёв — PH_* ниже.
// kind: 0 глина/мазанка, 1 солома, 2 бревна, 3 доски, 4 дёрн, 5 камень, 6 плетень, 7 ткань, 8 кожа/тело,
// 9 кора и лапник, 10 проём, освещённый очагом изнутри (ночь; цвет огня — tint), 11 сухая кладка из сланца,
// 12 саман, 13 войлок, 14 кожа, 15 пальмовый лист, 16 береста, 17 тростник, 18 крашеное дерево (цвет — tint),
// 19 уголь (обгоревшее дерево), 20 земляная крыша, 21 сеть (сквозная).
// wear — возраст (0 новое … 1 заброшенное), burn — обгорело, pattern — узор культуры (0 нет, 1 полоса, 2 зигзаг,
// 3 ромбы, 4 столбики, 5 меандр) цветом paint в полосе band (по UV.y). Геометрия — scripts/view/world3d/kit3d.gd.
// UV и вершины модели — в метрах пробы; wpos_scale переводит мировые единицы карты в метры (для шума).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool aging = false;  // возраст и гарь — только у модульных построек (старые сцены не меняются)
uniform float wear = 0.35;
uniform float burn = 0.0;
uniform int pattern = 0;
uniform vec3 paint : source_color = vec3(0.55, 0.16, 0.08);
uniform vec2 band = vec2(0.55, 0.72);

uniform sampler2DArray bld_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bld_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float wpos_scale = 1.0;

const int PH_THATCH = 0;
const int PH_CLAY = 1;
const int PH_LOGS = 2;
const int PH_PLANKS = 3;
const int PH_STONE = 4;
const int PH_GRASS = 5;
const int PH_DIRT = 6;
const int PH_BARK = 7;
const int PH_MUD = 8;
const int PH_SLATE = 9;
const int PH_ADOBE = 10;
const int PH_CLOTH = 11;
const int PH_LEATHER = 12;

vec3 ph_col(int layer, vec2 uv) {
	return texture(bld_albedo, vec3(uv, float(layer))).rgb;
}

vec3 ph_nrm(int layer, vec2 uv) {
	return texture(bld_normal, vec3(uv, float(layer))).rgb;
}

float ph_luma(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

// средний цвет материала (последний mip-уровень массива 512×512)
vec3 ph_avg(int layer) {
	return textureLod(bld_albedo, vec3(0.5, 0.5, float(layer)), 10.0).rgb;
}

vec3 ph_tone(int layer, vec3 c, vec3 target) {
	return c / max(ph_avg(layer), vec3(0.003)) * target;
}

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * wpos_scale;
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
		// сухие светлые пятна обмазки и тёмные потёки с карниза (вертикальные полосы сверху)
		col = mix(col, col * vec3(1.25, 1.2, 1.1), smoothstep(0.55, 0.75, nz(uv * 0.7 + 3.1)) * 0.6);
		float drip = smoothstep(0.5, 0.85, nz(vec2(UV.x * 1.3, UV.y * 0.06 + 0.2))) * smoothstep(0.35, 0.95, UV.y);
		col *= 1.0 - drip * 0.35;
		// трещины усадки: тонкие линии по изолинии шума
		float crack = 1.0 - smoothstep(0.0, 0.018, abs(nz(UV * vec2(0.9, 1.6) + 0.7) - 0.5));
		col *= 1.0 - crack * 0.4 * smoothstep(0.2, 0.5, UV.y);
		col = mix(mud, col, smoothstep(0.0, 0.5, UV.y + (n1 - 0.5) * 0.3));
		nm = ph_nrm(PH_CLAY, uv);
		nmd = 1.5;
	} else if (kind == 1) {
		// солома: фото соломенной кровли, волокна вдоль ската (UV.y), тёмный нижний срез, пятна мха
		vec2 uv = vec2(UV.x * 0.6, UV.y * 2.0);
		col = ph_tone(PH_THATCH, ph_col(PH_THATCH, uv), vec3(0.26, 0.195, 0.11));
		col = mix(col, col * vec3(0.75, 0.75, 0.8), smoothstep(0.4, 0.8, n1) * 0.6);  // серая старая солома
		col = mix(col, vec3(0.13, 0.16, 0.07), smoothstep(0.62, 0.8, nz(wpos.xz * 0.5)) * 0.45);  // мох
		// полосы стока вдоль ската, внизу — старая серо-бурая, у верха — посветлее (подновляют),
		// мох и лишайник — в нижней трети, где солома дольше сырая
		float streak = nz(vec2(UV.x * 0.8, UV.y * 0.07));
		col *= 0.82 + 0.36 * streak;
		col *= mix(0.78, 1.08, smoothstep(0.0, 0.85, UV.y));
		float moss = smoothstep(0.55, 0.75, nz(wpos.xz * 0.35 + 1.7) + n2 * 0.2) * smoothstep(0.55, 0.05, UV.y);
		col = mix(col, vec3(0.10, 0.13, 0.06), moss * 0.5);
		// нижний срез снопов (UV.y < 0) и исподний свес — тёмные
		col *= mix(0.42, 1.0, smoothstep(-0.06, 0.06, UV.y));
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
		col = mix(vec3(0.30, 0.23, 0.15), vec3(0.48, 0.40, 0.28), n2) * (aging ? 0.62 : 1.0) * mix(0.5, 1.0, sin(rods * 3.14159)) * (0.8 + weave * 0.3);
		nm = vec3(0.5, 0.5 + cos(rods * 3.14159) * 0.4, 1.0);
		nmd = 1.0;
	} else if (kind == 9) {
		// шалаш: пластины коры, поверх — пятна лапника
		vec2 uv = vec2(UV.x * 0.5, UV.y * 1.5);
		col = ph_tone(PH_BARK, ph_col(PH_BARK, uv), vec3(0.16, 0.12, 0.09));
		nm = ph_nrm(PH_BARK, uv);
		nmd = 1.6;
		float fir = smoothstep(0.5, 0.68, n1 + (nz(uv * 3.0) - 0.5) * 0.4);
		col = mix(col, vec3(0.05, 0.08, 0.035) * (0.7 + n2 * 0.7), fir);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), fir * 0.5);
	} else if (kind == 10) {
		// свет очага изнутри: ярче внизу, мерцает
		float fl = 0.8 + 0.2 * sin(TIME * 7.0 + wpos.x * 3.0) * sin(TIME * 3.1 + wpos.z);
		col = vec3(0.02);
		EMISSION = tint * 2.2 * fl * mix(1.0, 0.35, clamp(UV.y * 0.5, 0.0, 1.0));
	} else if (kind == 11) {
		// сухая кладка из плитняка (горы): фото сланцевой стены, UV — в метрах
		vec2 uv = vec2(UV.x * 0.45, UV.y * 0.45);
		col = ph_tone(PH_SLATE, ph_col(PH_SLATE, uv), vec3(0.16, 0.155, 0.145)) * (0.88 + n1 * 0.24);
		rough = 0.88;
		nm = ph_nrm(PH_SLATE, uv);
		nmd = 1.6;
	} else if (kind == 12) {
		// саман: кирпич-сырец под глиняной обмазкой; с возрастом обмазка осыпается и кирпич виден
		vec2 uv = vec2(UV.x * 0.5, UV.y * 0.5);
		vec3 brick = ph_tone(PH_ADOBE, ph_col(PH_ADOBE, uv), vec3(0.33, 0.235, 0.15));
		vec3 plaster = ph_tone(PH_CLAY, ph_col(PH_CLAY, uv * 0.8), vec3(0.40, 0.31, 0.21)) * (0.92 + n1 * 0.16);
		float bare = smoothstep(0.62 - wear * 0.25, 0.75 - wear * 0.25, nz(uv * 0.6 + 5.3) + (n2 - 0.5) * 0.2);
		col = mix(plaster, brick, bare);
		nm = mix(ph_nrm(PH_CLAY, uv * 0.8), ph_nrm(PH_ADOBE, uv), bare);
		nmd = 1.4;
	} else if (kind == 13) {
		// войлок юрты: грубая ткань, светлая шерсть с пятнами; сверху закопчён дымом очага
		vec2 uv = vec2(UV.x * 0.7, UV.y * 2.2);
		col = ph_tone(PH_CLOTH, ph_col(PH_CLOTH, uv), vec3(0.46, 0.42, 0.35));
		col *= 0.86 + 0.22 * nz(wpos.xz * 0.4 + wpos.y * 0.3);
		col = mix(col, col * vec3(0.55, 0.52, 0.5), smoothstep(0.55, 1.0, UV.y) * 0.5);
		rough = 1.0;
		nm = ph_nrm(PH_CLOTH, uv);
		nmd = 0.6;
	} else if (kind == 14) {
		// кожа шатров и шкур: фото кожи, швы между полотнищами (UV.x в метрах)
		vec2 uv = vec2(UV.x * 0.6, UV.y * 1.2);
		col = ph_tone(PH_LEATHER, ph_col(PH_LEATHER, uv), vec3(0.40, 0.29, 0.19)) * (0.85 + n1 * 0.3);
		float seam = 1.0 - smoothstep(0.0, 0.03, abs(fract(UV.x * 0.7) - 0.5) - 0.47);
		col *= 1.0 - seam * 0.35;
		rough = 0.75;
		nm = ph_nrm(PH_LEATHER, uv);
		nmd = 1.0;
	} else if (kind == 15) {
		// листья пальм внахлёст: ряды (по UV.y), в ряду — перья листа; низ каждого ряда — тень
		float rows = UV.y * 7.0;
		float rf = fract(rows);
		float row_id = floor(rows);
		float leaflet = sin(UV.x * 38.0 + nz(vec2(UV.x * 0.3, row_id * 0.37)) * 20.0) * 0.5 + 0.5;
		vec3 dry = vec3(0.33, 0.26, 0.13);
		vec3 green = vec3(0.16, 0.19, 0.07);
		col = mix(dry, green, clamp(nz(vec2(UV.x * 0.15, row_id * 0.21)) * 1.4 - 0.3 + (1.0 - wear) * 0.25, 0.0, 1.0));
		col *= mix(0.62, 1.05, smoothstep(0.0, 0.6, rf)) * (0.8 + leaflet * 0.3);
		nm = vec3(0.5 + (leaflet - 0.5) * 0.3, 0.5 + (0.5 - rf) * 0.5, 1.0);
		nmd = 1.0;
		rough = 0.95;
	} else if (kind == 16) {
		// береста: пластины внахлёст (ряды по UV.y), светлая с тёмными чечевичками, местами ржавая изнанка
		float rows = UV.y * 4.0;  // UV.y в метрах: полосы по 25 см
		float rf = fract(rows);
		float rid = floor(rows);
		vec2 q = vec2(UV.x * 1.4 + rid * 0.37, rows);
		float dash = smoothstep(0.64, 0.72, nz(vec2(q.x * 0.9, q.y * 3.0))) * smoothstep(0.3, 0.5, nz(q * 0.9 + 2.0));
		col = vec3(0.42, 0.40, 0.35) * (0.8 + n2 * 0.3) * (0.85 + 0.3 * nz(vec2(UV.x * 0.2 + rid * 0.13, 0.5)));
		col = mix(col, vec3(0.30, 0.18, 0.09), smoothstep(0.55, 0.75, nz(q * 0.35 + 7.0)) * 0.7);
		col = mix(col, vec3(0.05, 0.045, 0.04), dash * 0.8);
		col *= mix(0.35, 1.0, smoothstep(0.0, 0.3, rf));
		nm = vec3(0.5, 0.5 + (0.5 - rf) * 0.5, 1.0);
		nmd = 1.0;
		rough = 0.8;
	} else if (kind == 17) {
		// тростник: тоньше и светлее соломы, ровные пучки
		vec2 uv = vec2(UV.x * 1.1, UV.y * 3.0);
		col = ph_tone(PH_THATCH, ph_col(PH_THATCH, uv), vec3(0.24, 0.20, 0.12));
		col *= 0.85 + 0.3 * nz(vec2(UV.x * 1.5, UV.y * 0.05));
		col *= mix(0.45, 1.0, smoothstep(-0.06, 0.06, UV.y));
		rough = 1.0;
		nm = ph_nrm(PH_THATCH, uv);
		nmd = 1.0;
	} else if (kind == 18) {
		// крашеное дерево (резьба, знамёна на столбах): краска стёрта на рёбрах и с возрастом
		vec2 uv = UV.yx * 0.5;
		vec3 wood = ph_tone(PH_PLANKS, ph_col(PH_PLANKS, uv), vec3(0.24, 0.19, 0.13));
		float keep = smoothstep(0.3 + wear * 0.35, 0.45 + wear * 0.35, nz(uv * 1.3 + 1.1) * 0.6 + 0.4 + (n2 - 0.5) * 0.4);
		col = mix(wood, mix(tint, wood * 1.6, 0.25) * (0.85 + n2 * 0.2), keep);
		nm = ph_nrm(PH_PLANKS, uv);
		nmd = 1.0;
	} else if (kind == 19) {
		// уголь: обгоревшее дерево с сеткой трещин, кое-где не догорело
		vec2 q = UV * vec2(2.5, 4.0) + wpos.xz * 0.5;
		float c1 = abs(nz(q * 0.8) - 0.5);
		float c2 = abs(nz(q * 1.7 + 3.0) - 0.5);
		float crack = 1.0 - smoothstep(0.0, 0.03, min(c1, c2));
		col = vec3(0.035, 0.03, 0.028) * (0.8 + n2 * 0.6);
		col = mix(col, vec3(0.2, 0.15, 0.1), smoothstep(0.62, 0.78, n1) * 0.6);
		col *= 1.0 - crack * 0.7;
		rough = 1.0;
		nm = vec3(0.5, 0.5, 1.0);
	} else if (kind == 20) {
		// плоская земляная крыша: глина с соломой, утоптана, по краям — осыпи
		vec2 uv = wpos.xz * 0.45;
		col = ph_tone(PH_DIRT, ph_col(PH_DIRT, uv), vec3(0.36, 0.28, 0.19)) * (0.88 + n1 * 0.2);
		col = mix(col, vec3(0.42, 0.36, 0.22), smoothstep(0.6, 0.75, nz(wpos.xz * 2.6)) * 0.4);
		nm = ph_nrm(PH_DIRT, uv);
		nmd = 1.2;
	} else if (kind == 21) {
		// сеть: ячейки 6 см, нить — цвет tint, между нитями пусто
		vec2 g = abs(fract(UV * vec2(16.0, 16.0)) - 0.5);
		if (max(g.x, g.y) < 0.4) {
			discard;
		}
		col = tint * (0.8 + n2 * 0.4);
		rough = 1.0;
	} else if (kind == 7) {
		// домотканая одежда: тон из tint, лёгкая фактура
		col = tint * (0.85 + n2 * 0.25);
	} else if (kind == 8) {
		col = tint * (0.9 + n2 * 0.15);
		rough = 0.7;
	}
	bool building = kind < 7 || (kind >= 9 && kind <= 20 && kind != 10);
	if (kind < 7 || kind == 9 || (kind >= 11 && kind <= 17) || kind == 20) {
		col *= tint;
	}
	// узор культуры (#236): полоса на стене, цвет выцветает и шелушится с возрастом
	if (pattern > 0 && burn < 0.5) {
		float y = (UV.y - band.x) / max(band.y - band.x, 0.001);  // 0…1 внутри полосы
		float x = UV.x * 1.6;
		float m = 0.0;
		if (y > 0.0 && y < 1.0) {
			if (pattern == 1) {
				m = step(0.05, y) * step(y, 0.95);
			} else if (pattern == 2) {
				float tri_w = abs(fract(x) - 0.5) * 2.0;
				m = 1.0 - smoothstep(0.08, 0.14, abs(y - tri_w * 0.8 - 0.1));
				m = max(m, step(y, 0.08) + step(0.92, y));
			} else if (pattern == 3) {
				vec2 c = vec2(fract(x) - 0.5, y - 0.5);
				m = 1.0 - smoothstep(0.3, 0.36, abs(c.x) * 1.2 + abs(c.y));
				m = max(m, step(y, 0.06) + step(0.94, y));
			} else if (pattern == 4) {
				m = step(0.55, fract(x * 1.4));
			} else if (pattern == 5) {
				float fx = fract(x * 0.7);
				float step_y = floor(fx * 4.0) / 4.0;
				m = 1.0 - smoothstep(0.06, 0.12, abs(y - (fx < 0.5 ? step_y * 2.0 : 2.0 - step_y * 2.0) * 0.8 - 0.1));
				m = max(m, step(y, 0.07) + step(0.93, y));
			}
		}
		float flake = smoothstep(0.35 + wear * 0.4, 0.5 + wear * 0.4, nz(UV * vec2(2.3, 3.1) + 4.0) * 0.7 + 0.3);
		col = mix(col, paint * (0.82 + n2 * 0.25), clamp(m, 0.0, 1.0) * flake * 0.9);
	}
	if (building && aging) {
		// возраст: новое — светлее и чище; старое — темнее, серее, мох и лишайник у земли и на крыше
		float l = ph_luma(col);
		col *= mix(1.12, 0.78, wear);
		col = mix(col, vec3(l) * 0.85, wear * 0.4);
		float moss = smoothstep(0.55, 0.75, nz(wpos.xz * 0.6 + wpos.y * 0.2) + n2 * 0.25) * smoothstep(0.35, 1.0, wear);
		bool roof = kind == 1 || kind == 17 || kind == 4 || kind == 9 || kind == 15 || kind == 20;
		float low = roof ? 0.55 : 0.35 * smoothstep(0.45, 0.0, UV.y);
		col = mix(col, vec3(0.09, 0.11, 0.05), moss * low);
		// гарь: чёрная сажа языками снизу вверх, местами уголь
		float soot = burn * smoothstep(0.25, 0.75, nz(vec2(UV.x * 0.8, UV.y * 0.2)) + burn * 0.6 - UV.y * 0.2);
		col = mix(col, vec3(0.03, 0.028, 0.025) * (0.8 + n1 * 0.6), clamp(soot, 0.0, 1.0));
		rough = mix(rough, 1.0, soot);
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nmd;
}

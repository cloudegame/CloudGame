// Бумажная карта мира — дальний масштаб 3D-карты (#217; стиль — проба 3D, probe3d/shaders/paper.gdshader, #181):
// пергамент с волокнами, светлое море с тонкой сеткой и линиями вдоль берега, суша — акварель по биомам
// с отмывкой гор, лес — темнее, точками; государства — прозрачная заливка своим цветом, у границы гуще,
// граница — линия (доли областей — веса B-сплайна, как political_map.gdshader); берег и реки тушью.
// Данные — те же, что у карты мира (map_data.gd) и у 3D-рельефа (cell_tex). Рисуется поверх всего
// (без теста глубины) с прозрачностью alpha — так рельеф «растворяется» в карту.
shader_type spatial;
render_mode blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, unshaded, fog_disabled;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/map_smooth.gdshaderinc"

uniform sampler2D height_map : filter_linear, repeat_disable;  // высоты клеток мира (FORMAT_RF)
uniform sampler2D sea_map : filter_linear, repeat_disable;  // гладкая глубина моря 0…1 (map_data.gd)
uniform sampler2D color_map : source_color, filter_linear, repeat_disable;  // акварель биомов по клеткам
uniform sampler2D cell_tex : filter_linear, repeat_disable;  // R — лесистость (relief.gd)
uniform sampler2D water_map : filter_linear, repeat_disable;  // реки, вчетверо подробнее клеток
uniform sampler2D lake_map : filter_linear, repeat_disable;  // 1 — клетка озера
uniform sampler2D region_map : filter_nearest, repeat_disable;  // 0 море, 1 ничья земля, 2+ — государство
uniform sampler2D palette : filter_nearest, repeat_disable;  // цвета государств (16×1)
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform vec2 water_size = vec2(2048.0, 1024.0);
uniform float cell_units = 8.0;
uniform float sea_level = 0.0;
uniform float alpha = 1.0;
uniform float grid_cells = 32.0;  // шаг сетки координат по морю, клеток
uniform vec3 paper_color : source_color = vec3(0.93, 0.89, 0.79);
uniform vec3 sea_color : source_color = vec3(0.70, 0.80, 0.80);
uniform vec3 ink : source_color = vec3(0.30, 0.24, 0.18);
uniform vec3 river_ink : source_color = vec3(0.27, 0.43, 0.55);
uniform float wash = 0.5;  // заливка государства
uniform float pool = 0.35;  // натёк краски у границы

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// тонкая линия по значению v на уровне level (ширина — в пикселях экрана)
float iso(float v, float level, float px) {
	float w = fwidth(v) * px;
	return 1.0 - smoothstep(0.0, max(w, 1e-4), abs(v - level));
}

vec3 state_color(int id) {
	return texture(palette, vec2((float(id - 2) + 0.5) / 16.0, 0.5)).rgb;
}

// высота мира над морем → высота рельефа (как relief.gd, без шума): отмывка гор
float relief_h(float v) {
	return 2.4 + max(v, 0.0) * 10.0 + smoothstep(0.22, 0.6, v) * 30.0;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 uv = p / (map_cells * cell_units);
	vec2 q = uv * map_cells;  // клетки
	float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
	vec2 uvc = clamp(uv, 0.0, 1.0);
	float fib = nz_fbm3(q * 1.7) * 0.55 + nz_value(q * 9.0) * 0.3 + nz_value(q * 31.0) * 0.15;
	vec3 paper = paper_color * (0.93 + fib * 0.12);

	float hw = map_bspline(height_map, uvc, map_cells).r - sea_level;
	hw += (nz_fbm4(q * 0.45) - 0.5) * 0.07;  // берег чуть «рукописный», как на карте мира
	hw = mix(-0.3, hw, inside);
	float land_k = smoothstep(-0.004, 0.004, hw);

	// море: светлое, темнее вдали от берега; линии вдоль берега, как гравюра; сетка координат
	float depth = map_bspline(sea_map, uvc, map_cells).r;
	depth = mix(1.0, depth, inside);
	vec3 col = mix(paper, sea_color * (0.96 + fib * 0.06), 0.5 + depth * 0.3);
	float wob = (nz_fbm3(q * 0.6) - 0.5) * 0.03;
	float lines = iso(depth + wob, 0.07, 1.0) * 0.35 + iso(depth + wob, 0.17, 1.0) * 0.22 + iso(depth + wob, 0.3, 1.0) * 0.12;
	col = mix(col, river_ink, lines * inside);
	vec2 g = abs(fract(q / grid_cells + 0.5) - 0.5) * grid_cells;
	float grid = 1.0 - smoothstep(0.0, fwidth(q.x) * 1.2, min(g.x, g.y));
	col = mix(col, river_ink, grid * 0.16);

	// суша: акварель биомов с зерном пигмента
	vec3 land = map_bspline(color_map, uvc, map_cells).rgb * (0.9 + nz_fbm3(q * 0.8) * 0.14 + (fib - 0.5) * 0.06);
	// отмывка рельефа: свет с северо-запада, сильнее в горах
	vec2 e = 1.0 / map_cells;
	float rh = relief_h(hw);
	float hx = relief_h(map_bspline(height_map, uvc + vec2(e.x, 0.0), map_cells).r - sea_level) - relief_h(map_bspline(height_map, uvc - vec2(e.x, 0.0), map_cells).r - sea_level);
	float hz = relief_h(map_bspline(height_map, uvc + vec2(0.0, e.y), map_cells).r - sea_level) - relief_h(map_bspline(height_map, uvc - vec2(0.0, e.y), map_cells).r - sea_level);
	vec3 nrm = normalize(vec3(-hx, 2.0 * cell_units * 0.5, -hz));
	float shade = dot(nrm, normalize(vec3(-0.6, 0.7, -0.5)));
	float mountains = smoothstep(6.0, 20.0, rh);
	land *= mix(1.0, 0.55 + shade * 0.62, 0.35 + mountains * 0.65);
	land = mix(land, land * vec3(0.93, 0.88, 0.8), mountains * 0.4);
	land = mix(land, mix(land, paper * 1.02, 0.6), smoothstep(30.0, 40.0, rh + (nz_value(q * 2.0) - 0.5) * 6.0));
	// лес: темнее и зеленее, точками
	float forest = map_bspline(cell_tex, uvc, map_cells).r;
	float dots = smoothstep(0.55, 0.75, nz_value(q * 5.0));
	land = mix(land, land * vec3(0.8, 0.9, 0.74), smoothstep(0.3, 0.7, forest) * (0.5 + dots * 0.4));

	// государства: доли областей под точкой (веса B-сплайна), граница — где доли двух соседей равны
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
	float fw = fwidth(s);
	float border_px = b >= 0 ? s / max(fw, 1e-5) : 1e4;
	if (ids[a] >= 2 && inside > 0.5) {
		vec3 sc = state_color(ids[a]);
		vec3 pastel = mix(sc, paper_color, 0.35);
		float keep = clamp(dot(land, vec3(0.3, 0.55, 0.15)) / 0.72, 0.55, 1.1);
		float near_border = b >= 0 ? 1.0 - smoothstep(0.0, 0.6, s) : 0.0;
		land = mix(land, pastel * keep, wash);
		land = mix(land, sc * keep, pool * near_border);
		land = mix(land, sc * 0.5, (1.0 - smoothstep(1.0, 2.2, border_px)) * 0.8);
	}

	// озёра — вода с линией берега
	float lk = map_bspline(lake_map, uvc, map_cells).r * inside;
	float lake = smoothstep(0.45, 0.55, lk);
	land = mix(land, mix(paper, sea_color, 0.6), lake);
	// реки
	float r = map_bspline(water_map, uvc, water_size).r * inside;
	float river = smoothstep(0.45, 0.6, r);
	land = mix(land, river_ink * 1.1, river * 0.85);

	col = mix(col, land, land_k);
	// берег и озёра тушью
	col = mix(col, ink, iso(hw, 0.0, 1.3) * 0.75 * inside);
	col = mix(col, river_ink * 0.8, iso(lk, 0.5, 1.1) * 0.7);
	// за краем мира — чистая бумага; по краям листа — потемнение
	vec2 edge = min(uv, 1.0 - uv) * map_cells;
	float known = smoothstep(-1.0, 2.0, min(edge.x, edge.y) + (fib - 0.5) * 2.0);
	col = mix(paper, col, known);
	col *= 1.0 - 0.25 * smoothstep(0.0, 80.0, max(-min(edge.x, edge.y), 0.0));

	ALBEDO = col;
	ALPHA = alpha;
}

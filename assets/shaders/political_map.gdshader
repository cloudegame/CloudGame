// Политическая карта: заливка государств, цветная кайма вдоль границ и тонкая граница.
// Рисуется поверх природной карты (world_map.gdshader) тем же прямоугольником на всю карту.
//
// Как подключить:
//   region_map — FORMAT_R8 размером с карту: 0 — море, 1 — ничья земля,
//                2 и больше — государство (номер в палитре = значение − 2);
//   palette    — картинка 16×1 (FORMAT_RGBA8), цвет государства в столбце его номера;
//   height_map, sea_level, coast_wobble — те же, что у природной карты: берег политического слоя
//                совпадает с нарисованным берегом.
// Границы без «лесенки»: доля каждого государства под точкой считается по 16 соседним клеткам (веса B-сплайна),
// граница проходит там, где доли двух соседей равны, — плавная кривая. Море в доли не входит: вдоль моря
// заливка обрезается по гладкому берегу из карты высот.
// Вдоль границы с соседом или ничьей землёй: тёмная линия (тон цвета государства) и за ней светлая обводка цвета бумаги.
// Граница и кайма считаются в пикселях экрана, поэтому одинаково тонкие на любом масштабе.
// opacity — общая прозрачность слоя (режим карты «природа» ↔ «политика»).
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/map_smooth.gdshaderinc"

uniform sampler2D region_map : filter_nearest, repeat_disable;
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float sea_level = 0.0;
uniform float coast_wobble : hint_range(0.0, 0.08) = 0.035;
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.13;    // заливка внутри государства
uniform float band_alpha : hint_range(0.0, 1.0) = 0.55;    // кайма у границы
uniform float band_px : hint_range(0.0, 30.0) = 9.0;       // ширина каймы в пикселях экрана
uniform float border_px : hint_range(0.0, 4.0) = 1.4;      // полуширина линии границы
uniform float border_wobble : hint_range(0.0, 1.5) = 0.55; // изрезанность границы (в клетках)
uniform float halo_px : hint_range(0.0, 6.0) = 2.0;       // светлая обводка внутри границы (ширина в пикселях экрана)
uniform float halo_alpha : hint_range(0.0, 1.0) = 0.5;
uniform vec3 halo_color : source_color = vec3(0.965, 0.933, 0.851);  // бумага #f6eed9
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

const int SEA = 0;
const int SLOTS = 6;   // сколько разных областей учитываем под точкой (больше на 4×4 клетках не бывает почти никогда)

vec3 state_color(int id) {
	return texture(palette, vec2((float(id - 2) + 0.5) / 16.0, 0.5)).rgb;
}

void fragment() {
	vec2 q = UV * map_cells;

	// Суша по гладкому берегу — как на природной карте (тот же шум берега).
	float h = map_bspline(height_map, UV, map_cells).r;
	float hn = h + (nz_fbm4(q * 0.45) - 0.5) * 2.0 * coast_wobble;
	float d_land = hn - sea_level;
	// Расстояние до берега в пикселях экрана. Масштаб — по гладкой высоте: у шума берега производная скачет,
	// и кайма вдоль моря рассыпалась бы на точки.
	float coast_px = d_land / max(fwidth(h), 1e-5);

	// Доли областей под точкой. Граница чуть «рукописная»: координаты сдвигаются плавным шумом.
	vec2 warp = (vec2(nz_fbm3(q * 0.25 + 40.0), nz_fbm3(q * 0.25 + 71.0)) - 0.5) * 2.0 * border_wobble;
	vec2 st = q + warp - 0.5;
	vec2 ci = floor(st);
	vec2 w0;
	vec2 w1;
	vec2 w2;
	vec2 w3;
	map_bspline_weights(st - ci, w0, w1, w2, w3);
	vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);
	vec4 wy = vec4(w0.y, w1.y, w2.y, w3.y);
	int ids[SLOTS];
	float ws[SLOTS];
	for (int k = 0; k < SLOTS; k++) {
		ids[k] = -1;
		ws[k] = 0.0;
	}
	for (int j = 0; j < 4; j++) {
		for (int i = 0; i < 4; i++) {
			int id = map_id_at(region_map, ci + vec2(float(i - 1), float(j - 1)), map_cells);
			if (id == SEA) {
				continue;
			}
			float w = wx[i] * wy[j];
			for (int k = 0; k < SLOTS; k++) {
				if (ids[k] == id || ids[k] < 0) {
					ids[k] = id;
					ws[k] += w;
					break;
				}
			}
		}
	}
	// Главная область и её самый сильный сосед.
	int a = 0;
	for (int k = 1; k < SLOTS; k++) {
		if (ws[k] > ws[a]) {
			a = k;
		}
	}
	int b = -1;
	for (int k = 0; k < SLOTS; k++) {
		if (k != a && ids[k] >= 0 && (b < 0 || ws[k] > ws[b])) {
			b = k;
		}
	}
	int id_a = ids[a];
	// Расстояние до границы с соседом в пикселях экрана: поле «моя доля − доля соседа» равно 0 на границе.
	// Производные (fwidth) считаем вне условий: внутри ветвления они не определены.
	float wb = b >= 0 ? ws[b] : 0.0;
	float s = (ws[a] - wb) / max(ws[a] + wb, 1e-4);
	float border_dist = b >= 0 ? s / max(fwidth(s), 1e-5) : 1e4;
	// Доля соседа гаснет за 1–2 клетки; там, где она почти 0, плавно считаем, что кайма кончилась.
	border_dist = mix(border_dist, max(border_dist, band_px), smoothstep(0.6, 0.98, s));
	vec4 outc = vec4(0.0);
	if (id_a >= 2) {
		vec3 sc = state_color(id_a);
		float near = clamp(min(border_dist, coast_px) / band_px, 0.0, 1.0);
		float band = 1.0 - smoothstep(0.0, 1.0, near);
		// Издалека клетка мельче каймы: тогда кайма — вся зона, где чувствуется сосед (около клетки).
		band = max(band, b >= 0 ? 1.0 - smoothstep(0.0, 1.0, s) : 0.0);
		outc = vec4(sc, fill_alpha + (band_alpha - fill_alpha) * band);
		// Лёгкая обводка: тонкая светлая полоска сразу за тёмной линией, со стороны своего государства, —
		// граница читается и на тёмном лесе, и на соседней кайме того же тона. Кладётся поверх каймы.
		float halo = smoothstep(border_px, border_px + 0.8, border_dist)
				* (1.0 - smoothstep(border_px + halo_px, border_px + halo_px + 1.0, border_dist));
		float ha = halo * halo_alpha;
		float a_out = ha + outc.a * (1.0 - ha);
		outc.rgb = (halo_color * ha + outc.rgb * outc.a * (1.0 - ha)) / max(a_out, 1e-4);
		outc.a = a_out;
		// Линия границы — только с другим государством или ничьей землёй (вдоль моря — одна кайма).
		float line = 1.0 - smoothstep(border_px, border_px + 1.0, border_dist);
		outc = mix(outc, vec4(sc * 0.42, 0.95), line);
	}
	// Вне суши слоя нет; край по берегу сглажен на пиксель.
	outc.a *= smoothstep(-0.5, 0.5, coast_px);
	COLOR = vec4(outc.rgb, outc.a * opacity);
}

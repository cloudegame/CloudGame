// Политическая карта: заливка государств, цветная кайма вдоль границ и тонкая граница.
// Рисуется поверх природной карты (world_map.gdshader) тем же прямоугольником на всю карту.
//
// Как подключить:
//   region_map — FORMAT_R8 размером с карту, фильтр ближайший: 0 — море, 1 — ничья земля,
//                2 и больше — государство (номер в палитре = значение − 2);
//   palette    — картинка 16×1 (FORMAT_RGBA8), цвет государства в столбце его номера.
// Граница и кайма считаются в пикселях экрана, поэтому одинаково тонкие на любом масштабе.
// opacity — общая прозрачность слоя (режим карты «природа» ↔ «политика»).
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D region_map : filter_nearest, repeat_disable;
uniform sampler2D palette : filter_nearest, repeat_disable;
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float fill_alpha : hint_range(0.0, 1.0) = 0.13;    // заливка внутри государства
uniform float band_alpha : hint_range(0.0, 1.0) = 0.55;    // кайма у границы
uniform float band_px : hint_range(0.0, 30.0) = 9.0;       // ширина каймы в пикселях экрана
uniform float border_px : hint_range(0.0, 4.0) = 1.4;      // полуширина линии границы
uniform float border_wobble : hint_range(0.0, 1.5) = 0.55; // изрезанность границы (в клетках)
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

const int SEA = 0;
const int NO_STATE = 1;

int region_at(vec2 uv) {
	vec2 c = clamp(floor(uv * map_cells), vec2(0.0), map_cells - 1.0);
	return int(texture(region_map, (c + 0.5) / map_cells).r * 255.0 + 0.5);
}

vec3 state_color(int id) {
	return texture(palette, vec2((float(id - 2) + 0.5) / 16.0, 0.5)).rgb;
}

void fragment() {
	vec2 q = UV * map_cells;
	// Граница чуть «рукописная»: координаты сдвигаются плавным шумом.
	vec2 warp = (vec2(nz_fbm3(q * 0.25 + 40.0), nz_fbm3(q * 0.25 + 71.0)) - 0.5) * 2.0 * border_wobble;
	vec2 uv = UV + warp / map_cells;
	int id = region_at(uv);
	vec2 px_uv = fwidth(UV);   // один пиксель экрана в UV

	vec4 outc = vec4(0.0);
	if (id >= 2) {
		vec3 sc = state_color(id);
		// Расстояние до границы: проверяем 8 направлений на нескольких радиусах.
		float near = 1.0;       // 0 — у самой границы, 1 — дальше каймы
		bool line = false;      // граница с другим государством или ничьей землёй (не берег)
		for (int r = 1; r <= 6; r++) {
			float rad = r == 1 ? border_px : band_px * float(r - 1) / 5.0;
			bool hit = false;
			for (int k = 0; k < 8; k++) {
				float a = float(k) * 0.785398;
				int o = region_at(uv + vec2(cos(a), sin(a)) * px_uv * rad);
				if (o != id) {
					hit = true;
					if (r == 1 && o != SEA) {
						line = true;
					}
				}
			}
			if (hit) {
				near = min(near, float(r - 1) / 5.0);
				break;
			}
		}
		float band = 1.0 - smoothstep(0.0, 1.0, near);
		outc = vec4(sc, fill_alpha + (band_alpha - fill_alpha) * band);
		if (line) {
			outc = vec4(sc * 0.42, 0.95);
		}
	}
	COLOR = vec4(outc.rgb, outc.a * opacity);
}

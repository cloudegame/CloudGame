// Дорожки поселения: утоптанная тропа (style = 0) и мощёная главная улица (style = 1).
//
// Как подключить (так же, как река): Line2D по точкам дорожки, texture = любая белая квадратная
// текстура (например 8×8), texture_mode = Tile, joint_mode = Round, begin/end_cap_mode = Round,
// материал с этим шейдером. UV.y идёт поперёк дорожки (0..1), край мягко растворяется в траве.
// Рисунок земли и камней считается по координатам мира, поэтому две дорожки, которые
// пересекаются или сходятся под углом, сливаются без шва: перекрёстки и повороты получаются сами.
// Дорожки рисуй ниже спрайтов (отдельным слоем над землёй), мощёную улицу — поверх тропинок.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform int style = 0;                                         // 0 — тропа, 1 — мостовая
uniform vec3 color_dirt : source_color = vec3(0.58, 0.47, 0.31);
uniform vec3 color_dirt_dark : source_color = vec3(0.42, 0.33, 0.21);
uniform vec3 color_stone : source_color = vec3(0.60, 0.57, 0.52);
uniform vec3 color_stone_dark : source_color = vec3(0.40, 0.37, 0.34);
uniform float edge_soft = 0.35;      // доля ширины у края, где дорожка растворяется в траве
uniform float stone_px = 5.0;        // размер булыжника, пиксели мира
uniform float ruts = 1.0;            // колеи от телег на тропе: 0 — нет, 1 — есть

varying vec2 v_world;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	float across = UV.y;
	float edge = abs(across - 0.5) * 2.0;   // 0 по центру, 1 у края
	vec2 w = v_world;
	// Неровный край: шум по миру, чтобы край тропы «гулял» одинаково у соседних дорожек.
	float wobble = (nz_fbm3(w / 7.0) - 0.5) * 0.45;
	float e = edge + wobble;

	// Утоптанная земля: пятна, мелкие камешки, тёмные колеи.
	float mott = nz_fbm4(w / 11.0);
	vec3 col = mix(color_dirt_dark, color_dirt, smoothstep(0.25, 0.75, mott));
	// Камешки — круглые точки (а не квадратные пиксели), чтобы не рябило при приближении.
	vec2 gc = w * 0.8;
	float grit = nz_hash12(floor(gc));
	float pebble = 1.0 - smoothstep(0.22, 0.4, length(fract(gc) - 0.5));
	col = mix(col, color_dirt * 1.18, step(0.94, grit) * pebble * 0.7);
	col = mix(col, color_dirt_dark * 0.85, step(grit, 0.05) * pebble * 0.7);
	if (style == 0) {
		float rut = smoothstep(0.1, 0.0, abs(edge - 0.5)) * ruts;
		col = mix(col, color_dirt_dark * 0.9, rut * 0.45 * smoothstep(0.3, 0.7, nz_value(w / 6.0) + 0.3));
		// Пробивающиеся травинки у края.
		float blade = 1.0 - smoothstep(0.1, 0.35, abs(fract(w.x / 2.0) - 0.5) + abs(fract(w.y / 2.0) - 0.5) * 0.4);
		float tuft = step(0.86, nz_hash12(floor(w / 2.0))) * blade * smoothstep(0.45, 0.8, e);
		col = mix(col, vec3(0.36, 0.48, 0.22), tuft * 0.8);
	} else {
		// Булыжник: ячейки Вороного, швы тёмные, у камней светлый верх-лево (свет сверху-слева).
		vec2 vc = nz_voronoi(w / stone_px);
		float seam = smoothstep(0.02, 0.16, vc.y);
		// Оттенок камня — гладкий шум (квадратный хеш давал бы ступеньки внутри камней).
		float tone = nz_value(w / stone_px * 1.4 + 17.0);
		vec3 stone = mix(color_stone_dark, color_stone, 0.45 + tone * 0.55);
		float lit = nz_value(w / stone_px * 2.0 + vec2(-0.3, -0.3)) * 0.25;
		stone *= 0.9 + lit;
		float paved = 1.0 - smoothstep(0.55, 0.8, e);   // ближе к краю камни реже, видна земля
		float keep = smoothstep(-0.05, 0.05, paved - nz_value(w / stone_px * 0.9 + 5.0) * 0.6);
		col = mix(col, mix(color_dirt_dark * 0.8, stone, seam), keep * paved);
	}
	// Мягкий край: земля темнеет к траве и уходит в прозрачность.
	col *= 1.0 - smoothstep(0.55, 1.0, e) * 0.12;
	float alpha = 1.0 - smoothstep(1.0 - edge_soft, 1.0, e);
	COLOR = vec4(col, alpha * COLOR.a);
}

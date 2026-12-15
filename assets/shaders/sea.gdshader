// Море: глубина темнее, волны, блики солнца, пена у берега, прозрачное мелководье.
//
// Как подключить: прямоугольник поверх земли (пляж под ним просвечивает на мелководье)
// и карта глубины depth_map: красный канал 0 — суша/линия берега, 1 — глубокое море.
// Карту удобно получать из карты высот мира: глубина = уровень моря − высота.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D depth_map : filter_linear, repeat_disable;
uniform vec3 color_shallow : source_color = vec3(0.36, 0.70, 0.66);
uniform vec3 color_mid : source_color = vec3(0.16, 0.45, 0.55);
uniform vec3 color_deep : source_color = vec3(0.07, 0.22, 0.36);
uniform vec3 color_foam : source_color = vec3(0.93, 0.97, 0.96);
uniform vec2 wave_dir = vec2(0.6, 0.8);   // куда бегут волны (к берегу)
uniform float wave_speed = 0.35;
uniform float foam_width : hint_range(0.0, 0.5) = 0.10;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec2 p = local_px;
	// Береговая линия чуть «дышит» и изрезана шумом.
	// Сдвиг вниз на 0.03 гарантирует, что суша (0 в карте) не станет водой из-за шума.
	float depth = texture(depth_map, UV).r - 0.03 + (nz_fbm3(p / 40.0) - 0.5) * 0.05;
	if (depth <= 0.0) {
		discard;
	}
	// Две ряби в разные стороны дают живую поверхность без повторений.
	vec2 d = normalize(wave_dir);
	float t = TIME * wave_speed;
	float w1 = nz_fbm3(p / vec2(46.0, 22.0) - d * t * 2.0);
	float w2 = nz_fbm3(p / 30.0 + vec2(t * 1.3, -t * 0.7) + 13.0);
	float wave = w1 * 0.6 + w2 * 0.4;

	vec3 col = mix(color_shallow, color_mid, smoothstep(0.0, 0.35, depth));
	col = mix(col, color_deep, smoothstep(0.3, 0.95, depth));
	// Склоны волн: светлее к солнцу (сверху-слева), темнее в ложбинах.
	float slope = wave - nz_fbm3((p + vec2(4.0, 4.0)) / vec2(46.0, 22.0) - d * t * 2.0) * 0.6
		- nz_fbm3((p + vec2(4.0, 4.0)) / 30.0 + vec2(t * 1.3, -t * 0.7) + 13.0) * 0.4;
	col *= 0.92 + wave * 0.16;
	col += vec3(0.10, 0.12, 0.12) * clamp(slope * 6.0, -0.6, 1.0);
	// Солнечные блики — редкие яркие искры на гребнях.
	float glint = nz_value(p / 3.0 + vec2(t * 3.0, -t * 2.0));
	float sparkle = smoothstep(0.86, 0.95, glint) * smoothstep(0.55, 0.7, w2) * smoothstep(0.4, 0.8, depth);
	col = mix(col, vec3(1.0, 0.98, 0.9), sparkle * 0.6);

	// Пена: полосы набегают на берег, плюс постоянная кайма у самой кромки.
	float n = nz_fbm3(p / 14.0 + t);
	float bands = sin(depth / foam_width * 9.0 - TIME * 1.4 + n * 4.0) * 0.5 + 0.5;
	float near = 1.0 - smoothstep(0.0, foam_width, depth);
	float foam = smoothstep(0.8, 0.95, bands) * near * smoothstep(0.4, 0.65, n);
	foam = max(foam, (1.0 - smoothstep(0.008, 0.02 + n * 0.015, depth)) * 0.9);
	col = mix(col, color_foam, foam);

	// Мелководье полупрозрачное: видно песок под водой.
	float alpha = mix(0.45, 1.0, smoothstep(0.0, 0.3, depth));
	alpha = max(alpha, foam);
	alpha *= smoothstep(0.0, 0.01, depth);
	COLOR = vec4(col, alpha);
}

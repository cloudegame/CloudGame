// Озеро: спокойная гладь, отражение неба, мягкая рябь, кувшинки на мелководье, мокрый берег.
//
// Как подключить: прямоугольник (ColorRect) поверх земли; форма озера — овал на весь
// прямоугольник с изрезанным шумом краем. Для озёр сложной формы можно передать
// shape_map (красный канал: 1 — центр озера, 0 — берег) и включить use_shape_map.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform sampler2D shape_map : filter_linear, repeat_disable;
uniform bool use_shape_map = false;
uniform vec3 color_shallow : source_color = vec3(0.34, 0.55, 0.50);
uniform vec3 color_deep : source_color = vec3(0.12, 0.30, 0.38);
uniform vec3 color_sky : source_color = vec3(0.75, 0.86, 0.90);
uniform vec3 color_shore : source_color = vec3(0.24, 0.22, 0.14);
uniform float lily_amount : hint_range(0.0, 1.0) = 0.6;
// Солёное озеро пустыни (1): широкая белая соляная кайма берега и корки соли на мелководье.
// Цвета воды для него задаются снаружи (молочно-бирюзовые), кувшинок нет (lily_amount = 0).
uniform float salt : hint_range(0.0, 1.0) = 0.0;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

void fragment() {
	vec2 p = local_px;
	float depth;
	if (use_shape_map) {
		depth = texture(shape_map, UV).r;
	} else {
		vec2 q = (UV - 0.5) * 2.0;
		depth = 1.0 - length(q) - (nz_fbm3(p / 45.0) - 0.5) * 0.35;
	}
	// Кольцо мокрого берега снаружи воды.
	if (depth < 0.0) {
		float wet = 1.0 - smoothstep(0.0, mix(0.07, 0.16, salt), -depth);
		if (wet <= 0.0) {
			discard;
		}
		COLOR = vec4(color_shore, wet * mix(0.45, 0.85, salt));
	} else {
		float t = TIME * 0.12;
		float ripple = nz_fbm3(p / 26.0 + vec2(t, t * 0.6));
		float ripple2 = nz_value(p / 9.0 - vec2(t * 2.0, 0.0));
		vec3 col = mix(color_shallow, color_deep, smoothstep(0.0, 0.55, depth));
		// Отражение неба: светлая полоса с верхне-левой стороны, плавно гуляет с рябью.
		float sky = smoothstep(0.35, 1.0, 1.0 - (UV.x * 0.6 + UV.y)) * (0.25 + ripple * 0.35);
		col = mix(col, color_sky, sky);
		col *= 0.95 + ripple2 * 0.08;
		// Кувшинки: круглые листья в мелкой воде у берега, некоторые с цветком.
		// Центр листа внутри своей клетки, радиус меньше запаса — лист никогда не обрезается краем клетки.
		vec2 cell = floor(p / 16.0);
		vec2 centre = cell + 0.27 + nz_hash22(cell) * 0.46;
		float dist = length(p / 16.0 - centre);
		float pad_here = step(1.0 - lily_amount * 0.45, nz_hash12(cell)) * (1.0 - smoothstep(0.12, 0.3, depth));
		float notch = step(0.0, dot(normalize(p / 16.0 - centre + 0.0001), vec2(0.7, -0.7)) - 0.93);
		float pad = (1.0 - smoothstep(0.2, 0.235, dist)) * pad_here * (1.0 - notch);
		vec2 v = vec2(dist * 1.4, 0.0);
		vec3 pad_col = mix(vec3(0.26, 0.45, 0.20), vec3(0.42, 0.60, 0.28), smoothstep(0.3, 0.0, v.x));
		col = mix(col, pad_col, pad);
		float flower = (1.0 - smoothstep(0.08, 0.12, v.x)) * pad * step(0.6, nz_hash12(cell + 5.0));
		col = mix(col, vec3(0.98, 0.92, 0.95), flower);
		// Соль: белые корки пятнами на мелководье, у берега их больше.
		if (salt > 0.0) {
			float crust = smoothstep(0.55, 0.62, nz_fbm3(p / 14.0 + 9.0) + (0.3 - depth) * 0.6);
			col = mix(col, vec3(0.96, 0.95, 0.91), crust * salt * (1.0 - smoothstep(0.1, 0.4, depth)));
		}
		// Тонкая светлая кромка у самого берега.
		col = mix(col, vec3(0.80, 0.88, 0.84), (1.0 - smoothstep(0.0, 0.025, depth)) * 0.6);
		COLOR = vec4(col, mix(0.7, 1.0, smoothstep(0.0, 0.15, depth)));
	}
}

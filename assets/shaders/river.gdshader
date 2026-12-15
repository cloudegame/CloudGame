// Река: вода течёт вдоль русла, у берегов светлее и с пеной, посередине глубже.
//
// Как подключить: Line2D по точкам русла (от истока к устью), texture = любая квадратная
// текстура (например 8×8 белых пикселей), texture_mode = Tile, материал с этим шейдером.
// Тогда UV.x растёт вдоль русла (1 = одна ширина реки), UV.y идёт поперёк от берега к берегу.
// Скорость течения задаётся flow_speed (в ширинах реки в секунду).
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform vec3 color_shallow : source_color = vec3(0.38, 0.66, 0.64);
uniform vec3 color_deep : source_color = vec3(0.15, 0.40, 0.50);
uniform vec3 color_bank : source_color = vec3(0.36, 0.30, 0.20);
uniform vec3 color_foam : source_color = vec3(0.90, 0.96, 0.95);
uniform float flow_speed = 0.35;
uniform float width_px = 40.0;   // ширина Line2D в пикселях — чтобы рябь не растягивалась
// Длина русла в ширинах реки (длина линии / ширина). Если задана, устье плавно растворяется
// в море или озере на последних полутора ширинах. 0 — не растворять.
uniform float length_uv = 0.0;

void fragment() {
	float along = UV.x;
	float across = UV.y;                 // 0..1 поперёк
	float edge = abs(across - 0.5) * 2.0; // 0 по центру, 1 у берега
	// Изрезанный берег: край русла чуть гуляет шумом.
	float wobble = (nz_value(vec2(along * 1.6, across > 0.5 ? 3.0 : 9.0)) - 0.5) * 0.22;
	float e = edge + wobble;
	if (e > 1.0) {
		discard;
	}
	float t = TIME * flow_speed;
	// Течение: вытянутые вдоль русла струи сносятся вниз по течению, посередине быстрее.
	float speed = 1.0 - e * e * 0.6;
	vec2 q = vec2((along - t * speed) * width_px / 9.0, across * width_px / 4.0);
	float streak = nz_fbm3(vec2(q.x * 0.35, q.y));
	float ripple = nz_value(vec2((along - t * speed * 1.3) * width_px / 5.0, across * width_px / 3.0));

	vec3 col = mix(color_deep, color_shallow, smoothstep(0.2, 0.95, e));
	col *= 0.9 + streak * 0.22;
	col = mix(col, vec3(0.85, 0.95, 0.95), smoothstep(0.72, 0.8, ripple) * (1.0 - e) * 0.45);

	// Пена и мокрый берег по краям.
	float foam = smoothstep(0.78, 0.92, e) * smoothstep(0.35, 0.65, streak + ripple * 0.3);
	col = mix(col, color_foam, foam * 0.85);
	float bank = smoothstep(0.9, 1.0, e);
	col = mix(col, color_bank, bank * 0.7);
	float mouth = length_uv > 0.0 ? 1.0 - smoothstep(length_uv - 1.6, length_uv - 0.1, along) : 1.0;
	COLOR = vec4(col, (1.0 - smoothstep(0.95, 1.0, e)) * mouth);
}

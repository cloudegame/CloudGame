// Ветер для деревьев, кустов и травы (Sprite2D со спрайтом из assets/sprites/nature).
//
// Верх спрайта качается, основание (ствол у земли, тень) стоит на месте.
// Колебание = медленное покачивание со своей фазой у каждого объекта (по его позиции в мире)
// + порывы: шум, бегущий по миру по направлению ветра, поэтому соседние деревья
// наклоняются друг за другом, как от одной волны воздуха.
// В спрайте нужен прозрачный запас по бокам не меньше sway_px + gust_px пикселей.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

uniform float sway_px = 1.2;        // обычное покачивание, пиксели текстуры у верхушки
uniform float gust_px = 2.5;        // добавка от порыва
uniform float sway_speed = 1.6;     // частота покачивания
uniform vec2 wind_dir = vec2(1.0, 0.35);
uniform float gust_speed = 40.0;    // скорость бегущих порывов, пиксели мира в секунду
uniform float gust_scale = 260.0;   // размер порыва, пиксели мира
uniform float stiff_base = 0.12;    // доля высоты снизу, которая не гнётся
uniform float bend_power = 1.6;     // больше — гнётся в основном верхушка

varying float v_sway;
varying float v_gust;
varying vec4 v_modulate;
varying float v_flip;

void vertex() {
	v_modulate = COLOR;
	// Отражённый спрайт (scale.x < 0) должен клониться в ту же сторону, что и остальные.
	v_flip = MODEL_MATRIX[0].x < 0.0 ? -1.0 : 1.0;
	vec2 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xy;
	vec2 wd = normalize(wind_dir);
	float phase = nz_hash12(floor(origin)) * 6.2832;
	float speed_k = 0.8 + nz_hash12(floor(origin) + 3.1) * 0.4;
	float gust = nz_fbm3(vec2(dot(origin, wd) - TIME * gust_speed, dot(origin, vec2(-wd.y, wd.x)) * 0.5) / gust_scale);
	v_gust = smoothstep(0.45, 0.75, gust);
	v_sway = sin(TIME * sway_speed * speed_k + phase) * sway_px
		+ sin(TIME * sway_speed * 2.3 * speed_k + phase * 1.7) * sway_px * 0.3
		+ v_gust * gust_px;
}

void fragment() {
	float h = clamp((1.0 - UV.y - stiff_base) / (1.0 - stiff_base), 0.0, 1.0);
	float bend = pow(h, bend_power);
	vec2 wd = normalize(wind_dir);
	// Сдвигаем выборку против ветра: картинка наклоняется по ветру.
	vec2 offset = vec2(wd.x * v_flip, wd.y * 0.25) * v_sway * bend * TEXTURE_PIXEL_SIZE;
	vec4 c = texture(TEXTURE, UV - offset);
	// Под порывом листва чуть светлеет (видна изнанка листьев).
	c.rgb *= 1.0 + v_gust * bend * 0.08;
	COLOR = c * v_modulate;
}

// Земля по биомам для близкого масштаба: процедурные бесшовные текстуры и плавные переходы.
//
// Как подключить: прямоугольник (ColorRect или Sprite2D) размером map_cells * cell_px пикселей,
// материал с этим шейдером и картой биомов biome_map — картинка map_cells, в красном канале
// номер биома (R8, значение = номер / 255). Номера:
//   0 трава, 1 лесная подстилка, 2 степь, 3 песок пустыни, 4 снег,
//   5 тундра, 6 болото, 7 камень гор, 8 пляж; тропики: 10 подстилка джунглей, 11 саванна,
//   12 каменистая пустыня, 13 солончак (номера те же, что на карте world_map.gdshader).
// Границы клеток размываются шумом, поэтому биомы перетекают друг в друга без «квадратов».
// Стоимость: один общий набор шумов на пиксель, затем дешёвое смешивание четырёх соседних клеток.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"
#include "res://assets/shaders/ground_materials.gdshaderinc"

uniform sampler2D biome_map : filter_nearest, repeat_disable;
uniform vec2 map_cells = vec2(10.0, 5.0);
uniform float cell_px = 128.0;
// Ширина перехода между биомами (доля клетки) и сила «изрезанности» границы.
uniform float blend_width : hint_range(0.02, 0.5) = 0.14;
uniform float border_warp : hint_range(0.0, 1.5) = 0.75;
// Ветер: светлые волны, бегущие по траве и степи.
uniform vec2 wind_dir = vec2(1.0, 0.35);
uniform float wind_speed = 40.0;
uniform float wind_strength : hint_range(0.0, 1.0) = 0.6;

varying vec2 local_px;

void vertex() {
	local_px = VERTEX;
}

int biome_at(vec2 cell) {
	vec2 c = clamp(cell, vec2(0.0), map_cells - 1.0);
	return int(texture(biome_map, (c + 0.5) / map_cells).r * 255.0 + 0.5);
}

void fragment() {
	vec2 p = local_px;
	// Мелкие детали — только вблизи: при отдалении пиксель экрана накрывает несколько пикселей мира.
	float detail = 1.0 - smoothstep(1.2, 3.0, length(fwidth(p)));
	Ground g = make_ground(p, detail, wind_dir, wind_speed, wind_strength, TIME);

	// Изрезанная граница: координаты клетки сдвигаются шумом.
	// Крупные изгибы границы плюс мелкая «бахрома», чтобы край был живым, а не размазанным.
	vec2 warp = (vec2(nz_fbm4(p / (cell_px * 1.1)), nz_fbm4(p / (cell_px * 1.1) + 31.7)) - 0.5) * 2.0;
	vec2 fringe = vec2(nz_fbm3(p / 11.0), nz_fbm3(p / 11.0 + 7.7)) - 0.5;
	vec2 c = p / cell_px + warp * border_warp + fringe * 0.22 - 0.5;
	vec2 i = floor(c);
	vec2 f = fract(c);
	vec2 w = smoothstep(0.5 - blend_width, 0.5 + blend_width, f);
	int b00 = biome_at(i);
	int b10 = biome_at(i + vec2(1.0, 0.0));
	int b01 = biome_at(i + vec2(0.0, 1.0));
	int b11 = biome_at(i + vec2(1.0, 1.0));

	vec3 col;
	if (b00 == b10 && b00 == b01 && b00 == b11) {
		col = biome_color(b00, g);   // внутри биома — один расчёт
	} else {
		col = biome_color(b00, g) * (1.0 - w.x) * (1.0 - w.y)
			+ biome_color(b10, g) * w.x * (1.0 - w.y)
			+ biome_color(b01, g) * (1.0 - w.x) * w.y
			+ biome_color(b11, g) * w.x * w.y;
	}
	COLOR = vec4(col, 1.0);
}

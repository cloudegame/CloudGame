// Земля по биомам для близкого масштаба: процедурные бесшовные текстуры и плавные переходы.
//
// Как подключить: прямоугольник (ColorRect или Sprite2D) размером map_cells * cell_px пикселей,
// материал с этим шейдером и картой биомов biome_map — картинка map_cells, в красном канале
// номер биома (R8, значение = номер / 255). Номера:
//   0 трава, 1 лесная подстилка, 2 степь, 3 песок пустыни, 4 снег,
//   5 тундра, 6 болото, 7 камень гор, 8 пляж.
// Границы клеток размываются шумом, поэтому биомы перетекают друг в друга без «квадратов».
// Стоимость: один общий набор шумов на пиксель, затем дешёвое смешивание четырёх соседних клеток.
shader_type canvas_item;

#include "res://assets/shaders/noise.gdshaderinc"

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

// Общие шумы пикселя: считаются один раз и используются всеми биомами.
struct Ground {
	float big;     // крупные пятна (оттенок участка)
	float mid;     // средние пятна (мох, лужи, лишайник)
	float fine;    // мелкая зернистость
	float blades;  // вытянутые штрихи — стебли травы
	float relief;  // освещённость рельефа светом сверху-слева
	vec2 cells;    // ячейки: камни, трещины, галька
	float gust;    // порыв ветра над этим местом
	vec2 p;
};

vec3 hex3(int c) {
	return vec3(float((c >> 16) & 255), float((c >> 8) & 255), float(c & 255)) / 255.0;
}

vec3 biome_color(int id, Ground g) {
	vec3 col;
	if (id == 0) {
		// Трава: летние зелёные пятна, тёмные и светлые стебли, редкие цветы.
		col = mix(hex3(0x4a6b2f), hex3(0x688d42), smoothstep(0.25, 0.75, g.big));
		col = mix(col, hex3(0x56783a), g.mid * 0.5);
		col *= 0.84 + 0.26 * g.blades;
		// Редкие цветы только на светлых полянах: жёлтые, белые, лиловые.
		vec2 fc = floor(g.p / 2.5);
		float round_dot = 1.0 - smoothstep(0.25, 0.4, length(fract(g.p / 2.5) - 0.5));
		float flower = step(0.993, nz_hash12(fc)) * smoothstep(0.55, 0.65, g.mid) * round_dot;
		float hue = nz_hash12(fc + 7.0);
		vec3 fcol = hue < 0.45 ? hex3(0xe8c84a) : (hue < 0.8 ? hex3(0xeee8dc) : hex3(0xa27ac0));
		col = mix(col, fcol, flower * 0.8);
		col *= 1.0 + g.gust * 0.10;
	} else if (id == 1) {
		// Лесная подстилка: тёмная земля, хвоя и листья, пятна мха.
		col = mix(hex3(0x3e3122), hex3(0x5a4630), g.big);
		float moss = smoothstep(0.48, 0.66, g.mid) * (0.6 + 0.4 * g.big);
		col = mix(col, mix(hex3(0x3a5129), hex3(0x4f6a35), g.fine), moss * 0.85);
		float needle = step(0.78, nz_value(vec2(g.p.x * 0.9 + g.p.y * 0.4, g.p.y * 0.25 - g.p.x * 0.6)));
		col = mix(col, hex3(0x9a7048), needle * (1.0 - moss) * 0.45);
		float leaf = step(0.992, nz_hash12(floor(g.p / 2.0))) * (1.0 - smoothstep(0.25, 0.45, length(fract(g.p / 2.0) - 0.5)));
		col = mix(col, hex3(0xb07a3a), leaf * 0.7);
		col *= 0.92 + 0.16 * g.fine;
	} else if (id == 2) {
		// Степь: выгоревшая трава, полосы ковыля, серо-зелёные пятна полыни.
		col = mix(hex3(0xa88f4c), hex3(0xc9ad62), g.big);
		col = mix(col, hex3(0x8c9058), smoothstep(0.58, 0.72, g.mid) * 0.55);
		col *= 0.88 + 0.24 * g.blades;
		col = mix(col, hex3(0xe6d39a), step(0.9, g.blades) * 0.35);
		col *= 1.0 + g.gust * 0.14;
	} else if (id == 3) {
		// Песок пустыни: тёплый песок, барханная рябь с тенью.
		float rip = sin((g.p.y + g.p.x * 0.35 + g.big * 60.0) * 0.55);
		col = mix(hex3(0xd2ac6c), hex3(0xe8cc92), g.big);
		col *= 1.0 + 0.07 * rip - 0.04 * step(0.75, rip);
		col *= 0.95 + 0.1 * g.fine;
	} else if (id == 4) {
		// Снег: белый с холодными голубыми тенями сугробов и искрами.
		col = mix(hex3(0xb9c8de), hex3(0xf4f6fa), smoothstep(0.25, 0.75, g.big));
		col = mix(col, hex3(0xd6e0ee), smoothstep(0.5, 0.7, g.mid) * 0.5);
		col += vec3(0.08, 0.08, 0.06) * clamp(g.relief, -1.0, 1.0);
		col *= 0.97 + 0.05 * g.fine;
		col = mix(col, vec3(1.0), step(0.996, nz_hash12(floor(g.p))) * 0.8);
	} else if (id == 5) {
		// Тундра: серо-оливковый мох, светлые пятна лишайника, мелкие камни.
		col = mix(hex3(0x5f6347), hex3(0x7d8462), g.big);
		col = mix(col, hex3(0x9a7a4e), smoothstep(0.6, 0.7, g.mid) * 0.5);
		float lichen = smoothstep(0.80, 0.86, nz_value(g.p / 6.0)) * smoothstep(0.45, 0.6, g.mid);
		col = mix(col, hex3(0xb9b38e), lichen * 0.6);
		col *= 0.9 + 0.2 * g.fine;
		float stone = 1.0 - smoothstep(0.10, 0.16, nz_voronoi(g.p / 14.0).x);
		col = mix(col, hex3(0x8c8a84) * (0.9 + 0.2 * g.fine), stone * step(0.6, nz_hash12(floor(g.p / 14.0))));
	} else if (id == 6) {
		// Болото: тёмный мох и кочки, окна стоячей воды с бликом.
		col = mix(hex3(0x3b4526), hex3(0x55632f), g.big);
		col *= 0.88 + 0.24 * g.blades;
		// Окна воды небольшие: порог по средним пятнам и мелкому шуму.
		float wmask = g.mid * 0.7 + nz_value(g.p / 12.0) * 0.3;
		float water = smoothstep(0.60, 0.63, wmask);
		vec3 wcol = mix(hex3(0x34463d), hex3(0x55695a), clamp(0.5 + g.relief * 0.5, 0.0, 1.0));
		wcol = mix(wcol, hex3(0x8fa59a), smoothstep(0.75, 0.85, nz_value(g.p / 4.0 + TIME * 0.2)) * 0.25);
		col = mix(col, hex3(0x2e3520), (smoothstep(0.55, 0.60, wmask) - water) * 0.7);
		col = mix(col, wcol, water);
	} else if (id == 7) {
		// Камень гор: серые плиты, тёмные трещины, свет сверху-слева.
		col = mix(hex3(0x6c6862), hex3(0x908c84), g.big);
		col *= 0.9 + 0.2 * g.fine;
		col += vec3(0.09) * g.relief;
		float crack = 1.0 - smoothstep(0.0, 0.06, g.cells.y);
		col = mix(col, hex3(0x3f3c39), crack * 0.75);
	} else {
		// Пляж: светлый песок, мелкая галька и ракушки.
		col = mix(hex3(0xdcc48e), hex3(0xeedcae), g.big);
		col *= 0.95 + 0.1 * g.fine;
		vec2 v = nz_voronoi(g.p / 5.0);
		float pebble = (1.0 - smoothstep(0.12, 0.2, v.x)) * step(0.82, nz_hash12(floor(g.p / 5.0)));
		col = mix(col, mix(hex3(0x9c9488), hex3(0xd8d0c4), g.fine), pebble);
	}
	return col;
}

int biome_at(vec2 cell) {
	vec2 c = clamp(cell, vec2(0.0), map_cells - 1.0);
	return int(texture(biome_map, (c + 0.5) / map_cells).r * 255.0 + 0.5);
}

void fragment() {
	vec2 p = local_px;
	Ground g;
	g.p = p;
	g.big = nz_fbm4(p / 170.0);
	g.mid = nz_fbm3(p / 38.0 + 40.0);
	g.fine = nz_value(p / 2.2);
	// Стебли: два слоя коротких штрихов с наклоном в разные стороны; лёгкий сдвиг шумом против повторов.
	vec2 q = p + (vec2(nz_value(p / 17.0), nz_value(p / 17.0 + 5.0)) - 0.5) * 3.0;
	g.blades = max(nz_value(vec2(q.x / 1.4 + q.y * 0.3, q.y / 4.5)),
		nz_value(vec2(q.x / 1.4 - q.y * 0.3, q.y / 3.5) + 17.0)) * 1.25 - 0.25;
	g.relief = (g.mid - nz_fbm3((p + vec2(3.0, 3.0)) / 38.0 + 40.0)) * 6.0;
	g.cells = nz_voronoi(p / 26.0 + (nz_value(p / 7.0) - 0.5) * 0.5);
	vec2 wd = normalize(wind_dir);
	float wave = nz_fbm3(vec2(dot(p, wd) - TIME * wind_speed, dot(p, vec2(-wd.y, wd.x)) * 0.5) / 120.0);
	g.gust = smoothstep(0.45, 0.75, wave) * wind_strength;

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

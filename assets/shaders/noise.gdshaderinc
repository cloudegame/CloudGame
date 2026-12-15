// Общие функции шума для шейдеров природы. Подключение:
//   #include "res://assets/shaders/noise.gdshaderinc"
// Всё дешёвое: хеш без синусов, value-шум, фрактальный шум на 3–4 октавы, ячеистый шум.
// Шум считается от координат в пикселях карты, поэтому текстуры бесшовные на любой площади.

float nz_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 nz_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Гладкий value-шум, значения 0..1.
float nz_value(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = nz_hash12(i);
	float b = nz_hash12(i + vec2(1.0, 0.0));
	float c = nz_hash12(i + vec2(0.0, 1.0));
	float d = nz_hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Фрактальный шум: 3 октавы (для фона) и 4 октавы (для крупных пятен).
float nz_fbm3(vec2 p) {
	float s = nz_value(p) * 0.5714;
	s += nz_value(p * 2.03 + 11.7) * 0.2857;
	s += nz_value(p * 4.11 + 5.3) * 0.1429;
	return s;
}

float nz_fbm4(vec2 p) {
	float s = nz_value(p) * 0.5333;
	s += nz_value(p * 2.03 + 11.7) * 0.2667;
	s += nz_value(p * 4.11 + 5.3) * 0.1333;
	s += nz_value(p * 8.07 + 23.1) * 0.0667;
	return s;
}

// Ячеистый шум (Вороной): x — расстояние до ближайшей точки, y — разница со второй (около 0 на границах ячеек).
vec2 nz_voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = nz_hash22(i + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	d1 = sqrt(d1);
	d2 = sqrt(d2);
	return vec2(d1, d2 - d1);
}

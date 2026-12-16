// Гладкое чтение данных клеток для карты мира: никаких «лесенок» и квадратов клеток ни на каком масштабе.
//
// Числовые данные (высота, реки) читаются кубическим B-сплайном: 4 билинейные выборки вместо 16 и
// без «ромбов» билинейной интерполяции. Изолинии (берег, линии мелководья) получаются плавными кривыми.
// Номера (биом, государство) смешивать нельзя, поэтому для них берутся веса того же B-сплайна по 16 соседним
// клеткам (map_bspline_weights): доля каждого номера под точкой — гладкое поле, граница — его середина.

// Веса кубического B-сплайна для дробной части f (по каждой оси отдельно).
void map_bspline_weights(vec2 f, out vec2 w0, out vec2 w1, out vec2 w2, out vec2 w3) {
	vec2 f2 = f * f;
	vec2 f3 = f2 * f;
	vec2 u = 1.0 - f;
	w0 = u * u * u / 6.0;
	w1 = (4.0 - 6.0 * f2 + 3.0 * f3) / 6.0;
	w2 = (1.0 + 3.0 * f + 3.0 * f2 - 3.0 * f3) / 6.0;
	w3 = f3 / 6.0;
}

// Кубический B-сплайн по картинке с линейным фильтром. uv — 0..1, size — размер картинки в пикселях.
vec4 map_bspline(sampler2D tex, vec2 uv, vec2 size) {
	vec2 st = uv * size - 0.5;
	vec2 i = floor(st);
	vec2 w0;
	vec2 w1;
	vec2 w2;
	vec2 w3;
	map_bspline_weights(st - i, w0, w1, w2, w3);
	vec2 g0 = w0 + w1;
	vec2 g1 = w2 + w3;
	vec2 h0 = (i - 0.5 + w1 / g0) / size;
	vec2 h1 = (i + 1.5 + w3 / g1) / size;
	return g0.y * (g0.x * texture(tex, vec2(h0.x, h0.y)) + g1.x * texture(tex, vec2(h1.x, h0.y)))
		+ g1.y * (g0.x * texture(tex, vec2(h0.x, h1.y)) + g1.x * texture(tex, vec2(h1.x, h1.y)));
}

// Номер в клетке (картинка FORMAT_R8, номер/255), без фильтрации. cell — целые координаты клетки.
int map_id_at(sampler2D tex, vec2 cell, vec2 cells) {
	ivec2 c = ivec2(clamp(cell, vec2(0.0), cells - 1.0));
	return int(texelFetch(tex, c, 0).r * 255.0 + 0.5);
}

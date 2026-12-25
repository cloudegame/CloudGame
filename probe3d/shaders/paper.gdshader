// Бумажная карта (#181, дальний масштаб, ориентир — Victoria 3 при максимальном отдалении):
// пергамент с волокнами, светлое море с тонкой сеткой и линиями у берега, суша — акварель по биомам
// с лёгкой отмывкой гор, заливка государства его цветом с «натёком» краски у границы, берег и реки тушью,
// знак поселения. Те же данные, что у 3D-рельефа (высоты, реки, лес), поэтому берег совпадает.
// Рисуется поверх всего (без теста глубины) с прозрачностью alpha — так рельеф «растворяется» в карту.
shader_type spatial;
render_mode blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform sampler2D height_tex : filter_linear, repeat_disable;  // высоты рельефа (как у 3D)
uniform sampler2D color_tex : source_color, filter_linear, repeat_disable;  // акварель биомов по клеткам мира
uniform sampler2D owner_tex : filter_linear, repeat_disable;  // R — земли государства
uniform sampler2D river_tex : filter_linear, repeat_disable;  // R — близость к руслу
uniform sampler2D mask_tex : filter_linear, repeat_disable;  // R — лес (маска 3D-рельефа)
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float terrain_size = 256.0;
uniform float alpha = 1.0;
uniform vec3 state_color : source_color = vec3(0.78, 0.33, 0.24);
uniform vec2 settlement = vec2(128.0);
uniform float grid_step = 32.0;
uniform vec3 paper_color : source_color = vec3(0.93, 0.89, 0.79);
uniform vec3 sea_color : source_color = vec3(0.70, 0.80, 0.80);
uniform vec3 ink : source_color = vec3(0.30, 0.24, 0.18);
uniform vec3 river_ink : source_color = vec3(0.27, 0.43, 0.55);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float n(vec2 p) { return texture(noise_tex, p).r; }

// яркость акварели после отмывки рельефа относительно чистой бумаги — заливка государства её сохраняет
float land_shade_keep(vec3 c) {
	return clamp(dot(c, vec3(0.3, 0.55, 0.15)) / 0.72, 0.55, 1.1);
}

// тонкая линия по значению v на уровне level (ширина — в пикселях экрана)
float iso(float v, float level, float px) {
	float w = fwidth(v) * px;
	return 1.0 - smoothstep(0.0, max(w, 1e-4), abs(v - level));
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 uv = p / terrain_size;
	float inside = step(0.0, uv.x) * step(0.0, uv.y) * step(uv.x, 1.0) * step(uv.y, 1.0);
	float h = mix(-7.0, texture(height_tex, clamp(uv, 0.0, 1.0)).r, inside);
	float fib = n(p * 0.031) * 0.55 + n(p * 0.17) * 0.3 + n(p * 0.9) * 0.15;
	vec3 paper = paper_color * (0.93 + fib * 0.12);

	// море: светлое, чуть темнее вдали от берега; волнистые линии вдоль берега, как гравюра
	float depth = clamp(-h / 6.0, 0.0, 1.0);
	vec3 col = mix(paper, sea_color * (0.96 + fib * 0.06), 0.55 + depth * 0.25);
	float wob = (n(p * 0.05) - 0.5) * 0.5;
	float lines = iso(h + wob, -0.9, 1.0) * 0.35 + iso(h + wob, -2.0, 1.0) * 0.22 + iso(h + wob, -3.4, 1.0) * 0.12;
	col = mix(col, river_ink, lines * (1.0 - step(0.0, h)));
	// сетка координат по морю
	vec2 g = abs(fract(p / grid_step + 0.5) - 0.5) * grid_step;
	float grid = 1.0 - smoothstep(0.0, fwidth(p.x) * 1.2, min(g.x, g.y));
	col = mix(col, river_ink, grid * 0.18 * (1.0 - step(0.0, h)));

	// суша: акварель биомов с зерном пигмента
	vec3 land = texture(color_tex, uv).rgb * (0.9 + n(p * 0.06) * 0.14 + (fib - 0.5) * 0.06);
	// отмывка рельефа: свет с северо-запада, сильнее в горах
	float e = 1.0 / terrain_size;
	float hx = texture(height_tex, uv + vec2(e, 0.0)).r - texture(height_tex, uv - vec2(e, 0.0)).r;
	float hz = texture(height_tex, uv + vec2(0.0, e)).r - texture(height_tex, uv - vec2(0.0, e)).r;
	vec3 nrm = normalize(vec3(-hx, 2.0, -hz));
	float shade = dot(nrm, normalize(vec3(-0.6, 0.7, -0.5)));
	float mountains = smoothstep(6.0, 20.0, h);
	land *= mix(1.0, 0.55 + shade * 0.62, 0.35 + mountains * 0.65);
	land = mix(land, land * vec3(0.93, 0.88, 0.8), mountains * 0.4);
	// снежные вершины — светлее, почти бумага
	land = mix(land, mix(land, paper * 1.02, 0.6), smoothstep(30.0, 40.0, h + (n(p * 0.1) - 0.5) * 6.0));
	// лес: темнее и зеленее, точками
	float forest = texture(mask_tex, uv).r;
	float dots = smoothstep(0.55, 0.75, n(p * 0.55));
	land = mix(land, land * vec3(0.8, 0.9, 0.74), forest * (0.5 + dots * 0.4));
	// государство: прозрачная заливка его цветом, у границы краска гуще (натёк), граница — линия
	float o = texture(owner_tex, uv).r + (n(p * 0.08) - 0.5) * 0.12;
	float wash = smoothstep(0.45, 0.55, o);
	float pool = wash * (1.0 - smoothstep(0.55, 0.8, o));
	vec3 pastel = mix(state_color, paper_color, 0.35);
	float relief_k = land_shade_keep(land);
	land = mix(land, pastel * relief_k, wash * 0.6);
	land = mix(land, state_color * relief_k, pool * 0.3);
	land = mix(land, state_color * 0.6, iso(o, 0.5, 1.3) * 0.7);

	// реки прорезают русло ниже уровня моря — на карте это суша с линией реки, а не пролив
	float r = texture(river_tex, uv).r * inside;
	float on_land = max(smoothstep(-0.05, 0.25, h), smoothstep(0.02, 0.15, r) * step(-2.5, h));
	col = mix(col, land, on_land);
	// берег тушью
	col = mix(col, ink, iso(h, 0.1, 1.4) * 0.75 * (1.0 - smoothstep(0.0, 0.08, r)));
	// реки
	col = mix(col, river_ink, smoothstep(0.25, 0.6, r) * 0.9 * on_land);
	// знак поселения: кружок тушью с точкой цвета государства
	float d = length(p - settlement);
	float ring = 1.0 - smoothstep(0.0, fwidth(d) * 1.5, abs(d - 2.6));
	col = mix(col, state_color * 0.55, 1.0 - smoothstep(1.5, 1.5 + fwidth(d) * 1.5, d));
	col = mix(col, ink, ring);
	// за краем куска мира — чистая бумага; по краям листа — потемнение
	vec2 edge = min(uv, 1.0 - uv);
	float known = smoothstep(-0.02, 0.06, min(edge.x, edge.y) + (fib - 0.5) * 0.04);
	col = mix(paper, col, known);
	col *= 1.0 - 0.22 * smoothstep(140.0, 380.0, length(p - vec2(terrain_size * 0.5)));

	ALBEDO = col;
	ALPHA = alpha;
}

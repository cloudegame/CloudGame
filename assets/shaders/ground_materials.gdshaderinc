// Материалы земли (общие для ground.gdshader и terrain.gdshader): шумы пикселя и цвет каждого материала.
// Подключать после noise.gdshaderinc:
//   #include "res://assets/shaders/noise.gdshaderinc"
//   #include "res://assets/shaders/ground_materials.gdshaderinc"
// Номера материалов: 0 трава, 1 лесная подстилка, 2 степь, 3 песок пустыни, 4 снег,
//   5 тундра, 6 болото, 7 камень гор, 8 пляж, 9 сухая земля полупустыни,
//   10 подстилка джунглей, 11 трава саванны, 12 каменистая пустыня (хамада), 13 солончак.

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
	} else if (id == 9) {
		// Сухая земля полупустыни: светлая глина, растрескавшаяся на плитки, редкие камешки.
		col = mix(hex3(0x9c7f58), hex3(0xbca07a), g.big);
		col = mix(col, hex3(0x8a7656), smoothstep(0.55, 0.75, g.mid) * 0.4);
		col *= 0.93 + 0.12 * g.fine;
		float dcrack = 1.0 - smoothstep(0.0, 0.05, g.cells.y);
		col = mix(col, hex3(0x6e5a40), dcrack * 0.55);
		col += vec3(0.04) * g.relief;
	} else if (id == 10) {
		// Подстилка джунглей: влажная красно-бурая почва, тёмные сырые пятна, опавшие листья, ростки.
		col = mix(hex3(0x3e2a1e), hex3(0x5e3c28), g.big);
		col = mix(col, hex3(0x2c2118), smoothstep(0.55, 0.7, g.mid) * 0.6);
		float sprout = smoothstep(0.5, 0.62, g.mid) * smoothstep(0.55, 0.8, nz_value(g.p / 3.0));
		col = mix(col, mix(hex3(0x2f5a2a), hex3(0x4f8a3a), g.fine), sprout * 0.8);
		vec2 lc = floor(g.p / 2.2);
		float jleaf = step(0.97, nz_hash12(lc)) * (1.0 - smoothstep(0.2, 0.42, length(fract(g.p / 2.2) - 0.5)));
		col = mix(col, nz_hash12(lc + 3.0) < 0.5 ? hex3(0xa8642e) : hex3(0x8a8a3a), jleaf * 0.75);
		col *= 0.9 + 0.2 * g.fine;
	} else if (id == 11) {
		// Трава саванны: высокая золотистая солома, между пучками — красная латеритная земля.
		col = mix(hex3(0xbf9440), hex3(0xdcb458), g.big);
		col = mix(col, hex3(0xa65a32), smoothstep(0.56, 0.7, g.mid) * 0.6);
		col *= 0.8 + 0.34 * g.blades;
		col = mix(col, hex3(0xf0d98e), step(0.88, g.blades) * 0.35);
		col *= 1.0 + g.gust * 0.14;
	} else if (id == 12) {
		// Каменистая пустыня (хамада): красно-бурая щебёнка, тёмный «загар» на камнях, светлые проплешины.
		col = mix(hex3(0x9c6e48), hex3(0xbf9064), g.big);
		col = mix(col, hex3(0xd4b080), smoothstep(0.6, 0.75, g.mid) * 0.45);
		vec2 hv = nz_voronoi(g.p / 4.5);
		float hn = nz_hash12(floor(g.p / 4.5));
		float pebble = (1.0 - smoothstep(0.12, 0.24, hv.x)) * step(0.45, hn);
		vec3 pcol = hn < 0.8 ? hex3(0x7a4c34) : hex3(0xdcc29a);
		col = mix(col, pcol * (0.9 + 0.2 * g.fine), pebble * 0.6);
		col += vec3(0.06) * g.relief;
		col *= 0.94 + 0.12 * g.fine;
	} else if (id == 13) {
		// Солончак: белая соляная корка, многоугольники с валиками, сероватые сырые пятна.
		col = mix(hex3(0xe4dccb), hex3(0xf4efe3), g.big);
		col = mix(col, hex3(0xbdb29c), smoothstep(0.6, 0.78, g.mid) * 0.45);
		// Валики по краям многоугольников: светлый гребень и тень с нижней правой стороны.
		vec2 sv = nz_voronoi(g.p / 16.0 + (nz_value(g.p / 6.0) - 0.5) * 0.3);
		float ridge = 1.0 - smoothstep(0.0, 0.08, sv.y);
		float ridge_sh = 1.0 - smoothstep(0.0, 0.1, nz_voronoi((g.p - vec2(1.2)) / 16.0
			+ (nz_value((g.p - vec2(1.2)) / 6.0) - 0.5) * 0.3).y);
		col = mix(col, hex3(0xa89a80), max(ridge_sh - ridge, 0.0) * 0.55);
		col = mix(col, hex3(0xfffcf4), ridge * 0.8);
		col *= 0.97 + 0.05 * g.fine;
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


// Шумы пикселя p (пиксели мира). detail 0..1 — мелкие детали (стебли, зерно, трещины):
// при отдалении они меньше пикселя экрана, поэтому их не считаем (дешевле и без ряби).
Ground make_ground(vec2 p, float detail, vec2 wind_dir, float wind_speed, float wind_strength, float time) {
	Ground g;
	g.p = p;
	g.big = nz_fbm4(p / 170.0);
	g.mid = nz_fbm3(p / 38.0 + 40.0);
	g.relief = (g.mid - nz_fbm3((p + vec2(3.0, 3.0)) / 38.0 + 40.0)) * 6.0;
	if (detail > 0.0) {
		g.fine = mix(0.5, nz_value(p / 2.2), detail);
		// Стебли: два слоя коротких штрихов с наклоном в разные стороны; лёгкий сдвиг шумом против повторов.
		vec2 q = p + (vec2(nz_value(p / 17.0), nz_value(p / 17.0 + 5.0)) - 0.5) * 3.0;
		float bl = max(nz_value(vec2(q.x / 1.4 + q.y * 0.3, q.y / 4.5)),
			nz_value(vec2(q.x / 1.4 - q.y * 0.3, q.y / 3.5) + 17.0)) * 1.25 - 0.25;
		g.blades = mix(0.5, bl, detail);
		g.cells = mix(vec2(0.5), nz_voronoi(p / 26.0 + (nz_value(p / 7.0) - 0.5) * 0.5), detail);
	} else {
		g.fine = 0.5;
		g.blades = 0.5;
		g.cells = vec2(0.5);
	}
	vec2 wd = normalize(wind_dir);
	float wave = nz_fbm3(vec2(dot(p, wd) - time * wind_speed, dot(p, vec2(-wd.y, wd.x)) * 0.5) / 120.0);
	g.gust = smoothstep(0.45, 0.75, wave) * wind_strength;
	return g;
}

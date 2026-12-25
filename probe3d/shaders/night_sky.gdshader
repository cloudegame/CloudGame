// Ночное небо (#220): синева к зениту, тёплая засветка у горизонта, звёзды (мерцают), Млечный Путь, луна.
// Луна — направление первого источника (DirectionalLight «Sun» в ночном настрое светит как луна).
shader_type sky;

uniform vec3 zenith_color : source_color = vec3(0.012, 0.018, 0.045);
uniform vec3 horizon_color : source_color = vec3(0.06, 0.07, 0.11);
uniform vec3 ground_color : source_color = vec3(0.01, 0.012, 0.016);
uniform float star_cells = 260.0;  // чем больше, тем мельче и гуще сетка звёзд
uniform float star_amount = 0.016;  // доля клеток со звездой
uniform float star_energy = 2.2;
uniform vec3 milky_axis = vec3(0.35, 0.55, 0.76);
uniform float moon_size = 0.9996;  // косинус углового радиуса диска

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.45));
	if (d.y < 0.0) {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.15, d.y));
	}
	// Млечный Путь: размытая полоса вдоль большого круга, клочковатая
	float band = exp(-pow(dot(d, normalize(milky_axis)) * 5.0, 2.0));
	float cloud = vnoise(d * 9.0) * 0.6 + vnoise(d * 23.0) * 0.4;
	col += vec3(0.045, 0.05, 0.07) * band * smoothstep(0.3, 0.8, cloud) * smoothstep(0.0, 0.25, d.y);
	if (!AT_CUBEMAP_PASS) {
		// звёзды: по одной в части клеток сетки направлений, яркость и цвет разные, лёгкое мерцание
		vec3 p = d * star_cells;
		vec3 cell = floor(p);
		float h = hash13(cell);
		float extra = band * 0.03;  // в Млечном Пути звёзд больше
		if (h > 1.0 - star_amount - extra) {
			vec3 c = cell + 0.5 + (vec3(hash13(cell + 7.1), hash13(cell + 3.3), hash13(cell + 5.7)) - 0.5) * 0.6;
			float dist = length(p - c);
			float b = pow(hash13(cell + 11.0), 3.0) * 0.9 + 0.1;
			float tw = 0.75 + 0.25 * sin(TIME * (1.5 + h * 4.0) + h * 50.0);
			vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.85, 0.7), hash13(cell + 2.0));
			col += tint * star_energy * b * tw * smoothstep(0.22, 0.0, dist) * smoothstep(0.02, 0.18, d.y);
		}
	}
	// луна и ореол вокруг неё
	if (LIGHT0_ENABLED) {
		float m = dot(d, LIGHT0_DIRECTION);
		col += vec3(0.08, 0.09, 0.12) * pow(max(m, 0.0), 60.0);
		col += vec3(0.95, 0.95, 0.88) * 3.0 * smoothstep(moon_size, moon_size + 0.00008, m) * (0.85 + 0.15 * vnoise(d * 900.0));
	}
	COLOR = col;
}

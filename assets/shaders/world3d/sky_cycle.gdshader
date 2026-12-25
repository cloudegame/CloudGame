// Небо 3D-карты мира со сменой суток (#230; из пробы 3D: HDRI-небо дня и заката, ночное небо night_sky.gdshader).
// Три неба смешиваются по весам из lighting3d.gd (set_hour): day_k — дневная панорама, dusk_k — закатная
// (утро и вечер), остальное — ночь: синева к зениту, звёзды, Млечный Путь, луна.
// Панорамы поворачиваются так, чтобы их солнце стояло по направлению нашего света (LIGHT0 — солнце днём,
// луна ночью): sun_u — где на панораме солнце (доля ширины, ищет lighting3d.gd).
shader_type sky;

uniform sampler2D day_pano : source_color, filter_linear, repeat_enable;
uniform sampler2D dusk_pano : source_color, filter_linear, repeat_enable;
uniform float day_sun_u = 0.5;
uniform float dusk_sun_u = 0.5;
uniform float day_k = 1.0;
uniform float dusk_k = 0.0;
uniform float day_energy = 0.55;
uniform float dusk_energy = 0.4;
uniform vec3 zenith_color : source_color = vec3(0.012, 0.018, 0.045);
uniform vec3 horizon_color : source_color = vec3(0.06, 0.07, 0.11);
uniform vec3 ground_color : source_color = vec3(0.01, 0.012, 0.016);
uniform float star_cells = 260.0;
uniform float star_amount = 0.016;
uniform float star_energy = 2.2;
uniform vec3 milky_axis = vec3(0.35, 0.55, 0.76);
uniform float moon_size = 0.9996;
uniform vec3 sun_dir = vec3(0.0, 0.4, 0.9);  // направление на солнце или луну (для поворота панорам)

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

// Панорама (равнопромежуточная проекция), повёрнутая солнцем к sun_dir.
vec3 pano(sampler2D tex, vec3 d, float sun_u) {
	float u = atan(d.x, -d.z) / 6.2831853;
	float su = atan(sun_dir.x, -sun_dir.z) / 6.2831853;
	float v = acos(clamp(d.y, -1.0, 1.0)) / 3.1415927;
	return textureLod(tex, vec2(fract(u - su + sun_u), v), 0.0).rgb;
}

vec3 night(vec3 d) {
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, zenith_color, pow(up, 0.45));
	if (d.y < 0.0) {
		col = mix(horizon_color, ground_color, smoothstep(0.0, -0.15, d.y));
	}
	float band = exp(-pow(dot(d, normalize(milky_axis)) * 5.0, 2.0));
	float cloud = vnoise(d * 9.0) * 0.6 + vnoise(d * 23.0) * 0.4;
	col += vec3(0.045, 0.05, 0.07) * band * smoothstep(0.3, 0.8, cloud) * smoothstep(0.0, 0.25, d.y);
	if (!AT_CUBEMAP_PASS) {
		vec3 p = d * star_cells;
		vec3 cell = floor(p);
		float h = hash13(cell);
		float extra = band * 0.03;
		if (h > 1.0 - star_amount - extra) {
			vec3 c = cell + 0.5 + (vec3(hash13(cell + 7.1), hash13(cell + 3.3), hash13(cell + 5.7)) - 0.5) * 0.6;
			float dist = length(p - c);
			float b = pow(hash13(cell + 11.0), 3.0) * 0.9 + 0.1;
			// без мерцания: TIME в шейдере неба заставлял бы пересчитывать отражения неба каждый кадр
			float tw = 0.75 + 0.25 * sin(h * 50.0);
			vec3 tint = mix(vec3(0.75, 0.82, 1.0), vec3(1.0, 0.85, 0.7), hash13(cell + 2.0));
			col += tint * star_energy * b * tw * smoothstep(0.22, 0.0, dist) * smoothstep(0.02, 0.18, d.y);
		}
	}
	float m = dot(d, normalize(sun_dir));
	col += vec3(0.08, 0.09, 0.12) * pow(max(m, 0.0), 60.0);
	col += vec3(0.95, 0.95, 0.88) * 3.0 * smoothstep(moon_size, moon_size + 0.00008, m) * (0.85 + 0.15 * vnoise(d * 900.0));
	return col;
}

void sky() {
	vec3 d = EYEDIR;
	float night_k = clamp(1.0 - day_k - dusk_k, 0.0, 1.0);
	vec3 col = vec3(0.0);
	if (day_k > 0.001) {
		col += pano(day_pano, d, day_sun_u) * day_energy * day_k;
	}
	if (dusk_k > 0.001) {
		col += pano(dusk_pano, d, dusk_sun_u) * dusk_energy * dusk_k;
	}
	if (night_k > 0.001) {
		col += night(d) * night_k;
	}
	COLOR = col;
}

// Живая природа (#223): порывы ветра и тени облаков — общие для травы, деревьев, земли и построек.
// Включаются глобальными параметрами (project.godot, [shader_globals]); по умолчанию 0 — старый вид.
global uniform float wind_gust;  // сила порывов: 0 — только ровное покачивание
global uniform float cloud_shadow;  // глубина тени облака: 0 — теней нет
global uniform sampler2D life_noise : filter_linear_mipmap, repeat_enable;  // бесшовный шум

const vec2 LIFE_WIND_DIR = vec2(0.8, 0.6);  // куда дует ветер (по x, z)
const float LIFE_CLOUD_SPEED = 0.006;  // скорость теней облаков, доли текстуры в секунду
const float LIFE_CLOUD_SCALE = 0.0045;  // доли текстуры на метр: пятно тени ≈ 60–120 м

// Порыв: широкая волна, бегущая по ветру, и мелкая рябь внутри неё. 0 — затишье, 1 — пик порыва.
float life_gust(vec3 wp) {
	if (wind_gust <= 0.0) {
		return 0.0;
	}
	float s = dot(wp.xz, LIFE_WIND_DIR);
	float g = sin(s * 0.05 - TIME * 0.8) * 0.65 + sin(s * 0.13 + wp.x * 0.04 - wp.z * 0.03 - TIME * 1.7) * 0.35;
	return smoothstep(0.2, 0.95, g) * wind_gust;
}

// Направление ветра в координатах модели (экземпляры повёрнуты по-разному).
vec3 life_wind_local(mat4 model) {
	return normalize(inverse(mat3(model)) * vec3(LIFE_WIND_DIR.x, 0.0, LIFE_WIND_DIR.y));
}

// Освещённость под облаками: 1 — солнце, меньше — тень проплывающего облака.
float life_cloud(vec3 wp) {
	if (cloud_shadow <= 0.0) {
		return 1.0;
	}
	vec2 drift = LIFE_WIND_DIR * TIME * LIFE_CLOUD_SPEED;
	float n = texture(life_noise, wp.xz * LIFE_CLOUD_SCALE + drift).r * 0.7;
	n += texture(life_noise, wp.xz * LIFE_CLOUD_SCALE * 2.7 + drift * 1.3 + vec2(0.37, 0.11)).r * 0.3;
	return 1.0 - cloud_shadow * smoothstep(0.5, 0.66, n);
}

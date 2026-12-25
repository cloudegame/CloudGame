// Фотоматериалы CC0 (Poly Haven): общий массив цвета и нормалей, см. scripts/photo.gd (там тот же порядок слоёв).
uniform sampler2DArray photo_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray photo_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

const int PH_GRASS_AERIAL = 0;
const int PH_GRASS = 1;
const int PH_FOREST_FLOOR = 2;
const int PH_ALPINE = 3;
const int PH_DIRT = 4;
const int PH_MUD = 5;
const int PH_ROCK = 6;
const int PH_STONE = 7;
const int PH_SNOW = 8;
const int PH_SAND = 9;
const int PH_SOIL = 10;
const int PH_BARK_PINE = 11;
const int PH_BARK = 12;
const int PH_THATCH = 13;
const int PH_CLAY = 14;
const int PH_LOGS = 15;
const int PH_PLANKS = 16;
const int PH_SLATE = 17;
const int PH_ADOBE = 18;
const int PH_CLOTH = 19;
const int PH_LEATHER = 20;

vec3 ph_col(int layer, vec2 uv) {
	return texture(photo_albedo, vec3(uv, float(layer))).rgb;
}

vec3 ph_nrm(int layer, vec2 uv) {
	return texture(photo_normal, vec3(uv, float(layer))).rgb;
}

// Против повторения плитки: тот же материал ещё раз, крупнее и повернутым, смешан по шуму k (0..1).
vec3 ph_col2(int layer, vec2 uv, float k) {
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.43 + 0.31;
	return mix(ph_col(layer, uv), ph_col(layer, uv2), smoothstep(0.3, 0.7, k));
}

vec3 ph_nrm2(int layer, vec2 uv, float k) {
	vec2 uv2 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * uv * 0.43 + 0.31;
	// поворот uv поворачивает и нормаль: возвращаем её в систему первой плитки
	vec3 n2 = ph_nrm(layer, uv2) * 2.0 - 1.0;
	n2.xy = mat2(vec2(0.8, -0.6), vec2(0.6, 0.8)) * n2.xy;
	return mix(ph_nrm(layer, uv), n2 * 0.5 + 0.5, smoothstep(0.3, 0.7, k));
}

// Яркость материала (для шероховатости и смешивания по «высоте»).
float ph_luma(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

// Средний цвет материала (последний mip-уровень массива — 1×1).
vec3 ph_avg(int layer) {
	return textureLod(photo_albedo, vec3(0.5, 0.5, float(layer)), 11.0).rgb;
}

// Привести фото к нужному среднему цвету (арт-направление), сохранив его детали и пятна.
vec3 ph_tone(int layer, vec3 c, vec3 target) {
	return c / max(ph_avg(layer), vec3(0.003)) * target;
}

// Деревья из карточек (#198): part 0 — кора (фото из массива photo_albedo), part 1 — листва/хвоя
// (карточка с прозрачностью). Оттенок экземпляра — INSTANCE_CUSTOM, мягкий свет кроны — нормали от центра,
// просвечивание (BACKLIGHT), лёгкий ветер по высоте. Края карточек — alpha scissor со сглаживанием.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx;
#include "res://shaders/life.gdshaderinc"

#include "res://shaders/photo.gdshaderinc"

uniform int part = 1;
uniform int bark_layer = 12;  // PH_BARK_PINE (ель) или PH_BARK
uniform sampler2D leaf_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec3 leaf_color = vec3(0.13, 0.2, 0.07);  // средний цвет листвы (линейный)
uniform float wind_strength = 0.03;
uniform float model_height = 1.0;
uniform float ao_bottom = 0.5;  // затенение низа кроны
uniform float alpha_cut = 0.45;
uniform float card_px = 512.0;  // размер карточки в пикселях (для уровня mip)

varying vec3 tint;
varying float rel_h;

void vertex() {
	tint = INSTANCE_CUSTOM.rgb * 2.0;
	rel_h = clamp(VERTEX.y / model_height, 0.0, 1.0);
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = life_gust(wp);  // в порыв крона клонится по ветру и качается сильнее
	float sway = sin(TIME * 1.3 * (1.0 + gust * 0.4) + wp.x * 0.37 + wp.z * 0.21) * wind_strength * rel_h * rel_h;
	sway *= 1.0 + gust * 0.8;
	vec3 lean = life_wind_local(MODEL_MATRIX) * gust * wind_strength * 1.4 * rel_h * rel_h;
	VERTEX.x += (sway + lean.x) * model_height;
	VERTEX.z += (sway * 0.6 + lean.z) * model_height;
}

void fragment() {
	if (part == 0) {
		vec2 uv = UV * vec2(1.0, 1.0);
		vec3 c = ph_tone(bark_layer, ph_col(bark_layer, uv), vec3(0.16, 0.13, 0.10));
		ALBEDO = c * mix(vec3(1.0), tint, 0.3) * mix(0.55, 1.0, rel_h);
		NORMAL_MAP = ph_nrm(bark_layer, uv);
		ROUGHNESS = 0.9;
		SPECULAR = 0.2;
	} else {
		vec4 t = texture(leaf_tex, UV);
		vec3 avg = textureLod(leaf_tex, vec2(0.5), 10.0).rgb / max(textureLod(leaf_tex, vec2(0.5), 10.0).a, 0.05);
		vec3 c = t.rgb / max(avg, vec3(0.003)) * leaf_color * tint;
		c *= mix(ao_bottom, 1.1, rel_h);
		ALBEDO = c;
		// края по mip-уровню не тают: прозрачность «подтягивается» вдали
		// (уровень mip — по большей из производных UV, без поправки анизотропии, иначе вдали листва редеет)
		vec2 dx = dFdx(UV) * card_px;
		vec2 dy = dFdy(UV) * card_px;
		float lod = max(0.0, 0.5 * log2(max(dot(dx, dx), dot(dy, dy))));
		ALPHA = t.a * (1.0 + lod * 0.6);
		ALPHA_SCISSOR_THRESHOLD = alpha_cut;
		ALPHA_ANTIALIASING_EDGE = 0.2;
		ROUGHNESS = 0.8;
		SPECULAR = 0.25;
		BACKLIGHT = c * 0.35;
		// у обратной стороны карточки — та же «шаровая» нормаль кроны
		if (!FRONT_FACING) {
			NORMAL = -NORMAL;
		}
	}
	ALBEDO *= life_cloud((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);  // тень облака (#223)
}

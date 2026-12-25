// Деревья, кусты и домики-макеты через MultiMesh: цвет вершины × оттенок экземпляра (INSTANCE_CUSTOM),
// мягкая «просвечивающая» листва (обёрнутый свет) и лёгкий ветер по высоте.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_lambert_wrap, specular_schlick_ggx;
#include "res://shaders/life.gdshaderinc"

uniform float wind_strength = 0.03;
uniform float ao_bottom = 0.55;  // затенение низа кроны
uniform float tint_amount = 1.0;
uniform float model_height = 2.0;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float leaf_detail = 0.0;  // > 0 — пятна листвы и просветы (для крупных деревьев вблизи)
uniform float leaf_scale = 6.0;

varying vec3 tint;
varying float rel_h;
varying vec3 mpos;

void vertex() {
	tint = mix(vec3(1.0), INSTANCE_CUSTOM.rgb * 2.0, tint_amount);
	rel_h = clamp(VERTEX.y / model_height, 0.0, 1.0);
	mpos = VERTEX + INSTANCE_CUSTOM.rgb * 13.0;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = life_gust(wp);  // в порыв крона клонится по ветру и качается сильнее
	float sway = sin(TIME * 1.3 * (1.0 + gust * 0.4) + wp.x * 0.37 + wp.z * 0.21) * wind_strength * rel_h * rel_h;
	sway *= 1.0 + gust * 0.8;
	vec3 lean = life_wind_local(MODEL_MATRIX) * gust * wind_strength * 1.4 * rel_h * rel_h;
	VERTEX.x += (sway + lean.x) * model_height;
	VERTEX.z += (sway * 0.6 + lean.z) * model_height;
}

void fragment() {
	float leaf = COLOR.a;  // 1 — листва/хвоя, 0 — ствол и прочее
	vec3 c = COLOR.rgb * mix(vec3(1.0), tint, leaf);
	c *= mix(1.0, mix(ao_bottom, 1.08, rel_h), leaf);
	if (leaf_detail > 0.0) {
		float a = texture(noise_tex, mpos.xy * leaf_scale).r;
		float b = texture(noise_tex, mpos.zy * leaf_scale * 1.3 + 0.37).r;
		float clump = smoothstep(0.3, 0.7, (a + b) * 0.5);
		c *= mix(1.0, mix(0.45, 1.15, clump), leaf * leaf_detail);
	}
	ALBEDO = c;
	ROUGHNESS = mix(0.85, 0.78, leaf);
	SPECULAR = 0.25;
	BACKLIGHT = vec3(0.12, 0.15, 0.05) * leaf;
	ALBEDO *= life_cloud((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);  // тень облака (#223)
}

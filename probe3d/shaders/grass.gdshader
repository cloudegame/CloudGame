// Травинки (MultiMesh): от тёмного корня к светлому кончику, оттенок экземпляра, ветер.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert_wrap, specular_disabled;
#include "res://shaders/life.gdshaderinc"

uniform vec3 root_color : source_color = vec3(0.10, 0.15, 0.05);
uniform vec3 tip_color : source_color = vec3(0.36, 0.46, 0.15);
uniform vec3 dry_color : source_color = vec3(0.55, 0.52, 0.28);
uniform float wind = 0.12;

varying float h;
varying vec3 tint;

void vertex() {
	h = UV.y;
	tint = INSTANCE_CUSTOM.rgb;
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float gust = life_gust(wp);  // в порыв трава клонится по ветру и чаще треплется
	float w = sin(TIME * 1.7 * (1.0 + gust * 0.6) + wp.x * 0.45 + wp.z * 0.3) * 0.5 + sin(TIME * 2.9 + wp.x * 1.3) * 0.2;
	w *= 1.0 + gust * 1.2;
	vec3 lean = life_wind_local(MODEL_MATRIX) * gust * wind * 2.2;
	VERTEX.x += (w * wind + lean.x) * h * h;
	VERTEX.z += (w * wind * 0.5 + lean.z) * h * h;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.7));
}

void fragment() {
	vec3 tip = mix(tip_color, dry_color, tint.r * 0.7);  // r — сухость
	vec3 c = mix(root_color, tip, smoothstep(0.0, 1.0, h));
	c *= 0.8 + tint.g * 0.4;  // g — яркость
	// цветы: кончик некоторых пучков (b > 0.9) окрашен
	if (tint.b > 0.92 && h > 0.85) {
		c = mix(vec3(0.95, 0.9, 0.75), vec3(0.85, 0.75, 0.25), step(0.96, tint.b));
	}
	ALBEDO = c;
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.35, 0.4, 0.15) * h;
	ALBEDO *= life_cloud((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);  // тень облака (#223)
}

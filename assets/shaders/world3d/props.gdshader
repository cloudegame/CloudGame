// Постройки-макеты поселений 3D-карты мира (#218, scripts/view/world3d/props3d.gd): цвет — в вершинах
// (стены, солома, шкуры, бревна, цвет государства на знамени), лёгкие пятна шума — чтобы не «пластик».
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, wpos.xz * 0.9 + wpos.y * 0.37).r;
	ALBEDO = COLOR.rgb * (0.86 + n * 0.28);
	ROUGHNESS = 0.92;
	SPECULAR = 0.2;
}

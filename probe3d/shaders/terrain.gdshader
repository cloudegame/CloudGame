// Рельеф пробы 3D: смешивание процедурных «материалов» по высоте, уклону и маскам
// (лес, сырость у реки, тропы, поля). Готовых текстур нет — только шум (NoiseTexture2D из кода).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mask_tex : filter_linear, repeat_disable;   // R лес, G сырость, B тропа, A поле
uniform sampler2D field_tex : filter_linear, repeat_disable;  // цвет поля
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;      // бесшовный шум (детали)
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;  // нормали из шума
uniform float terrain_size = 256.0;
uniform float snow_line = 33.0;
uniform float normal_strength = 0.9;

varying vec3 world_pos;
varying vec3 world_nrm;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float n(vec2 p) { return texture(noise_tex, p).r; }

void fragment() {
	vec2 uvm = world_pos.xz / terrain_size;
	vec4 m = texture(mask_tex, uvm);
	vec3 fcol = texture(field_tex, uvm).rgb;
	float h = world_pos.y;
	float slope = 1.0 - world_nrm.y;
	float n_big = n(world_pos.xz * 0.006);
	float n_mid = n(world_pos.xz * 0.045);
	float n_fine = n(world_pos.xz * 0.37);

	// трава: от сочной у реки до суховатой на буграх
	vec3 grass_a = vec3(0.235, 0.33, 0.115);
	vec3 grass_b = vec3(0.40, 0.43, 0.19);
	vec3 grass = mix(grass_a, grass_b, smoothstep(0.3, 0.75, n_big + (n_mid - 0.5) * 0.35));
	grass *= 0.86 + n_fine * 0.28;
	grass = mix(grass, vec3(0.17, 0.29, 0.10), m.g * 0.8);
	// подлесок под лесом — тёмный, с хвоей
	vec3 forest_floor = mix(vec3(0.10, 0.14, 0.06), vec3(0.17, 0.17, 0.08), n_mid) * (0.85 + n_fine * 0.3);
	vec3 col = mix(grass, forest_floor, smoothstep(0.1, 0.6, m.r));
	// альпийские луга — бурые, выше 20
	vec3 alpine = mix(vec3(0.38, 0.36, 0.22), vec3(0.30, 0.31, 0.18), n_mid);
	col = mix(col, alpine, smoothstep(16.0, 26.0, h + (n_mid - 0.5) * 8.0));
	// скалы на уклонах: слоистые, серо-бурые
	float strata = sin(h * 1.7 + n_mid * 6.0) * 0.5 + 0.5;
	vec3 rock = mix(vec3(0.33, 0.31, 0.29), vec3(0.52, 0.49, 0.44), strata * 0.6 + n_fine * 0.4);
	rock = mix(rock, vec3(0.42, 0.36, 0.30), n_big * 0.5);
	float rock_k = smoothstep(0.28, 0.5, slope + (n_mid - 0.5) * 0.22);
	rock_k = max(rock_k, smoothstep(30.0, 42.0, h) * 0.6);
	col = mix(col, rock, rock_k);
	// поля лоскутами с бороздами
	float furrow = sin(dot(world_pos.xz, vec2(0.6, 0.8)) * 7.0) * 0.5 + 0.5;
	vec3 field = fcol * (0.82 + furrow * 0.22) * (0.9 + n_fine * 0.2);
	col = mix(col, field, m.a);
	// тропы
	vec3 dirt = vec3(0.46, 0.38, 0.27) * (0.85 + n_fine * 0.3);
	col = mix(col, dirt, m.b * 0.85);
	// песок у моря и мокрый песок у кромки
	float beach = smoothstep(1.05, 0.45, h + (n_mid - 0.5) * 0.6) * (1.0 - m.g * 0.7);
	vec3 sand = mix(vec3(0.74, 0.67, 0.50), vec3(0.80, 0.74, 0.58), n_fine);
	sand = mix(sand * 0.72, sand, smoothstep(0.05, 0.5, h));
	col = mix(col, sand, beach);
	// дно моря и реки
	vec3 seabed = mix(vec3(0.55, 0.52, 0.40), vec3(0.30, 0.33, 0.28), smoothstep(-0.5, -5.0, h));
	col = mix(col, seabed, smoothstep(0.05, -0.4, h));
	// снег: ниже держится только на пологих местах
	float snow = smoothstep(snow_line - 4.0, snow_line + 3.0, h + (n_mid - 0.5) * 10.0);
	snow *= 1.0 - smoothstep(0.5, 0.8, slope) * 0.7;
	col = mix(col, vec3(0.90, 0.92, 0.96), snow);

	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.55, snow) - smoothstep(0.3, -0.2, h) * 0.3;
	SPECULAR = 0.3;
	NORMAL_MAP = texture(noise_normal, world_pos.xz * 0.09).rgb;
	NORMAL_MAP_DEPTH = normal_strength * mix(1.0, 2.0, rock_k) * (1.0 - snow * 0.6);
}

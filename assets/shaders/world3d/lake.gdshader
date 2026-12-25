// Озёра 3D-карты мира (#217): вода моря (sea.gdshader, из пробы 3D), край — по гладкой карте озёр (B-сплайн по
// клеткам, как на карте мира): у дальних грубых кусков берег не «лесенкой» по клеткам. Море: цвет по глубине (бирюза у берега → глубокий синий), волны из двух бегущих карт нормалей,
// блики солнца, пена у берега по разнице глубин.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/map_smooth.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.16, 0.52, 0.52);
uniform vec3 deep_color : source_color = vec3(0.04, 0.20, 0.33);
uniform float depth_scale = 0.28;
uniform float foam_width = 0.4;
uniform float wave_scale = 0.05;
uniform float time_offset = 0.0;
uniform sampler2D lake_map : filter_linear, repeat_disable;  // 1 — клетка озера (map_data.gd)
uniform vec2 map_cells = vec2(512.0, 256.0);
uniform float cell_units = 8.0;
uniform vec2 lake_edge = vec2(0.42, 0.5);  // край воды по доле озера под точкой
uniform vec2 calm_far = vec2(100.0, 600.0);  // вдали рябь мельче пикселя: волны и блики гаснут (не «снег» бликов)

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME + time_offset;
	vec2 uv1 = world_pos.xz * wave_scale + vec2(t * 0.011, t * 0.007);
	vec2 uv2 = world_pos.xz * wave_scale * 2.3 + vec2(-t * 0.009, t * 0.013);
	vec3 n1 = texture(wave_normal, uv1).rgb;
	vec3 n2 = texture(wave_normal, uv2).rgb;
	NORMAL_MAP = normalize(mix(n1, n2, 0.5));
	float calm = smoothstep(calm_far.x, calm_far.y, -VERTEX.z);
	NORMAL_MAP_DEPTH = mix(1.0, 0.15, calm);

	// глубина воды под пикселем
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	view.xyz /= view.w;
	float water_depth = max(VERTEX.z - view.z, 0.0);  // вдоль луча зрения
	float depth_k = 1.0 - exp(-water_depth * depth_scale);

	// преломление: чуть сдвигаем то, что под водой
	vec2 ruv = SCREEN_UV + (NORMAL_MAP.xy - 0.5) * 0.02 * (1.0 - depth_k * 0.5);
	vec3 below = texture(screen_tex, ruv).rgb;
	vec3 water = mix(shallow_color, deep_color, smoothstep(0.0, 1.0, depth_k));
	vec3 col = mix(below * mix(vec3(0.75, 0.95, 0.9), shallow_color * 1.6, 0.5), water, smoothstep(0.0, 0.55, depth_k));

	// пена у берега: полосы, бегущие к суше
	float fn = texture(foam_noise, world_pos.xz * 0.11 + vec2(t * 0.02, 0.0)).r;
	float fn2 = texture(foam_noise, world_pos.xz * 0.37 - vec2(0.0, t * 0.03)).r;
	float shore = 1.0 - smoothstep(0.0, foam_width, water_depth);
	float bands = smoothstep(0.55, 0.75, sin(water_depth * 9.0 - t * 1.6 + fn * 5.0) * 0.5 + 0.5) * smoothstep(foam_width * 3.0, 0.1, water_depth);
	float foam = clamp(shore * (0.5 + fn2) + bands * fn2 * 0.8, 0.0, 1.0);
	foam *= smoothstep(0.25, 0.55, fn2 + shore * 0.5);
	foam *= 1.0 - calm * 0.8;
	col = mix(col, vec3(0.92, 0.95, 0.95), foam);

	ALBEDO = col;
	ROUGHNESS = mix(mix(0.06, 0.3, calm), 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = mix(0.6, 0.35, calm);
	ALPHA = smoothstep(lake_edge.x, lake_edge.y, map_bspline(lake_map, world_pos.xz / (map_cells * cell_units), map_cells).r);
}

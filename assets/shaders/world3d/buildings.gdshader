// Материалы построек вблизи (#230; перенесено из пробы 3D, probe3d/shaders/props.gdshader, виды 0–10 после #220):
// глина, солома, бревна, доски, дёрн, камень — фото CC0 (Poly Haven, массив bld_albedo — scripts/view/world3d/photo.gd,
// BUILD_LAYERS); плетень — процедурный. Износ (#220): потёки дождя и трещины на глине, полосы, выцветание и мох
// на соломе. kind: 0 глина/мазанка, 1 солома, 2 бревна, 3 доски, 4 дёрн, 5 камень, 6 плетень, 9 кора и лапник
// (шалаш), 10 проём, освещённый очагом изнутри (ночь; цвет огня — tint). Геометрия — buildings3d.gd.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray bld_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bld_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;

const int PB_THATCH = 0;
const int PB_CLAY = 1;
const int PB_LOGS = 2;
const int PB_PLANKS = 3;
const int PB_STONE = 4;
const int PB_GRASS = 5;
const int PB_DIRT = 6;
const int PB_BARK = 7;
const int PB_MUD = 8;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 pb_col(int layer, vec2 uv) {
	return texture(bld_albedo, vec3(uv, float(layer))).rgb;
}

vec3 pb_nrm(int layer, vec2 uv) {
	return texture(bld_normal, vec3(uv, float(layer))).rgb;
}

float pb_luma(vec3 c) {
	return dot(c, vec3(0.3, 0.59, 0.11));
}

// средний цвет материала (последний mip-уровень массива)
vec3 pb_avg(int layer) {
	return textureLod(bld_albedo, vec3(0.5, 0.5, float(layer)), 10.0).rgb;
}

vec3 pb_tone(int layer, vec3 c, vec3 target) {
	return c / max(pb_avg(layer), vec3(0.003)) * target;
}

float nz(vec2 p) { return texture(noise_tex, p).r; }

// трипланарный шум для предметов без хороших UV
float tri(vec3 p, float s) {
	vec3 w = abs(wnrm);
	w /= (w.x + w.y + w.z);
	return nz(p.yz * s) * w.x + nz(p.xz * s) * w.y + nz(p.xy * s) * w.z;
}

void fragment() {
	vec3 col = vec3(0.5);
	float rough = 0.9;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float nmd = 0.0;
	float n1 = tri(wpos, 0.35);
	float n2 = tri(wpos, 2.1);
	if (kind == 0) {
		// мазанка: фото глиняной штукатурки, низ забрызган грязью, потёки с карниза, трещины усадки
		vec2 uv = vec2(UV.x * 0.4, UV.y * 0.7);
		col = pb_tone(PB_CLAY, pb_col(PB_CLAY, uv), vec3(0.36, 0.27, 0.18)) * (0.9 + n1 * 0.2);
		vec3 mud = pb_tone(PB_MUD, pb_col(PB_MUD, uv * 1.7), vec3(0.15, 0.11, 0.07));
		col = mix(col, col * vec3(1.25, 1.2, 1.1), smoothstep(0.55, 0.75, nz(uv * 0.7 + 3.1)) * 0.6);
		float drip = smoothstep(0.5, 0.85, nz(vec2(UV.x * 1.3, UV.y * 0.06 + 0.2))) * smoothstep(0.35, 0.95, UV.y);
		col *= 1.0 - drip * 0.35;
		float crack = 1.0 - smoothstep(0.0, 0.018, abs(nz(UV * vec2(0.9, 1.6) + 0.7) - 0.5));
		col *= 1.0 - crack * 0.4 * smoothstep(0.2, 0.5, UV.y);
		col = mix(mud, col, smoothstep(0.0, 0.5, UV.y + (n1 - 0.5) * 0.3));
		nm = pb_nrm(PB_CLAY, uv);
		nmd = 1.5;
	} else if (kind == 1) {
		// солома: волокна вдоль ската (UV.y), серая старая солома, мох внизу, тёмный нижний срез
		vec2 uv = vec2(UV.x * 0.6, UV.y * 2.0);
		col = pb_tone(PB_THATCH, pb_col(PB_THATCH, uv), vec3(0.26, 0.195, 0.11));
		col = mix(col, col * vec3(0.75, 0.75, 0.8), smoothstep(0.4, 0.8, n1) * 0.6);
		col = mix(col, vec3(0.13, 0.16, 0.07), smoothstep(0.62, 0.8, nz(wpos.xz * 0.5)) * 0.45);
		float streak = nz(vec2(UV.x * 0.8, UV.y * 0.07));
		col *= 0.82 + 0.36 * streak;
		col *= mix(0.78, 1.08, smoothstep(0.0, 0.85, UV.y));
		float moss = smoothstep(0.55, 0.75, nz(wpos.xz * 0.35 + 1.7) + n2 * 0.2) * smoothstep(0.55, 0.05, UV.y);
		col = mix(col, vec3(0.10, 0.13, 0.06), moss * 0.5);
		col *= mix(0.42, 1.0, smoothstep(-0.06, 0.06, UV.y));
		rough = 1.0;
		nm = pb_nrm(PB_THATCH, uv);
		nmd = 1.4;
	} else if (kind == 2) {
		// бревенчатый сруб: яркость — от фото, цвет — свой (зелёный мох фото убираем)
		vec2 uv = vec2(UV.x * 0.5, UV.y * 0.9);
		float l = pb_luma(pb_col(PB_LOGS, uv)) / pb_luma(pb_avg(PB_LOGS));
		col = vec3(0.24, 0.19, 0.14) * l;
		nm = pb_nrm(PB_LOGS, uv);
		nmd = 1.3;
	} else if (kind == 3) {
		vec2 uv = UV.yx * 0.5;
		col = pb_tone(PB_PLANKS, pb_col(PB_PLANKS, uv), vec3(0.22, 0.18, 0.13));
		nm = pb_nrm(PB_PLANKS, uv);
		nmd = 1.0;
	} else if (kind == 4) {
		// дёрн на землянке: трава с проплешинами земли
		vec2 uv = vec2(UV.x * 0.5, UV.y * 1.2);
		col = pb_tone(PB_GRASS, pb_col(PB_GRASS, uv), vec3(0.10, 0.13, 0.05));
		col = mix(col, pb_tone(PB_DIRT, pb_col(PB_DIRT, uv), vec3(0.22, 0.17, 0.12)), smoothstep(0.55, 0.7, n2) * 0.6);
		nm = pb_nrm(PB_GRASS, uv);
		nmd = 1.5;
	} else if (kind == 5) {
		vec2 uv = wpos.xz * 0.6 + vec2(wpos.y * 0.4);
		col = pb_tone(PB_STONE, pb_col(PB_STONE, uv), vec3(0.30, 0.29, 0.27));
		rough = 0.85;
		nm = pb_nrm(PB_STONE, uv);
		nmd = 1.5;
	} else if (kind == 6) {
		// плетень: прутья волной вокруг кольев
		float rods = fract(UV.y * 9.0);
		float weave = sin(UV.x * 12.0 + floor(UV.y * 9.0) * 3.14159) * 0.5 + 0.5;
		col = mix(vec3(0.30, 0.23, 0.15), vec3(0.48, 0.40, 0.28), n2) * mix(0.5, 1.0, sin(rods * 3.14159)) * (0.8 + weave * 0.3);
		nm = vec3(0.5, 0.5 + cos(rods * 3.14159) * 0.4, 1.0);
		nmd = 1.0;
	} else if (kind == 9) {
		// шалаш: пластины коры, поверх — пятна лапника
		vec2 uv = vec2(UV.x * 0.5, UV.y * 1.5);
		col = pb_tone(PB_BARK, pb_col(PB_BARK, uv), vec3(0.16, 0.12, 0.09));
		nm = pb_nrm(PB_BARK, uv);
		nmd = 1.6;
		float fir = smoothstep(0.5, 0.68, n1 + (nz(uv * 3.0) - 0.5) * 0.4);
		col = mix(col, vec3(0.05, 0.08, 0.035) * (0.7 + n2 * 0.7), fir);
		nm = mix(nm, vec3(0.5, 0.5, 1.0), fir * 0.5);
	} else if (kind == 10) {
		// свет очага изнутри: ярче внизу, мерцает
		float fl = 0.8 + 0.2 * sin(TIME * 7.0 + wpos.x * 3.0) * sin(TIME * 3.1 + wpos.z);
		col = vec3(0.02);
		EMISSION = tint * 2.2 * fl * mix(1.0, 0.35, clamp(UV.y * 0.5, 0.0, 1.0));
	}
	if (kind != 10) {
		col *= tint;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.2;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nmd;
}

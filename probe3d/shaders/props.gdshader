// Материалы построек и предметов поселения — все процедурные (шум + UV), «потёртые», без пластика.
// kind: 0 глина/мазанка, 1 солома, 2 бревна, 3 доски, 4 дёрн, 5 камень, 6 плетень, 7 ткань, 8 кожа/тело.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int kind = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_normal : hint_normal, filter_linear_mipmap, repeat_enable;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
		// мазанка: светлая глина, пятна, трещинки, низ забрызган грязью
		col = mix(vec3(0.42, 0.33, 0.24), vec3(0.54, 0.45, 0.34), n1);
		col *= 0.85 + n2 * 0.25;
		float crack = smoothstep(0.48, 0.5, abs(n2 - 0.5) + 0.48) * 0.25;
		col *= 1.0 - crack;
		col = mix(vec3(0.33, 0.26, 0.19), col, smoothstep(0.0, 0.55, UV.y + (n1 - 0.5) * 0.3));
		nm = texture(noise_normal, wpos.xy * 0.9 + wpos.zy * 0.9).rgb;
		nmd = 1.2;
	} else if (kind == 1) {
		// солома: ряды снопов по скату (UV.y), волокна вдоль ската, тёмный край, серая выветренная старая солома
		float rows = fract(UV.y * 7.0 + (n1 - 0.5) * 0.7);
		float strand = nz(vec2(UV.x * 40.0, UV.y * 2.0));
		vec3 fresh = vec3(0.50, 0.38, 0.19);
		vec3 old = vec3(0.30, 0.26, 0.20);
		col = mix(fresh, old, smoothstep(0.35, 0.75, n1));
		col *= 0.6 + strand * 0.6;
		col *= mix(0.72, 1.0, smoothstep(0.0, 0.35, rows));
		col = mix(col, vec3(0.26, 0.30, 0.16), smoothstep(0.62, 0.8, nz(wpos.xz * 0.5)) * 0.5);  // мох
		col *= mix(0.55, 1.0, smoothstep(0.0, 0.08, UV.y));  // тёмный нижний срез
		rough = 1.0;
		nm = vec3(0.5 + (strand - 0.5) * 0.8, 0.5 + (rows - 0.5) * 0.4, 1.0);
		nmd = 1.0;
	} else if (kind == 2) {
		// бревенчатый сруб: горизонтальные бревна (UV.y), годичные трещины, серо-бурое старое дерево
		float logs = fract(UV.y * 5.2);
		float round_k = sin(logs * 3.14159);
		vec3 wood = mix(vec3(0.36, 0.27, 0.19), vec3(0.50, 0.42, 0.33), n1);
		wood *= 0.8 + nz(vec2(UV.x * 0.6, UV.y * 20.0)) * 0.35;
		col = wood * mix(0.45, 1.05, round_k);
		nm = vec3(0.5, 0.5 + cos(logs * 3.14159) * 0.45, 1.0);
		nmd = 1.0;
	} else if (kind == 3) {
		// доски: вертикальные полосы
		float pl = fract(UV.x * 4.0);
		col = mix(vec3(0.34, 0.26, 0.18), vec3(0.47, 0.39, 0.29), n1) * (0.82 + nz(vec2(UV.x * 4.0, UV.y * 0.3)) * 0.3);
		col *= mix(0.6, 1.0, smoothstep(0.0, 0.06, pl) * smoothstep(1.0, 0.94, pl));
	} else if (kind == 4) {
		// дёрн на землянке: трава с землёй
		col = mix(vec3(0.12, 0.18, 0.06), vec3(0.22, 0.24, 0.11), n1);
		col = mix(col, vec3(0.30, 0.24, 0.17), smoothstep(0.55, 0.7, n2) * 0.6);
		nm = texture(noise_normal, wpos.xz * 1.3).rgb;
		nmd = 1.5;
	} else if (kind == 5) {
		col = mix(vec3(0.33, 0.32, 0.30), vec3(0.52, 0.50, 0.46), n1) * (0.8 + n2 * 0.35);
		rough = 0.85;
		nm = texture(noise_normal, wpos.xz * 2.0 + wpos.y).rgb;
		nmd = 1.5;
	} else if (kind == 6) {
		// плетень: прутья волной вокруг кольев
		float rods = fract(UV.y * 9.0);
		float weave = sin(UV.x * 12.0 + floor(UV.y * 9.0) * 3.14159) * 0.5 + 0.5;
		col = mix(vec3(0.30, 0.23, 0.15), vec3(0.48, 0.40, 0.28), n2) * mix(0.5, 1.0, sin(rods * 3.14159)) * (0.8 + weave * 0.3);
		nm = vec3(0.5, 0.5 + cos(rods * 3.14159) * 0.4, 1.0);
		nmd = 1.0;
	} else if (kind == 7) {
		// домотканая одежда: тон из tint, лёгкая фактура
		col = tint * (0.85 + n2 * 0.25);
	} else if (kind == 8) {
		col = tint * (0.9 + n2 * 0.15);
		rough = 0.7;
	}
	if (kind < 7) {
		col *= tint;
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = 0.3;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = nmd;
}

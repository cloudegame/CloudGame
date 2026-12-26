// Облака перехода «карта → поселение вблизи» (#219; перенесено из пробы 3D, probe3d/shaders/veil.gdshader, #181):
// клубы наползают от краёв экрана к середине и сходятся в сплошную пелену (amount = 1), потом расходятся.
// Цвет — освещённые сверху облака с голубоватой тенью.
shader_type canvas_item;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float amount = 0.0;
uniform vec3 lit : source_color = vec3(0.97, 0.96, 0.93);
uniform vec3 shade : source_color = vec3(0.70, 0.75, 0.83);

void fragment() {
	vec2 uv = UV;
	vec2 asp = vec2(1.78, 1.0);
	vec2 q = uv * asp;
	vec2 warp = vec2(texture(noise_tex, q * 0.21 + 0.13).r, texture(noise_tex, q * 0.21 + 0.57).r) - 0.5;
	float n1 = texture(noise_tex, q * 0.42 + warp * 0.12 + vec2(amount * 0.05, 0.0)).r;
	float n2 = texture(noise_tex, q * 1.1 + warp * 0.18 - vec2(0.0, amount * 0.08)).r;
	float n3 = texture(noise_tex, q * 1.9 + vec2(0.3, 0.7)).r;
	float clouds = n1 * 0.6 + n2 * 0.28 + n3 * 0.12;
	// от краёв к середине: края закрываются раньше, в середине — «окно», в которое летит камера
	float edge = length((uv - 0.5) * vec2(1.3, 1.0));
	float front = amount * 1.3 - (0.75 - edge) * 0.8;
	float dens = smoothstep(-0.05, 0.55, front + (clouds - 0.5) * 1.1);
	dens = max(dens, smoothstep(0.85, 1.0, amount));
	vec3 c = mix(shade, lit, smoothstep(0.25, 0.65, n1 * 0.6 + n2 * 0.4 + (0.5 - uv.y) * 0.3));
	COLOR = vec4(c, dens);
}

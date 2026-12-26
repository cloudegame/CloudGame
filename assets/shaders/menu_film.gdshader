shader_type canvas_item;
// Поверх живого 3D-фона главного меню (#226, docs/ui-style.md): приглушённый тёплый цвет кадра, мягкое
// затемнение со стороны текста (плавная кривая, без видимой границы), виньетка и «шторка» склейки фильма.

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
// Затемнение под текстом: сторона (x: 1 — слева, -1 — справа, 0 — нет; y: 1 — снизу) и сила.
uniform vec2 shade_side = vec2(1.0, 0.0);
uniform float shade_strength = 0.7;
uniform float shade_width = 0.66;  // доля экрана, на которой затемнение сходит на нет
uniform vec4 shade_color : source_color = vec4(0.055, 0.06, 0.07, 1.0);
uniform float vignette = 0.38;
// Цветовая правка кадра: чуть приглушить зелень и согреть тени.
uniform float saturation = 0.86;
uniform vec4 tint : source_color = vec4(1.0, 0.97, 0.92, 1.0);
// Шторка склейки: 0 — мир виден, 1 — тёмный экран.
uniform float curtain = 1.0;
uniform vec4 curtain_color : source_color = vec4(0.035, 0.037, 0.045, 1.0);

void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * tint.rgb;
	float sx = shade_side.x > 0.0 ? 1.0 - UV.x : (shade_side.x < 0.0 ? UV.x : 1.0);
	float sy = shade_side.y > 0.0 ? UV.y : 1.0;
	float side = abs(shade_side.x) > 0.0 ? smoothstep(1.0 - shade_width, 1.0, sx) : 0.0;
	float bottom = shade_side.y > 0.0 ? smoothstep(1.0 - shade_width, 1.0, sy) : 0.0;
	float shade = clamp(max(side, bottom), 0.0, 1.0);
	c = mix(c, shade_color.rgb, shade * shade_strength);
	vec2 d = UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.85, dot(d, d) * 2.2);
	// шторка — плавно (кривая), чтобы проявление было мягким
	c = mix(c, curtain_color.rgb, smoothstep(0.0, 1.0, curtain));
	COLOR = vec4(c, 1.0);
}

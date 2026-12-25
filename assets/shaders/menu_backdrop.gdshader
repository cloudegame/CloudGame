shader_type canvas_item;
// Фон главного меню (#225): кадр облёта мира из пробы 3D, медленный дрейф камеры («живой» неподвижный кадр,
// пока настоящий 3D-облёт не подключён в игру), мягкое затемнение под текстом и виньетка — без рамок.

uniform float drift_period = 90.0;  // секунд на полный цикл дрейфа (вперёд и назад)
uniform float zoom_min = 1.04;  // кадр чуть крупнее экрана, чтобы края не показались при дрейфе
uniform float zoom_max = 1.10;
uniform vec2 pan = vec2(0.025, -0.012);  // насколько смещается центр за цикл (доля кадра)
uniform float start_time = 0.0;  // смещение времени (разные кадры CI — разные фазы)
// Затемнение под текстом: сторона (x: 1 — слева, -1 — справа, 0 — нет; y: 1 — снизу) и сила.
uniform vec2 shade_side = vec2(1.0, 0.0);
uniform float shade_strength = 0.62;
uniform float shade_width = 0.55;  // доля экрана, на которой затемнение сходит на нет
uniform vec4 shade_color : source_color = vec4(0.055, 0.06, 0.07, 1.0);
uniform float vignette = 0.38;
// Цветовая правка кадра: чуть приглушить кислотную зелень и согреть тени.
uniform float saturation = 0.86;
uniform vec4 tint : source_color = vec4(1.0, 0.97, 0.92, 1.0);

void fragment() {
	float t = (TIME + start_time) / drift_period * 6.2831853;
	float k = 0.5 - 0.5 * cos(t);  // 0…1…0, плавно
	float zoom = mix(zoom_min, zoom_max, k);
	vec2 center = vec2(0.5) + pan * (k - 0.5);
	vec2 uv = (UV - 0.5) / zoom + center;
	vec3 c = texture(TEXTURE, uv).rgb;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(l), c, saturation) * tint.rgb;
	// затемнение под текстом (плавная кривая, без видимой границы)
	float sx = shade_side.x > 0.0 ? 1.0 - UV.x : (shade_side.x < 0.0 ? UV.x : 1.0);
	float sy = shade_side.y > 0.0 ? UV.y : 1.0;
	float side = abs(shade_side.x) > 0.0 ? smoothstep(1.0 - shade_width, 1.0, sx) : 0.0;
	float bottom = shade_side.y > 0.0 ? smoothstep(1.0 - shade_width, 1.0, sy) : 0.0;
	float shade = clamp(max(side, bottom), 0.0, 1.0);
	c = mix(c, shade_color.rgb, shade * shade_strength);
	// виньетка
	vec2 d = UV - 0.5;
	c *= 1.0 - vignette * smoothstep(0.25, 0.85, dot(d, d) * 2.2);
	COLOR = vec4(c, 1.0);
}

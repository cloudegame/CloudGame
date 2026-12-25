extends Node3D
## Бумажная карта мира — дальний масштаб 3D-карты (#217, стиль пробы 3D #181): один лист (квад) над рельефом
## с шейдером assets/shaders/world3d/paper.gdshader по данным мира (map_data.gd, relief.gd, слой государств
## state_layer.gd), и названия государств разреженными буквами вдоль и по изгибу земель (#218), лежащие на листе.
## Прозрачность (set_alpha) задаёт world3d_view.gd: вдали бумага закрывает рельеф, при приближении тает.

const Relief = preload("res://scripts/view/world3d/relief.gd")
const SHADER := preload("res://assets/shaders/world3d/paper.gdshader")
const FONT := preload("res://assets/ui/fonts/Lora-Italic-Variable.ttf")
const StateLayer = preload("res://scripts/view/state_layer.gd")

## Акварель биомов (номера — WorldMap.BIOME_*), как в пробе (probe_world.gd).
const BIOME_PAPER := [
	Color(0.80, 0.80, 0.70),  # нет
	Color(0.80, 0.80, 0.72),  # тундра
	Color(0.58, 0.67, 0.52),  # тайга
	Color(0.64, 0.73, 0.52),  # смешанный лес
	Color(0.66, 0.75, 0.50),  # широколиственный
	Color(0.84, 0.80, 0.58),  # степь
	Color(0.87, 0.80, 0.62),  # пустыня
	Color(0.62, 0.70, 0.58),  # болото
	Color(0.76, 0.70, 0.60),  # горы
	Color(0.95, 0.95, 0.93),  # снега
	Color(0.84, 0.80, 0.64),  # побережье
	Color(0.54, 0.67, 0.44),  # джунгли
	Color(0.82, 0.76, 0.52),  # саванна
	Color(0.92, 0.82, 0.60),  # жаркая пустыня
]
const MARGIN := 6000.0  # лист шире мира на столько единиц с каждой стороны (за краем — чистая бумага)
const LIFT := 0.5  # лист над уровнем моря
const NAME_FONT := 64  # размер шрифта букв (128 — +20 МБ видеопамяти на буквы, а на бумаге не видно разницы)
## Название по изгибу земель (name_curve): занимает NAME_SPAN длины земель по главной оси (концы земель —
## без CURVE_TRIM крайних клеток), средняя линия — по CURVE_BINS полосам, парабола с прогибом не больше
## CURVE_SAG полудлины; высота буквы — LETTER_FILL шага букв, но не толще земель, в пределах LETTER_MIN…MAX клеток.
const NAME_SPAN := 0.8
const CURVE_TRIM := 0.04
const CURVE_BINS := 8
const CURVE_SAG := 0.35
const CURVE_SAMPLES := 64
const LETTER_FILL := 0.62
const LETTER_MIN := 1.5
const LETTER_MAX := 14.0
const LETTER_GAP := 2.6  # шаг букв — не больше стольких высот буквы
const LETTER_EM := 0.72  # высота прописной буквы — такая доля размера шрифта
const NAME_PX_MIN := 0.1  # пределы размера букв (единиц на пиксель шрифта)
const NAME_PX_MAX := 1.2
const NAME_DARKEN := 0.5
const NAME_ALPHA := 0.85

var material: ShaderMaterial
var sheet: MeshInstance3D
var names: Array[Label3D] = []
var state_layer  # StateLayer: области государств (текстура и места названий), null — без государств
var _version := -1
var _alpha := 1.0


## world — GameWorld, data — MapData карты мира, relief — рельеф 3D, layer — StateLayer (или null).
func setup(world, data, relief: Relief, layer) -> void:
	state_layer = layer
	var m = world.map
	var params: Dictionary = data.map_shader_params()
	material = ShaderMaterial.new()
	material.shader = SHADER
	for key in ["height_map", "sea_map", "water_map", "lake_map", "map_cells", "water_size", "sea_level"]:
		material.set_shader_parameter(key, params[key])
	material.set_shader_parameter("color_map", ImageTexture.create_from_image(color_image(m)))
	material.set_shader_parameter("cell_tex", ImageTexture.create_from_image(relief.cell_image()))
	material.set_shader_parameter("cell_units", Relief.CELL)
	if layer != null:
		var lm: ShaderMaterial = layer.rect.material
		material.set_shader_parameter("region_map", lm.get_shader_parameter("region_map"))
		material.set_shader_parameter("palette", lm.get_shader_parameter("palette"))
	else:
		var empty := Image.create(m.width, m.height, false, Image.FORMAT_R8)
		material.set_shader_parameter("region_map", ImageTexture.create_from_image(empty))
	material.render_priority = 10
	sheet = MeshInstance3D.new()
	sheet.name = "Paper"
	var pm := PlaneMesh.new()
	pm.size = relief.size_units + Vector2(MARGIN, MARGIN) * 2.0
	sheet.mesh = pm
	sheet.position = Vector3(relief.size_units.x * 0.5, LIFT, relief.size_units.y * 0.5)
	sheet.material_override = material
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)
	refresh()


## Акварель биомов по клеткам (RGBA8, размер карты).
static func color_image(m) -> Image:
	var n: int = m.width * m.height
	var data := PackedByteArray()
	data.resize(n * 4)
	for i in n:
		var c: Color = BIOME_PAPER[clampi(int(m.biome[i]), 0, BIOME_PAPER.size() - 1)]
		data[i * 4] = c.r8
		data[i * 4 + 1] = c.g8
		data[i * 4 + 2] = c.b8
		data[i * 4 + 3] = 255
	return Image.create_from_data(m.width, m.height, false, Image.FORMAT_RGBA8, data)


## Прозрачность листа и названий (0 — не видно).
func set_alpha(a: float) -> void:
	_alpha = a
	visible = a > 0.001
	material.set_shader_parameter("alpha", a)
	for l in names:
		l.modulate.a = a * NAME_ALPHA


## Территории государств пересчитаны — названия на новые места (текстуру областей обновляет state_layer).
## Название — буквы вдоль и по изгибу земель (name_curve), каждая буква — Label3D, лежащая на листе.
func refresh() -> void:
	if state_layer == null:
		return
	state_layer.refresh()
	if state_layer.world.states.version == _version:
		return
	_version = state_layer.world.states.version
	for l in names:
		l.queue_free()
	names.clear()
	var world = state_layer.world
	var m = world.map
	var cells := {}  # id государства → его клетки суши
	for i in m.cell_count():
		var id: int = world.states.regions[i]
		if id < 0 or (m.water[i] & m.WATER_SEA) != 0:
			continue
		if not cells.has(id):
			cells[id] = PackedInt32Array()
		cells[id].append(i)
	for s in world.states.alive_states():
		if not cells.has(s.id):
			continue
		var text := str(s.name).to_upper()
		var lay := name_curve(cells[s.id], m.width, text.length())
		if lay.is_empty():
			continue
		var ink: Color = StateLayer.color_of(s).darkened(NAME_DARKEN)
		var pts: PackedVector2Array = lay.points
		var angles: PackedFloat32Array = lay.angles
		for k in text.length():
			var l := Label3D.new()
			l.text = text[k]
			l.font = FONT
			l.font_size = NAME_FONT
			l.outline_size = 0
			l.modulate = Color(ink.r, ink.g, ink.b, NAME_ALPHA * _alpha)
			l.no_depth_test = true
			l.render_priority = 12
			l.shaded = false
			l.double_sided = true
			l.pixel_size = clampf(float(lay.size) * Relief.CELL / (NAME_FONT * LETTER_EM), NAME_PX_MIN, NAME_PX_MAX)
			var p := pts[k] * Relief.CELL
			l.basis = Basis(Vector3.UP, -angles[k]) * Basis(Vector3.RIGHT, -PI * 0.5)
			l.position = Vector3(p.x, LIFT + 0.5, p.y)
			add_child(l)
			names.append(l)


## Раскладка названия из n букв вдоль и по изгибу земель (клетки cells, индексы карты шириной w):
## главная ось земель (по разбросу клеток), средняя линия земель поперёк оси по CURVE_BINS полосам,
## сглаженная параболой; буквы — на равных расстояниях по ней на NAME_SPAN длины земель, слева направо.
## Возвращает {"points": PackedVector2Array (середины букв, клетки), "angles": PackedFloat32Array (наклон
## линии письма на карте, радианы: atan2(dy, dx)), "size": высота буквы в клетках}; пусто — земель нет.
static func name_curve(cells: PackedInt32Array, w: int, n: int) -> Dictionary:
	if cells.is_empty() or n <= 0:
		return {}
	var mean := Vector2.ZERO
	for i in cells:
		mean += Vector2(i % w + 0.5, i / w + 0.5)
	mean /= cells.size()
	var cxx := 0.0
	var cyy := 0.0
	var cxy := 0.0
	for i in cells:
		var d := Vector2(i % w + 0.5, i / w + 0.5) - mean
		cxx += d.x * d.x
		cyy += d.y * d.y
		cxy += d.x * d.y
	var u := Vector2.RIGHT.rotated(0.5 * atan2(2.0 * cxy, cxx - cyy))
	if u.x < 0.0:
		u = -u  # читается слева направо
	var v := Vector2(-u.y, u.x)
	var ts := PackedFloat32Array()
	var ss := PackedFloat32Array()
	for i in cells:
		var d := Vector2(i % w + 0.5, i / w + 0.5) - mean
		ts.append(d.dot(u))
		ss.append(d.dot(v))
	var sorted_t := ts.duplicate()
	sorted_t.sort()
	var t0: float = sorted_t[int(sorted_t.size() * CURVE_TRIM)]
	var t1: float = sorted_t[int((sorted_t.size() - 1) * (1.0 - CURVE_TRIM))]
	if t1 - t0 < 1.0:
		t0 -= 0.5
		t1 += 0.5
	# средняя линия поперёк оси по полосам → парабола s(t) (t нормирована к −1…1)
	var half := (t1 - t0) * 0.5
	var mid := (t0 + t1) * 0.5
	var sum := PackedFloat32Array()
	sum.resize(CURVE_BINS)
	var cnt := PackedFloat32Array()
	cnt.resize(CURVE_BINS)
	var spread := 0.0
	for k in ts.size():
		var b := clampi(int((ts[k] - t0) / (t1 - t0) * CURVE_BINS), 0, CURVE_BINS - 1)
		sum[b] += ss[k]
		cnt[b] += 1.0
		spread += ss[k] * ss[k]
	spread = sqrt(spread / ts.size())
	var mx := []  # [t, s, вес]
	for b in CURVE_BINS:
		if cnt[b] > 0.0:
			mx.append([((t0 + (b + 0.5) * (t1 - t0) / CURVE_BINS) - mid) / half, sum[b] / cnt[b], cnt[b]])
	var coef := _fit_parabola(mx)
	# изгиб не круче: стрела прогиба — не больше CURVE_SAG полудлины
	coef[2] = clampf(coef[2], -CURVE_SAG * half, CURVE_SAG * half)
	# кривая подробно, длина по дуге
	var poly := PackedVector2Array()
	for k in CURVE_SAMPLES + 1:
		var x := -NAME_SPAN + 2.0 * NAME_SPAN * k / CURVE_SAMPLES
		var sv: float = coef[0] + coef[1] * x + coef[2] * x * x
		poly.append(mean + u * (mid + x * half) + v * sv)
	# короткое название в длинных землях — не реже LETTER_GAP высоты буквы: строка короче, по середине
	var size0 := clampf(maxf(spread * 1.6, LETTER_MIN), LETTER_MIN, LETTER_MAX)
	var span := NAME_SPAN
	var arc := 0.0
	for k in CURVE_SAMPLES:
		arc += poly[k].distance_to(poly[k + 1])
	if arc / n > size0 * LETTER_GAP:
		span = NAME_SPAN * size0 * LETTER_GAP * n / arc
		poly.clear()
		for k in CURVE_SAMPLES + 1:
			var x := -span + 2.0 * span * k / CURVE_SAMPLES
			var sv: float = coef[0] + coef[1] * x + coef[2] * x * x
			poly.append(mean + u * (mid + x * half) + v * sv)
	var acc := PackedFloat32Array([0.0])
	for k in range(1, poly.size()):
		acc.append(acc[k - 1] + poly[k].distance_to(poly[k - 1]))
	var total: float = acc[acc.size() - 1]
	var step := total / n
	var points := PackedVector2Array()
	var angles := PackedFloat32Array()
	var j := 0
	for k in n:
		var target := step * (k + 0.5)
		while j < poly.size() - 2 and acc[j + 1] < target:
			j += 1
		var f := clampf((target - acc[j]) / maxf(acc[j + 1] - acc[j], 1e-6), 0.0, 1.0)
		points.append(poly[j].lerp(poly[j + 1], f))
		var tg := poly[j + 1] - poly[j]
		angles.append(atan2(tg.y, tg.x))
	var size := clampf(minf(step * LETTER_FILL, maxf(spread * 1.6, LETTER_MIN)), LETTER_MIN, LETTER_MAX)
	return {"points": points, "angles": angles, "size": size}


## Парабола s = a + b·x + c·x² по точкам [x, s, вес] (наименьшие квадраты); меньше трёх точек — прямая.
static func _fit_parabola(pts: Array) -> Array:
	if pts.size() < 3:
		var a := 0.0
		var wsum := 0.0
		for p in pts:
			a += p[1] * p[2]
			wsum += p[2]
		return [a / maxf(wsum, 1e-6), 0.0, 0.0]
	var m := [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
	var r := [0.0, 0.0, 0.0]
	for p in pts:
		var x: float = p[0]
		var pw := [1.0, x, x * x]
		for i in 3:
			for k in 3:
				m[i][k] += pw[i] * pw[k] * p[2]
			r[i] += pw[i] * p[1] * p[2]
	var det := _det3(m)
	if absf(det) < 1e-9:
		return [r[0] / maxf(m[0][0], 1e-6), 0.0, 0.0]
	var out := []
	for col in 3:
		var mm := [m[0].duplicate(), m[1].duplicate(), m[2].duplicate()]
		for i in 3:
			mm[i][col] = r[i]
		out.append(_det3(mm) / det)
	return out


static func _det3(m: Array) -> float:
	return (
		m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
		- m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
		+ m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0])
	)


## Название разреженными буквами: «П Е Ч И Л Ь Т Л А Н».
static func spaced(s: String) -> String:
	var out := ""
	for i in s.length():
		out += s[i] + (" " if i < s.length() - 1 else "")
	return out

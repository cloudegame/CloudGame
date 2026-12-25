extends Node3D
## Проба 3D (#181, режим --3d-probe): кусок настоящего мира в трёх масштабах с плавными переходами.
## Один параметр t ведёт камеру и всё остальное:
##   t = 0 — бумажная карта (сверху, рельеф сплющен, поверх — карта-пергамент);
##   0…1  — рельеф поднимается из карты, бумага тает, камера наклоняется (масштаб 1 → 2);
##   t = 1 — 3D-регион под углом (как Victoria 3 вблизи);
##   1…1.8 — камера опускается к поселению, его закрывают облака;
##   1.8…2 — за облаками — поселение вблизи (как Manor Lords), облака расходятся.
## Поселение вблизи — отдельная сцена в метрах: масштабы региона и поселения различаются в тысячи раз,
## поэтому переход через облака, а не непрерывный полёт.

const Region := preload("res://scripts/region.gd")
const Settlement := preload("res://scripts/settlement.gd")
const Lighting := preload("res://scripts/lighting.gd")
const Tex := preload("res://scripts/tex.gd")

const T_REGION := 1.0
const T_SWITCH := 1.8  # здесь облака закрывают всё и сцена меняется на поселение
const T_MAX := 2.0
const LABEL_HIDE_T := 1.45
const ZOOM_SPEED := 0.12  # шаг t на одно деление колёсика
const FOLLOW := 3.0  # скорость, с которой t догоняет цель (1/с)
const MAP_HEIGHT := 330.0  # высота камеры над бумажной картой
const REGION_OFFSET := Vector3(-10.0, 128.0, 136.0)  # камера региона относительно точки взгляда
const REGION_LOOK_TO_SETTLEMENT := 0.22  # точка взгляда региона: от середины куска к поселению
const DIVE_OFFSET := Vector3(0.0, 24.0, 28.0)  # камера над поселением-макетом перед облаками
const SETTLE_CAM := Vector3(-21.0, 15.0, 25.0)
const SETTLE_LOOK := Vector3(1.0, 0.0, -2.0)
const SETTLE_CAM_START := 2.4  # во сколько раз дальше камера в начале показа поселения
const FOV_MAP := 40.0
const FOV_REGION := 42.0
const FOV_SETTLE := 50.0
## Акварель биомов для бумажной карты (номера — WorldMap.BIOME_*).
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
const STATE_LABEL_PX := 0.11  # размер букв названия государства на карте (единиц на пиксель шрифта)

var region: Node3D
var settlement: Node3D
var camera := Camera3D.new()
var paper: MeshInstance3D
var paper_mat: ShaderMaterial
var paper_labels: Array[Label3D] = []
var veil: ColorRect
var veil_mat: ShaderMaterial
var light_region := Node3D.new()
var light_settle := Node3D.new()
var t := T_REGION
var target_t := T_REGION
var interactive := false
var stats := {}
var _center := Vector3(128, 0, 128)
var _settle3 := Vector3(128, 0, 128)


## start_t — начальный масштаб; need_all — построить обе сцены (для свободного просмотра), иначе только нужную.
func build(seed_value: int, world_path: String, start_t: float, need_all: bool) -> void:
	var t0 := Time.get_ticks_msec()
	t = clampf(start_t, 0.0, T_MAX)
	target_t = t
	if need_all or t < T_SWITCH:
		region = Region.new()
		add_child(region)
		region.build(seed_value, world_path)
		stats["region"] = region.stats
		var g = region.gen
		_center = Vector3(g.SIZE * 0.5, 0.0, g.SIZE * 0.5)
		var sp: Vector2 = g.settlement_pos
		_settle3 = Vector3(sp.x, g.height_at(sp.x, sp.y), sp.y)
		_build_paper()
		var day: Dictionary = Lighting.DAY.duplicate()
		day["fog_height_density"] = 0.0  # рельеф сплющивается в бумагу: дымка в долинах легла бы на карту
		Lighting.setup(light_region, day, 420.0)
	if need_all or t >= T_SWITCH:
		settlement = Settlement.new()
		add_child(settlement)
		settlement.build(seed_value)
		stats["settlement"] = settlement.stats
		Lighting.setup(light_settle, Lighting.EVENING, 90.0)
	_build_veil()
	camera.near = 0.2
	camera.far = 3000.0
	add_child(camera)
	camera.make_current()
	stats["build_ms"] = Time.get_ticks_msec() - t0
	_apply()


func _process(delta: float) -> void:
	if not interactive:
		return
	var nt := move_toward(t, target_t, maxf(absf(target_t - t) * FOLLOW, 0.05) * delta)
	if absf(nt - t) > 0.0001:
		t = nt
		_apply()


func _unhandled_input(event: InputEvent) -> void:
	if not interactive:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_t = clampf(target_t + ZOOM_SPEED, 0.0, T_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_t = clampf(target_t - ZOOM_SPEED, 0.0, T_MAX)
	elif event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_1:
				target_t = 0.0
			KEY_2:
				target_t = T_REGION
			KEY_3:
				target_t = T_MAX


## Всё по текущему t: какая сцена видна, свет, рельеф, бумага, облака, камера.
func _apply() -> void:
	var in_settlement := t >= T_SWITCH
	if region:
		region.visible = not in_settlement
	if settlement:
		settlement.visible = in_settlement
	_set_light(light_settle if in_settlement else light_region)
	if region and not in_settlement:
		var k := smoothstep(0.0, T_REGION, t)
		region.set_relief(smoothstep(0.12, 0.95, t))
		for l in region.label_nodes:
			l.visible = l.visible and t < LABEL_HIDE_T  # над самым поселением плашка закрыла бы его
		var a := 1.0 - smoothstep(0.12, 0.85, t)
		paper.visible = a > 0.001
		region.relief_root.visible = a < 0.999  # под сплошной бумагой рельеф не рисуем (кадр карты дешевле)
		paper_mat.set_shader_parameter("alpha", a)
		for l in paper_labels:
			l.modulate.a = a * float(l.get_meta("alpha"))
		var look1 := _center.lerp(_settle3, REGION_LOOK_TO_SETTLEMENT)
		var look: Vector3
		var pos: Vector3
		if t <= T_REGION:
			# сверху (чуть со смещением, иначе look_at не знает, где «верх») → под углом
			look = _center.lerp(look1, k)
			var top := _center + Vector3(0.0, MAP_HEIGHT, 0.5)
			pos = top.lerp(look1 + REGION_OFFSET, k)
			# дуга: камера не пролетает «сквозь» горы, а наклоняется над картой
			pos.y += sin(k * PI) * 30.0
			camera.fov = lerpf(FOV_MAP, FOV_REGION, k)
		else:
			var d := smoothstep(T_REGION, T_SWITCH, t)
			var dd := d * d * (3.0 - 2.0 * d)  # сильнее замедляется у земли
			look = look1.lerp(_settle3, d)
			pos = (look1 + REGION_OFFSET).lerp(_settle3 + DIVE_OFFSET, dd)
			camera.fov = FOV_REGION
		camera.position = pos
		camera.look_at(look, Vector3.UP)
	elif settlement:
		var s := smoothstep(T_SWITCH, T_MAX, t)
		var far := SETTLE_LOOK + (SETTLE_CAM - SETTLE_LOOK) * SETTLE_CAM_START
		camera.position = far.lerp(SETTLE_CAM, s)
		camera.fov = FOV_SETTLE
		camera.look_at(SETTLE_LOOK, Vector3.UP)
	# облака: сгущаются к T_SWITCH и расходятся над поселением
	var v := smoothstep(T_SWITCH - 0.25, T_SWITCH, t) if t < T_SWITCH else 1.0 - smoothstep(T_SWITCH, T_MAX - 0.02, t)
	veil.visible = v > 0.001
	veil_mat.set_shader_parameter("amount", v)


var _light_on: Node3D


func _set_light(holder: Node3D) -> void:
	if _light_on == holder:
		return
	if _light_on != null and _light_on.get_parent() == self:
		remove_child(_light_on)
	if holder.get_child_count() > 0:
		add_child(holder)
		_light_on = holder


## Бумажная карта — большой лист над рельефом; данные — те же, что у 3D (высоты, реки, лес) и клетки мира.
func _build_paper() -> void:
	var g = region.gen
	var n: int = g.SIZE + 1
	var himg := Image.create(n, n, false, Image.FORMAT_RF)
	var rimg := Image.create(n, n, false, Image.FORMAT_L8)
	for z in n:
		for x in n:
			var i: int = g.idx(x, z)
			himg.set_pixel(x, z, Color(g.heights[i], 0, 0))
			rimg.set_pixel(x, z, Color(1.0 - smoothstep(0.2, 1.1, g.river_dist[i]), 0, 0))
	var w: Dictionary = g.world
	var cells: int = int(w.get("size", 1))
	var cimg := Image.create(cells, cells, false, Image.FORMAT_RGB8)
	var oimg := Image.create(cells, cells, false, Image.FORMAT_L8)
	var state_col := Color(0.78, 0.33, 0.24)
	if not w.is_empty():
		for y in cells:
			for x in cells:
				var i := y * cells + x
				cimg.set_pixel(x, y, BIOME_PAPER[clampi(int(w.biome[i]), 0, BIOME_PAPER.size() - 1)])
				oimg.set_pixel(x, y, Color(float(w.owner[i]), 0, 0))
		if not w.state.is_empty():
			state_col = Color(w.state.color)
	else:
		cimg.fill(BIOME_PAPER[3])
		oimg.fill(Color(0, 0, 0))
	paper_mat = ShaderMaterial.new()
	paper_mat.shader = load("res://shaders/paper.gdshader")
	paper_mat.set_shader_parameter("height_tex", ImageTexture.create_from_image(himg))
	paper_mat.set_shader_parameter("river_tex", ImageTexture.create_from_image(rimg))
	paper_mat.set_shader_parameter("color_tex", ImageTexture.create_from_image(cimg))
	paper_mat.set_shader_parameter("owner_tex", ImageTexture.create_from_image(oimg))
	paper_mat.set_shader_parameter("mask_tex", ImageTexture.create_from_image(g.mask_image))
	paper_mat.set_shader_parameter("noise_tex", Tex.noise(g.seed_value + 77, 512, 0.02, 5))
	paper_mat.set_shader_parameter("terrain_size", float(g.SIZE))
	paper_mat.set_shader_parameter("state_color", Vector3(state_col.r, state_col.g, state_col.b))
	paper_mat.set_shader_parameter("settlement", g.settlement_pos)
	paper_mat.render_priority = 10
	paper = MeshInstance3D.new()
	paper.name = "Paper"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	paper.mesh = pm
	paper.position = _center + Vector3(0, 0.5, 0)
	paper.material_override = paper_mat
	paper.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(paper)
	if not w.is_empty():
		_build_paper_labels(w, state_col)


## Подписи на карте: название государства — крупно, разреженными буквами, вдоль его земель;
## залив — мелко курсивом по морю; поселение — у знака.
func _build_paper_labels(w: Dictionary, state_col: Color) -> void:
	var g = region.gen
	var cells: int = int(w.size)
	var cell := float(g.SIZE) / cells
	var land: Array[Vector2] = []
	var sea: Array[Vector2] = []
	for y in cells:
		for x in cells:
			var i := y * cells + x
			var p := Vector2(x + 0.5, y + 0.5) * cell
			var edge := minf(minf(p.x, g.SIZE - p.x), minf(p.y, g.SIZE - p.y))
			if edge < cell * 2.0:
				continue  # у края куска — рельеф уходит в море, подпись туда не ставим
			if int(w.owner[i]) == 1 and g.height_at(p.x, p.y) > 0.5:
				land.append(p)
			elif int(w.water[i]) & 1 and g.height_at(p.x, p.y) < -1.0:
				sea.append(p)
	if not w.state.is_empty() and land.size() > 4:
		var fit := _axis_fit(land)
		var ink := state_col.darkened(0.45)
		ink.a = 0.85
		var text := _spaced(str(w.state.name).to_upper())
		var lb := _flat_label(text, fit.center, fit.angle, 220, ink)
		# растягиваем вдоль земель: ширина подписи ≈ 70 % протяжённости
		var want: float = fit.length * 0.7
		var have: float = lb.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, lb.font_size).x * lb.pixel_size
		lb.pixel_size *= clampf(want / maxf(have, 1.0), 0.5, 1.6)
	if sea.size() > 4 and str(w.get("sea_name", "")) != "":
		var fit := _axis_fit(sea)
		_flat_label(_spaced(str(w.sea_name)), fit.center, fit.angle, 90, Color(0.27, 0.40, 0.50, 0.8))
	var sp: Vector2 = g.settlement_pos
	_flat_label(str(w.settlement.name), sp + Vector2(0, 7.5), 0.0, 110, Color(0.18, 0.14, 0.10, 0.9))


func _spaced(s: String) -> String:
	var out := ""
	for i in s.length():
		out += s[i] + (" " if i < s.length() - 1 else "")
	return out


func _flat_label(text: String, at: Vector2, angle: float, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://fonts/Lora-Italic-Variable.ttf")
	l.font_size = size
	l.pixel_size = STATE_LABEL_PX * 0.5
	l.outline_size = 0
	l.modulate = color
	l.set_meta("alpha", color.a)
	l.no_depth_test = true
	l.render_priority = 12
	l.shaded = false
	l.double_sided = true
	l.fixed_size = false
	l.position = Vector3(at.x, 1.0, at.y)
	l.rotation = Vector3(-PI * 0.5, -angle, 0.0)
	add_child(l)
	paper_labels.append(l)
	return l


## Середина, направление (рад) и протяжённость облака точек (главная ось), подпись — без переворота.
func _axis_fit(pts: Array[Vector2]) -> Dictionary:
	var c := Vector2.ZERO
	for p in pts:
		c += p
	c /= pts.size()
	var sxx := 0.0
	var szz := 0.0
	var sxz := 0.0
	for p in pts:
		var d := p - c
		sxx += d.x * d.x
		szz += d.y * d.y
		sxz += d.x * d.y
	var ang := 0.5 * atan2(2.0 * sxz, sxx - szz)
	# не круче 35° — подпись должна читаться
	ang = clampf(wrapf(ang, -PI * 0.5, PI * 0.5), -0.6, 0.6)
	var dir := Vector2(cos(ang), sin(ang))
	var lo := INF
	var hi := -INF
	for p in pts:
		var s := (p - c).dot(dir)
		lo = minf(lo, s)
		hi = maxf(hi, s)
	return {"center": c, "angle": ang, "length": hi - lo}


## Облака перехода: экранный слой с шумом, «amount» 0…1 — от чистого неба до сплошной пелены.
func _build_veil() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	veil = ColorRect.new()
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil_mat = ShaderMaterial.new()
	veil_mat.shader = load("res://shaders/veil.gdshader")
	veil_mat.set_shader_parameter("noise_tex", Tex.noise(91, 256, 0.02, 5))
	veil.material = veil_mat
	layer.add_child(veil)

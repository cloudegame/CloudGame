extends Node3D
## Витрина модульных построек (#236).
##   --view=kit            шесть поселений разных народов и природы рядом (общий вид сверху)
##   --view=kit_1 … kit_6  каждое поселение вблизи
##   --view=kit_natures | kit_wealth | kit_ages | kit_cultures | kit_trades — каталог деталей по осям
## Дома собирает scripts/kit.gd по рецептам; правила выбора деталей — Kit.recipe().

const Kit := preload("res://scripts/kit.gd")
const Tex := preload("res://scripts/tex.gd")
const Photo := preload("res://scripts/photo.gd")
const Trees := preload("res://scripts/trees.gd")

const PLOT_R := 34.0  # радиус участка поселения
const PLOT_STEP := 82.0  # шаг сетки участков
const RING_R := 15.0  # радиус кольца домов вокруг площади
const WORK_R := 25.0  # мастерские и святилище — на краю

## Поселения витрины: название, природа, культура (номер или [a, b, доля] — смешение), занятия, планировка,
## состав по богатству (0…3) и возрасту, сдвиг участка в сетке.
const VILLAGES := [
	{
		"name": "Таёжные охотники",
		"nature": "taiga",
		"culture": 3,
		"trades": ["hunter", "hunter", "priest"],
		"houses": [[3, "lived"], [2, "new"], [1, "lived"], [1, "old"], [1, "lived"], [0, "old"], [0, "abandoned"]],
	},
	{
		"name": "Степные скотоводы",
		"nature": "steppe",
		"culture": 8,
		"trades": ["herder", "herder", "smith", "priest"],
		"houses": [[3, "new"], [2, "lived"], [1, "lived"], [1, "new"], [1, "old"], [0, "lived"], [0, "old"], [1, "burnt"]],
	},
	{
		"name": "Земледельцы лесной полосы (смешение двух культур)",
		"nature": "forest",
		"culture": [5, 3, 0.4],
		"trades": ["farmer", "farmer", "potter", "priest"],
		"houses": [[3, "lived"], [2, "lived"], [2, "new"], [1, "old"], [1, "lived"], [1, "new"], [0, "old"], [1, "burnt"]],
	},
	{
		"name": "Горные кузнецы",
		"nature": "mountains",
		"culture": 11,
		"trades": ["smith", "smith", "herder", "priest"],
		"houses": [[3, "old"], [2, "lived"], [1, "lived"], [1, "old"], [1, "new"], [0, "abandoned"], [0, "lived"]],
	},
	{
		"name": "Рыбаки на сваях",
		"nature": "jungle",
		"culture": 14,
		"trades": ["fisher", "fisher", "potter", "priest"],
		"houses": [[3, "lived"], [2, "new"], [1, "lived"], [1, "old"], [1, "lived"], [0, "lived"], [0, "abandoned"]],
	},
	{
		"name": "Оазис в пустыне",
		"nature": "desert",
		"culture": 6,
		"trades": ["potter", "farmer", "smith", "priest"],
		"houses": [[3, "lived"], [2, "lived"], [2, "old"], [1, "new"], [1, "lived"], [1, "old"], [0, "burnt"]],
	},
]

## Земля участка по природе: основной слой, его тон, пятна второго слоя.
const GROUNDS := {
	"taiga": [1, Color(0.075, 0.095, 0.04), 2, Color(0.10, 0.085, 0.05)],
	"steppe": [1, Color(0.21, 0.19, 0.09), 0, Color(0.19, 0.17, 0.09)],
	"forest": [1, Color(0.10, 0.125, 0.05), 4, Color(0.20, 0.16, 0.11)],
	"jungle": [5, Color(0.13, 0.12, 0.07), 2, Color(0.08, 0.10, 0.04)],
	"mountains": [1, Color(0.09, 0.10, 0.05), 7, Color(0.16, 0.155, 0.145)],
	"desert": [9, Color(0.40, 0.31, 0.20), 4, Color(0.33, 0.25, 0.17)],
	"coast": [9, Color(0.40, 0.36, 0.26), 1, Color(0.14, 0.16, 0.07)],
}

var stats := {}
var night := false
var kit: Kit
var noise_tex: Texture2D
var cameras := {}
var _rng := RandomNumberGenerator.new()
var _smoke_tex: ImageTexture


func build(view: String, seed_value: int) -> void:
	var t0 := Time.get_ticks_msec()
	_rng.seed = seed_value * 31 + 5
	noise_tex = Tex.noise(seed_value, 512, 0.012, 5)
	kit = Kit.new(seed_value, noise_tex, Tex.noise_normal(seed_value + 5, 512, 0.03, 4, 5.0))
	kit.night = night
	_far_ground()
	if view == "kit" or view.begins_with("kit_") and view.substr(4).is_valid_int():
		_build_villages(seed_value)
	else:
		_build_catalog(seed_value)
	stats["build_ms"] = Time.get_ticks_msec() - t0


func _plot_center(i: int) -> Vector3:
	return Vector3((i % 3 - 1) * PLOT_STEP, 0, (i / 3) * PLOT_STEP - PLOT_STEP * 0.5)


func _culture(spec: Variant) -> Dictionary:
	if spec is Array:
		return Kit.mix(Kit.culture(spec[0]), Kit.culture(spec[1]), spec[2], 1)
	return Kit.culture(int(spec))


# --- шесть поселений ------------------------------------------------------


func _build_villages(seed_value: int) -> void:
	cameras["kit"] = [Vector3(0, 125, 150), Vector3(0, 0, 4), 46.0]
	var centers := []
	var natures := []
	for i in VILLAGES.size():
		centers.append(_plot_center(i))
		natures.append(VILLAGES[i]["nature"])
	_ground(centers, natures, Vector3(0, 0, 0), Vector2(PLOT_STEP * 3.0 + 120.0, PLOT_STEP * 2.0 + 120.0))
	var houses := 0
	for i in VILLAGES.size():
		var v: Dictionary = VILLAGES[i]
		var c := _plot_center(i)
		var cult := _culture(v["culture"])
		var nature: String = v["nature"]
		var spots := _layout(cult["layout"] if nature != "jungle" else "street", v["houses"].size())
		_hearth(c, nature)
		var village := Node3D.new()
		village.name = "village_%d" % i
		add_child(village)
		for k in v["houses"].size():
			var h: Array = v["houses"][k]
			var rec := Kit.recipe(nature, cult, h[0], h[1], seed_value * 1000 + i * 50 + k)
			var p: Vector2 = spots[k]
			if h[0] == 3:
				p = Vector2(0, -RING_R * 0.85)
				if nature == "jungle":
					p = Vector2(0, -11)
			var pos := c + Vector3(p.x, 0, p.y)
			var to_center := -p.normalized() if p.length() > 0.1 else Vector2(0, 1)
			if nature == "jungle":
				to_center = Vector2(0, -signf(p.y))
			var yaw := atan2(-to_center.y, to_center.x) + _rng.randf_range(-0.2, 0.2)
			var node := kit.build(village, rec, pos, yaw)
			_smoke_from(node)
			houses += 1
		# мастерские — на краю с подветренной стороны (+x), святилище — за поселением (−z)
		var trades: Array = v["trades"]
		var n_work := 0
		for t in trades:
			var pos: Vector3
			if t == "priest":
				pos = c + Vector3(-WORK_R * 0.75, 0, -WORK_R * 0.75)
			elif t == "fisher":
				pos = c + Vector3(-14.0 + n_work * 16.0, 0, 17.0)
				n_work += 1
			else:
				var a := -0.9 + n_work * 0.75
				pos = c + Vector3(cos(a), 0, sin(a)) * WORK_R
				n_work += 1
			var w := kit.workshop(village, t, cult, nature, "lived", pos, _rng.randf_range(-0.5, 0.5), seed_value * 77 + i * 9 + n_work)
			_smoke_from(w)
		stats["parts_%d" % (i + 1)] = Kit.merge(village)
		if nature == "jungle":
			_water(c + Vector3(-4, 0.04, 27), Vector2(74, 19))
		_nature_trees(c, nature, i)
		cameras["kit_%d" % (i + 1)] = [c + Vector3(-30, 22, 36), c + Vector3(2, 0, 0), 48.0]
	stats["houses"] = houses


## Места домов по планировке культуры: кольцо вокруг площади, кучка, улица в два ряда.
func _layout(kind: String, n: int) -> Array:
	var out := []
	match kind:
		"ring":
			for k in n:
				var a := PI * 0.5 + TAU * (k + 0.5) / n
				out.append(Vector2(cos(a), sin(a)) * RING_R * _rng.randf_range(0.95, 1.1))
		"street":
			for k in n:
				var side := 1.0 if k % 2 == 0 else -1.0
				out.append(Vector2(-18.0 + (k / 2) * 11.0 + _rng.randf_range(-1.0, 1.0), side * 9.0))
		_:
			var tries := 0
			while out.size() < n and tries < 400:
				tries += 1
				var a := _rng.randf() * TAU
				var p := Vector2(cos(a), sin(a)) * _rng.randf_range(9.0, 20.0)
				if p.y < -8.0 and absf(p.x) < 10.0:
					continue  # место дома вождя
				var ok := true
				for q in out:
					if p.distance_to(q) < 10.5:
						ok = false
				if ok:
					out.append(p)
			while out.size() < n:
				out.append(Vector2(_rng.randf_range(-20, 20), _rng.randf_range(10, 20)))
	return out


## Земля под участками: одна плоскость, природа каждого участка — по ближайшему центру (kit_ground.gdshader).
func _ground(centers: Array, natures: Array, center: Vector3, size: Vector2) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = size
	mi.mesh = pm
	mi.position = center + Vector3(0, -0.02, 0)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/kit_ground.gdshader")
	m.set_shader_parameter("noise_tex", noise_tex)
	var cs := PackedVector3Array()
	var la := PackedInt32Array()
	var ta := PackedVector3Array()
	var lb := PackedInt32Array()
	var tb := PackedVector3Array()
	for i in centers.size():
		var g: Array = GROUNDS[natures[i]]
		cs.append(centers[i])
		la.append(g[0])
		ta.append(Vector3(g[1].r, g[1].g, g[1].b))
		lb.append(g[2])
		tb.append(Vector3(g[3].r, g[3].g, g[3].b))
	m.set_shader_parameter("count", centers.size())
	m.set_shader_parameter("centers", cs)
	m.set_shader_parameter("layer_a", la)
	m.set_shader_parameter("tone_a", ta)
	m.set_shader_parameter("layer_b", lb)
	m.set_shader_parameter("tone_b", tb)
	Photo.apply(m)
	mi.material_override = m
	add_child(mi)


func _far_ground() -> void:
	var far := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	far.mesh = pm
	far.position = Vector3(0, -0.3, 0)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.11, 0.13, 0.065)
	fm.roughness = 1.0
	far.material_override = fm
	add_child(far)


## Заводь: вытянутое озерцо с изрезанными шумом берегами (c — середина, size — длина и ширина).
func _water(c: Vector3, size: Vector2) -> void:
	var fn := FastNoiseLite.new()
	fn.seed = 41
	fn.frequency = 0.09
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	var edge := func(x: float, side: float) -> float:
		var t := clampf(2.0 * x / size.x, -1.0, 1.0)
		return side * (size.y * 0.5 * sqrt(1.0 - t * t) + fn.get_noise_2d(x, side * 50.0) * 2.5 * sqrt(1.0 - t * t))
	for i in n:
		var x0 := -size.x * 0.5 + size.x * i / n
		var x1 := -size.x * 0.5 + size.x * (i + 1) / n
		var a0 := Vector3(x0, 0, edge.call(x0, -1.0))
		var a1 := Vector3(x1, 0, edge.call(x1, -1.0))
		var b0 := Vector3(x0, 0, edge.call(x0, 1.0))
		var b1 := Vector3(x1, 0, edge.call(x1, 1.0))
		for v in [a0, b1, b0, a0, a1, b1]:
			st.set_normal(Vector3.UP)
			st.add_vertex(c + v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.15, 0.11)
	m.roughness = 0.3
	m.metallic_specular = 0.45
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Очаг на площади: кольцо камней, поленья, огонь (свет).
func _hearth(c: Vector3, nature: String) -> void:
	var st := Kit._st()
	for k in 9:
		var a := TAU * k / 9.0
		var p := c + Vector3(cos(a), 0, sin(a)) * 0.8
		var s := _rng.randf_range(0.15, 0.24)
		kit.cyl(st, p - Vector3(0, 0.05, 0), p + Vector3(0, s, 0), s, s * 0.6, 6)
	Kit._add(st, kit.mat(5, Color(1, 1, 1), 0.5), self)
	var sl := Kit._st()
	for k in 4:
		var a := TAU * k / 4.0 + 0.3
		var d := Vector3(cos(a), 0, sin(a))
		kit.cyl(sl, c + d * 0.6 + Vector3(0, 0.05, 0), c + Vector3(0, 0.55, 0) - d * 0.05, 0.07, 0.05, 6)
	Kit._add(sl, kit.mat(19), self)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.28)
	light.light_energy = 2.0 if not night else 4.0
	light.omni_range = 8.0
	light.position = c + Vector3(0, 0.9, 0)
	add_child(light)
	var shader: Shader = load("res://shaders/flame.gdshader")
	for i in 2:
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.9, 1.1)
		f.mesh = q
		var m := ShaderMaterial.new()
		m.shader = shader
		m.set_shader_parameter("noise_tex", noise_tex)
		m.set_shader_parameter("seed", i * 0.37)
		f.material_override = m
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = c + Vector3(0, 0.55, 0)
		f.rotation.y = i * 1.2
		add_child(f)
	_smoke(c + Vector3(0, 0.8, 0), 0.8)


## Деревья и кусты вокруг участка по природе (тайга — ели, джунгли — густые кроны, пустыня — пусто).
func _nature_trees(c: Vector3, nature: String, idx: int) -> void:
	var counts := {"taiga": [70, 10, 6], "forest": [12, 50, 20], "jungle": [0, 60, 40], "mountains": [26, 4, 8], "steppe": [0, 3, 12], "desert": [0, 0, 6], "coast": [4, 10, 10]}
	var n: Array = counts.get(nature, [10, 10, 10])
	var lists := [[], [], []]
	var tints := [PackedColorArray(), PackedColorArray(), PackedColorArray()]
	for kind in 3:
		var tries := 0
		while lists[kind].size() < n[kind] and tries < 500:
			tries += 1
			var a := _rng.randf() * TAU
			# поляна со стороны камеры (юго-запад) — деревья не заслоняют дома
			if absf(angle_difference(a, 2.3)) < 0.9:
				continue
			var r := _rng.randf_range(PLOT_R * 0.85, PLOT_STEP * 0.5)
			if nature == "jungle" and sin(a) > 0.3:
				continue  # там вода
			var p := c + Vector3(cos(a) * r, -0.1, sin(a) * r)
			var h := _rng.randf_range(8.0, 14.0) if kind < 2 else _rng.randf_range(1.4, 2.6)
			if nature == "jungle" and kind == 1:
				h *= 1.3
			var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(h, h, h) * Vector3(_rng.randf_range(0.85, 1.15), 1.0, _rng.randf_range(0.85, 1.15)))
			lists[kind].append(Transform3D(basis, p))
			var tint := Color(0.46 + _rng.randf_range(-0.06, 0.06), 0.44 + _rng.randf_range(-0.05, 0.05), 0.46)
			if nature in ["steppe", "desert"] and kind == 2:
				tint = Color(0.62, 0.55, 0.4)
			if nature == "jungle":
				tint = Color(0.36, 0.46, 0.36)
			tints[kind].append(tint)
	var names := ["conifer", "broadleaf", "bush"]
	for kind in 3:
		if lists[kind].is_empty():
			continue
		var trs: Array[Transform3D] = []
		trs.assign(lists[kind])
		Trees.plant(self, names[kind], trs, tints[kind], 24.0, 90.0, 0.01, 11 + kind + idx * 3)


# --- каталог деталей ----------------------------------------------------------


func _build_catalog(seed_value: int) -> void:
	_ground([Vector3(0, 0, -90)], ["forest"], Vector3(0, 0, -90), Vector2(700, 700))
	var base_cult := Kit.culture(5)
	# 1. природа: один и тот же народ и достаток в семи природах
	var natures := ["taiga", "steppe", "forest", "jungle", "mountains", "desert", "coast"]
	for i in natures.size():
		var rec := Kit.recipe(natures[i], base_cult, 1, "lived", seed_value * 100 + i)
		if natures[i] in ["taiga", "mountains", "desert", "jungle"]:
			rec["plan"] = "rect"
		rec["addons"] = []
		var x := -42.0 + i * 14.0
		_smoke_from(kit.build(self, rec, Vector3(x, 0, 0), -1.05))
	cameras["kit_natures"] = [Vector3(0, 12, 34), Vector3(0, 1.5, 0), 64.0]
	# 2. богатство: лачуга → обычный → богатый → дом вождя (лесная полоса)
	for w in 4:
		var rec := Kit.recipe("forest", base_cult, w, "lived", seed_value * 100 + 20 + w)
		rec["plan"] = "rect" if w >= 1 else "round"
		var x: float = [-34.0, -18.0, 0.0, 26.0][w]
		_smoke_from(kit.build(self, rec, Vector3(x, 0, -40), -1.05))
	cameras["kit_wealth"] = [Vector3(2, 13, -4), Vector3(2, 1.5, -40), 58.0]
	# 3. время: новое, обжитое, старое, заброшенное, сгоревшее (сруб в тайге)
	for a in Kit.AGES.size():
		var rec := Kit.recipe("taiga", Kit.culture(3), 1, Kit.AGES[a], seed_value * 100 + 40)
		rec["plan"] = "rect"
		rec["addons"] = ["woodpile"]
		_smoke_from(kit.build(self, rec, Vector3(-32.0 + a * 16.0, 0, -80), -1.05))
	cameras["kit_ages"] = [Vector3(0, 13, -44), Vector3(0, 1.5, -80), 58.0]
	# 4. культура: четыре народа и их смесь в одной природе, один достаток
	var cults := [Kit.culture(3), Kit.culture(5), Kit.culture(11), Kit.culture(14), Kit.mix(Kit.culture(3), Kit.culture(14), 0.5, 2)]
	for k in cults.size():
		var rec := Kit.recipe("coast", cults[k], 2, "lived", seed_value * 100 + 60 + k)
		rec["plan"] = "rect"
		rec["addons"] = ["porch"] if cults[k]["porch"] else []
		_smoke_from(kit.build(self, rec, Vector3(-36.0 + k * 18.0, 0, -120), -1.05))
	cameras["kit_cultures"] = [Vector3(0, 13, -84), Vector3(0, 1.5, -120), 58.0]
	# 5. занятия: мастерские и святилища разных вер
	var trades := ["hunter", "potter", "smith", "farmer", "herder", "fisher"]
	for k in trades.size():
		_smoke_from(kit.workshop(self, trades[k], base_cult, "forest", "lived", Vector3(-36.0 + k * 14.4, 0, -160), 0.3, seed_value * 7 + k))
	for k in Kit.FAITHS.size():
		var cult := Kit.culture(3 + k * 4)
		cult["faith"] = Kit.FAITHS[k]
		_smoke_from(kit.workshop(self, "priest", cult, "forest", "lived", Vector3(-21.0 + k * 14.0, 0, -190), 0.3, seed_value * 7 + 10 + k))
	cameras["kit_trades"] = [Vector3(0, 11, -134), Vector3(0, 0.5, -160), 66.0]
	cameras["kit_shrines"] = [Vector3(0, 9, -170), Vector3(0, 1.2, -190), 64.0]
	stats["parts"] = Kit.merge(self)


# --- дым ------------------------------------------------------------------


func _smoke_from(node: Node3D) -> void:
	if not node.has_meta("smoke"):
		return
	for p in node.get_meta("smoke"):
		_smoke(node.global_transform * (p as Vector3), 0.4)


func _smoke(pos: Vector3, amount: float) -> void:
	if _smoke_tex == null:
		var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var q := Vector2(x + 0.5, y + 0.5) / 64.0 * 2.0 - Vector2.ONE
				var a := clampf(1.0 - q.length(), 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a * a * 0.8))
		img.generate_mipmaps()
		_smoke_tex = ImageTexture.create_from_image(img)
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = int(30 * amount) + 6
	p.lifetime = 8.0
	p.preprocess = 8.0
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 8.0
	p.gravity = Vector3(0.35, 0.28, 0.12)
	p.initial_velocity_min = 0.4
	p.initial_velocity_max = 0.8
	p.scale_amount_min = 0.6 * amount + 0.2
	p.scale_amount_max = 1.0 * amount + 0.3
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 2.6))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.55, 0.52, 0.5, 0.0))
	grad.add_point(0.08, Color(0.5, 0.48, 0.46, 0.45))
	grad.set_color(grad.get_point_count() - 1, Color(0.7, 0.68, 0.66, 0.0))
	p.color_ramp = grad
	if "use_fixed_seed" in p:
		p.set("use_fixed_seed", true)
		p.set("seed", 1234)
	var q := QuadMesh.new()
	q.size = Vector2(1.6, 1.6)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _smoke_tex
	m.roughness = 1.0
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)

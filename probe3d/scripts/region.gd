extends Node3D
## Средний масштаб (ориентир — Victoria 3 вблизи): кусок рельефа с горами и снегом, море с пеной,
## река, лес из тысяч маленьких деревьев (MultiMesh), лоскуты полей, поселение-макет с подписью, облака.

const TerrainGen := preload("res://scripts/terrain_gen.gd")
const Meshes := preload("res://scripts/meshes.gd")
const Tex := preload("res://scripts/tex.gd")
const Photo := preload("res://scripts/photo.gd")
const Trees := preload("res://scripts/trees.gd")

const TREE_SPACING := 0.8  # шаг сетки посадки деревьев
const TREE_HEIGHT_MIN := 1.2
const TREE_HEIGHT_MAX := 1.9
const LONE_TREE_CHANCE := 0.025  # одиночные деревья на лугах
const CONIFER_LINE := 9.0  # выше — в основном ели
const FOREST_CHUNK := 32.0  # сторона квадрата леса (для LOD)
const TREE_LOD_DIST := 190.0  # ближе — подробные деревья, дальше — упрощённые
const HOUSES := 30
const CLOUDS := 7

const PLATE_LIFT := 11.0  # подпись поселения над землёй
const CLOUD_MIN_GROUND := 14.0  # в куске мира облака — над горами (не ниже этой высоты рельефа)

var gen: TerrainGen
## Всё, что стоит на рельефе (сам рельеф, реки, лес, домики): при переходе к бумажной карте его
## сплющивает масштаб по высоте (set_relief), море и подписи — отдельно.
var relief_root := Node3D.new()
var relief := 1.0
var terrain_mat: ShaderMaterial
var sea_bed: MeshInstance3D
var cloud_mats: Array[ShaderMaterial] = []
var label_nodes: Array[Node3D] = []  # плашка, подпись и флажок поселения (поднимаются вместе с рельефом)
var label_ground := 0.0
var noise_tex: Texture2D
var noise_normal: Texture2D
var stats := {}


## world_path — кусок настоящего мира (JSON из tests/export_region_3d.gd); пусто — придуманный рельеф.
func build(seed_value: int, world_path := "") -> void:
	var t0 := Time.get_ticks_msec()
	relief_root.name = "Relief"
	add_child(relief_root)
	gen = TerrainGen.new(seed_value)
	if world_path != "":
		gen.load_world(world_path)
	gen.generate()
	stats["gen_ms"] = Time.get_ticks_msec() - t0
	stats["erosion_ms"] = gen.erosion_ms
	_make_noise()
	_build_terrain()
	_build_sea()
	_build_river()
	var t1 := Time.get_ticks_msec()
	_build_forest()
	stats["forest_ms"] = Time.get_ticks_msec() - t1
	_build_settlement()
	_build_clouds()
	stats["build_ms"] = Time.get_ticks_msec() - t0


func _make_noise() -> void:
	noise_tex = Tex.noise(gen.seed_value, 512, 0.012, 5)
	noise_normal = Tex.noise_normal(gen.seed_value + 7, 512, 0.02, 4, 6.0)


func _build_terrain() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = Meshes.terrain_mesh(gen)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/terrain.gdshader")
	mat.set_shader_parameter("mask_tex", ImageTexture.create_from_image(gen.mask_image))
	mat.set_shader_parameter("field_tex", ImageTexture.create_from_image(gen.field_image))
	mat.set_shader_parameter("erosion_tex", ImageTexture.create_from_image(gen.erosion_image))
	mat.set_shader_parameter("noise_tex", noise_tex)
	mat.set_shader_parameter("terrain_size", float(gen.SIZE))
	Photo.apply(mat)
	stats["photo_ms"] = Photo.load_ms
	mi.material_override = mat
	terrain_mat = mat
	relief_root.add_child(mi)


func _water_noise() -> Array:
	return [Tex.noise_normal(gen.seed_value + 101, 256, 0.03, 3, 3.0), noise_tex]


func _build_sea() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(1400, 1400)
	mi.mesh = pm
	mi.position = Vector3(gen.SIZE * 0.5, 0.0, gen.SIZE * 0.5)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/sea.gdshader")
	var wn := _water_noise()
	mat.set_shader_parameter("wave_normal", wn[0])
	mat.set_shader_parameter("foam_noise", wn[1])
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# дно за краем куска мира — на глубине края, чтобы цвет моря не менялся у границы сетки
	var bed := MeshInstance3D.new()
	sea_bed = bed
	var bm := PlaneMesh.new()
	bm.size = Vector2(1400, 1400)
	bed.mesh = bm
	bed.position = Vector3(gen.SIZE * 0.5, -gen.SEA_DEPTH - 0.6, gen.SIZE * 0.5)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.30, 0.33, 0.28)
	bed.material_override = bmat
	add_child(bed)


func _build_river() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/river.gdshader")
	var wn := _water_noise()
	mat.set_shader_parameter("wave_normal", wn[0])
	mat.set_shader_parameter("foam_noise", wn[1])
	for r in gen.rivers:
		var mi := MeshInstance3D.new()
		mi.name = "River"
		mi.mesh = Meshes.river_mesh(r.points, r.widths)
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relief_root.add_child(mi)


func _foliage_material(model_h: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/foliage.gdshader")
	mat.set_shader_parameter("model_height", model_h)
	return mat


func _build_forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * 7919 + 3
	var conifers: Array[Transform3D] = []
	var conifer_tint := PackedColorArray()
	var broad: Array[Transform3D] = []
	var broad_tint := PackedColorArray()
	var img: Image = gen.mask_image
	var res: int = gen.MASK_RES
	var scale := float(res) / gen.SIZE
	var z := 0.5
	while z < gen.SIZE:
		var x := 0.5
		while x < gen.SIZE:
			var px := x + rng.randf_range(-0.45, 0.45) * TREE_SPACING
			var pz := z + rng.randf_range(-0.45, 0.45) * TREE_SPACING
			x += TREE_SPACING
			if px < 0 or pz < 0 or px >= gen.SIZE or pz >= gen.SIZE:
				continue
			var m := img.get_pixel(int(px * scale), int(pz * scale))
			var chance := m.r
			if m.a < 0.1 and m.b < 0.1:
				var h0: float = gen.height_at(px, pz)
				if h0 > 1.2 and h0 < 26.0 and gen.normal_at(px, pz).y > 0.8:
					chance = maxf(chance, LONE_TREE_CHANCE + m.g * 0.05)
			if rng.randf() > chance:
				continue
			var h: float = gen.height_at(px, pz)
			var height := rng.randf_range(TREE_HEIGHT_MIN, TREE_HEIGHT_MAX)
			var is_conifer := h + rng.randf_range(-6.0, 6.0) > CONIFER_LINE or rng.randf() < 0.18
			if is_conifer:
				height *= 1.1
			if h > 22.0:
				height *= lerpf(1.0, 0.6, clampf((h - 22.0) / 10.0, 0.0, 1.0))  # к границе леса ниже
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(height, height, height) * Vector3(rng.randf_range(0.9, 1.15), 1.0, rng.randf_range(0.9, 1.15)))
			var tr := Transform3D(basis, Vector3(px, h - 0.05, pz))
			var tint := Color(0.5 + rng.randf_range(-0.07, 0.07), 0.5 + rng.randf_range(-0.06, 0.06), 0.5 + rng.randf_range(-0.05, 0.04))
			if is_conifer:
				conifers.append(tr)
				conifer_tint.append(tint)
			else:
				# изредка — желтоватые и рыжеватые кроны (берёза, клён)
				if rng.randf() < 0.08:
					tint = Color(0.62, 0.56, 0.36)
				broad.append(tr)
				broad_tint.append(tint)
		z += TREE_SPACING
	var chunks := Trees.plant(relief_root, "conifer", conifers, conifer_tint, FOREST_CHUNK, TREE_LOD_DIST, 0.03, 1)
	chunks += Trees.plant(relief_root, "broadleaf", broad, broad_tint, FOREST_CHUNK, TREE_LOD_DIST, 0.03, 2)
	stats["trees"] = conifers.size() + broad.size()
	stats["tree_chunks"] = chunks


func _add_multimesh(node_name: String, mesh: Mesh, trs: Array[Transform3D], tints: PackedColorArray, model_h: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = trs.size()
	for i in trs.size():
		mm.set_instance_transform(i, trs[i])
		mm.set_instance_custom_data(i, tints[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _foliage_material(model_h)
	relief_root.add_child(mmi)


## Поселение-макет: домики вокруг площади у реки и подпись на плашке цвета государства.
func _build_settlement() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * 31 + 5
	var c: Vector2 = gen.settlement_pos
	var houses: Array[Transform3D] = []
	var tints := PackedColorArray()
	var tries := 0
	while houses.size() < HOUSES and tries < 400:
		tries += 1
		var a := rng.randf() * TAU
		var r := rng.randf_range(2.5, 9.0)
		var p := c + Vector2(cos(a), sin(a)) * r
		if gen.height_at(p.x, p.y) < 0.7 or gen._river_dist_at(p.x, p.y) < 1.6:
			continue
		var ok := true
		for t in houses:
			if Vector2(t.origin.x, t.origin.z).distance_to(p) < 2.1:
				ok = false
				break
		if not ok:
			continue
		var s := rng.randf_range(1.2, 1.6)
		var yaw := a + PI * 0.5 + rng.randf_range(-0.3, 0.3)
		var basis := Basis(Vector3.UP, yaw).scaled(Vector3(s, s, s))
		houses.append(Transform3D(basis, Vector3(p.x, gen.height_at(p.x, p.y) - 0.05, p.y)))
		tints.append(Color(0.5, 0.5, 0.5))
	var mesh := Meshes.mini_house_mesh(Color(0.66, 0.55, 0.34), Color(0.78, 0.72, 0.60))
	_add_multimesh("Houses", mesh, houses, tints, 1.0)
	# подпись на плашке
	label_ground = gen.height_at(c.x, c.y)
	var top := label_ground + PLATE_LIFT
	var plate_color := Color(0.55, 0.16, 0.12, 0.88)
	var title := "Изборье"
	if not gen.world.is_empty():
		title = gen.world.settlement.name
		if not gen.world.state.is_empty():
			plate_color = Color(gen.world.state.color).darkened(0.25)
			plate_color.a = 0.88
	var plate := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(maxf(15.0, title.length() * 1.35 + 5.0), 3.6)
	plate.mesh = qm
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pmat.albedo_color = plate_color
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.disable_fog = true
	pmat.no_depth_test = true
	pmat.render_priority = 1
	plate.material_override = pmat
	plate.position = Vector3(c.x, top, c.y)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plate)
	var label := Label3D.new()
	label.text = title
	label.font = load("res://fonts/Lora-Italic-Variable.ttf")
	label.font_size = 96
	label.pixel_size = 0.03
	label.outline_size = 0
	label.modulate = Color(0.98, 0.93, 0.82)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.render_priority = 2
	label.fixed_size = false
	label.position = Vector3(c.x + 0.6, top, c.y)
	add_child(label)
	# флажок на плашке
	var flag := MeshInstance3D.new()
	var fq := QuadMesh.new()
	fq.size = Vector2(2.2, 2.2)
	flag.mesh = fq
	var fmat := pmat.duplicate()
	fmat.albedo_color = Color(0.92, 0.78, 0.30, 1.0)
	fmat.render_priority = 2
	flag.material_override = fmat
	flag.position = Vector3(c.x - qm.size.x * 0.5 + 1.5, top, c.y)
	add_child(flag)
	label_nodes = [plate, label, flag]


func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = gen.seed_value * 13 + 1
	var shader: Shader = load("res://shaders/cloud.gdshader")
	for i in CLOUDS:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1, 1)
		mi.mesh = qm
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("noise_tex", noise_tex)
		mat.set_shader_parameter("seed", rng.randf() * 10.0)
		mat.set_shader_parameter("opacity", rng.randf_range(0.6, 0.85))
		mat.set_meta("opacity", mat.get_shader_parameter("opacity"))
		cloud_mats.append(mat)
		mi.material_override = mat
		var w := rng.randf_range(34.0, 60.0)
		mi.scale = Vector3(w, w * 0.42, 1.0)
		var p := Vector3(rng.randf_range(20.0, 236.0), rng.randf_range(52.0, 62.0), rng.randf_range(55.0, 120.0))
		if not gen.world.is_empty():
			# над горами куска мира (там, где рельеф выше CLOUD_MIN_GROUND)
			for k in 40:
				var q := Vector2(rng.randf_range(16.0, 240.0), rng.randf_range(16.0, 240.0))
				if gen.height_at(q.x, q.y) > CLOUD_MIN_GROUND:
					p = Vector3(q.x, gen.height_at(q.x, q.y) + rng.randf_range(26.0, 36.0), q.y)
					break
		mi.position = p
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)


## Высота рельефа 0…1 (0 — плоская бумажная карта): сплющивает всё, что стоит на земле; облака тают.
func set_relief(r: float) -> void:
	relief = clampf(r, 0.02, 1.0)
	relief_root.scale = Vector3(1.0, relief, 1.0)
	terrain_mat.set_shader_parameter("relief", relief)
	sea_bed.position.y = (-gen.SEA_DEPTH - 0.6) * relief
	for n in label_nodes:
		n.position.y = label_ground * relief + PLATE_LIFT * lerpf(0.4, 1.0, relief)
	var fade := smoothstep(0.3, 0.9, r)
	for m in cloud_mats:
		m.set_shader_parameter("opacity", float(m.get_meta("opacity")) * fade)
	for n in label_nodes:
		n.visible = r > 0.25

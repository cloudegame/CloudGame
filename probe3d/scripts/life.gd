extends Node3D
## Жизнь вокруг поселения (#223): люди и звери с анимациями (модели CC0 — см. assets/CREDITS.md),
## птицы стайкой и орёл в небе, искры костра, порывы ветра и тени облаков (shaders/life.gdshaderinc).
##
## Разнообразие (п. 4 задачи): у каждой фигуры свой рост, цвет одежды или шерсти, скорость анимации
## и сдвиг по времени — толпа не двигается в такт.
## Детализация (LOD): анимация ближних фигур считается каждый кадр, средних — раз в несколько кадров,
## дальних — редко; ещё дальше фигура не рисуется (visibility_range_end).

const Tex := preload("res://scripts/tex.gd")

## Модели: файл, масштаб (подобран под рост в метрах), поворот к «вперёд» = -Z (рад),
## скорость шага анимации ходьбы при speed_scale = 1 (м/с).
const MODELS := {
	"man_fur": ["man_fur.fbx", 0.5, PI, 1.25],
	"woman_fur": ["woman_fur.fbx", 0.47, PI, 1.2],
	"man_cloth": ["man_worker.fbx", 0.5, PI, 1.25],
	"woman_cloth": ["woman_worker.fbx", 0.47, PI, 1.2],
	"wolf": ["wolf.fbx", 0.11, PI, 1.4],
	"fox": ["fox.fbx", 0.12, PI, 2.2],
	"deer_idle": ["deer/deer-female-anim-idle.fbx", 0.28, PI, 1.0],
	"deer_run": ["deer/deer-female-anim-run.fbx", 0.28, PI, 7.0],
	"rabbit": ["rabbit/rabbit.fbx", 0.024, PI, 2.5],
	"sheep": ["sheep.fbx", 0.13, PI, 1.0],
	"bird": ["bird.fbx", 0.12, PI, 1.0],
	"eagle": ["eagle.fbx", 0.18, PI, 1.0],
}

## Анимации по действиям: имена дорожек в моделях.
const HUMAN_ANIMS := {
	"idle": "CharacterArmature|Idle",
	"walk": "CharacterArmature|Walk",
	"carry": "CharacterArmature|Walk_Carry",
	"gather": "CharacterArmature|PickUp",
	"chop": "CharacterArmature|Punch",
	"sit": "CharacterArmature|SitDown",
	"talk": "CharacterArmature|Victory",
}
## Масштаб костей людей: голова и кулаки меньше, тело как есть.
const HUMAN_BONE_SCALE := {"Head": 0.7, "Fist.L": 0.8, "Fist.R": 0.8}
## Анимации, которые не повторяются по кругу (фигура замирает в конце: сел — сидит).
const HOLD_ANIMS := ["CharacterArmature|SitDown"]

## Палитры (#223, п. 3): эпоха мехов и шкур (fur) и домотканой ткани (cloth).
const SKIN := [Color("c9a07e"), Color("b48663"), Color("98694a"), Color("d6b293"), Color("a77556")]
const FACE := Color("2a1e18")
const HAIR := [Color("2b1d14"), Color("3d2a1c"), Color("5a3b22"), Color("1d1714"), Color("6b5440")]
const FUR := [Color("5b4330"), Color("6e5038"), Color("4a3a2c"), Color("7a5f45"), Color("3e3128")]
const FUR_LIGHT := [Color("b39b7c"), Color("9c8466"), Color("c4b192"), Color("8d7a62")]
const LINEN := [Color("cdbf9f"), Color("b8a888"), Color("d8cdb3"), Color("a99a7c")]
const WOOL := [Color("6a5a45"), Color("4f4a3d"), Color("7b4a32"), Color("5d6150"), Color("8a6b45")]
const HIDE := [Color("6d4c32"), Color("5a3f2a"), Color("7d5a3c")]
const STRAW := [Color("b49a5a"), Color("a08850"), Color("c2ab6e")]

## Цвета зверей по именам материалов модели (вершинные цвета в FBX не пришли — красим сами).
const ANIMAL_COLORS := {
	"wolf": {"Wolf": [Color("6f6a62"), Color("5d5850"), Color("85807a")]},
	"fox": {"Material.001": [Color("b0602a"), Color("a2552a")], "Material.002": [Color("e6dccb")]},
	"sheep": {"White": [Color("d9d2c1"), Color("cfc6b2"), Color("bfb39c")], "Black": [Color("2d2723")]},
	"bird": {"Material.002": [Color("3b342d"), Color("2c2a28")], "Material.006": [Color("6a5d4f")]},
	"eagle": {
		"Wings": [Color("4a3423")], "Head": [Color("e8e2d4")], "Beak": [Color("d9a62b")], "Claws": [Color("d9a62b")]
	},
}

const LOD_NEAR := 28.0  # ближе — анимация каждый кадр
const LOD_MID := 60.0  # ближе — раз в MID_STEP кадров
const LOD_HIDE := 140.0  # дальше фигура не рисуется
const MID_STEP := 3
const FAR_STEP := 8
const SHADOW_DIST := 45.0  # дальше фигуры не отбрасывают тень

const FIRE := Vector2(0.5, -1.0)
const SCREENSHOT_STEP := 1.0 / 30.0  # при съёмке время идёт ровными шагами: кадр повторяется

## Глобальные параметры шейдеров (life.gdshaderinc).
const WIND_GUST := 1.0
const CLOUD_SHADOW := 0.38

var stats := {}
var fixed_step := false
var ground: Node3D  # поселение: ground_h(x, z)
var rng := RandomNumberGenerator.new()
var figures: Array[Figure] = []
var flocks: Array[Dictionary] = []
var _scenes := {}
var _frame := 0
var _time := 0.0


## Одна фигура: узел, проигрыватель анимации, путь (замкнутая ломаная) и скорость по нему.
class Figure:
	var node: Node3D
	var ap: AnimationPlayer
	var meshes: Array[GeometryInstance3D] = []
	var anim_speed := 1.0
	var path := PackedVector2Array()
	var cum := PackedFloat32Array()  # накопленная длина пути до каждой точки
	var dist := 0.0
	var move_speed := 0.0
	var yaw_offset := 0.0
	var walk_speed := 1.0  # скорость шага анимации при speed_scale = 1
	var slot := 0  # сдвиг кадра для редкого обновления
	var acc := 0.0
	var hold := false
	var shadows := true


func setup(settlement: Node3D, seed_value: int, crowd := 0) -> void:
	var t0 := Time.get_ticks_msec()
	ground = settlement
	rng.seed = seed_value * 131 + 7
	RenderingServer.global_shader_parameter_set("life_noise", Tex.noise(seed_value + 41, 256, 0.02, 4))
	RenderingServer.global_shader_parameter_set("wind_gust", WIND_GUST)
	RenderingServer.global_shader_parameter_set("cloud_shadow", CLOUD_SHADOW)
	_people()
	_animals()
	_birds()
	_sparks(Vector3(FIRE.x, ground.ground_h(FIRE.x, FIRE.y) + 0.5, FIRE.y))
	if crowd > 0:
		_crowd(crowd)
	stats["figures"] = figures.size()
	stats["birds"] = flocks.reduce(func(s, f): return s + f.birds.size(), 0)
	stats["life_ms"] = Time.get_ticks_msec() - t0


# --- люди ------------------------------------------------------------------


func _people() -> void:
	# у костра сидят и разговаривают
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var p := FIRE + Vector2(cos(a), sin(a)) * rng.randf_range(1.75, 2.0)
		var f := _human(["man_fur", "woman_fur"][i % 2], p, "sit")
		_face(f, FIRE)
	var t1 := _human("man_fur", FIRE + Vector2(-3.4, 1.6), "talk")
	var t2 := _human("woman_cloth", FIRE + Vector2(-2.3, 2.5), "idle")
	_face(t1, FIRE + Vector2(-2.3, 2.5))
	_face(t2, FIRE + Vector2(-3.4, 1.6))
	# работа: собирают на огородах, колют дрова у поленницы
	for g in [Vector2(-17.0, 2.0), Vector2(17.0, -6.0)]:
		for k in 2:
			var p: Vector2 = g + Vector2(rng.randf_range(-1.8, 1.8), rng.randf_range(-1.2, 1.2))
			var f := _human(["woman_cloth", "man_cloth"][k], p, "gather")
			f.node.rotation.y = rng.randf() * TAU
	var chopper := _human("man_cloth", Vector2(12.2, -0.8), "chop")
	_face(chopper, Vector2(13.6, 0.2))
	# ходят по поселению; двое носят дрова от поленницы к костру
	var loop := [Vector2(3, -4), Vector2(4.5, 7), Vector2(-4, 8.5), Vector2(-6, 1.5), Vector2(-3.5, -3.5)]
	for i in 3:
		var f := _human(["man_fur", "woman_cloth", "man_cloth"][i], loop[0], "walk")
		_follow(f, loop, 1.15 + i * 0.12, i * 7.0)
	var haul := [Vector2(12.0, -1.8), Vector2(7.0, -2.6), Vector2(2.6, -2.2), Vector2(7.0, -0.6)]
	for i in 2:
		var f := _human(["man_cloth", "woman_fur"][i], haul[0], "carry")
		_follow(f, haul, 1.05, i * 9.0)
	# тропа к огороду
	var lane := [Vector2(-3.0, 0.5), Vector2(-11.5, 1.5), Vector2(-13.5, 3.5), Vector2(-5.0, 3.0)]
	var w := _human("woman_fur", lane[0], "walk")
	_follow(w, lane, 1.1, 4.0)


func _human(kind: String, p: Vector2, action: String) -> Figure:
	var f := _spawn(kind, p, rng.randf_range(0.93, 1.07))
	_dress(f, kind)
	_proportions(f)
	_play(f, HUMAN_ANIMS[action], rng.randf_range(0.88, 1.12))
	return f


## Модели нарисованы «мультяшно» (крупная голова и кулаки) — уменьшаем их под пропорции взрослого.
## Анимации не двигают масштаб костей, поэтому хватает одного раза.
func _proportions(f: Figure) -> void:
	var sk := f.node.find_child("Skeleton3D", true, false) as Skeleton3D
	for bone in HUMAN_BONE_SCALE:
		var i := sk.find_bone(bone)
		if i >= 0:
			sk.set_bone_pose_scale(i, Vector3.ONE * HUMAN_BONE_SCALE[bone])


## Одежда и внешность: свои цвета каждой фигуре по именам материалов модели.
func _dress(f: Figure, kind: String) -> void:
	var fur := kind.ends_with("fur")
	var skin: Color = SKIN[rng.randi() % SKIN.size()]
	var pick := {
		"Skin": skin,
		"Face": FACE,  # глаза и брови
		"Hair": HAIR[rng.randi() % HAIR.size()],
		"Main": FUR[rng.randi() % FUR.size()],
		"Light": FUR_LIGHT[rng.randi() % FUR_LIGHT.size()],
		"Pants": (HIDE if fur else WOOL)[rng.randi() % (HIDE if fur else WOOL).size()],
		"Shirt": LINEN[rng.randi() % LINEN.size()],
		"Vest": (HIDE if rng.randf() < 0.6 else WOOL)[rng.randi() % 3],
		"Hat": STRAW[rng.randi() % STRAW.size()],
	}
	_recolor(f, pick)


func _recolor(f: Figure, colors: Dictionary) -> void:
	for mi in f.meshes:
		var mesh: Mesh = (mi as MeshInstance3D).mesh
		for s in mesh.get_surface_count():
			var src := mesh.surface_get_material(s)
			var mname := src.resource_name if src else ""
			var m := StandardMaterial3D.new()
			m.roughness = 0.92
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_LAMBERT_WRAP
			if src is BaseMaterial3D and (src as BaseMaterial3D).albedo_texture:
				m.albedo_texture = (src as BaseMaterial3D).albedo_texture  # олень, заяц — свои текстуры
			if colors.has(mname):
				var c = colors[mname]
				m.albedo_color = c if c is Color else c[rng.randi() % c.size()]
				# лёгкий разброс оттенка: одинаковые звери не похожи как близнецы
				m.albedo_color = m.albedo_color.lightened(rng.randf_range(-0.06, 0.06))
			(mi as MeshInstance3D).set_surface_override_material(s, m)


# --- звери -----------------------------------------------------------------


func _animals() -> void:
	# олени пасутся на поляне, второе стадо бежит вдоль опушки
	var herd := Vector2(-31.0, 21.0)
	for i in 5:
		var p := herd + Vector2(rng.randf_range(-4.5, 4.5), rng.randf_range(-3.0, 3.0))
		var f := _spawn("deer_idle", p, rng.randf_range(0.85, 1.05))
		_recolor(f, {})
		_play(f, "Armature|Idle", rng.randf_range(0.8, 1.2))
		f.node.rotation.y = rng.randf() * TAU
	var run := [Vector2(-52, 6), Vector2(-44, 30), Vector2(-24, 40), Vector2(-6, 44), Vector2(-30, 52), Vector2(-58, 30)]
	for i in 4:
		var f := _spawn("deer_run", run[0], rng.randf_range(0.85, 1.05))
		_recolor(f, {})
		_play(f, "Armature|Run", 1.0)
		_follow(f, run, rng.randf_range(6.2, 6.8), i * 2.6 + rng.randf_range(0.0, 1.2))
		f.path = _offset_path(f.path, rng.randf_range(-1.8, 1.8))
	# волки идут цепочкой по краю леса
	var pack := [Vector2(-40, -6), Vector2(-26, -30), Vector2(-2, -38), Vector2(-20, -18), Vector2(-36, 8)]
	for i in 4:
		var f := _spawn("wolf", pack[0], rng.randf_range(0.9, 1.08))
		_recolor(f, ANIMAL_COLORS["wolf"])
		_play(f, "WolfArmature|Walking", 1.0)
		_follow(f, pack, 1.5, i * 2.4)
	# лисы, зайцы, овцы у хижин
	for i in 2:
		var f := _spawn("fox", Vector2.ZERO, 1.0)
		_recolor(f, ANIMAL_COLORS["fox"])
		_play(f, "Armature|ArmatureAction", 1.0)
		var c := Vector2(-24.0 + i * 40.0, 14.0 - i * 30.0)
		_follow(f, _circle(c, 5.0 + i * 2.0, 7), 2.0, i * 3.0)
	for i in 6:
		var p := Vector2(-26.0, 30.0) + Vector2(rng.randf_range(-7.0, 7.0), rng.randf_range(-5.0, 5.0))
		var f := _spawn("rabbit", p, rng.randf_range(0.85, 1.1))
		_recolor(f, {})
		var hop := rng.randf() < 0.5
		_play(f, "Armature|Jump" if hop else "Armature|Sitting_000", rng.randf_range(0.8, 1.2))
		if hop:
			_follow(f, _circle(p, rng.randf_range(1.2, 2.5), 6), 1.3, rng.randf() * 5.0)
		else:
			f.node.rotation.y = rng.randf() * TAU
	for i in 4:
		var p := Vector2(-21.0, 9.0) + Vector2(rng.randf_range(-3.0, 3.0), rng.randf_range(-2.0, 2.0))
		var f := _spawn("sheep", p, rng.randf_range(0.9, 1.1))
		_recolor(f, ANIMAL_COLORS["sheep"])
		_play(f, "Armature|Idle", rng.randf_range(0.8, 1.2))
		f.node.rotation.y = rng.randf() * TAU


# --- птицы -----------------------------------------------------------------


## Стайка кружит над лесом: центр стаи идёт по большому кругу, птицы держатся рядом
## и медленно меняются местами (у каждой своя орбита и своя частота взмахов).
func _birds() -> void:
	_flock("bird", Vector3(-6, 24, -30), 32.0, 0.11, 14, 5.0)
	_flock("bird", Vector3(28, 30, 10), 26.0, -0.09, 9, 4.0)
	_flock("eagle", Vector3(-20, 48, -10), 40.0, 0.05, 1, 0.0)


func _flock(kind: String, center: Vector3, radius: float, ang_speed: float, count: int, spread: float) -> void:
	var birds: Array[Dictionary] = []
	for i in count:
		var f := _spawn(kind, Vector2(center.x, center.z), rng.randf_range(0.85, 1.15), false)
		_recolor(f, ANIMAL_COLORS[kind])
		var glide := kind == "eagle"
		_play(f, "EagleArmature|Flying" if glide else "Armature|ArmatureAction", 0.35 if glide else rng.randf_range(1.6, 2.2))
		f.shadows = false
		birds.append({
			"fig": f,
			"off": Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1)) * spread,
			"phase": rng.randf() * TAU,
			"wobble": rng.randf_range(0.3, 0.7),
		})
	flocks.append({"center": center, "radius": radius, "speed": ang_speed, "birds": birds, "angle": rng.randf() * TAU})


func _update_flocks(dt: float) -> void:
	for fl in flocks:
		fl.angle += fl.speed * dt
		var c: Vector3 = fl.center
		var r: float = fl.radius
		var dir := signf(fl.speed)
		for b in fl.birds:
			var f: Figure = b.fig
			var ph: float = b.phase + _time * b.wobble
			var off: Vector3 = b.off + Vector3(sin(ph), sin(ph * 1.7) * 0.4, cos(ph * 0.8)) * 1.5
			var a: float = fl.angle + off.x / r
			var rr: float = r + off.z
			var p := c + Vector3(cos(a) * rr, off.y + sin(_time * 0.3 + b.phase) * 1.5, sin(a) * rr)
			var tangent := Vector3(-sin(a), 0, cos(a)) * dir
			f.node.position = p
			f.node.basis = Basis.looking_at(tangent, Vector3.UP).rotated(tangent, -0.35 * dir)
			f.node.rotate_object_local(Vector3.UP, f.yaw_offset)
			f.node.scale = Vector3.ONE * f.node.get_meta("s")


# --- искры костра ------------------------------------------------------------


func _sparks(pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.position = pos
	p.amount = 28
	p.lifetime = 1.6
	p.preprocess = 2.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.3
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.6
	p.gravity = Vector3(0.4, 0.6, 0.2)  # тёплый воздух несёт искры вверх, ветер — вбок
	p.damping_min = 0.4
	p.damping_max = 0.9
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var grad := Gradient.new()
	grad.set_color(0, Color(1.0, 0.85, 0.45, 1.0))
	grad.set_color(1, Color(0.9, 0.25, 0.05, 0.0))
	p.color_ramp = grad
	if "use_fixed_seed" in p:
		p.set("use_fixed_seed", true)
		p.set("seed", 77)
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(3.0, 2.0, 1.2)
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


# --- толпа для замера --------------------------------------------------------


## --crowd=N: N дополнительных фигур (люди и звери вперемешку) бродят по кругам вокруг поселения.
func _crowd(n: int) -> void:
	var kinds := ["man_fur", "woman_fur", "man_cloth", "woman_cloth", "wolf", "deer_run", "sheep"]
	for i in n:
		var a := rng.randf() * TAU
		var r := rng.randf_range(6.0, 34.0)
		var c := Vector2(cos(a), sin(a)) * r
		var kind: String = kinds[i % kinds.size()]
		var f: Figure
		if kind.begins_with("man") or kind.begins_with("woman"):
			f = _human(kind, c, "walk")
		else:
			f = _spawn(kind, c, rng.randf_range(0.9, 1.1))
			_recolor(f, ANIMAL_COLORS.get(kind, {}))
			var anim: String = {"wolf": "WolfArmature|Walking", "deer_run": "Armature|Run", "sheep": "Armature|Idle"}[kind]
			_play(f, anim, 1.0)
		if kind != "sheep":
			var spd := 6.0 if kind == "deer_run" else rng.randf_range(1.0, 1.6)
			_follow(f, _circle(c, rng.randf_range(3.0, 9.0), 8), spd, rng.randf() * 20.0)


# --- общее -------------------------------------------------------------------


func _spawn(kind: String, p: Vector2, size: float, on_ground := true) -> Figure:
	var m: Array = MODELS[kind]
	if not _scenes.has(kind):
		_scenes[kind] = load("res://models/" + m[0])
	var f := Figure.new()
	f.node = Node3D.new()
	var model: Node3D = _scenes[kind].instantiate()
	# в некоторых FBX остались свет и камера из сцены Blender — каждый лишний свет стоит дорого
	for extra in model.find_children("*", "Light3D", true, false) + model.find_children("*", "Camera3D", true, false):
		extra.free()
	f.node.add_child(model)
	f.node.set_meta("s", m[1] * size)
	f.node.scale = Vector3.ONE * m[1] * size
	f.yaw_offset = m[2]
	f.walk_speed = m[3]
	f.node.position = Vector3(p.x, ground.ground_h(p.x, p.y) if on_ground else 0.0, p.y)
	f.node.rotation.y = f.yaw_offset
	add_child(f.node)
	f.ap = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	f.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var g := mi as GeometryInstance3D
		g.visibility_range_end = LOD_HIDE
		g.visibility_range_end_margin = 10.0
		f.meshes.append(g)
	f.slot = figures.size()
	figures.append(f)
	return f


## Запустить анимацию со своей скоростью и случайным местом начала (толпа не в такт).
func _play(f: Figure, anim: String, speed: float) -> void:
	if not f.ap.has_animation(anim):
		push_warning("life: нет анимации %s" % anim)
		return
	var a := f.ap.get_animation(anim)
	f.hold = anim in HOLD_ANIMS
	a.loop_mode = Animation.LOOP_NONE if f.hold else Animation.LOOP_LINEAR
	f.anim_speed = speed
	f.ap.play(anim)
	f.ap.seek(a.length if f.hold else rng.randf() * a.length, true)


func _face(f: Figure, target: Vector2) -> void:
	var d := target - Vector2(f.node.position.x, f.node.position.z)
	f.node.rotation.y = atan2(d.x, d.y) + PI + f.yaw_offset


## Идти по замкнутой ломаной; start — сколько метров уже пройдено (фигуры на одном пути не слипаются).
func _follow(f: Figure, pts: Array, speed: float, start: float) -> void:
	f.path = PackedVector2Array(pts)
	f.move_speed = speed
	f.dist = start * speed
	f.anim_speed *= speed / f.walk_speed  # ноги не скользят: шаг анимации под скорость движения
	_recalc(f)
	_place(f)


func _recalc(f: Figure) -> void:
	f.cum = PackedFloat32Array([0.0])
	for i in f.path.size():
		f.cum.append(f.cum[i] + f.path[i].distance_to(f.path[(i + 1) % f.path.size()]))


func _offset_path(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var t := (pts[(i + 1) % pts.size()] - pts[i - 1]).normalized()
		out.append(pts[i] + Vector2(-t.y, t.x) * d)
	return out


func _circle(c: Vector2, r: float, n: int) -> Array:
	var out := []
	for i in n:
		var a := TAU * i / n
		out.append(c + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.8, 1.2))
	return out


func _place(f: Figure) -> void:
	var total: float = f.cum[f.cum.size() - 1]
	var d := fposmod(f.dist, total)
	var i := 0
	while i < f.path.size() - 1 and f.cum[i + 1] < d:
		i += 1
	var a := f.path[i]
	var b := f.path[(i + 1) % f.path.size()]
	var seg: float = f.cum[i + 1] - f.cum[i]
	var p := a.lerp(b, (d - f.cum[i]) / maxf(seg, 0.001))
	f.node.position = Vector3(p.x, ground.ground_h(p.x, p.y), p.y)
	var dir := b - a
	var want := atan2(dir.x, dir.y) + PI + f.yaw_offset
	f.node.rotation.y = lerp_angle(f.node.rotation.y, want, 0.15)


func _process(delta: float) -> void:
	var dt := SCREENSHOT_STEP if fixed_step else delta
	_time += dt
	_frame += 1
	var cam := get_viewport().get_camera_3d()
	var eye := cam.global_position if cam else Vector3.ZERO
	for f in figures:
		if f.move_speed > 0.0:
			f.dist += f.move_speed * dt
			_place(f)
		f.acc += dt
		var d := eye.distance_to(f.node.position)
		var step := 1 if d < LOD_NEAR else (MID_STEP if d < LOD_MID else FAR_STEP)
		if (_frame + f.slot) % step == 0:
			f.ap.advance(f.acc * f.anim_speed)
			f.acc = 0.0
		var shadows := d < SHADOW_DIST and f.shadows
		for g in f.meshes:
			g.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
	_update_flocks(dt)

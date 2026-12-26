extends RefCounted
## Тесты поселения вблизи (#219): scripts/view/world3d/settlement_close.gd и переход в world3d_view.gd.
## Сцена из данных общины: жилищ — как в планировке (та же, что у 2D-стоянки), постройки на суше и в пределах
## земли, люди по численности (днём ходят по тропам, ночью — у огня и спят), звери по численности участка,
## звуки костра и поселения из своих точек; свет по темноте. Переход: колесо на самом крупном масштабе над
## поселением — облака — поселение вблизи (карта скрыта, у камеры окружение сцены); колесо от себя на самом
## дальнем виде — обратно к карте. Высота камеры для звука: над картой — высоко, вблизи — метры.
## Подключены в run_tests.gd (test_world3d_close). Без окна: мир маленький, общины добавлены вручную.

const GameWorld = preload("res://scripts/sim/game_world.gd")
const Community = preload("res://scripts/sim/people/community.gd")
const Settlement = preload("res://scripts/sim/people/settlement.gd")
const Animals = preload("res://scripts/sim/animals.gd")
const Layout = preload("res://scripts/sim/settlement_layout.gd")
const MapData = preload("res://scripts/view/map_data.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const Relief = preload("res://scripts/view/world3d/relief.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")
const Photo = preload("res://scripts/view/world3d/photo.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const SettlementClose = preload("res://scripts/view/world3d/settlement_close.gd")
const Buildings3D = preload("res://scripts/view/world3d/buildings3d.gd")
const World3DView = preload("res://scripts/view/world3d/world3d_view.gd")
const CameraController = preload("res://scripts/view/camera_controller.gd")
const HeightMix = preload("res://scripts/view/audio/height_mix.gd")

const WORLD := {"seed": 5, "width": 96, "height": 48}
const CELL_PX := 8.0

var runner
var _world
var _data: MapData
var _relief: Relief
var _noise: Texture2D
var _village  # деревня земледельцев с полями и гончарами
var _camp  # стоянка родовой общины


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	_world = GameWorld.new(WORLD)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	_data = MapData.new()
	_data.build(_world, rng)
	_relief = Relief.new()
	_relief.setup(_world.map, _world.params.sea_level, _world.params.seed_value, _data.rivers, _data.river_widths)
	_noise = ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_R8))
	_add_people()
	test_counts()
	test_scene_from_data()
	test_people_walk_and_night()
	test_proto_houses()
	test_camp_scene()
	test_enter_and_leave()
	Forest3D.clear_cache()
	Buildings3D.clear_cache()
	Photo.clear_cache()


## Две общины на сухих клетках равнины далеко друг от друга: деревня земледельцев и стоянка.
func _add_people() -> void:
	var m = _world.map
	var spots: Array = []
	for y in range(4, m.height - 4):
		for x in range(4, m.width - 4):
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * Relief.CELL
			if m.water[m.index(x, y)] != m.WATER_NONE or _relief.base_height(p.x, p.y) < 1.5:
				continue
			if _relief.base_height(p.x, p.y) > 12.0 or _relief.river_dist_at(p.x, p.y) < 8.0:
				continue
			var far := true
			for s in spots:
				if (s as Vector2i).distance_to(Vector2i(x, y)) < 12.0:
					far = false
			if far:
				spots.append(Vector2i(x, y))
	runner._check(spots.size() >= 2, "в тестовом мире есть место для двух общин: %d" % spots.size())
	_village = _community(9101, spots[0], "first_farmers", 60)
	var st := Settlement.new()
	st.name = "Тестоград"
	st.cell = spots[0]
	st.arable = 30
	_village.settlement = st
	_village.farms = true
	_village.professions = {"farmer": 0.6, "gatherer": 0.3, "potter": 0.1}
	_camp = _community(9102, spots[1], "clan", 18)
	_camp.professions = {"gatherer": 0.6, "hunter": 0.4}


func _community(id: int, cell: Vector2i, era: String, n: int):
	var c := Community.new()
	c.id = id
	c.name = "род Тест"
	c.cell = cell
	c.era = era
	c.adults = n * 0.6
	c.children = n * 0.3
	c.elders = n - c.adults - c.children
	_world.people.communities.append(c)
	return c


func _build(c, dark := 0.0) -> SettlementClose:
	var s := SettlementClose.new()
	s.darkness = dark
	s.build(_world, _relief, c, _noise)
	return s


## Фигуры людей и зверей — по численности, в пределах.
func test_counts() -> void:
	var prev := 0
	var ok := true
	for n in range(1, 400, 5):
		var f := SettlementClose.figures_for(n)
		ok = ok and f >= prev and f >= 1 and f <= SettlementClose.MAX_FIGURES
		prev = f
	runner._check(ok, "фигур людей не меньше с ростом общины, хотя бы одна, не больше потолка")
	runner._check(SettlementClose.figures_for(0) == 0, "нет людей — нет фигур")
	runner._check(SettlementClose.figures_for(30) == 10, "фигура на троих")
	runner._check(SettlementClose.beasts_for(Animals.DEER, 0) == 0, "нет оленей в участке — нет стада")
	runner._check(
		SettlementClose.beasts_for(Animals.DEER, 100000) == SettlementClose.MAX_DEER,
		"большое стадо — не больше потолка"
	)
	runner._check(SettlementClose.beasts_for(Animals.WOLF, 12) == 2, "волков — по численности")
	runner._check(SettlementClose.beasts_for(Animals.HARE, 1000) == 0, "зайцев не показываем")


## Деревня: жилища — как в планировке (мазанки), делянки на маске земли, постройки на суше в пределах земли,
## звуки костра и поселения из своих точек, лес не на поляне.
func test_scene_from_data() -> void:
	var s := _build(_village)
	runner._check(s.kind == "mazanka" and s.settled, "осевшая община — мазанки")
	runner._check(
		s.stats.houses == s.layout.houses.size() and s.stats.houses == Settlements3D.houses_for(60, true),
		"жилищ — сколько в планировке, по численности: %d" % s.stats.houses
	)
	var mi := s.get_node_or_null("Buildings") as MeshInstance3D
	runner._check(mi != null and s.stats.triangles > 0, "постройки — один меш")
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var inside := true
	for v in verts:
		inside = inside and absf(v.x) < SettlementClose.GROUND_M * 0.5 and absf(v.z) < SettlementClose.GROUND_M * 0.5
		inside = inside and v.y > s.water_y
	runner._check(inside, "постройки — в пределах земли и выше воды")
	var dry := true
	for h in s.layout.houses:
		dry = dry and s.dry_m(SettlementClose.px_to_m(h.base))
	runner._check(dry, "жилища — на суше")
	var plots := 0
	for wp in s.layout.workplaces:
		if wp.kind == "plot":
			plots += 1
	runner._check(plots > 0, "у деревни земледельцев есть делянки: %d" % plots)
	var on_mask := false
	for wp in s.layout.workplaces:
		if wp.kind == "plot":
			var p: Vector2 = s._mask_px(SettlementClose._rect_m(wp.rect).get_center())
			on_mask = on_mask or s._mask.get_pixel(int(p.x), int(p.y)).g > 0.5
	runner._check(on_mask, "делянки — на маске земли (пашня)")
	var c: Color = s._mask.get_pixel(SettlementClose.MASK_RES / 2, SettlementClose.MASK_RES / 2)
	runner._check(c.r > 0.8, "у костра земля утоптана")
	runner._check(s.sounds.has("fire") and s.sounds.has("settlement"), "звуки костра и поселения есть")
	var fire: AudioStreamPlayer3D = s.sounds["fire"]
	runner._check(
		Vector2(fire.position.x, fire.position.z).distance_to(Vector2(s.hearth.x, s.hearth.z)) < 0.5,
		"костёр звучит из точки костра"
	)
	runner._check(fire.stream != null, "у звука костра есть запись")
	# деревья — не на поляне поселения
	var near := 0
	for n in s.get_children():
		if n is MultiMeshInstance3D:
			var mm: MultiMesh = n.multimesh
			for k in mm.instance_count:
				var p: Vector3 = n.position + mm.get_instance_transform(k).origin
				if Vector2(p.x, p.z).length() < SettlementClose.TREE_CLEAR_M * 0.8:
					near += 1
	runner._check(near == 0, "на поляне поселения деревьев нет")
	runner._check(s.stats.trees <= SettlementClose.MAX_TREES, "деревьев не больше потолка")
	# та же община — та же сцена (только отображение, своя случайность)
	var s2 := _build(_village)
	runner._check(s2.layout.signature() == s.layout.signature(), "планировка поселения вблизи повторяется")
	s.free()
	s2.free()


## Днём работники идут по тропам (позиция меняется и близка к тропам планировки), ночью — у огня и спят.
func test_people_walk_and_night() -> void:
	var s := _build(_village)
	var n := SettlementClose.figures_for(_village.headcount())
	runner._check(s.figures.size() == n, "фигур людей по численности: %d" % s.figures.size())
	var walker = null
	for f in s.figures:
		if f.mode == "walk" and (f.path as PackedVector3Array).size() >= 2:
			walker = f
			break
	runner._check(walker != null, "днём есть ходоки")
	var sitters := 0
	for f in s.figures:
		if f.mode == "sit":
			sitters += 1
	runner._check(sitters == mini(n, SettlementClose.DAY_SITTERS), "днём у огня сидят несколько")
	if walker != null:
		walker.wait = 0.0
		var before: Vector3 = walker.node.position
		for i in 20:
			s.update(0.1)
		var after: Vector3 = walker.node.position
		runner._check(before.distance_to(after) > 0.5, "ходок двигается")
		var q := Vector2(after.x, after.z) / SettlementClose.M_PER_PX
		q.y *= Layout.EARLY_SQUASH
		runner._check(s.layout.distance_to_graph(q) < 25.0, "ходок — на тропах планировки")
	var fire0: float = s.fire_light.light_energy
	s.set_darkness(1.0)
	var awake := 0
	var walking := 0
	for f in s.figures:
		if f.mode == "walk":
			walking += 1
		elif f.mode == "sit":
			awake += 1
	runner._check(walking == 0 and awake == mini(n, SettlementClose.NIGHT_SITTERS), "ночью — у огня и спят")
	runner._check(s.fire_light.light_energy > fire0 * 2.0, "ночью костёр светит ярче")
	runner._check(s.sun.light_energy < 0.5, "ночью — луна вместо солнца")
	runner._check(s._glow_mat.emission_energy_multiplier > 1.0, "ночью в дверях свет")
	s.free()


## Постройки пробы (#250): жилища и амбары — buildings3d.gd по эпохе общины, вход к костру, тот же дом —
## тот же вид; ночью проёмы светятся (части строятся заново с огнём в дверях).
func test_proto_houses() -> void:
	var s := _build(_village)
	runner._check(s.houses.size() == s.layout.houses.size(), "у каждого жилища — постройка пробы")
	var kinds := Buildings3D.kinds_for(_village.era, true)
	var ok := true
	var facing := true
	for i in s.houses.size():
		var rec: Dictionary = s.houses[i]
		ok = ok and kinds.has(rec.kind)
		var h = s.layout.houses[i]
		var q := SettlementClose.px_to_m(h.base)
		var door := SettlementClose.px_to_m(h.door)
		var to := door if door.distance_to(q) > 0.3 else Vector2.ZERO
		var d3 := Basis(Vector3.UP, rec.yaw) * Vector3(1, 0, 0)
		facing = facing and Vector2(d3.x, d3.z).dot((to - q).normalized()) > 0.99
	runner._check(ok, "вид постройки — по эпохе общины (%s)" % str(kinds))
	runner._check(facing, "вход постройки смотрит к двери планировки")
	runner._check(s._houses_node != null and s.stats.house_parts > 0, "постройки — части по материалу")
	runner._check(s.stats.house_parts <= 12, "частей мало (вызовы отрисовки): %d" % s.stats.house_parts)
	runner._check(not _has_fire_part(s), "днём проёмы не светятся")
	var s2 := _build(_village)
	var same := s2.houses.size() == s.houses.size()
	for i in mini(s.houses.size(), s2.houses.size()):
		same = same and s.houses[i].kind == s2.houses[i].kind and s.houses[i].seed == s2.houses[i].seed
	runner._check(same, "тот же дом — тот же вид и та же геометрия")
	s.set_darkness(1.0)
	runner._check(_has_fire_part(s), "ночью проёмы светятся очагом")
	var n := _build(_village, 1.0)
	runner._check(_has_fire_part(n), "построенное ночью поселение — с огнём в дверях")
	s.free()
	s2.free()
	n.free()


func _has_fire_part(s) -> bool:
	if s._houses_node == null:
		return false
	for mi in s._houses_node.get_children():
		if mi.is_queued_for_deletion():
			continue
		if int((mi.material_override as ShaderMaterial).get_shader_parameter("kind")) == Buildings3D.M_FIRE:
			return true
	return false


## Стоянка: шалаши, полей нет; на ночь построенная сразу — без ходоков.
func test_camp_scene() -> void:
	var s := _build(_camp, 1.0)
	runner._check(s.kind == "shelter" and not s.settled, "родовая община — шалаши")
	var plots := 0
	for wp in s.layout.workplaces:
		if wp.kind == "plot":
			plots += 1
	runner._check(plots == 0, "у стоянки делянок нет")
	var walking := 0
	for f in s.figures:
		if f.mode == "walk":
			walking += 1
	runner._check(walking == 0 and s.figures.size() > 0, "ночная стоянка — без ходоков")
	s.free()


## Колесо на самом крупном масштабе над деревней — облака — поселение вблизи; колесо от себя на дальнем виде —
## облака — карта. Звук по высоте: над картой — ветер высоты, вблизи — детали.
func test_enter_and_leave() -> void:
	var m = _world.map
	var layer := StateLayer.new()
	layer.setup(_world, CELL_PX, ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RF)))
	var cam := CameraController.new()
	cam.world_rect = Rect2(Vector2.ZERO, Vector2(m.width, m.height) * CELL_PX)
	cam.zoom_min = 0.05
	cam.zoom_max = 30.0
	var v := World3DView.new()
	v.setup(_world, _data, layer, cam, CELL_PX)
	var z := v.zoom_for_distance(150.0)
	cam.zoom = Vector2(z, z)
	cam.position = (Vector2(_village.cell) + Vector2(0.5, 0.5)) * CELL_PX
	v.update(0.0)
	v.finish_jobs()
	var map_air: float = HeightMix.mix(v.audio_height_m()).air
	runner._check(map_air > 0.3, "над картой слышен ветер высоты: %.2f" % map_air)
	var mid := v.screen_size() * 0.5
	# не на самом крупном масштабе — колесо просто приближает
	v.zoom_at(mid, World3DView.ZOOM_STEP)
	runner._check(v.close == null and v.veil_amount == 0.0, "колесо не на самом крупном масштабе — масштаб")
	cam.zoom = Vector2(cam.zoom_max, cam.zoom_max)
	v.update(0.0)
	runner._check(v.enter_candidate(mid) == _village, "над деревней на самом крупном масштабе — к ней можно спуститься")
	v.zoom_at(mid, World3DView.ZOOM_STEP)
	runner._check(v.close == null and v.veil.visible, "колесо к себе — облака закрываются")
	for i in 30:
		v.update(0.05)
	runner._check(v.close != null and v.close.community == _village, "за облаками — поселение вблизи")
	runner._check(not v.relief_root.visible and not v.plates_layer.visible, "карта скрыта")
	runner._check(v.camera.environment == v.close.env, "свет и небо — поселения")
	var near_details: float = HeightMix.mix(v.audio_height_m()).details
	runner._check(near_details > 0.3, "вблизи слышны детали: %.2f" % near_details)
	for i in 30:
		v.update(0.05)
	runner._check(v.veil_amount == 0.0 and not v.veil.visible, "облака разошлись")
	v.darkness = 1.0
	v.update(0.05)
	runner._check(v.close.darkness == 1.0, "темнота по часу передаётся поселению")
	# колесо от себя: сначала дальше, на самом дальнем виде — к карте
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = mid
	for i in 40:
		v.handle_input(wheel)
		if v.veil.visible:
			break
	runner._check(v.close != null and v.veil.visible, "колесо от себя на дальнем виде — облака")
	for i in 60:
		v.update(0.05)
	runner._check(v.close == null and v.relief_root.visible, "за облаками — снова карта")
	runner._check(v.camera.environment == null and v.lighting.sun.visible, "свет карты вернулся")
	v.enter_now(_village)
	runner._check(v.close != null and v.cell_at_screen(mid) == _village.cell, "вблизи клетка под мышью — поселения")
	v.leave_now()
	v.free()
	cam.free()
	layer.overlay.free()
	layer.free()

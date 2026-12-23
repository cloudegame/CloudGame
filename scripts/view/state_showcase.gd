extends "res://scripts/view/early_showcase.gd"
## Витрина графики государства первых эпох (этап H, художник): столица раннего государства за частоколом на валу
## (дом правителя, капище с идолом, знамя цвета государства), ставка вождя союза племён (большой шатёр, тотем
## с лентами, круг менгиров) и каталог всех спрайтов assets/sprites/state. Только отображение.
##
## Запуск:  godot --path . -- --state-showcase
## Скриншот: godot --path . -- --state-showcase --screenshot=res://shots/state.png [--view=capital] [--night]
##           [--zoom=3] [--center=X,Y] [--wait=1.5]
## Виды (--view): overview — всё сразу, capital — столица, chiefdom — ставка вождя, close — дом правителя и знамя,
## shrine — капище, catalog — все спрайты. Клавиши 1–6 — виды, N — день/ночь, колесо — масштаб, ПКМ — двигать.
##
## Строительные блоки (земля, тропы, костры, люди, трава) — из витрины первых эпох (early_showcase.gd).
## Точки привязки — в assets/sprites/state/README.md (здесь те же числа).

const STATE_DIR := "res://assets/sprites/state/"
const STATE_ANCHORS := {
	"palisade_h": Vector2(4, 78),
	"palisade_v": Vector2(18, 54),
	"palisade_gate": Vector2(4, 98),
	"chief_house": Vector2(102, 152),
	"chief_hut": Vector2(75, 136),
	"shrine_ground": Vector2(96, 64),
	"idol": Vector2(21, 126),
	"menhir": Vector2(18, 60),
	"banner_pole": Vector2(27, 150),
	"banner_cloth": Vector2(27, 150),
	"totem": Vector2(33, 150),
	"totem_ribbons": Vector2(33, 150),
}
const STATE_FRAMES := {"banner_cloth": ["banner_cloth_0", "banner_cloth_1", "banner_cloth_2"]}
## Порядок кадров знамени: туда и обратно, чтобы полотнище колыхалось без рывка.
const BANNER_CYCLE := [0, 1, 2, 1]
const BANNER_FRAME_TIME := 0.4
const PALISADE_STEP := 24.0  # шаг секции частокола, px мира (как у плетня)
const CHIEF_WINDOWS := [Vector2(44, 117), Vector2(160, 117)]  # окна дома правителя в SVG
const SHRINE_FIRES := [Vector2(62, 72), Vector2(130, 72)]  # ямы для огня на площадке капища в SVG
const SHRINE_IDOL := Vector2(96, 68)  # где стоит идол на площадке капища в SVG
const WINDOW_GLOW_SIZE := 18.0
const SHRINE_FIRE_SCALE := 0.75
const CHIEF_HOUSE_SCALE := 1.15  # дом правителя в столице чуть крупнее: главное здание

# Цвета государств — как на политической карте (docs/art-style.md).
const COLOR_CAPITAL_STATE := Color("c8553d")
const COLOR_CHIEFDOM := Color("3f7cac")
const CATALOG_COLORS := [Color("c8553d"), Color("3f7cac"), Color("8e6bb0"), Color("d39b2a"), Color("3c9a6e")]

const STATE_VIEWS := {
	"overview": [Vector2(576, 320), 1.0],
	"capital": [Vector2(320, 300), 2.2],
	"chiefdom": [Vector2(900, 150), 2.6],
	"close": [Vector2(322, 250), 5.0],
	"shrine": [Vector2(410, 258), 6.0],
	"catalog": [Vector2(882, 486), 2.4],
}

var banners: Array = []  # [{sprite, step, timer}]


func _ready() -> void:
	var shot_path := ""
	var view := "overview"
	var zoom_override := 0.0
	var center_override: Variant = null
	var wait := 1.5
	var night := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			view = arg.get_slice("=", 1)
		elif arg.begins_with("--zoom="):
			zoom_override = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--center="):
			var xy := arg.get_slice("=", 1).split(",")
			center_override = Vector2(xy[0].to_float(), xy[1].to_float())
		elif arg.begins_with("--wait="):
			wait = arg.get_slice("=", 1).to_float()
		elif arg == "--night":
			night = true

	rng.seed = DECOR_SEED + 151
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wind_material = ShaderMaterial.new()
	wind_material.shader = SHADER_WIND
	_load_textures()
	for file in state_sprite_files():
		textures[file] = load(STATE_DIR + file + ".svg")

	# Земля: слева луг столицы, справа сверху степь ставки вождя, справа снизу луг каталога.
	var map := []
	for y in 10:
		var row := []
		for x in 18:
			row.append(2 if x >= 10 and y < 5 else 0)
		map.append(row)
	_ground(Vector2.ZERO, map)
	path_layer = Node2D.new()
	add_child(path_layer)
	decor = Node2D.new()
	decor.y_sort_enabled = true
	add_child(decor)
	glow_layer = CanvasLayer.new()
	glow_layer.layer = 2
	glow_layer.follow_viewport_enabled = true
	add_child(glow_layer)

	_build_capital()
	_build_chiefdom(Vector2(640, 0))
	_build_state_catalog(Vector2(640, 320))

	camera = CameraController.new()
	camera.world_rect = Rect2(Vector2.ZERO, WORLD)
	add_child(camera)
	camera.make_current()
	_set_view(view if STATE_VIEWS.has(view) else "overview")
	if zoom_override > 0.0:
		camera.zoom = Vector2(zoom_override, zoom_override)
	if center_override != null:
		camera.position = center_override

	night_modulate = CanvasModulate.new()
	add_child(night_modulate)
	_set_night(night)

	var hud := CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var title := _make_label("Государство вблизи   1–6 — виды, N — ночь, колесо — масштаб, ПКМ — двигать", 18)
	title.position = Vector2(10, 690)
	hud.add_child(title)

	if shot_path != "":
		_take_screenshot(shot_path, wait)


func _process(delta: float) -> void:
	super(delta)
	for b in banners:
		banner_step(b, delta)


## Кадр знамени: 0 → 1 → 2 → 1 → 0, у каждого знамени свой разбег, чтобы не колыхались хором.
func banner_step(b: Dictionary, delta: float) -> void:
	b.timer -= delta
	if b.timer > 0.0:
		return
	b.step = (b.step + 1) % BANNER_CYCLE.size()
	b.timer = BANNER_FRAME_TIME * rng.randf_range(0.8, 1.2)
	var s: Sprite2D = b.sprite
	s.texture = textures["banner_cloth_%d" % BANNER_CYCLE[b.step]]


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_N:
			_set_night(not glow_layer.visible)
			return
		var keys := STATE_VIEWS.keys()
		var idx: int = event.keycode - KEY_1
		if idx >= 0 and idx < keys.size():
			_set_view(keys[idx])


func _set_view(view: String) -> void:
	camera.position = STATE_VIEWS[view][0]
	camera.zoom = Vector2.ONE * STATE_VIEWS[view][1]


## Все файлы набора state (для теста и загрузки).
static func state_sprite_files() -> Array:
	var files := []
	for kind in STATE_ANCHORS:
		if STATE_FRAMES.has(kind):
			files.append_array(STATE_FRAMES[kind])
		else:
			files.append(kind)
	return files


## Точка привязки файла набора state (кадры знамени — общая).
static func state_anchor(file: String) -> Vector2:
	if STATE_ANCHORS.has(file):
		return STATE_ANCHORS[file]
	for kind in STATE_FRAMES:
		if file in STATE_FRAMES[kind]:
			return STATE_ANCHORS[kind]
	return Vector2.ZERO


# ---------- Столица раннего государства ----------


func _build_capital() -> void:
	var tl := Vector2(176, 200)  # левый верхний угол частокола
	var nx := 12
	var ny := 8
	var gate := 5
	var gate_x := tl.x + (gate + 0.5) * PALISADE_STEP
	var bottom := tl.y + ny * PALISADE_STEP
	var square := Vector2(312, 318)
	# Тропы: от ворот наружу к полям и реке, внутри — к площади, к дому правителя и к капищу.
	_path([Vector2(gate_x, bottom - 6), Vector2(gate_x - 6, 460), Vector2(280, 540), Vector2(300, 650)], PATH_WIDTH + 2)
	_path([Vector2(gate_x - 6, 460), Vector2(160, 480), Vector2(40, 470), Vector2(-10, 480)], PATH_WIDTH)
	_path([Vector2(gate_x - 4, 470), Vector2(470, 470), Vector2(560, 430), Vector2(650, 420)], PATH_WIDTH)
	_path([Vector2(gate_x, bottom - 4), square + Vector2(0, 12)], PATH_WIDTH + 1)
	_path([square + Vector2(-6, -10), Vector2(302, 276)], PATH_WIDTH)
	_path([square + Vector2(16, -6), Vector2(372, 288), Vector2(402, 282)], PATH_WIDTH * 0.8)
	_path([square + Vector2(-20, 4), Vector2(232, 300), Vector2(212, 268)], PATH_WIDTH * 0.8)
	_palisade(tl, nx, ny, gate)
	# Дом правителя в глубине, знамя у крыльца, капище справа.
	_chief_house(Vector2(298, 274), CHIEF_HOUSE_SCALE)
	_banner(Vector2(348, 286), COLOR_CAPITAL_STATE)
	_shrine(Vector2(412, 256), 1.0)
	# Площадь с костром, люди.
	_camp_core(square, Vector2(2.4, 1.7), 2)
	_put("hunter_stand", square + Vector2(30, 8), 1.0, true, Color.WHITE, ANCHORS["hunter"])
	_walker("gatherer", Vector2(gate_x, bottom - 8), square + Vector2(4, 14))
	_walker("hunter", Vector2(gate_x - 6, 460), Vector2(gate_x - 2, 400))
	_walker("gatherer", square + Vector2(20, -4), Vector2(396, 282))
	# Дома внутри стен.
	_mazanka(Vector2(214, 262), 0.95)
	_mazanka(Vector2(224, 350), 1.0)
	_mazanka(Vector2(398, 362), 0.95)
	_mazanka(Vector2(440, 330), 0.9)
	_put("drying_rack", Vector2(258, 384), 0.85)
	_put("brushwood", Vector2(370, 330))
	_put("basket_berries", Vector2(284, 336))
	# Посад за стенами: мазанки, полуземлянка, делянки за плетнём.
	_mazanka(Vector2(108, 300), 1.0)
	_mazanka(Vector2(540, 318), 0.95)
	_put("pit_house", Vector2(530, 240), 0.95)
	_mazanka(Vector2(520, 410), 0.9)
	_put("plot_ripe", Vector2(110, 560))
	_fence(Vector2(86, 524), 2, 2, 1)
	_put("plot_sown", Vector2(426, 572))
	_fence(Vector2(402, 536), 2, 2, 0)
	_put("plot_ripe", Vector2(520, 560), 0.95)
	_put("hide_frame", Vector2(560, 372), 0.9)
	_put("gatherer_stand", Vector2(140, 590), 1.0, false, Color.WHITE, ANCHORS["gatherer"])
	# Деревья по краям поляны.
	var trees := [Vector2(30, 60), Vector2(90, 40), Vector2(40, 180), Vector2(600, 60), Vector2(560, 130)]
	trees.append_array([Vector2(30, 380), Vector2(610, 560), Vector2(250, 620), Vector2(20, 610), Vector2(150, 120)])
	trees.append_array([Vector2(480, 120), Vector2(620, 250)])
	for p in trees:
		_put(["birch", "oak", "pine", "birch"][rng.randi() % 4], p, rng.randf_range(0.85, 1.15), rng.randf() < 0.5)
	for p in [Vector2(70, 230), Vector2(590, 470), Vector2(330, 120)]:
		_put("bush", p, rng.randf_range(0.8, 1.0), rng.randf() < 0.5)
	_scatter_grass(Rect2(0, 0, 640, 640), GRASS_MEADOW, 520, ["daisy", "poppy", "bluebell"], 28)


## Частокол на валу: прямоугольник из секций (шаг 24 px мира), gate — номер нижней секции с воротами.
func _palisade(top_left: Vector2, nx: int, ny: int, gate := -1) -> void:
	for i in nx:
		var p := top_left + Vector2(i * PALISADE_STEP, 0)
		_sput("palisade_h", p)
		var q := top_left + Vector2(i * PALISADE_STEP, ny * PALISADE_STEP)
		_sput("palisade_gate" if i == gate else "palisade_h", q)
	for j in ny:
		_sput("palisade_v", top_left + Vector2(0, j * PALISADE_STEP))
		_sput("palisade_v", top_left + Vector2(nx * PALISADE_STEP, j * PALISADE_STEP))


## Дом правителя: ночью тёплый свет в окнах.
func _chief_house(pos: Vector2, k: float) -> void:
	_sput("chief_house", pos, k)
	for w in CHIEF_WINDOWS:
		var p: Vector2 = pos + (w - STATE_ANCHORS["chief_house"]) * SPRITE_SCALE * k
		_glow(p, WINDOW_GLOW_SIZE, Color(COLOR_WINDOW, 0.65))


## Знамя: древко и полотнище цвета государства (modulate), полотнище колышется.
func _banner(pos: Vector2, color: Color, k := 1.0) -> void:
	var pole := _sput("banner_pole", pos, k)
	var step := rng.randi() % BANNER_CYCLE.size()
	var cloth := _overlay(pole, "banner_cloth_%d" % BANNER_CYCLE[step], color)
	banners.append({"sprite": cloth, "step": step, "timer": rng.randf() * BANNER_FRAME_TIME})


## Серый слой поверх спрайта (полотнище, ленты), окрашенный цветом государства. Дочерний спрайт: та же привязка
## и масштаб, рисуется сразу над основой и сортируется вместе с ней.
func _overlay(base: Sprite2D, file: String, color: Color) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = textures[file]
	s.centered = false
	s.offset = base.offset
	s.modulate = color
	base.add_child(s)
	return s


## Тотем рода с лентами цвета государства.
func _totem(pos: Vector2, color: Color, k := 1.0) -> void:
	_overlay(_sput("totem", pos, k), "totem_ribbons", color)


## Капище: площадка (плоская, в слое троп), идол в середине, два огня в ямах.
func _shrine(center: Vector2, k: float) -> void:
	var g := Sprite2D.new()
	g.texture = textures["shrine_ground"]
	g.position = center
	g.scale = Vector2.ONE * SPRITE_SCALE * k
	path_layer.add_child(g)
	occupied.append(Rect2(center - Vector2(32, 21) * k, Vector2(64, 43) * k))
	var o: Vector2 = STATE_ANCHORS["shrine_ground"]
	_sput("idol", center + (SHRINE_IDOL - o) * SPRITE_SCALE * k, k)
	for f in SHRINE_FIRES:
		_shrine_fire(center + (f - o) * SPRITE_SCALE * k)


## Огонь в яме капища: костёр помельче, со своим мерцанием и светом.
func _shrine_fire(pos: Vector2) -> void:
	_hearth(pos)
	var fire: Dictionary = fires[fires.size() - 1]
	var s: Sprite2D = fire.sprite
	s.scale = Vector2.ONE * SPRITE_SCALE * SHRINE_FIRE_SCALE


# ---------- Ставка вождя союза племён ----------


func _build_chiefdom(o: Vector2) -> void:
	var c := o + Vector2(256, 176)
	_path([c + Vector2(-20, 10), o + Vector2(140, 230), o + Vector2(40, 300), o + Vector2(-10, 330)], PATH_WIDTH)
	_path([c + Vector2(30, -10), o + Vector2(360, 120), o + Vector2(414, 104)], PATH_WIDTH * 0.8)
	_path([c + Vector2(10, 24), o + Vector2(300, 280), o + Vector2(330, 330)], PATH_WIDTH * 0.8)
	_camp_core(c, Vector2(3.6, 2.6), 3)
	_sput("chief_hut", c + Vector2(-4, -36))
	_totem(c + Vector2(34, -30), COLOR_CHIEFDOM)
	_banner(c + Vector2(-40, -30), COLOR_CHIEFDOM, 0.9)
	for p in [Vector2(-92, -20), Vector2(-86, 52), Vector2(0, 82), Vector2(86, 54), Vector2(96, -18)]:
		_put("hut_hide", c + p, rng.randf_range(0.88, 0.98), rng.randf() < 0.5)
	_put("hide_frame", c + Vector2(-40, 60))
	_put("hide_frame", c + Vector2(46, 70), 0.9, true)
	_put("drying_rack", c + Vector2(-140, 10), 0.9)
	_put("bones", c + Vector2(-30, 26))
	_put("brushwood", c + Vector2(24, 26), 0.9)
	_put("sleeper", c + Vector2(-14, 40))
	_walker("hunter", c + Vector2(30, 20), o + Vector2(300, 276))
	_walker("gatherer", o + Vector2(140, 228), c + Vector2(-24, 12))
	# Круг менгиров на холме: площадка капища, камни по кругу, огонь в середине.
	var sc := o + Vector2(420, 72)
	var g := Sprite2D.new()
	g.texture = textures["shrine_ground"]
	g.position = sc
	g.scale = Vector2.ONE * SPRITE_SCALE * 0.9
	path_layer.add_child(g)
	occupied.append(Rect2(sc - Vector2(30, 20), Vector2(60, 40)))
	for p in [Vector2(-17, -6), Vector2(-6, -11), Vector2(7, -11), Vector2(18, -5), Vector2(-15, 7), Vector2(16, 8)]:
		_sput("menhir", sc + p, rng.randf_range(0.85, 1.0), rng.randf() < 0.5)
	_shrine_fire(sc + Vector2(0, 3))
	for i in 9:
		var rp := o + Vector2(rng.randf_range(10, 500), rng.randf_range(10, 310))
		if _is_free(rp) and rp.distance_to(c) > 110.0:
			_put("rock", rp, rng.randf_range(0.6, 1.0))
	for i in 150:
		var p := o + Vector2(rng.randf() * 512.0, rng.randf() * 320.0)
		if _is_free(p):
			_put("grass_dry", p, rng.randf_range(0.8, 1.15), rng.randf() < 0.5)
	_scatter_grass(Rect2(o, Vector2(512, 320)), GRASS_STEPPE, 200, ["poppy"], 10)


# ---------- Каталог ----------


func _build_state_catalog(o: Vector2) -> void:
	var row1 := [
		["chief_house", "дом правителя", 70],
		["chief_hut", "шатёр вождя", 52],
		["idol", "идол", 18],
		["menhir", "менгир", 16],
		["banner", "знамя", 20],
		["totem", "тотем", 24],
		["palisade_gate", "ворота", 30],
		["palisade_h", "частокол", 34],
		["palisade_v", "вдоль стены", 26],
	]
	var x := 14.0
	for it in row1:
		x += it[2] * 0.5
		var p := o + Vector2(x, 108)
		match it[0]:
			"banner":
				_banner(p, CATALOG_COLORS[0])
			"totem":
				_totem(p, CATALOG_COLORS[1])
			"palisade_h", "palisade_gate":
				_sput(it[0], p - Vector2(12, 0))
			"palisade_v":
				_sput(it[0], p - Vector2(0, 30))
			_:
				_sput(it[0], p)
		_world_label(it[1], p + Vector2(0, 9), 6)
		x += it[2] * 0.5 + 12.0
	# Угол крепостицы: как секции сходятся.
	_palisade(o + Vector2(30, 190), 3, 3, 1)
	_world_label("частокол на валу: углы и ворота", o + Vector2(66, 284), 6)
	# Капище целиком.
	_shrine(o + Vector2(210, 236), 1.0)
	_world_label("капище", o + Vector2(210, 270), 6)
	# Знамёна в цветах государств.
	for i in CATALOG_COLORS.size():
		var p := o + Vector2(310 + i * 34, 250)
		_banner(p, CATALOG_COLORS[i], 0.9)
	_world_label("знамёна: цвет государства", o + Vector2(378, 270), 6)
	_scatter_grass(Rect2(o, Vector2(512, 320)), GRASS_MEADOW, 160, [], 0)


## Поставить спрайт набора state: привязка из STATE_ANCHORS (кадры знамени — общая).
func _sput(file: String, pos: Vector2, k := 1.0, flip := false, tint := Color.WHITE) -> Sprite2D:
	return _put(file, pos, k, flip, tint, state_anchor(file))

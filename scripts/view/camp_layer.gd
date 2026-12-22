extends Node2D
## Стоянки родовых общин вблизи, на местности (#116). Только отображение: читает world.people.
##
## Издалека общины — значки (people_layer.gd); когда проступает местность, на клетке стоянки видна
## сама стоянка из графики первых эпох (assets/sprites/early/, правила — README набора):
## вытоптанная площадка, костёр с мерцающим огнём, жилища кругом (число — по численности общины,
## с потолком), навес для сушки и следы деятельности, люди. Днём собирательницы и охотники ходят
## от стоянки и обратно, один-два человека сидят у огня; ночью все у огня или спят у жилищ, костёр светится.
## Вид стоянки — по месту: у воды полуземлянки, в лесу шалаши и чум, на открытом месте только чумы.
## Община перекочевала — на старом месте остаётся остывшее кострище (пока виден пунктир кочевья).
## Деревья и кусты местности на месте стоянки не растут (TerrainChunks.set_clearings).
## Спрайты живут в слое растений местности (сортировка по y вместе с деревьями), площадки — в слое
## следов на земле; координаты — пиксели местности (клетка мира = LAB_CELL_PX).

const DIR := "res://assets/sprites/early/"
const TEX_GLOW := preload("res://assets/sprites/effects/glow.svg")
const PeopleLayer = preload("res://scripts/view/people_layer.gd")

const SPRITE_SCALE := 1.0 / 3.0
## Точка основания спрайта в пикселях SVG (README набора).
const ANCHORS := {
	"shelter_branch": Vector2(45, 77),
	"hut_hide": Vector2(54, 99),
	"pit_house": Vector2(66, 86),
	"hearth": Vector2(24, 46),
	"hearth_cold": Vector2(24, 46),
	"drying_rack": Vector2(54, 77),
	"basket_berries": Vector2(18, 27),
	"basket_empty": Vector2(18, 27),
	"hide_frame": Vector2(33, 67),
	"bones": Vector2(24, 23),
	"brushwood": Vector2(30, 25),
	"gatherer": Vector2(24, 55),
	"hunter": Vector2(24, 55),
	"sitter": Vector2(24, 55),
	"sleeper": Vector2(35, 33),
}

## Сколько людей живёт в одном жилище и сколько людей показывает один спрайт человека; потолки.
const PEOPLE_PER_DWELLING := 6.0
const MAX_DWELLINGS := 8
const PEOPLE_PER_SPRITE := 4.0
const MAX_PEOPLE := 9
const DAY_SITTERS := 2  # днём у огня сидят не больше стольких, остальные ходят
const NIGHT_SITTERS := 3  # ночью у огня сидят столько, остальные спят

## Раскладка стоянки, пиксели местности (как в витрине --early).
const RING_RADIUS := Vector2(48.0, 68.0)  # жилища кругом от костра: от и до
const RING_GROW := 4.0  # на каждое жилище сверх шести круг шире
const RING_SQUASH := 0.78  # круг чуть сплюснут по высоте (вид сверху-сбоку)
const PATCH_SCALE := Vector2(2.4, 2.0)  # площадка camp_patch при одном жилище (масштаб SVG/3)
const PATCH_GROW := Vector2(0.12, 0.08)  # и прибавка на каждое жилище
const PATCH_EDGE := 0.55  # мягкий край площадки прозрачный: до воды проверяем эту долю её размера
const PATCH_EDGE_POINTS := 12
const PATCH_SHRINK := 0.85  # у воды площадка уменьшается шагами…
const PATCH_MIN := 1.7  # …но не меньше этого масштаба
const SITTER_SPOTS := [Vector2(-16, 2), Vector2(15, -1), Vector2(2, -13)]
const WALK_FROM := 22.0  # ходоки идут от края площадки…
const WALK_RANGE := Vector2(1.6, 3.2)  # …в угодья за столько клеток
const WALK_TRIES := 8
const FIRE_FRAME_TIME := 0.12  # смена кадра огня, секунды
const WALK_FPS := 6.0
const WALK_SPEED := 9.0  # пикселей местности в секунду
const FIRE_LIGHT := Vector2(24, 30)  # центр огня в hearth_*.svg
const FIRE_GLOW_PX := 90.0  # пятно света костра ночью, пиксели местности
const COLOR_FIRE := Color("ff9a3c")
const FIRE_GLOW_ALPHA := 0.7

## Стоянки чуть за краем кадра тоже строятся (чтобы не появлялись на виду), клетки.
const VIEW_MARGIN_CELLS := 8
## Где не растут деревья и кусты (пиксели местности): стоянка и старое кострище.
const CLEAR_CAMP := 96.0
const CLEAR_RUIN := 30.0
## Вид стоянки по месту: вода (река, озеро, море) не дальше стольких клеток — «у реки»,
## лесистость клетки не ниже FOREST_CAMP — «в лесу», иначе — «в степи».
const WATER_NEAR := 2
const FOREST_CAMP := 0.3
const STYLE_RIVER := 0
const STYLE_FOREST := 1
const STYLE_STEPPE := 2
## Жилища по виду стоянки (по кругу).
const DWELLINGS := [
	["pit_house", "hut_hide", "pit_house", "shelter_branch"],
	["shelter_branch", "shelter_branch", "hut_hide", "shelter_branch"],
	["hut_hide"],
]

var world
var terrain  # TerrainChunks: слои растений и следов на земле
var cell_px := 8.0  # клетка мира в пикселях мира
var lab_cell_px := 32.0  # клетка мира в пикселях местности
var animate := true  # в кадре скриншота огонь не мерцает и люди стоят (кадр не зависит от времени)
var night := false  # ночь: люди у огня и спят, костёр светится
var glow_gain := 1.0  # сила света костров 0..1 (разгорается в сумерках по циклу дня и ночи, #105)
var sprite_count := 0  # спрайтов стоянок сейчас (жилища, огонь, люди, вещи)

var _close: Node2D  # спрайты стоянок (в слое растений местности)
var _decals: Node2D  # площадки (в слое следов на земле)
var _glow_layer: CanvasLayer  # свет костров: поверх ночного затемнения
var _glow_root: Node2D  # все огни костров; прозрачность — сколько видно местности (гаснут вместе с ней)
## id общины → {cell, counts: Vector2i(жилищ, людей), night, node, patch, glows, fires, walkers, people}
var _camps := {}
## клетка старой стоянки → {node, patch}
var _ruins := {}
var _textures := {}
var _clearings: Array = []  # последний список полян, отданный местности
var _clearings_stamp := Vector3i(-1, -1, -1)  # (день, год, общин), для которых поляны посчитаны
var _time := 0.0
var _anim_rng := RandomNumberGenerator.new()  # разброс мерцания огня (только отображение)


func setup(w, terrain_chunks, world_cell_px: float, terrain_cell_px: float) -> void:
	world = w
	terrain = terrain_chunks
	cell_px = world_cell_px
	lab_cell_px = terrain_cell_px
	_close = Node2D.new()
	_close.y_sort_enabled = true
	terrain.add_sorted(_close)
	_decals = Node2D.new()
	terrain.add_decal(_decals)
	_glow_layer = CanvasLayer.new()
	_glow_layer.follow_viewport_enabled = true
	_glow_layer.visible = false
	add_child(_glow_layer)
	_glow_root = Node2D.new()
	_glow_layer.add_child(_glow_root)


## Сколько жилищ стоит у общины из n человек (хотя бы одно, не больше MAX_DWELLINGS).
static func dwellings_for(n: int) -> int:
	return clampi(int(ceil(n / PEOPLE_PER_DWELLING)), 1, MAX_DWELLINGS)


## Сколько людей видно у стоянки общины из n человек (хотя бы один, не больше MAX_PEOPLE).
static func people_for(n: int) -> int:
	return clampi(int(ceil(n / PEOPLE_PER_SPRITE)), 1, MAX_PEOPLE)


## Включить или выключить ночь: стоянки пересобираются (люди у огня), свет костров.
func set_night(on: bool) -> void:
	night = on
	_glow_layer.visible = on


## Сила света костров 0..1: меняет яркость уже горящих огней.
func set_glow(gain: float) -> void:
	gain = clampf(gain, 0.0, 1.0)
	if is_equal_approx(gain, glow_gain):
		return
	glow_gain = gain
	for camp in _camps.values():
		for f in camp["fires"]:
			if f["glow"] != null:
				(f["glow"] as Sprite2D).modulate.a = FIRE_GLOW_ALPHA * glow_gain


## Камера сдвинулась или прошёл день: какие стоянки держать вблизи.
## blend — сколько видно местности (0 — только карта, 1 — только местность).
func update_view(view: Rect2, _z: float, blend: float) -> void:
	# Свет костров (свой CanvasLayer, поверх затемнения) гаснет вместе с местностью.
	_glow_root.modulate.a = clampf(blend, 0.0, 1.0)
	if blend <= 0.0:
		_clear_all()
		return
	_sync_clearings()
	var area := view.grow(VIEW_MARGIN_CELLS * cell_px)
	var keep := {}
	var ruins := {}
	var lived := _lived_cells()
	for c in world.people.alive_communities():
		if area.has_point((Vector2(c.cell) + Vector2(0.5, 0.5)) * cell_px):
			keep[c.id] = true
			_sync_camp(c)
		if _has_ruin(c, lived) and area.has_point((Vector2(c.prev_cell) + Vector2(0.5, 0.5)) * cell_px):
			ruins[c.prev_cell] = true
	for id in _camps.keys():
		if not keep.has(id):
			_drop_camp(id)
	for cell in ruins:
		if not _ruins.has(cell):
			_ruins[cell] = _build_ruin(cell)
	for cell in _ruins.keys():
		if not ruins.has(cell):
			_drop_ruin(cell)


## Остаётся ли на старом месте общины кострище: перекочевала недавно (пока виден пунктир кочевья)
## и на этом месте сейчас не стоит живая община (lived — клетки живых стоянок, _lived_cells).
func _has_ruin(c, lived: Dictionary) -> bool:
	if c.prev_cell.x < 0 or c.prev_cell == c.cell or lived.has(c.prev_cell):
		return false
	return world.people.year - c.moved_year <= PeopleLayer.TRAIL_YEARS


## Клетки, где сейчас стоят живые общины.
func _lived_cells() -> Dictionary:
	var lived := {}
	for c in world.people.alive_communities():
		lived[c.cell] = true
	return lived


## Стоянка общины c (id) сейчас: {cell, counts, …} или пусто.
func camp_of(c) -> Dictionary:
	return _camps.get(c.id, {})


## Есть ли кострище на клетке cell.
func has_ruin(cell: Vector2i) -> bool:
	return _ruins.has(cell)


func _process(delta: float) -> void:
	if not animate or _camps.is_empty():
		return
	_time += delta
	for camp in _camps.values():
		for f in camp["fires"]:
			f["timer"] -= delta
			if f["timer"] <= 0.0:
				f["frame"] = (f["frame"] + 1) % 3
				f["sprite"].texture = _tex("hearth_%d" % f["frame"])
				f["timer"] = FIRE_FRAME_TIME * _anim_rng.randf_range(0.8, 1.25)  # костры не мигают хором
			if f["glow"] != null:
				var g: Sprite2D = f["glow"]
				g.modulate.a = FIRE_GLOW_ALPHA * glow_gain * (0.88 + 0.12 * sin(_time * 8.0 + f["phase"]))
		for w in camp["walkers"]:
			_walk_step(w, delta)


## --------------------------------------------------------------- поляны в лесу


## Отдать местности поляны всех стоянок и свежих кострищ (меняются только при кочевании и угасании общин,
## то есть с ходом дней: в один и тот же день список не пересчитывается).
func _sync_clearings() -> void:
	var alive: Array = world.people.alive_communities()
	var stamp := Vector3i(world.calendar.total_days, world.people.year, alive.size())
	if stamp == _clearings_stamp:
		return
	_clearings_stamp = stamp
	var lived := _lived_cells()
	var list: Array = []
	for c in alive:
		var p := _cell_center(c.cell)
		list.append(Vector3(p.x, p.y, CLEAR_CAMP))
		if _has_ruin(c, lived):
			var q := _cell_center(c.prev_cell)
			list.append(Vector3(q.x, q.y, CLEAR_RUIN))
	if list != _clearings:
		_clearings = list
		terrain.set_clearings(list)


## --------------------------------------------------------------- стоянка


func _sync_camp(c) -> void:
	var counts := Vector2i(dwellings_for(c.headcount()), people_for(c.headcount()))
	if _camps.has(c.id):
		var camp: Dictionary = _camps[c.id]
		if camp["cell"] == c.cell and camp["counts"] == counts and camp["night"] == night:
			return
		_drop_camp(c.id)
	_camps[c.id] = _build_camp(c, counts)


## Середина клетки мира в пикселях местности.
func _cell_center(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * lab_cell_px


## Вид стоянки на клетке: у воды, в лесу или в степи.
func camp_style(cell: Vector2i) -> int:
	var m = world.map
	for dy in range(-WATER_NEAR, WATER_NEAR + 1):
		for dx in range(-WATER_NEAR, WATER_NEAR + 1):
			var x := cell.x + dx
			var y := cell.y + dy
			if m.in_bounds(x, y) and m.water[m.index(x, y)] != m.WATER_NONE:
				return STYLE_RIVER
	if m.forest[m.index(cell.x, cell.y)] >= FOREST_CAMP:
		return STYLE_FOREST
	return STYLE_STEPPE


func _build_camp(c, counts: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.params.seed_value, c.id, c.cell.x, c.cell.y])
	var center := _cell_center(c.cell)
	var node := Node2D.new()
	node.y_sort_enabled = true
	_close.add_child(node)
	var camp := {
		"cell": c.cell,
		"counts": counts,
		"night": night,
		"node": node,
		"patch": null,
		"glows": [],
		"fires": [],
		"walkers": [],
		"people": 0,
		"dwellings": 0,
	}
	var nd := counts.x
	camp["patch"] = _patch(center, _patch_scale(center, PATCH_SCALE + PATCH_GROW * nd))
	_hearth(camp, center, rng)
	# Жилища кругом, входом к костру (спрайты смотрят вправо: справа от костра — отражены).
	var style := camp_style(c.cell)
	var kinds: Array = DWELLINGS[style]
	var base := rng.randf() * TAU
	var grow := maxf(0.0, nd - 6.0) * RING_GROW
	var doors: Array = []
	for i in nd:
		var ang := base + TAU * i / nd + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(RING_RADIUS.x, RING_RADIUS.y) + grow
		var off := Vector2(cos(ang), sin(ang) * RING_SQUASH) * r
		var p := center + off
		if not _walkable(p):
			p = center + off * 0.7
			if not _walkable(p):
				continue
		_put(node, kinds[i % kinds.size()], p, rng.randf_range(0.9, 1.0), off.x > 0.0)
		camp["dwellings"] += 1
		doors.append(center + off * 0.72)
	# Навес для сушки и следы деятельности — между жилищами и костром.
	var things := ["brushwood", "basket_berries", "bones"]
	if nd >= 2:
		things.push_front("drying_rack")
	things.append("hide_frame")
	if style == STYLE_STEPPE:
		things.append("hide_frame")
	if nd >= 4:
		things.append("basket_empty")
	for j in things.size():
		var ang := base + TAU * (j + 0.5) / things.size()
		var r := RING_RADIUS.x * (0.8 if things[j] == "drying_rack" else rng.randf_range(0.4, 0.62))
		var p := center + Vector2(cos(ang), sin(ang) * RING_SQUASH) * r
		if _walkable(p):
			_put(node, things[j], p, rng.randf_range(0.85, 1.0), rng.randf() < 0.5)
	_place_people(camp, center, counts.y, doors, rng)
	return camp


## Люди стоянки: днём сидят у огня и ходят в угодья, ночью сидят у огня и спят у жилищ.
func _place_people(camp: Dictionary, center: Vector2, n: int, doors: Array, rng: RandomNumberGenerator) -> void:
	var node: Node2D = camp["node"]
	# Ночью у огня NIGHT_SITTERS, днём DAY_SITTERS, но хоть один человек ходит (если людей больше одного).
	var sitters := mini(n, NIGHT_SITTERS) if night else clampi(n - 1, 1, DAY_SITTERS)
	for i in sitters:
		var off: Vector2 = SITTER_SPOTS[i]
		_put(node, "sitter", center + off, 1.0, off.x > 0.0)
	camp["people"] += sitters
	for i in range(sitters, n):
		if night:
			var at: Vector2 = doors[i % doors.size()] if not doors.is_empty() else center + Vector2(0, 24)
			at += Vector2(rng.randf_range(-6, 6), rng.randf_range(-3, 3))
			_put(node, "sleeper", at, rng.randf_range(0.9, 1.0), rng.randf() < 0.5)
			camp["people"] += 1
			continue
		var kind := "gatherer" if i % 2 == 0 else "hunter"
		var ang := rng.randf() * TAU
		var a := center + Vector2(cos(ang), sin(ang) * RING_SQUASH) * WALK_FROM
		var b := a
		for t in WALK_TRIES:
			var q := (
				center
				+ Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(WALK_RANGE.x, WALK_RANGE.y) * lab_cell_px
			)
			if _walkable(q):
				b = q
				break
		var w := {
			"kind": kind,
			"a": a,
			"b": b,
			"t": rng.randf(),
			"dir": 1.0 if rng.randf() < 0.5 else -1.0,
			"frame": rng.randi() % 3,
			"frame_timer": rng.randf() / WALK_FPS,
		}
		w["sprite"] = _put(node, kind + "_walk_%d" % w["frame"], a.lerp(b, w["t"]), 1.0, false, ANCHORS[kind])
		_face_walker(w)
		camp["walkers"].append(w)
		camp["people"] += 1


## Костёр с огнём из трёх кадров и светом (виден ночью).
func _hearth(camp: Dictionary, pos: Vector2, rng: RandomNumberGenerator) -> void:
	var frame := rng.randi() % 3
	var s := _put(camp["node"], "hearth_%d" % frame, pos, 1.0, false, ANCHORS["hearth"])
	var g := _glow(pos + (FIRE_LIGHT - ANCHORS["hearth"]) * SPRITE_SCALE)
	camp["glows"].append(g)
	(
		camp["fires"]
		. append(
			{
				"sprite": s,
				"frame": frame,
				"glow": g,
				"timer": rng.randf() * FIRE_FRAME_TIME,
				"phase": rng.randf() * TAU,
			}
		)
	)


## Остывшее кострище на старом месте стоянки.
func _build_ruin(cell: Vector2i) -> Dictionary:
	var p := _cell_center(cell)
	var node := Node2D.new()
	_close.add_child(node)
	_put(node, "hearth_cold", p, 1.0, false)
	return {"node": node, "patch": _patch(p, PATCH_SCALE * 0.6)}


func _drop_camp(id) -> void:
	var camp: Dictionary = _camps[id]
	sprite_count -= camp["node"].get_child_count()
	_free_node(camp["node"])
	_free_node(camp["patch"])
	for g in camp["glows"]:
		_free_node(g)
	_camps.erase(id)


func _drop_ruin(cell: Vector2i) -> void:
	var r: Dictionary = _ruins[cell]
	sprite_count -= r["node"].get_child_count()
	_free_node(r["node"])
	_free_node(r["patch"])
	_ruins.erase(cell)


func _clear_all() -> void:
	for id in _camps.keys():
		_drop_camp(id)
	for cell in _ruins.keys():
		_drop_ruin(cell)


func _free_node(n: Node) -> void:
	n.get_parent().remove_child(n)
	n.free()  # стоянка ушла из кадра: освобождаем сразу (как участки местности)


## --------------------------------------------------------------- спрайты


## Поставить спрайт так, чтобы точка привязки попала в pos (пиксели местности).
func _put(parent: Node2D, kind: String, pos: Vector2, k := 1.0, flip := false, anchor := Vector2(-1, -1)) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex(kind)
	s.centered = false
	s.offset = -(anchor if anchor.x >= 0.0 else ANCHORS[kind])
	s.position = pos
	s.scale = Vector2(SPRITE_SCALE * k * (-1.0 if flip else 1.0), SPRITE_SCALE * k)
	parent.add_child(s)
	sprite_count += 1
	return s


## Вытоптанная площадка: в слое следов на земле, под всеми спрайтами.
func _patch(center: Vector2, k: Vector2) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = _tex("camp_patch")
	s.position = center
	s.scale = k * SPRITE_SCALE
	_decals.add_child(s)
	return s


## Площадка не заходит в воду: у берега она меньше (край проверяется по PATCH_EDGE_POINTS точкам).
func _patch_scale(center: Vector2, k: Vector2) -> Vector2:
	var half := _tex("camp_patch").get_size() * SPRITE_SCALE * 0.5 * PATCH_EDGE
	while k.x > PATCH_MIN:
		var dry := true
		for i in PATCH_EDGE_POINTS:
			var ang := TAU * i / PATCH_EDGE_POINTS
			if not _walkable(center + Vector2(cos(ang) * half.x * k.x, sin(ang) * half.y * k.y)):
				dry = false
				break
		if dry:
			break
		k *= PATCH_SHRINK
	return k


## Свет костра (сложение цветов) в слое света над ночным затемнением, в координатах мира.
func _glow(pos: Vector2) -> Sprite2D:
	var g := Sprite2D.new()
	g.texture = TEX_GLOW
	var k: float = terrain.scale.x
	g.position = pos * k
	g.scale = Vector2.ONE * FIRE_GLOW_PX * k / TEX_GLOW.get_size().x
	g.modulate = Color(COLOR_FIRE, FIRE_GLOW_ALPHA * glow_gain)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = m
	_glow_root.add_child(g)
	return g


## Шаг ходока: от стоянки в угодья и обратно, смотрит по ходу, кадры шага по кругу.
func _walk_step(w: Dictionary, delta: float) -> void:
	var a: Vector2 = w["a"]
	var b: Vector2 = w["b"]
	var length := maxf(a.distance_to(b), 1.0)
	w["t"] = clampf(w["t"] + w["dir"] * WALK_SPEED * delta / length, 0.0, 1.0)
	if w["t"] >= 1.0 or w["t"] <= 0.0:
		w["dir"] = -w["dir"]
		_face_walker(w)
	var s: Sprite2D = w["sprite"]
	s.position = a.lerp(b, w["t"])
	w["frame_timer"] -= delta
	if w["frame_timer"] <= 0.0:
		w["frame"] = (w["frame"] + 1) % 3
		w["frame_timer"] = 1.0 / WALK_FPS
		s.texture = _tex("%s_walk_%d" % [w["kind"], w["frame"]])


func _face_walker(w: Dictionary) -> void:
	var s: Sprite2D = w["sprite"]
	var right: bool = (w["b"].x - w["a"].x) * w["dir"] >= 0.0
	s.scale.x = absf(s.scale.x) * (1.0 if right else -1.0)


## Можно ли стоять в точке p (пиксели местности): суша без рек и озёр.
func _walkable(p: Vector2) -> bool:
	var m = world.map
	var x := floori(p.x / lab_cell_px)
	var y := floori(p.y / lab_cell_px)
	return m.in_bounds(x, y) and m.water[m.index(x, y)] == m.WATER_NONE


func _tex(kind: String) -> Texture2D:
	if not _textures.has(kind):
		_textures[kind] = load(DIR + kind + ".svg")
	return _textures[kind]

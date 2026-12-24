extends Node2D
## Животные на карте мира (этап F, #35). Только отображение: численность читается из world.animals.
##
## Издалека — значки на карте в глубине суши каждого участка, не в море (#96)
## (artist: assets/sprites/animals/map_*.svg):
## зелёный — стадо травоядных (олени и зайцы), красный — стая хищников (волки и медведи), под значком — число.
## Значки всегда 24 px на экране и гаснут, когда проступает местность.
## Вблизи (на местности) — отдельные звери: их число по численности популяции участка (один спрайт
## на ANIMALS_PER_SPRITE зверей), стада и стаи держатся группами, бродят, щиплют траву, медведь зимой спит.
## Звери вблизи живут в слое растений местности (TerrainChunks.add_sorted), чтобы прятаться за деревьями.

const Animals = preload("res://scripts/sim/animals.gd")
const RegionCenter = preload("res://scripts/sim/region_center.gd")

const ANIMAL_DIR := "res://assets/sprites/animals/"
const ICON_HERD := preload("res://assets/sprites/animals/map_herd.svg")
const ICON_PACK := preload("res://assets/sprites/animals/map_pack.svg")

const ICON_PX := 24.0  # значок на экране
const ICON_GAP_PX := 3.0  # зазор между значками стада и стаи
const ICON_FONT := 11  # число под значком
const ICON_TEXT := Color("fff4d6")
const ICON_OUTLINE := Color(0, 0, 0, 0.8)
const ICON_OUTLINE_PX := 3
## Значки проступают при приближении: на карте целиком их нет (сетка значков закрыла бы карту),
## с ICONS_FROM они появляются, к ICONS_FULL видны полностью (масштаб камеры).
const ICONS_FROM := 0.5
const ICONS_FULL := 0.7
const RESERVE_ALPHA := 0.3  # с такой прозрачности значки занимают место, и подписи их обходят (#119)

## Звери вблизи. Спрайты — как у растений местности: SVG в 3 раза крупнее, привязка — точка под ногами.
const SPRITE_SCALE := 1.0 / 3.0
const ANCHORS := [Vector2(39, 72), Vector2(24, 40), Vector2(33, 50), Vector2(42, 63)]  # по номерам видов
const IDS := ["deer", "hare", "wolf", "bear"]
const WALK_FRAMES := [3, 2, 3, 3]  # кадров шага (walk_0…)
const WALK_FPS := [6.0, 5.0, 7.0, 4.5]  # кадров шага в секунду
const WALK_SPEED := [9.0, 14.0, 12.0, 6.0]  # пикселей местности в секунду
const IDLE_FRAME := ["eat", "eat", "sleep", "stand"]  # чем зверь занят на месте (кроме «стоит»)
const IDLE_CHANCE := [0.6, 0.6, 0.3, 0.0]  # как часто зверь на месте занят этим, а не просто стоит
## Сколько зверей популяции показывает один спрайт и сколько спрайтов вида в участке самое большее.
const ANIMALS_PER_SPRITE := [25.0, 150.0, 2.0, 1.0]
const MAX_SPRITES := [10, 8, 6, 3]
## Размер группы: олени и волки держатся стадом и стаей, зайцы — по двое-трое, медведи — поодиночке.
const GROUP_SIZE := [5, 3, 6, 1]
const GROUP_RADIUS := [2.0, 1.5, 1.5, 0.0]  # разброс группы вокруг её центра, клетки
const WANDER_CELLS := 1.5  # как далеко зверь отходит от центра группы, клетки
const IDLE_TIME := Vector2(2.0, 6.0)  # сколько секунд зверь стоит или ест
const HABITAT_MIN := 0.3  # центр группы — в клетке с такой пригодностью биома для вида (медведь — не в степи)
const PLACE_TRIES := 40  # попыток найти клетку для центра группы
## Первую треть попыток центр группы ищется на опушках и полянах (лесистость ниже этой):
## в густом лесу звери скрыты кронами, а пасутся и охотятся звери чаще на открытом месте.
## Последнюю треть годится любая клетка, где вид вообще живёт (участок, где весь биом подходит плохо).
const CLEARING_FOREST := 0.6
const VIEW_MARGIN_CELLS := 8  # участки чуть за краем кадра тоже заселяются (чтобы звери не появлялись на виду)
## Численность сменилась (новый месяц): оставшиеся звери не трогаются, новые приходят к своему месту
## издалека, лишние уходят и пропадают (#83). Расстояния — в клетках.
const ENTER_CELLS := 3.0
const LEAVE_CELLS := 3.0
const LEAVE_TRIES := 6  # попыток найти сухую точку, куда уйти (иначе зверь пропадает сразу)
## Дикие звери держатся в стороне от людей (#163): не встают и не бродят ближе стольких клеток от клетки общины —
## стоянка (круг жилищ, костёр может отойти от середины клетки) и поселение (ещё делянки за плетнём).
const CAMP_KEEP_CELLS := 5.0
const SETTLEMENT_KEEP_CELLS := 7.0

var world
var terrain  # TerrainChunks: в его слой растений ставим зверей вблизи
var cell_px := 8.0  # клетка мира в пикселях мира
var lab_cell_px := 32.0  # клетка мира в пикселях местности
var animate := true  # в кадре скриншота звери не двигаются (кадр не зависит от времени)
var icon_alpha := 1.0  # прозрачность значков (гаснут вблизи)
var sprite_count := 0  # зверей вблизи сейчас
## Места на экране, под которыми значки стад не рисуются (названия государств на политической карте, #178).
var hide_under: Array = []

var _view := Rect2()
var _zoom := 1.0
var _close: Node2D  # звери вблизи (в координатах местности, сортировка по y вместе с растениями)
## Участок Vector2i → {node, counts, species: [звери каждого вида по порядку расстановки],
## animals: [все звери участка, и уходящие: {sprite, s, home, target, state, timer, frame, leaving}]}.
var _groups := {}
var _textures := {}
var _icon_cells := {}  # участок Vector2i → точка значка в клетках (суша не меняется — считаем один раз)
## Округа людей: участок Vector2i → [Vector3(x, y, радиус) в клетках] общин, чья округа задевает участок.
var _people_zones := {}
var _people_key := -1  # по каким общинам собрана _people_zones (хэш клеток)


func setup(w, terrain_chunks, world_cell_px: float, terrain_cell_px: float) -> void:
	world = w
	terrain = terrain_chunks
	cell_px = world_cell_px
	lab_cell_px = terrain_cell_px
	_close = Node2D.new()
	_close.y_sort_enabled = true
	terrain.add_sorted(_close)


## Камера сдвинулась или месяц сменился: какие значки рисовать и каких зверей держать вблизи.
## blend — сколько видно местности (0 — только карта, 1 — только местность).
func update_view(view: Rect2, z: float, blend: float) -> void:
	_view = view
	_zoom = z
	icon_alpha = icons_alpha(z, blend)
	visible = icon_alpha > 0.0
	queue_redraw()
	if blend <= 0.0:
		_clear_close()
		return
	if sync_people():
		# Общины сменились: звери, чьё место теперь в округе людей, расставляются заново.
		for key in _groups.keys():
			for an in _groups[key]["animals"]:
				if near_people(an["home"] / lab_cell_px):
					_drop_group(key)
					break
	var m = world.map
	var margin := VIEW_MARGIN_CELLS * cell_px
	var r := view.grow(margin)
	var step: float = m.chunk_size * cell_px
	var x0 := maxi(0, int(floor(r.position.x / step)))
	var y0 := maxi(0, int(floor(r.position.y / step)))
	var x1 := mini(m.chunks_x - 1, int(floor(r.end.x / step)))
	var y1 := mini(m.chunks_y - 1, int(floor(r.end.y / step)))
	var keep := {}
	for cy in range(y0, y1 + 1):
		for cx in range(x0, x1 + 1):
			var key := Vector2i(cx, cy)
			keep[key] = true
			_sync_group(key)
	for key in _groups.keys():
		if not keep.has(key):
			_drop_group(key)


func _process(delta: float) -> void:
	if not animate or _groups.is_empty():
		return
	for g in _groups.values():
		var sleeping_bears: bool = world.animals.is_sleeping(Animals.BEAR, g["chunk"])
		var gone: Array = []
		for a in g["animals"]:
			if _step_animal(a, delta, sleeping_bears):
				gone.append(a)  # ушедший зверь дошёл до своей точки
		for a in gone:
			_remove_animal(g, a)


## --------------------------------------------------------------- значки карты


func _draw() -> void:
	if icon_alpha <= 0.0:
		return
	var a = world.animals
	var m = world.map
	var step: float = m.chunk_size * cell_px
	var k := 1.0 / maxf(_zoom, 0.001)  # пиксель экрана в пикселях мира
	var font := ThemeDB.fallback_font
	var tint := Color(1, 1, 1, icon_alpha)
	var text_color := Color(ICON_TEXT, icon_alpha)
	var outline := Color(ICON_OUTLINE, ICON_OUTLINE.a * icon_alpha)
	var view := get_viewport().get_canvas_transform() if is_inside_tree() else Transform2D()
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			# Сначала грубо по рамке участка: точка значка всегда внутри неё.
			var box := Rect2(cx * step, cy * step, step, step)
			if not _view.grow(ICON_PX * k * 2.0).intersects(box):
				continue
			var herd: int = a.count(Animals.DEER, cx, cy) + a.count(Animals.HARE, cx, cy)
			var pack: int = a.count(Animals.WOLF, cx, cy) + a.count(Animals.BEAR, cx, cy)
			if herd <= 0 and pack <= 0:
				continue
			var center := icon_cell(Vector2i(cx, cy)) * cell_px
			if not _view.grow(ICON_PX * k * 2.0).has_point(center):
				continue
			var icons := []
			if herd > 0:
				icons.append([ICON_HERD, herd])
			if pack > 0:
				icons.append([ICON_PACK, pack])
			var texts: PackedStringArray = []
			var slots := PackedFloat32Array()
			var w := _icon_slots(icons, font, texts, slots)
			if hidden_at(icon_rect(view * center, w, font)):
				continue  # значок с числами лёг бы под название государства — текст на текст не кладём
			draw_set_transform(center, 0.0, Vector2(k, k))
			var x := -w * 0.5
			for j in icons.size():
				var slot: float = slots[j]
				draw_texture_rect(
					icons[j][0], Rect2(x + (slot - ICON_PX) * 0.5, -ICON_PX * 0.5, ICON_PX, ICON_PX), false, tint
				)
				var size := font.get_string_size(texts[j], HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT)
				var base := Vector2(x + (slot - size.x) * 0.5, ICON_PX * 0.5 + font.get_ascent(ICON_FONT))
				draw_string_outline(
					font, base, texts[j], HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, ICON_OUTLINE_PX, outline
				)
				draw_string(font, base, texts[j], HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT, text_color)
				x += slot + ICON_GAP_PX
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Место под значки участка: по ширине значка или числа под ним (большие числа шире значка).
## Заполняет texts (числа) и slots (ширина места каждого значка), возвращает общую ширину в пикселях экрана.
func _icon_slots(icons: Array, font: Font, texts: PackedStringArray, slots: PackedFloat32Array) -> float:
	var w := -ICON_GAP_PX
	for icon in icons:
		var text := short_number(icon[1])
		texts.append(text)
		slots.append(maxf(ICON_PX, font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, ICON_FONT).x))
		w += slots[slots.size() - 1] + ICON_GAP_PX
	return w


## Прямоугольники значков с числами на экране (view — преобразование камеры) — их место занято
## для подписей карты (#119). Пока значки едва проступают (icon_alpha < RESERVE_ALPHA), места не занимают.
func icon_rects(view: Transform2D, screen: Rect2) -> Array:
	var out: Array = []
	if icon_alpha < RESERVE_ALPHA:
		return out
	var a = world.animals
	var m = world.map
	var font := ThemeDB.fallback_font
	var area := screen.grow(ICON_PX * 2.0)
	for cy in m.chunks_y:
		for cx in m.chunks_x:
			var herd: int = a.count(Animals.DEER, cx, cy) + a.count(Animals.HARE, cx, cy)
			var pack: int = a.count(Animals.WOLF, cx, cy) + a.count(Animals.BEAR, cx, cy)
			if herd <= 0 and pack <= 0:
				continue
			var p: Vector2 = view * (icon_cell(Vector2i(cx, cy)) * cell_px)
			if not area.has_point(p):
				continue
			var icons := []
			if herd > 0:
				icons.append([ICON_HERD, herd])
			if pack > 0:
				icons.append([ICON_PACK, pack])
			var w := _icon_slots(icons, font, PackedStringArray(), PackedFloat32Array())
			out.append(icon_rect(p, w, font))
	return out


## Прямоугольник значков участка на экране: середина значков в точке p, ширина w, под значками — числа.
static func icon_rect(p: Vector2, w: float, font: Font) -> Rect2:
	var h := ICON_PX + font.get_height(ICON_FONT)
	return Rect2(p.x - w * 0.5, p.y - ICON_PX * 0.5, w, h)


## Значки на месте r (экран) скрыты: место занято названием государства (hide_under).
func hidden_at(r: Rect2) -> bool:
	for u in hide_under:
		if r.intersects(u):
			return true
	return false


## Названия государств легли на места rects: значки стад под ними не рисуются (#178).
func set_hide_under(rects: Array) -> void:
	if rects != hide_under:
		hide_under = rects.duplicate()
		queue_redraw()


## Где стоит значок участка (в клетках мира, середина клетки): самая глубокая клетка суши участка —
## дальше всего от моря, озёр и края участка. Суши без воды нет (одни реки) — любая клетка не в море
## и не в озере; совсем нет суши — центр участка.
func icon_cell(key: Vector2i) -> Vector2:
	if _icon_cells.has(key):
		return _icon_cells[key]
	var m = world.map
	var r: Rect2i = m.chunk_rect(key.x, key.y)
	var dry := PackedInt32Array()
	var banks := PackedInt32Array()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i: int = m.index(x, y)
			var wt: int = m.water[i]
			if wt == m.WATER_NONE:
				dry.append(i)
			elif (wt & (m.WATER_SEA | m.WATER_LAKE)) == 0:
				banks.append(i)
	var p := Vector2(r.get_center())
	if not dry.is_empty():
		p = RegionCenter.deepest_cell(dry, m.width)
	elif not banks.is_empty():
		p = RegionCenter.deepest_cell(banks, m.width)
	_icon_cells[key] = p
	return p


## Прозрачность значков на масштабе z: проступают при приближении, гаснут, когда видна местность (blend).
static func icons_alpha(z: float, blend: float) -> float:
	return smoothstep(ICONS_FROM, ICONS_FULL, z) * (1.0 - blend)


## Число под значком: 950, 1,2 тыс., 2 тыс., 12 тыс.
## До 10 тыс. — с десятыми (округление до сотен; «,0» не пишем), дальше — целые тысячи.
static func short_number(n: int) -> String:
	if n < 1000:
		return str(n)
	var tenths := roundi(n / 100.0)  # тысячи с десятыми, ×10
	if tenths < 100:
		if tenths % 10 == 0:
			return "%d тыс." % (tenths / 10)
		return "%d,%d тыс." % [tenths / 10, tenths % 10]
	return "%d тыс." % maxi(n / 1000, 10)


## --------------------------------------------------------------- звери вблизи


## Сколько спрайтов вида s показать при численности n.
static func sprites_for(s: int, n: float) -> int:
	if n < 0.5:
		return 0
	return clampi(int(ceil(n / ANIMALS_PER_SPRITE[s])), 1, MAX_SPRITES[s])


## Участок держит столько зверей, сколько сейчас по численности. Расстановка детерминированная и
## «с продолжением»: первые n зверей вида всегда те же, поэтому при смене числа меняется только хвост —
## новые приходят, лишние уходят, остальные продолжают своё (#83).
func _sync_group(key: Vector2i) -> void:
	var a = world.animals
	var counts := PackedInt32Array()
	for s in a.species_count():
		counts.append(sprites_for(s, a.population(s, a.chunk_index(key.x, key.y))))
	if _groups.has(key) and _groups[key]["counts"] == counts:
		return
	var fresh := not _groups.has(key)
	if fresh:
		var node := Node2D.new()
		node.y_sort_enabled = true
		_close.add_child(node)
		var species: Array = []
		for s in counts.size():
			species.append([])
		_groups[key] = {
			"node": node,
			"counts": PackedInt32Array(),
			"species": species,
			"animals": [],
			"chunk": a.chunk_index(key.x, key.y),
		}
	var g: Dictionary = _groups[key]
	for s in counts.size():
		var have: Array = g["species"][s]
		var n := counts[s]
		if n < have.size():
			for i in range(have.size() - 1, n - 1, -1):
				_leave(g, have[i])
			have.resize(n)
		elif n > have.size():
			var specs := _place_species(key, s, n)
			for i in range(have.size(), specs.size()):
				var an := _make_animal(s, specs[i], g["node"], fresh or not animate, a.is_sleeping(s, g["chunk"]))
				have.append(an)
				g["animals"].append(an)
				sprite_count += 1
	g["counts"] = counts


func _drop_group(key: Vector2i) -> void:
	if not _groups.has(key):
		return
	var g: Dictionary = _groups[key]
	sprite_count -= g["animals"].size()
	var node: Node2D = g["node"]
	node.get_parent().remove_child(node)
	node.free()  # участок ушёл из кадра: освобождаем сразу (как участки местности)
	_groups.erase(key)


func _clear_close() -> void:
	for key in _groups.keys():
		_drop_group(key)


## Зверь лишний: уходит прочь от центра группы и пропадает (в кадре скриншота — сразу).
func _leave(g: Dictionary, an: Dictionary) -> void:
	var sp: Sprite2D = an["sprite"]
	var r := _rng_of(an)
	var to := Vector2.ZERO
	if animate:
		for t in LEAVE_TRIES:
			var p: Vector2 = sp.position + Vector2.from_angle(r.randf() * TAU) * LEAVE_CELLS * lab_cell_px
			if _walkable(p):
				to = p
				break
	if to == Vector2.ZERO:
		_remove_animal(g, an)
		return
	an["leaving"] = true
	an["target"] = to
	an["state"] = "walk"
	an["frame_t"] = 0.0
	_face(sp, to)


func _remove_animal(g: Dictionary, an: Dictionary) -> void:
	g["animals"].erase(an)
	sprite_count -= 1
	var sp: Sprite2D = an["sprite"]
	sp.get_parent().remove_child(sp)
	sp.free()


## Где встанут первые n зверей вида s в участке: группами вокруг подходящих клеток.
## Тем же генератором при любом n: первые звери при n и при n + k одни и те же.
func _place_species(key: Vector2i, s: int, n: int) -> Array:
	var out: Array = []
	if n <= 0:
		return out
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.params.seed_value, key.x, key.y, s])  # как в first_group_cell
	var left := n
	while left > 0:
		var center := _find_cell(key, s, rng)
		if center.x < 0:
			return out  # подходящих клеток нет
		var size := mini(left, GROUP_SIZE[s])
		left -= size
		for i in size:
			var off: Vector2 = Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * GROUP_RADIUS[s]
			var home: Vector2 = (center + off) * lab_cell_px
			if not _walkable(home):
				home = center * lab_cell_px
			(
				out
				. append(
					{
						"home": home,
						"flip": -1.0 if rng.randf() < 0.5 else 1.0,
						"pose": IDLE_FRAME[s] if rng.randf() < IDLE_CHANCE[s] else "stand",
						"timer": rng.randf_range(0.0, IDLE_TIME.y),
						"rng": rng.randi(),
					}
				)
			)
	return out


## Собрать округа людей по живым общинам, если они сменились. true — сменились.
func sync_people() -> bool:
	var cells: Array = []
	for c in world.people.alive_communities():
		cells.append(Vector3i(c.cell.x, c.cell.y, 1 if c.settlement != null else 0))
	var key := hash(cells)
	if key == _people_key:
		return false
	_people_key = key
	_people_zones.clear()
	var m = world.map
	for v in cells:
		var r: float = SETTLEMENT_KEEP_CELLS if v.z == 1 else CAMP_KEEP_CELLS
		var zone := Vector3(v.x + 0.5, v.y + 0.5, r)
		var a: Vector2i = m.chunk_of(clampi(floori(v.x - r), 0, m.width - 1), clampi(floori(v.y - r), 0, m.height - 1))
		var b: Vector2i = m.chunk_of(clampi(ceili(v.x + r), 0, m.width - 1), clampi(ceili(v.y + r), 0, m.height - 1))
		for cy in range(a.y, b.y + 1):
			for cx in range(a.x, b.x + 1):
				var k := Vector2i(cx, cy)
				if not _people_zones.has(k):
					_people_zones[k] = []
				_people_zones[k].append(zone)
	return true


## В округе ли людей точка p (в клетках мира, дробных).
func near_people(p: Vector2) -> bool:
	var m = world.map
	if not m.in_bounds(floori(p.x), floori(p.y)):
		return false
	var zones = _people_zones.get(m.chunk_of(floori(p.x), floori(p.y)))
	if zones == null:
		return false
	for z in zones:
		if p.distance_squared_to(Vector2(z.x, z.y)) < z.z * z.z:
			return true
	return false


## Клетка участка, подходящая виду (суша без воды, биом с пригодностью не ниже HABITAT_MIN, вдали от людей):
## середина клетки.
## Если такой нет — (-1, -1).
func _find_cell(key: Vector2i, s: int, rng: RandomNumberGenerator) -> Vector2:
	var m = world.map
	var r: Rect2i = m.chunk_rect(key.x, key.y)
	for t in PLACE_TRIES:
		var x := r.position.x + rng.randi_range(0, r.size.x - 1)
		var y := r.position.y + rng.randi_range(0, r.size.y - 1)
		var i: int = m.index(x, y)
		if m.water[i] != m.WATER_NONE or near_people(Vector2(x + 0.5, y + 0.5)):
			continue
		var phase := t * 3 / PLACE_TRIES  # 0 — поляны, 1 — подходящий биом, 2 — любой, где вид живёт
		if phase == 0 and m.forest[i] >= CLEARING_FOREST:
			continue
		var hab: float = Animals.SPECIES[s]["habitat"][m.biome[i]]
		if hab >= HABITAT_MIN or (phase == 2 and hab > 0.0):
			return Vector2(x + 0.5, y + 0.5)
	return Vector2(-1, -1)


## Клетка, где встаёт первая группа вида s в участке key (там же, где её поставит _place_species):
## для кадра --focus=animals. (-1, -1), если вида там нет или места ему нет.
func first_group_cell(key: Vector2i, s: int) -> Vector2i:
	sync_people()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([world.params.seed_value, key.x, key.y, s])
	var c := _find_cell(key, s, rng)
	return Vector2i(c) if c.x >= 0 else Vector2i(-1, -1)


## Можно ли зверю стоять в точке p (пиксели местности): суша без рек и озёр, не в округе людей.
func _walkable(p: Vector2) -> bool:
	var m = world.map
	var x := floori(p.x / lab_cell_px)
	var y := floori(p.y / lab_cell_px)
	return m.in_bounds(x, y) and m.water[m.index(x, y)] == m.WATER_NONE and not near_people(p / lab_cell_px)


## Зверь по месту spec из _place_species. at_home — сразу на месте (участок только что появился у кадра
## или кадр скриншота), иначе приходит к нему издалека. sleeping — медведь участка сейчас спит.
func _make_animal(s: int, spec: Dictionary, node: Node2D, at_home: bool, sleeping: bool) -> Dictionary:
	var home: Vector2 = spec["home"]
	var sp := Sprite2D.new()
	sp.centered = false
	sp.offset = -ANCHORS[s]
	sp.position = home
	sp.scale = Vector2(SPRITE_SCALE * spec["flip"], SPRITE_SCALE)
	var a := {
		"sprite": sp,
		"s": s,
		"home": home,
		"target": home,
		"state": "idle",
		"pose": spec["pose"],
		"timer": spec["timer"],
		"frame": 0,
		"frame_t": 0.0,
		"rng": spec["rng"],
		"leaving": false,
	}
	if not at_home:
		var r := _rng_of(a)
		var from: Vector2 = home + Vector2.from_angle(r.randf() * TAU) * ENTER_CELLS * lab_cell_px
		if _walkable(from):
			sp.position = from
			a["state"] = "walk"
			_face(sp, home)
	var pose := "walk_0" if a["state"] == "walk" else _pose(a, sleeping)
	sp.texture = _tex(s, pose)
	node.add_child(sp)
	return a


## Кадр зверя на месте: спящий медведь зимой, иначе его поза.
func _pose(a: Dictionary, sleeping: bool) -> String:
	if sleeping:
		return "sleep"
	return a["pose"]


## Один шаг жизни зверя вблизи: стоит или ест, потом идёт к новой точке около центра группы.
func _step_animal(a: Dictionary, delta: float, sleeping_bears: bool) -> bool:
	var s: int = a["s"]
	var sp: Sprite2D = a["sprite"]
	if a["leaving"]:
		return _walk(a, delta)
	if s == Animals.BEAR and sleeping_bears and a["state"] != "walk":
		if a["state"] != "sleep":
			a["state"] = "sleep"
			sp.texture = _tex(s, "sleep")
		return false
	if a["state"] == "sleep":
		a["state"] = "idle"
		a["timer"] = 0.0
	if a["state"] == "idle":
		a["timer"] -= delta
		if a["timer"] <= 0.0:
			_pick_target(a)
		return false
	if _walk(a, delta):
		a["state"] = "idle"
		var r := _rng_of(a)
		a["pose"] = IDLE_FRAME[s] if r.randf() < IDLE_CHANCE[s] else "stand"
		a["timer"] = r.randf_range(IDLE_TIME.x, IDLE_TIME.y)
		sp.texture = _tex(s, a["pose"])
	return false


## Шаг к цели с кадрами ходьбы. true — дошёл.
func _walk(a: Dictionary, delta: float) -> bool:
	var s: int = a["s"]
	var sp: Sprite2D = a["sprite"]
	var to: Vector2 = a["target"] - sp.position
	var dist: float = WALK_SPEED[s] * delta
	if to.length() <= dist:
		sp.position = a["target"]
		return true
	sp.position += to.normalized() * dist
	a["frame_t"] += delta
	var period: float = 1.0 / WALK_FPS[s]
	if a["frame_t"] >= period:
		a["frame_t"] = fmod(a["frame_t"], period)
		a["frame"] = (a["frame"] + 1) % WALK_FRAMES[s]
		sp.texture = _tex(s, "walk_%d" % a["frame"])
	return false


func _pick_target(a: Dictionary) -> void:
	var r := _rng_of(a)
	var sp: Sprite2D = a["sprite"]
	var t: Vector2 = a["home"] + Vector2(r.randf_range(-1, 1), r.randf_range(-1, 1)) * WANDER_CELLS * lab_cell_px
	if not _walkable(t):
		t = a["home"]
	a["target"] = t
	a["state"] = "walk"
	_face(sp, t)


## Повернуть спрайт мордой к точке t.
func _face(sp: Sprite2D, t: Vector2) -> void:
	var dir := signf(t.x - sp.position.x)
	if dir != 0.0:
		sp.scale.x = absf(sp.scale.x) * dir


## Генератор зверя: своё зерно, сдвигается при каждом вызове (поведение не зависит от других зверей).
func _rng_of(a: Dictionary) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = a["rng"]
	a["rng"] = r.randi()
	return r


func _tex(s: int, frame: String) -> Texture2D:
	var key: String = IDS[s] + "_" + frame
	if not _textures.has(key):
		_textures[key] = load(ANIMAL_DIR + key + ".svg")
	return _textures[key]

extends Node2D
## Лаборатория переходов между биомами (экотонов): часть лаборатории природы (art_lab.gd).
## Шесть полос-«разрезов» (каждый переход отдельно) и общий вид местности; ниже — тропики (#57):
## три разреза (джунгли → саванна → пустыня, саванна → степь, жаркая пустыня) и общий вид тропиков.
## Земля — шейдер terrain.gdshader по полю параметров TerrainField; деревья, кусты и трава
## расставлены по тем же формулам (Ecotone.describe), поэтому роща на земле и деревья совпадают.
## Поля здесь пробные — плавные карты из шума. Настоящие придут из генерации мира (#9).
## Только отображение.

const TerrainField = preload("res://scripts/view/terrain_field.gd")
const Ecotone = preload("res://scripts/view/ecotone.gd")
const NatureNoise = preload("res://scripts/view/nature_noise.gd")

const SHADER_TERRAIN := preload("res://assets/shaders/terrain.gdshader")
const SHADER_SEA := preload("res://assets/shaders/sea.gdshader")
const SHADER_WIND := preload("res://assets/shaders/wind_sway.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/lake.gdshader")

const SPRITE_SCALE := 1.0 / 3.0
const CELL_PX := 32.0  # клетка пробного поля
const STRIP := Vector2(1280, 320)  # одна полоса-разрез
const LANDSCAPE := Vector2(1280, 720)  # общий вид
const TREE_STEP := 13.0  # шаг сетки кандидатов для деревьев, пиксели
const GRASS_STEP := 8.0  # шаг для травы, кустов и камней
const SINGLE_TREE := 0.05  # одиночные деревья среди степи (доля от лесистости)
const GRASS_MIN_ZOOM := 0.75  # трава-спрайты видны только вблизи
const SEA_DEPTH := 0.22  # перепад высоты до «глубокого» моря
const SEED := 381

const SPRITES := {
	"fir": ["res://assets/sprites/nature/tree_fir.svg", Vector2(48, 108)],
	"pine": ["res://assets/sprites/nature/tree_pine.svg", Vector2(48, 108)],
	"birch": ["res://assets/sprites/nature/tree_birch.svg", Vector2(48, 108)],
	"oak": ["res://assets/sprites/nature/tree_oak.svg", Vector2(60, 112)],
	"bush": ["res://assets/sprites/nature/bush.svg", Vector2(36, 48)],
	"shrub": ["res://assets/sprites/settlement/shrub_tint.svg", Vector2(36, 47)],
	"grass_a": ["res://assets/sprites/settlement/grass_tint_a.svg", Vector2(20, 32)],
	"grass_b": ["res://assets/sprites/settlement/grass_tint_b.svg", Vector2(12, 20)],
	"feather": ["res://assets/sprites/nature/grass_dry.svg", Vector2(20, 30)],
	"reeds": ["res://assets/sprites/nature/reeds.svg", Vector2(20, 52)],
	"rock": ["res://assets/sprites/nature/rock.svg", Vector2(24, 30)],
	"daisy": ["res://assets/sprites/settlement/flowers_daisy.svg", Vector2(21, 36)],
	"buttercup": ["res://assets/sprites/settlement/flowers_buttercup.svg", Vector2(21, 36)],
	"cornflower": ["res://assets/sprites/settlement/flowers_cornflower.svg", Vector2(21, 36)],
	"fireweed": ["res://assets/sprites/settlement/flowers_fireweed.svg", Vector2(21, 36)],
	"jungle": ["res://assets/sprites/nature/tree_jungle.svg", Vector2(72, 146)],
	"jungle_low": ["res://assets/sprites/nature/tree_jungle_low.svg", Vector2(48, 88)],
	"palm": ["res://assets/sprites/nature/palm.svg", Vector2(50, 124)],
	"acacia": ["res://assets/sprites/nature/tree_acacia.svg", Vector2(66, 100)],
	"fern": ["res://assets/sprites/nature/fern.svg", Vector2(30, 38)],
	"thorn": ["res://assets/sprites/nature/shrub_thorn.svg", Vector2(30, 40)],
	"cactus": ["res://assets/sprites/nature/cactus.svg", Vector2(27, 78)],
}
# Цвет травы (modulate серых пучков): сочная → выгоревшая степная → пустынная; холодная — тундровая.
const GRASS_LUSH := Color("8fb558")
const GRASS_STEPPE := Color("d2b86c")
const GRASS_DESERT := Color("c9b27a")
const GRASS_TUNDRA := Color("a09a72")
const SHRUB_GREEN := Color("8fb558")
const SHRUB_DRY := Color("b8b878")
# Тропики: трава саванны золотистая, камни пустыни красноватые.
const GRASS_SAVANNA := Color("e6c46a")
const ROCK_DESERT := Color("e0b48c")
# Разные оттенки крон джунглей: ярусы и породы различаются цветом.
const JUNGLE_TINTS := [Color(1, 1, 1), Color(0.82, 0.94, 0.86), Color(0.94, 1.0, 0.8), Color(0.76, 0.86, 0.8)]
const ACACIA_P := 0.03  # вероятность акации в клетке сетки деревьев при полной густоте
const PALM_BEACH_P := 0.05  # пальмы на тропическом пляже
const FERN_P := 0.09  # папоротники в просветах джунглей
const THORN_P := 0.012  # колючие кусты саванны и пустыни
const CACTUS_P := 0.006  # кактусы жаркой пустыни
# Солёное озеро: молочно-бирюзовая вода и белая соляная кайма.
const SALT_LAKE := {
	"color_shallow": Color("a9d6cc"),
	"color_deep": Color("5fa3a6"),
	"color_sky": Color("e4f2f0"),
	"color_shore": Color("f4f1e6"),
	"lily_amount": 0.0,
	"salt": 1.0,
}

# Подписи зон полос: (доля ширины, текст).
const LABELS_MOUNTAINS := [[0.2, "Лес"], [0.5, "Луга, кустарник"], [0.7, "Камень"], [0.9, "Снег"]]
const LABELS_COAST := [[0.2, "Крутой берег"], [0.8, "Пологий берег"]]
# Полосы-разрезы: ключ, название, подписи зон.
const STRIPS := [
	["forest_steppe", "Лес → лесостепь → степь", [[0.15, "Лес"], [0.5, "Лесостепь"], [0.85, "Степь"]]],
	["steppe_desert", "Степь → полупустыня → пустыня", [[0.15, "Степь"], [0.5, "Полупустыня"], [0.85, "Пустыня"]]],
	["taiga_tundra", "Тайга → лесотундра → тундра", [[0.15, "Тайга"], [0.55, "Лесотундра"], [0.88, "Тундра"]]],
	["mountains", "Горы по высоте: лес → луга и кустарник → камень → снег", LABELS_MOUNTAINS],
	["coast", "Побережье: крутой берег — узкий пляж, пологий — широкий", LABELS_COAST],
	["swamp", "Болото → лес: камыш и кочки", [[0.12, "Болото"], [0.4, "Заболоченный лес"], [0.8, "Лес"]]],
]
# Тропики (#57): разрезы ниже общего вида.
const LABELS_JUNGLE := [[0.1, "Джунгли"], [0.32, "Опушка джунглей"], [0.55, "Саванна"], [0.9, "Пустыня"]]
const LABELS_HOT_DESERT := [[0.14, "Барханы"], [0.42, "Солончак, солёное озеро"], [0.82, "Каменистая пустыня"]]
const TROPIC_STRIPS := [
	["jungle_savanna", "Тропики: джунгли → саванна → пустыня", LABELS_JUNGLE],
	["savanna_steppe", "Саванна → степь (холоднее к северу)", [[0.12, "Саванна"], [0.42, "Переход"], [0.82, "Степь"]]],
	["hot_desert", "Жаркая пустыня: пески в низинах, щебень на плато, солончак", LABELS_HOT_DESERT],
]
# Солёные озёра: центр (доли полосы или общего вида) и размер в пикселях.
const SALT_LAKE_STRIP := [Vector2(0.42, 0.52), Vector2(150, 84)]
const SALT_LAKE_TROPICS := [Vector2(0.17, 0.3), Vector2(130, 80)]

var origin_y := 0.0
var wind_material: ShaderMaterial
var grass_layers: Array[Node2D] = []
var rng := RandomNumberGenerator.new()
var textures := {}
var salt_lakes: Array[Rect2] = []  # растения в солёные озёра не ставим


## Строит всё, начиная с точки origin; возвращает высоту занятой области.
func build(origin: Vector2) -> float:
	rng.seed = SEED
	wind_material = ShaderMaterial.new()
	wind_material.shader = SHADER_WIND
	var y := origin.y
	for st in STRIPS:
		var field := _strip_field(st[0])
		_region(field, Vector2(origin.x, y), st[0] == "coast")
		_title(st[1], Vector2(origin.x, y))
		var labels: Array = st[2]
		for item in labels:
			_label(item[1], Vector2(origin.x + item[0] * STRIP.x, y + 36), 11)
		y += STRIP.y
	var land := _landscape_field()
	_region(land, Vector2(origin.x, y), true)
	_title("Общий вид: всё смешано по данным клеток", Vector2(origin.x, y))
	y += LANDSCAPE.y
	for st in TROPIC_STRIPS:
		var field := _strip_field(st[0])
		var lakes := [[SALT_LAKE_STRIP[0] * STRIP, SALT_LAKE_STRIP[1]]] if st[0] == "hot_desert" else []
		_region(field, Vector2(origin.x, y), false, lakes)
		_title(st[1], Vector2(origin.x, y))
		var labels: Array = st[2]
		for item in labels:
			_label(item[1], Vector2(origin.x + item[0] * STRIP.x, y + 36), 11)
		y += STRIP.y
	_region(_tropics_field(), Vector2(origin.x, y), true, [[SALT_LAKE_TROPICS[0] * LANDSCAPE, SALT_LAKE_TROPICS[1]]])
	_title("Тропики: побережье, джунгли, саванна, пустыня с солёным озером", Vector2(origin.x, y))
	y += LANDSCAPE.y
	return y - origin.y


## Траву-спрайты показываем только вблизи (вдали она меньше пикселя и только стоит лишних кадров).
func set_camera_zoom(z: float) -> void:
	var show := z >= GRASS_MIN_ZOOM
	for layer in grass_layers:
		if layer.visible != show:
			layer.visible = show


# ---------- Пробные поля ----------


func _strip_field(kind: String) -> TerrainField:
	var cols := int(STRIP.x / CELL_PX)
	var rows := int(STRIP.y / CELL_PX)
	var f := TerrainField.new(cols, rows, CELL_PX)
	for cy in rows:
		for cx in cols:
			var x := (cx + 0.5) / cols
			var y := (cy + 0.5) / rows
			# Плавные неровности, чтобы границы зон были не прямыми.
			var n1 := NatureNoise.fbm3(cx * 0.22 + 3.0, cy * 0.22 + 7.0) - 0.5
			var n2 := NatureNoise.fbm3(cx * 0.3 + 41.0, cy * 0.3 + 13.0) - 0.5
			var m := 0.5
			var t := 0.6
			var h := 0.5
			var fert := 0.7
			match kind:
				"forest_steppe":
					m = lerpf(0.86, 0.26, x) + n1 * 0.22
					h = 0.5 + n2 * 0.03
				"steppe_desert":
					m = lerpf(0.36, -0.02, x) + n1 * 0.12
					t = 0.8
					h = 0.45 + n2 * 0.03
					fert = 0.4
				"taiga_tundra":
					m = 0.66 + n2 * 0.1
					t = lerpf(0.46, 0.18, x) + n1 * 0.06
					h = 0.4 + n2 * 0.02
					fert = 0.5
				"mountains":
					# Склон к хребту справа; гребни и лощины дают крутые места.
					var ridge := 1.0 - absf(NatureNoise.fbm3(cx * 0.3 + 5.0, cy * 0.3 + 9.0) * 2.0 - 1.0)
					h = 0.4 + 0.5 * x + ridge * 0.16 * (0.3 + x) + n2 * 0.03
					t = 0.52
					m = 0.6 + n1 * 0.1
				"coast":
					# Берег посередине по высоте; слева круча, справа пологий пляж.
					var coast_y := 0.5 + n1 * 0.35
					var k := lerpf(0.8, 0.15, smoothstep(0.3, 0.7, x))
					h = Ecotone.SEA_LEVEL + (coast_y - y) * k
					m = 0.58 + n2 * 0.1
				"swamp":
					h = lerpf(0.32, 0.5, x) + n2 * 0.02
					m = lerpf(0.98, 0.66, x) + n1 * 0.06
					t = 0.5
				"jungle_savanna":
					m = lerpf(0.98, -0.02, x) + n1 * 0.14
					t = 0.93
					h = 0.42 + n2 * 0.03
					fert = 0.6
				"savanna_steppe":
					m = 0.34 + n1 * 0.12
					t = lerpf(0.97, 0.5, x) + n2 * 0.05
					h = 0.42 + n2 * 0.03
					fert = 0.6
				"hot_desert":
					# Слева низина с барханами, в середине котловина солёного озера, справа плато.
					m = 0.05 + n1 * 0.08
					t = 0.95
					h = 0.34 + smoothstep(0.55, 0.8, x + n1 * 0.25) * 0.13 + n2 * 0.03
					var basin := Vector2((x - SALT_LAKE_STRIP[0].x) * 4.0, y - SALT_LAKE_STRIP[0].y).length()
					fert = smoothstep(0.2, 1.0, basin + n1 * 0.6 + n2 * 0.4) * 0.4
			f.set_cell(cx, cy, m, t, h, fert)
	return f


## Общий вид: материк с горами на севере, лесами, степью и пустыней на юге, морем и болотом.
func _landscape_field() -> TerrainField:
	var cols := int(LANDSCAPE.x / CELL_PX)
	var rows := int(LANDSCAPE.y / CELL_PX)
	var f := TerrainField.new(cols, rows, CELL_PX)
	for cy in rows:
		for cx in cols:
			var x := (cx + 0.5) / cols
			var y := (cy + 0.5) / rows
			var n := NatureNoise.fbm4(cx * 0.09 + 17.0, cy * 0.09 + 3.0)
			var ridge := 1.0 - absf(NatureNoise.fbm3(cx * 0.16 + 2.0, cy * 0.16 + 31.0) * 2.0 - 1.0)
			# Море на востоке, хребет на северо-западе.
			var h := 0.36 + (n - 0.5) * 0.5 - smoothstep(0.62, 0.95, x) * 0.3
			h += ridge * 0.35 * smoothstep(0.55, 0.15, y) * smoothstep(0.75, 0.35, x)
			# Север холодный, юг жаркий; на юге сухо, у моря и на северо-западе влажно.
			var t := lerpf(0.1, 0.85, y) + (NatureNoise.fbm3(cx * 0.12, cy * 0.12 + 50.0) - 0.5) * 0.15
			var m := 0.75 - smoothstep(0.45, 1.0, y) * 0.75 * smoothstep(0.75, 0.3, x)
			m += (NatureNoise.fbm3(cx * 0.14 + 9.0, cy * 0.14) - 0.5) * 0.35
			var fert := NatureNoise.fbm3(cx * 0.2 + 70.0, cy * 0.2)
			f.set_cell(cx, cy, m, t, h, fert)
	return f


## Тропики: море на востоке, влажное побережье с джунглями, к западу суше — саванна и пустыня,
## на северо-западе каменистое плато и котловина солёного озера.
func _tropics_field() -> TerrainField:
	var cols := int(LANDSCAPE.x / CELL_PX)
	var rows := int(LANDSCAPE.y / CELL_PX)
	var f := TerrainField.new(cols, rows, CELL_PX)
	for cy in rows:
		for cx in cols:
			var x := (cx + 0.5) / cols
			var y := (cy + 0.5) / rows
			var n := NatureNoise.fbm4(cx * 0.09 + 57.0, cy * 0.09 + 23.0)
			var h := 0.41 + (n - 0.5) * 0.3 - smoothstep(0.7, 0.95, x + (n - 0.5) * 0.3) * 0.34
			# Плато на севере, в середине запада.
			h += smoothstep(0.42, 0.12, y) * smoothstep(0.2, 0.4, x) * smoothstep(0.62, 0.45, x) * 0.14
			var t := 0.92 + (NatureNoise.fbm3(cx * 0.12, cy * 0.12 + 80.0) - 0.5) * 0.08
			var m := 0.02 + smoothstep(0.15, 0.7, x) * 0.66 + smoothstep(0.35, 1.0, y) * 0.3
			m += (NatureNoise.fbm3(cx * 0.14 + 29.0, cy * 0.14) - 0.5) * 0.3
			var basin := Vector2((x - SALT_LAKE_TROPICS[0].x) * 2.2, (y - SALT_LAKE_TROPICS[0].y) * 1.3).length()
			var fert := NatureNoise.fbm3(cx * 0.2 + 70.0, cy * 0.2) * smoothstep(0.12, 0.32, basin + (n - 0.5) * 0.3)
			# Дно котловины ровное: там вода высыхает и оставляет соль.
			h = lerpf(0.36, h, smoothstep(0.15, 0.45, basin))
			f.set_cell(cx, cy, m, t, h, fert)
	return f


# ---------- Земля, вода, растения ----------


## Солёное озеро (шейдер озера в режиме соли); рисуется поверх земли, под растениями.
func _salt_lake(center: Vector2, size: Vector2) -> void:
	var lake := ColorRect.new()
	lake.position = center - size * 0.5
	lake.size = size
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_LAKE
	for key in SALT_LAKE:
		mat.set_shader_parameter(key, SALT_LAKE[key])
	lake.material = mat
	salt_lakes.append(Rect2(lake.position, size))
	add_child(lake)


## lakes — солёные озёра: [центр от origin, размер].
func _region(field: TerrainField, origin: Vector2, with_sea: bool, lakes := []) -> void:
	var rect := ColorRect.new()
	rect.position = origin
	rect.size = field.size_px()
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TERRAIN
	for key in Ecotone.shader_params():
		mat.set_shader_parameter(key, Ecotone.shader_params()[key])
	mat.set_shader_parameter("field", field.to_texture())
	mat.set_shader_parameter("field_cells", Vector2(field.cols, field.rows))
	mat.set_shader_parameter("cell_px", field.cell_px)
	rect.material = mat
	add_child(rect)
	if with_sea:
		var sea := TextureRect.new()
		sea.position = origin
		sea.size = field.size_px()
		sea.texture = field.depth_texture(Ecotone.SEA_LEVEL, SEA_DEPTH, 4.0)
		sea.stretch_mode = TextureRect.STRETCH_SCALE
		var sm := ShaderMaterial.new()
		sm.shader = SHADER_SEA
		sm.set_shader_parameter("depth_map", sea.texture)
		sea.material = sm
		add_child(sea)
	for lk in lakes:
		_salt_lake(origin + lk[0], lk[1])
	var layer := Node2D.new()
	layer.y_sort_enabled = true
	layer.position = origin
	add_child(layer)
	var grass := Node2D.new()
	grass.y_sort_enabled = true
	layer.add_child(grass)
	grass_layers.append(grass)
	_plant_trees(field, layer)
	_plant_ground_cover(field, layer, grass)


func _plant_trees(field: TerrainField, layer: Node2D) -> void:
	var size := field.size_px()
	var y := TREE_STEP * 0.5
	while y < size.y:
		var x := TREE_STEP * 0.5
		while x < size.x:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-5, 5), rng.randf_range(-5, 5))
			x += TREE_STEP
			var h := field.height_at(p)
			if h < Ecotone.SEA_LEVEL or _in_salt_lake(layer.position + p):
				continue
			var d := Ecotone.describe(field.sample(p), field.slope_at(p, h), p)
			var r := rng.randf()
			if r < d.acacia * ACACIA_P and d.canopy < 0.3:
				_put(layer, "acacia", p, rng.randf_range(0.8, 1.1))
			elif r < d.beach * d.tropic * PALM_BEACH_P:
				_put(layer, "palm", p, rng.randf_range(0.8, 1.05))
			elif r < d.canopy * 0.92 or r < d.forest * SINGLE_TREE:
				var kind: String
				if rng.randf() < d.tropic:
					# Джунгли: высокие деревья, подлесок из бананов, кое-где пальмы.
					var jr := rng.randf()
					kind = "jungle" if jr < 0.5 else ("jungle_low" if jr < 0.88 else "palm")
					var jt: Color = JUNGLE_TINTS[rng.randi() % JUNGLE_TINTS.size()]
					var big := rng.randf_range(1.05, 1.35) if kind == "jungle" else rng.randf_range(0.85, 1.1)
					_put(layer, kind, p, big, jt)
					continue
				elif rng.randf() < d.conifer:
					kind = "pine" if rng.randf() < 0.6 else "fir"
				else:
					# Дуб — в теплом и суше, берёза — во влажном и прохладном.
					kind = "oak" if rng.randf() < 0.25 + smoothstep(0.35, 0.65, d.te) * 0.5 else "birch"
				_put(layer, kind, p, d.tree_size * rng.randf_range(0.85, 1.1))
		y += TREE_STEP


func _plant_ground_cover(field: TerrainField, layer: Node2D, grass: Node2D) -> void:
	var size := field.size_px()
	var y := GRASS_STEP * 0.5
	while y < size.y:
		var x := GRASS_STEP * 0.5
		while x < size.x:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-3.5, 3.5))
			x += GRASS_STEP
			var h := field.height_at(p)
			if h < Ecotone.SEA_LEVEL - 0.005 or _in_salt_lake(layer.position + p):
				continue
			var d := Ecotone.describe(field.sample(p), field.slope_at(p, h), p)
			var open: float = (1.0 - d.canopy) * (1.0 - d.snow) * (1.0 - d.beach * 0.9)
			var r := rng.randf()
			# Тропики: папоротники в джунглях, колючие кусты саванны и пустыни, кактусы в жаркой пустыне.
			var fern_p: float = FERN_P * d.jungle * (1.0 - d.canopy * 0.6)
			if r < fern_p:
				_put(grass, "fern", p, rng.randf_range(0.8, 1.15))
				continue
			r -= fern_p
			var dry_hot: float = d.tropic * (d.sand * 0.3 + d.hamada + d.earth) * (1.0 - d.salt)
			var thorn_p: float = THORN_P * open * (d.savanna * d.grass * 0.6 + dry_hot)
			if r < thorn_p:
				_put(layer, "thorn", p, rng.randf_range(0.8, 1.1))
				continue
			r -= thorn_p
			var cactus_p: float = CACTUS_P * dry_hot
			if r < cactus_p:
				_put(layer, "cactus", p, rng.randf_range(0.75, 1.05))
				continue
			r -= cactus_p
			# Кусты: опушки и перелески, горный и тундровый кустарник.
			var edge: float = smoothstep(0.05, 0.35, d.forest) * (1.0 - smoothstep(0.6, 0.95, d.forest))
			var shrub_w: float = 0.022 * edge + 0.008 * d.tundra * (1.0 - d.rock) + 0.003 * d.grass * (1.0 - d.dryness)
			var shrub_p: float = open * shrub_w
			if r < shrub_p:
				if d.dryness < 0.3 and d.tundra < 0.3 and rng.randf() < 0.5:
					_put(layer, "bush", p, 0.8)
				else:
					var shrub_tint := SHRUB_GREEN.lerp(SHRUB_DRY, d.dryness).lerp(GRASS_TUNDRA, d.tundra * 0.6)
					_put(layer, "shrub", p, lerpf(1.0, 0.55, d.tundra), shrub_tint)
				continue
			r -= shrub_p
			# Камни: кручи, высокогорье, тундра, сухая земля.
			var rock_p: float = 0.05 * d.rock * (1.0 - d.snow * 0.7) + 0.012 * d.tundra * open + 0.004 * d.earth
			rock_p += 0.02 * d.hamada
			if r < rock_p:
				var rock_tint := Color.WHITE.lerp(ROCK_DESERT, d.tropic)
				_put(layer, "rock", p, rng.randf_range(0.45, 0.9), rock_tint, false)
				continue
			r -= rock_p
			# Камыш и кочки на болоте.
			var reed_p: float = 0.2 * d.swamp * (1.0 - d.canopy * 0.7)
			if r < reed_p:
				_put(grass, "reeds", p, rng.randf_range(0.75, 1.05))
				continue
			r -= reed_p
			# Цветы на сочных лугах.
			var lush: float = d.grass * (1.0 - d.dryness) * (1.0 - d.tundra)
			var flower_p: float = 0.012 * lush * open * (0.5 + d.fertility)
			if r < flower_p:
				var kinds := ["daisy", "buttercup", "cornflower"] if d.tundra < 0.2 else ["fireweed"]
				_put(grass, kinds[rng.randi() % kinds.size()], p, 0.8)
				continue
			r -= flower_p
			# Трава: чем суше — тем реже, ниже и желтее; в степи — ковыль.
			var grass_w: float = d.grass * lerpf(0.3, 0.12, d.dryness) + d.earth * 0.08 + d.tundra * 0.07
			var grass_p: float = open * grass_w * (0.6 + 0.4 * d.fertility)
			if r < grass_p:
				var tint := GRASS_LUSH.lerp(GRASS_STEPPE, smoothstep(0.0, 0.7, d.dryness))
				tint = tint.lerp(GRASS_DESERT, smoothstep(0.7, 1.0, d.dryness) * (1.0 - smoothstep(0.1, 0.25, d.grass)))
				tint = tint.lerp(GRASS_TUNDRA, d.tundra * 0.8)
				# Саванна: трава золотистая и выше, чем в степи.
				var sav: float = d.savanna * smoothstep(0.0, 0.35, d.dryness)
				tint = tint.lerp(GRASS_SAVANNA, sav)
				var k := lerpf(1.0, 0.65, d.dryness) * lerpf(1.0, 0.7, d.tundra) * lerpf(1.0, 1.4, sav)
				if d.dryness > 0.55 and d.tundra < 0.3 and sav < 0.5 and rng.randf() < 0.45:
					_put(grass, "feather", p, k * 0.9)
				else:
					_put(grass, "grass_a" if rng.randf() < 0.55 - d.dryness * 0.3 else "grass_b", p, k, tint)
		y += GRASS_STEP


func _in_salt_lake(pos: Vector2) -> bool:
	for r in salt_lakes:
		if r.grow(6.0).has_point(pos):
			return true
	return false


func _put(layer: Node2D, kind: String, pos: Vector2, k := 1.0, tint := Color.WHITE, sway := true) -> void:
	if not textures.has(kind):
		textures[kind] = load(SPRITES[kind][0])
	var s := Sprite2D.new()
	s.texture = textures[kind]
	s.centered = false
	s.offset = -SPRITES[kind][1]
	s.position = pos
	var flip := -1.0 if rng.randf() < 0.5 and kind != "rock" else 1.0
	s.scale = Vector2(SPRITE_SCALE * k * flip, SPRITE_SCALE * k)
	s.modulate = tint
	if sway:
		s.material = wind_material
	layer.add_child(s)


# ---------- Подписи ----------


func _make_label(text: String, font_size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", Color("f4ecd8"))
	l.add_theme_color_override("font_outline_color", Color("2b2116"))
	l.add_theme_constant_override("outline_size", 4)
	return l


func _label(text: String, center: Vector2, font_size: int) -> void:
	var l := _make_label(text, font_size * 2)
	l.scale = Vector2(0.5, 0.5)
	l.z_index = 10
	add_child(l)
	l.position = center - l.get_combined_minimum_size() * 0.25


func _title(text: String, origin: Vector2) -> void:
	var l := _make_label(text, 28)
	l.scale = Vector2(0.5, 0.5)
	l.position = origin + Vector2(6, 4)
	l.z_index = 10
	add_child(l)

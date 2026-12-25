extends Node3D
## Бумажная карта мира — дальний масштаб 3D-карты (#217, стиль пробы 3D #181): один лист (квад) над рельефом
## с шейдером assets/shaders/world3d/paper.gdshader по данным мира (map_data.gd, relief.gd, слой государств
## state_layer.gd), и названия государств разреженными буквами, лежащие на листе.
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
const NAME_FONT := 128
const NAME_WIDTH := 0.6  # название занимает такую долю ширины земель государства
const NAME_PX_MIN := 0.05  # пределы размера букв (единиц на пиксель шрифта)
const NAME_PX_MAX := 0.5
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
	for info in state_layer.labels:
		var s = info.state
		var cell: Vector2 = info.cell
		var text := spaced(str(s.name).to_upper())
		var ink: Color = StateLayer.color_of(s).darkened(NAME_DARKEN)
		var l := Label3D.new()
		l.text = text
		l.font = FONT
		l.font_size = NAME_FONT
		l.outline_size = 0
		l.modulate = Color(ink.r, ink.g, ink.b, NAME_ALPHA * _alpha)
		l.no_depth_test = true
		l.render_priority = 12
		l.shaded = false
		l.double_sided = true
		var have: float = FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT).x
		var want: float = float(info.width) * Relief.CELL * NAME_WIDTH
		l.pixel_size = clampf(want / maxf(have, 1.0), NAME_PX_MIN, NAME_PX_MAX)
		l.position = Vector3((cell.x + 0.5) * Relief.CELL, LIFT + 0.5, (cell.y + 0.5) * Relief.CELL)
		l.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		add_child(l)
		names.append(l)


## Название разреженными буквами: «П Е Ч И Л Ь Т Л А Н».
static func spaced(s: String) -> String:
	var out := ""
	for i in s.length():
		out += s[i] + (" " if i < s.length() - 1 else "")
	return out

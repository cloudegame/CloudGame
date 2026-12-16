extends RefCounted
## Поле природных параметров по клеткам: влажность, температура, высота, плодородие.
## Это вход для шейдера земли assets/shaders/terrain.gdshader и для расстановки деревьев и травы.
##
## Каждая клетка — одно число каждого параметра (0..1). Между клетками значения сглаживаются
## кубическим B-сплайном — в шейдере и здесь одинаково, поэтому ни на каком масштабе нет «ступенек».
## Центр клетки (x, y) — точка ((x + 0.5) * cell_px, (y + 0.5) * cell_px) в пикселях поля.
## Сейчас поля пробные (лаборатория); потом программист заполнит их из генерации мира (#9).

const SLOPE_STEP_PX := 8.0  # шаг разности для крутизны (так же в шейдере)
const SLOPE_K := 10.0  # крутизна = изменение высоты на клетку × SLOPE_K (0.05 на клетку → 0.5)

var cols: int
var rows: int
var cell_px: float
var data := PackedFloat32Array()  # по 4 числа на клетку: влажность, температура, высота, плодородие


func _init(columns: int, row_count: int, cell_size_px: float) -> void:
	cols = columns
	rows = row_count
	cell_px = cell_size_px
	data.resize(cols * rows * 4)


func set_cell(x: int, y: int, moisture: float, temperature: float, height: float, fertility: float) -> void:
	var i := (y * cols + x) * 4
	data[i] = clampf(moisture, 0.0, 1.0)
	data[i + 1] = clampf(temperature, 0.0, 1.0)
	data[i + 2] = clampf(height, 0.0, 1.0)
	data[i + 3] = clampf(fertility, 0.0, 1.0)


func size_px() -> Vector2:
	return Vector2(cols, rows) * cell_px


## Значение параметров в точке p (пиксели поля): x — влажность, y — температура, z — высота, w — плодородие.
func sample(p: Vector2) -> Vector4:
	var st := p / cell_px - Vector2(0.5, 0.5)
	var ix := floori(st.x)
	var iy := floori(st.y)
	var wx := _bspline(st.x - ix)
	var wy := _bspline(st.y - iy)
	var out := Vector4.ZERO
	for j in 4:
		var y := clampi(iy - 1 + j, 0, rows - 1)
		var row := Vector4.ZERO
		for k in 4:
			var x := clampi(ix - 1 + k, 0, cols - 1)
			var i := (y * cols + x) * 4
			row += Vector4(data[i], data[i + 1], data[i + 2], data[i + 3]) * wx[k]
		out += row * wy[j]
	return out


## Только высота (быстрее полного sample).
func height_at(p: Vector2) -> float:
	var st := p / cell_px - Vector2(0.5, 0.5)
	var ix := floori(st.x)
	var iy := floori(st.y)
	var wx := _bspline(st.x - ix)
	var wy := _bspline(st.y - iy)
	var h := 0.0
	for j in 4:
		var y := clampi(iy - 1 + j, 0, rows - 1)
		for k in 4:
			var x := clampi(ix - 1 + k, 0, cols - 1)
			h += data[(y * cols + x) * 4 + 2] * wx[k] * wy[j]
	return h


## Крутизна склона в точке: 0 — ровно, около 1 — круча (так же считает шейдер).
func slope_at(p: Vector2, h := NAN) -> float:
	if is_nan(h):
		h = height_at(p)
	var gx := height_at(p + Vector2(SLOPE_STEP_PX, 0.0)) - h
	var gy := height_at(p + Vector2(0.0, SLOPE_STEP_PX)) - h
	return Vector2(gx, gy).length() / SLOPE_STEP_PX * cell_px * SLOPE_K


## Текстура для шейдера: RGBA = влажность, температура, высота, плодородие (полуточные числа,
## чтобы плавные склоны не шли полосами). Сглаживание между клетками делает шейдер.
func to_texture() -> ImageTexture:
	var img := Image.create(cols, rows, false, Image.FORMAT_RGBAH)
	for y in rows:
		for x in cols:
			var i := (y * cols + x) * 4
			img.set_pixel(x, y, Color(data[i], data[i + 1], data[i + 2], data[i + 3]))
	return ImageTexture.create_from_image(img)


## Карта глубины моря для sea.gdshader: 0 — суша и берег, 1 — глубина max_depth ниже уровня моря.
func depth_texture(sea_level: float, max_depth: float, px_per_texel: float) -> ImageTexture:
	var size := size_px()
	var w := int(ceilf(size.x / px_per_texel))
	var h := int(ceilf(size.y / px_per_texel))
	var img := Image.create(w, h, false, Image.FORMAT_RF)
	for y in h:
		for x in w:
			var p := (Vector2(x, y) + Vector2(0.5, 0.5)) * px_per_texel
			img.set_pixel(x, y, Color(clampf((sea_level - height_at(p)) / max_depth, 0.0, 1.0), 0, 0))
	return ImageTexture.create_from_image(img)


## Веса кубического B-сплайна для дробной части t.
static func _bspline(t: float) -> PackedFloat32Array:
	var t2 := t * t
	var t3 := t2 * t
	var u := 1.0 - t
	var w0 := u * u * u / 6.0
	var w1 := (4.0 - 6.0 * t2 + 3.0 * t3) / 6.0
	var w2 := (1.0 + 3.0 * t + 3.0 * t2 - 3.0 * t3) / 6.0
	return PackedFloat32Array([w0, w1, w2, t3 / 6.0])

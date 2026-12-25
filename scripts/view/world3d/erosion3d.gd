extends RefCounted
## Эрозия гор 3D-карты мира (#230; перенесено из пробы 3D, probe3d/scripts/terrain_gen.gd — _erode, _thermal).
##
## В пробе эрозия шла по всему кусочку мира 256×256 сразу. Мир игры в сотни раз больше и строится кусками в
## потоках, поэтому эрозия считается по плиткам: плитка — кусок рельефа (Relief.CHUNK) с полями APRON вокруг,
## на грубой сетке STEP. Плитка считается при первой постройке соседнего ближнего куска (лениво, в потоке
## куска) и хранится в кэше. Поля соседних плиток перекрываются: у границы плиток значения смешиваются
## плавно (BLEND), поэтому шва нет, а одна и та же точка всегда получает одно и то же значение — стыки кусков
## совпадают. Плитка зависит только от seed и своего номера: тот же мир → те же горы.
##
## Что даёт плитка: поправку высоты (промоины и ущелья, осыпи у подножий) и маски для шейдера рельефа —
## R промоины (сток воды), G осыпи (нанос), B кривизна (0,5 — ровно, больше — ложбины и кары, меньше — гребни).
## Только в горах: поправка и маски умножаются на «горность» (как подъём горной страны в relief.gd); у рек и
## озёр поправки нет (иначе вода повисла бы над промоиной или нанос засыпал бы чашу озера).
##
## Кэш — единственное, что меняется после setup рельефа; его охраняет Mutex. Только отображение.

const TILE := 128.0  # сторона плитки, единиц рельефа (= Relief.CHUNK, проверяет тест)
const STEP := 4.0  # шаг сетки эрозии, единиц
const APRON := 32.0  # поля плитки вокруг куска, единиц (капли стекают и за край куска)
const BLEND := 24.0  # полуширина полосы смешивания соседних плиток (< APRON − STEP)
const SIDE := int((TILE + 2.0 * APRON) / STEP) + 1  # точек сетки плитки по стороне
## Капли (как в пробе; высоты в сетке делятся на STEP — уклоны те же, что в пробе на шаге 1).
const DROPS_PER_POINT := 0.7
const DROP_STEPS := 30
const INERTIA := 0.3
const CAPACITY := 1.2
const MIN_SLOPE := 0.02
const ERODE := 0.35
const DEPOSIT := 0.25
const EVAPORATE := 0.03
const GRAVITY := 4.0
const RADIUS := 2  # кисть размыва, точек сетки
const MIN_START := 1.0  # капли падают только выше этой высоты (в единицах сетки)
const THERMAL_PASSES := 12
const THERMAL_TALUS := 0.85  # предельная разница высот соседних точек (в единицах сетки, ≈40°)
const THERMAL_RATE := 0.5
const CURVATURE_GAIN := 0.09 * STEP  # кривизна (лапласиан по ±2 точкам) → маска гребней и ложбин
const DEPTH_MAX := 6.0  # поправка высоты не больше стольких единиц (иначе редкие глубокие ямы)
const CACHE_MAX := 400  # плиток в кэше (≈ 30 КБ каждая); старые выбрасываются
## Горность: доля подъёма горной страны (как в relief.gd: от MOUNT_FROM до MOUNT_FULL высоты мира).
const MOUNT_FROM := 0.2
const MOUNT_FULL := 0.45
## У рек поправки нет ближе RIVER_CALM.x ширин реки, полная — с RIVER_CALM.y.
const RIVER_CALM := Vector2(2.6, 5.0)

var relief  # Relief (без preload: relief.gd сам загружает этот файл)
var tiles_built := 0
var build_ms := 0.0
var _cache := {}  # Vector2i плитки → {"delta": PackedFloat32Array, "mask": PackedByteArray} или {} (гор нет)
var _mutex := Mutex.new()


func setup(p_relief) -> void:
	relief = p_relief
	_cache.clear()


## Плитка t (номер куска): поправка высоты и маски на сетке SIDE × SIDE. Пустой словарь — гор в плитке нет.
func tile(t: Vector2i) -> Dictionary:
	_mutex.lock()
	var got = _cache.get(t)
	_mutex.unlock()
	if got != null:
		return got
	var res := _build_tile(t)  # вне замка: тот же номер → тот же результат, двойной расчёт ничего не портит
	_mutex.lock()
	if not _cache.has(t):
		if _cache.size() >= CACHE_MAX:
			_cache.erase(_cache.keys()[0])
		_cache[t] = res
		tiles_built += 1
	_mutex.unlock()
	return res


## Есть ли в плитке горы (точки с горностью > 0).
func _has_mountains(t: Vector2i) -> bool:
	var c: float = relief.CELL
	var x0 := maxi(0, floori((t.x * TILE - APRON) / c) - 1)
	var x1 := mini(relief.width - 1, ceili(((t.x + 1) * TILE + APRON) / c) + 1)
	var z0 := maxi(0, floori((t.y * TILE - APRON) / c) - 1)
	var z1 := mini(relief.height - 1, ceili(((t.y + 1) * TILE + APRON) / c) + 1)
	for z in range(z0, z1 + 1):
		for x in range(x0, x1 + 1):
			if relief.wh[z * relief.width + x] > MOUNT_FROM:
				return true
	return false


## Горность точки 0…1.
func mountness(x: float, z: float) -> float:
	return smoothstep(MOUNT_FROM, MOUNT_FULL, relief._sample(relief.wh, x, z))


func _build_tile(t: Vector2i) -> Dictionary:
	if t.x < 0 or t.y < 0 or t.x >= relief.chunks.x or t.y >= relief.chunks.y or not _has_mountains(t):
		return {}
	var t0 := Time.get_ticks_usec()
	var n := SIDE
	var ox := t.x * TILE - APRON
	var oz := t.y * TILE - APRON
	var h := PackedFloat32Array()
	h.resize(n * n)
	for j in n:
		for i in n:
			h[j * n + i] = relief.base_height(ox + i * STEP, oz + j * STEP) / STEP
	var src := h.duplicate()
	var flow := PackedFloat32Array()
	flow.resize(n * n)
	var depo := PackedFloat32Array()
	depo.resize(n * n)
	_thermal(h, depo, THERMAL_PASSES / 2)
	_drops(h, flow, depo, t)
	_thermal(h, depo, THERMAL_PASSES - THERMAL_PASSES / 2)
	# поправка высоты (сглаженная: без игл от отдельных капель) и маски — с учётом горности, рек и озёр
	var delta := PackedFloat32Array()
	delta.resize(n * n)
	var mask := PackedByteArray()
	mask.resize(n * n * 3)
	for j in n:
		for i in n:
			var k := j * n + i
			var d := h[k] - src[k]
			if i > 0 and j > 0 and i < n - 1 and j < n - 1:
				d = (d * 4.0 + h[k - 1] - src[k - 1] + h[k + 1] - src[k + 1] + h[k - n] - src[k - n]) / 8.0
				d += (h[k + n] - src[k + n]) / 8.0
			var x := ox + i * STEP
			var z := oz + j * STEP
			var keep := mountness(x, z)
			if keep > 0.0 and relief._lake_level_at(x, z) > relief.NO_LAKE:
				keep = 0.0
			if keep > 0.0:
				keep *= smoothstep(RIVER_CALM.x, RIVER_CALM.y, relief.river_dist_at(x, z))
			delta[k] = clampf(d * STEP, -DEPTH_MAX, DEPTH_MAX) * keep
			var f := clampf(log(1.0 + flow[k]) / 4.0 - 0.15, 0.0, 1.0) * keep
			var g := clampf(depo[k] * STEP * 0.3, 0.0, 1.0) * keep
			var c := 0.5
			if i >= 2 and j >= 2 and i < n - 2 and j < n - 2:
				var lap := h[k - 2] + h[k + 2] + h[k - 2 * n] + h[k + 2 * n] - 4.0 * h[k]
				c = 0.5 + clampf(lap * CURVATURE_GAIN, -0.5, 0.5) * keep
			mask[k * 3] = int(f * 255.0)
			mask[k * 3 + 1] = int(g * 255.0)
			mask[k * 3 + 2] = int(c * 255.0)
	var res := {"delta": delta, "mask": mask}
	_mutex.lock()
	build_ms += (Time.get_ticks_usec() - t0) / 1000.0
	_mutex.unlock()
	return res


## Осыпание: где сосед ниже больше чем на THERMAL_TALUS, часть грунта сползает к нему (копится в depo).
func _thermal(h: PackedFloat32Array, depo: PackedFloat32Array, passes: int) -> void:
	var n := SIDE
	for p in passes:
		var src := h.duplicate()
		for z in range(1, n - 1):
			for x in range(1, n - 1):
				var i := z * n + x
				var hi := src[i]
				if hi < 0.2:
					continue
				for o in [-1, 1, -n, n]:
					var diff: float = hi - src[i + o]
					if diff > THERMAL_TALUS:
						var mv: float = (diff - THERMAL_TALUS) * THERMAL_RATE * 0.25
						h[i] -= mv
						h[i + o] += mv
						depo[i + o] += mv


## Капли: размыв по уклону кистью и нанос там, где капля замедляется (как _erode пробы).
func _drops(h: PackedFloat32Array, flow: PackedFloat32Array, depo: PackedFloat32Array, t: Vector2i) -> void:
	var n := SIDE
	var lim := float(n - 2)
	var brush_off := PackedInt32Array()
	var brush_w := PackedFloat32Array()
	var wsum := 0.0
	for oz in range(-RADIUS, RADIUS + 1):
		for ox in range(-RADIUS, RADIUS + 1):
			var r := sqrt(ox * ox + oz * oz)
			if r <= RADIUS:
				brush_off.append(oz * n + ox)
				brush_w.append(1.0 - r / (RADIUS + 1.0))
				wsum += 1.0 - r / (RADIUS + 1.0)
	for k in brush_w.size():
		brush_w[k] /= wsum
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([relief.seed_value, t.x, t.y, 7717])
	var drops := int(n * n * DROPS_PER_POINT)
	for d in drops:
		var px := rng.randf_range(1.0, lim)
		var pz := rng.randf_range(1.0, lim)
		if h[int(pz) * n + int(px)] < MIN_START:
			continue
		var dx := 0.0
		var dz := 0.0
		var speed := 1.0
		var water := 1.0
		var sed := 0.0
		for s in DROP_STEPS:
			var ix := int(px)
			var iz := int(pz)
			var fx := px - ix
			var fz := pz - iz
			var i00 := iz * n + ix
			var h00 := h[i00]
			var h10 := h[i00 + 1]
			var h01 := h[i00 + n]
			var h11 := h[i00 + n + 1]
			var gx := (h10 - h00) * (1.0 - fz) + (h11 - h01) * fz
			var gz := (h01 - h00) * (1.0 - fx) + (h11 - h10) * fx
			var hcur := lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)
			dx = dx * INERTIA - gx * (1.0 - INERTIA)
			dz = dz * INERTIA - gz * (1.0 - INERTIA)
			var ln := sqrt(dx * dx + dz * dz)
			if ln < 0.0001:
				var a := rng.randf() * TAU
				dx = cos(a)
				dz = sin(a)
			else:
				dx /= ln
				dz /= ln
			var nx := px + dx
			var nz := pz + dz
			if nx < 1.0 or nz < 1.0 or nx >= lim or nz >= lim:
				break
			var jx := int(nx)
			var jz := int(nz)
			var gfx := nx - jx
			var gfz := nz - jz
			var j00 := jz * n + jx
			var hnew := lerpf(lerpf(h[j00], h[j00 + 1], gfx), lerpf(h[j00 + n], h[j00 + n + 1], gfx), gfz)
			var dh := hnew - hcur
			var cap := maxf(-dh, MIN_SLOPE) * speed * water * CAPACITY
			if sed > cap or dh > 0.0:
				# нанос: в ямку — сколько нужно, чтобы её заполнить, иначе — излишек
				var amount := minf(dh, sed) if dh > 0.0 else (sed - cap) * DEPOSIT
				sed -= amount
				h[i00] += amount * (1.0 - fx) * (1.0 - fz)
				h[i00 + 1] += amount * fx * (1.0 - fz)
				h[i00 + n] += amount * (1.0 - fx) * fz
				h[i00 + n + 1] += amount * fx * fz
				depo[i00] += amount
			else:
				# размыв кистью (иначе капли роют острые ямки и иглы)
				var amount := minf((cap - sed) * ERODE, -dh)
				var cx := int(px + 0.5)
				var cz := int(pz + 0.5)
				if cx < RADIUS or cz < RADIUS or cx > n - 1 - RADIUS or cz > n - 1 - RADIUS:
					break
				sed += amount
				var ci := cz * n + cx
				for k in brush_off.size():
					h[ci + brush_off[k]] -= amount * brush_w[k]
			flow[i00] += water
			speed = sqrt(maxf(0.0, speed * speed - dh * GRAVITY))
			water *= 1.0 - EVAPORATE
			px = nx
			pz = nz
			if hnew < 0.1:
				break


## Значения точки (x, z): out = [поправка высоты, R, G, B масок 0…1] — со смешиванием соседних плиток.
## tiles — словарь плиток (Vector2i → плитка), заранее взятых через tile(): так у куска нет замков на вершину.
## Горячее место (каждая вершина ближнего куска): без выделения памяти.
func sample(tiles: Dictionary, x: float, z: float, out: PackedFloat32Array) -> void:
	out[0] = 0.0
	out[1] = 0.0
	out[2] = 0.0
	out[3] = 0.5
	var tx := floori(x / TILE)
	var tz := floori(z / TILE)
	var lx := x - tx * TILE
	var lz := z - tz * TILE
	# по каждой оси: своя плитка (вес w0) и, у края, соседняя (t1, 1 − w0)
	var x1 := tx
	var wx0 := 1.0
	if lx < BLEND:
		wx0 = smoothstep(-BLEND, BLEND, lx)
		x1 = tx - 1
	elif lx > TILE - BLEND:
		wx0 = 1.0 - smoothstep(-BLEND, BLEND, lx - TILE)
		x1 = tx + 1
	var z1 := tz
	var wz0 := 1.0
	if lz < BLEND:
		wz0 = smoothstep(-BLEND, BLEND, lz)
		z1 = tz - 1
	elif lz > TILE - BLEND:
		wz0 = 1.0 - smoothstep(-BLEND, BLEND, lz - TILE)
		z1 = tz + 1
	var curv := 0.0
	for b in 2:
		var wz := wz0 if b == 0 else 1.0 - wz0
		if wz <= 0.0:
			continue
		var kz := tz if b == 0 else z1
		for a in 2:
			var w := (wx0 if a == 0 else 1.0 - wx0) * wz
			if w <= 0.0:
				continue
			var key := Vector2i(tx if a == 0 else x1, kz)
			var tl: Dictionary = tiles.get(key, {})
			if tl.is_empty():
				continue
			var gx := (x - (key.x * TILE - APRON)) / STEP
			var gz := (z - (key.y * TILE - APRON)) / STEP
			var ix := clampi(int(gx), 0, SIDE - 2)
			var iz := clampi(int(gz), 0, SIDE - 2)
			var fx := clampf(gx - ix, 0.0, 1.0)
			var fz := clampf(gz - iz, 0.0, 1.0)
			var i := iz * SIDE + ix
			var j := i + SIDE
			var dl: PackedFloat32Array = tl.delta
			out[0] += lerpf(lerpf(dl[i], dl[i + 1], fx), lerpf(dl[j], dl[j + 1], fx), fz) * w
			var mk: PackedByteArray = tl.mask
			var w255 := w / 255.0
			var i3 := i * 3
			var j3 := j * 3
			out[1] += lerpf(lerpf(mk[i3], mk[i3 + 3], fx), lerpf(mk[j3], mk[j3 + 3], fx), fz) * w255
			out[2] += lerpf(lerpf(mk[i3 + 1], mk[i3 + 4], fx), lerpf(mk[j3 + 1], mk[j3 + 4], fx), fz) * w255
			var c := lerpf(lerpf(mk[i3 + 2], mk[i3 + 5], fx), lerpf(mk[j3 + 2], mk[j3 + 5], fx), fz) / 255.0
			curv += (c - 0.5) * w
	out[3] = 0.5 + curv


## Плитки вокруг куска (cx, cz): сам кусок и соседи (их поля заходят на край куска).
func tiles_near(cx: int, cz: int) -> Dictionary:
	var res := {}
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			res[key] = tile(key)
	return res

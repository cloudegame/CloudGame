extends RefCounted
# gdlint: disable=max-file-lines
## Модульный набор построек (#236): из деталей собираются тысячи разных домов.
## Дом = основание + стены + крыша + пристройки + украшения; детали выбираются по пяти осям:
##   природа (материалы под рукой) → культура (почерк: крыша, узор, цвет, резьба, тотем) →
##   занятие (мастерская рядом с домом) → богатство (размер и убранство) → время (износ, разрушение).
## Правила выбора — recipe(); постройка по рецепту — build(); мастерские и святилища — workshop().
## Масштаб — метры. Материалы — kit.gdshader (фото CC0 Poly Haven + процедурные).
##
## Перенесено в игру из пробы 3D (probe3d/scripts/kit.gd, #236) для поселений 3D-карты (#246): материалы —
## assets/shaders/world3d/kit.gdshader (массив построек Photo.build_arrays()), кольца и купола — buildings3d.gd;
## огонь кузни светится материалом, без источника света (lights = true — со светом, как в пробе).
## Что строить по данным общины — settlements3d.gd (kit_plan).

const Settlement := preload("res://scripts/view/world3d/buildings3d.gd")
const Photo := preload("res://scripts/view/world3d/photo.gd")
const SHADER := preload("res://assets/shaders/world3d/kit.gdshader")

# --- материалы (kind в props.gdshader) -------------------------------------
const M_CLAY := 0
const M_THATCH := 1
const M_LOGS := 2
const M_PLANKS := 3
const M_TURF := 4
const M_STONE := 5
const M_WATTLE := 6
const M_CLOTH := 7
const M_DOOR_GLOW := 10
const M_SLATE := 11
const M_ADOBE := 12
const M_FELT := 13
const M_LEATHER := 14
const M_LEAF := 15
const M_BIRCH := 16
const M_REED := 17
const M_PAINTED := 18
const M_CHAR := 19
const M_EARTH := 20
const M_BARK := 9

## Природа → что растёт и лежит под рукой. plans — формы домов (повтор = чаще), walls/roof_mats — материалы,
## roofs — формы крыш, base — основание, extra — что ставят у дома почти все.
const NATURE := {
	"taiga":
	{
		"plans": ["rect", "rect", "rect", "pit"],
		"walls": ["logs"],
		"roofs": ["gable"],
		"roof_mats": ["planks", "turf", "birch", "bark"],
		"base": "stone_pad",
		"ground": Color(0.13, 0.15, 0.07),
	},
	"steppe":
	{
		"plans": ["yurt", "yurt", "yurt", "pit", "tent"],
		"walls": ["felt"],
		"roofs": ["dome"],
		"roof_mats": ["felt"],
		"base": "ground",
		"ground": Color(0.30, 0.27, 0.13),
	},
	"forest":
	{
		"plans": ["round", "round", "rect"],
		"walls": ["clay", "wattle", "clay"],
		"roofs": ["cone", "gable"],
		"roof_mats": ["thatch"],
		"base": "plinth",
		"ground": Color(0.11, 0.15, 0.05),
	},
	"jungle":
	{
		"plans": ["rect", "rect", "round"],
		"walls": ["leafwall", "wattle", "planks"],
		"roofs": ["hip", "gable", "cone"],
		"roof_mats": ["leaf"],
		"base": "stilts",
		"ground": Color(0.12, 0.13, 0.06),
	},
	"mountains":
	{
		"plans": ["rect"],
		"walls": ["stone"],
		"roofs": ["low_gable", "flat"],
		"roof_mats": ["slate", "earth"],
		"base": "stone",
		"ground": Color(0.20, 0.20, 0.13),
	},
	"desert":
	{
		"plans": ["rect", "rect", "round"],
		"walls": ["adobe"],
		"roofs": ["flat"],
		"roof_mats": ["earth"],
		"base": "ground",
		"ground": Color(0.50, 0.40, 0.27),
	},
	"coast":
	{
		"plans": ["rect", "round"],
		"walls": ["wattle", "planks", "clay"],
		"roofs": ["gable", "cone", "hip"],
		"roof_mats": ["reed"],
		"base": "ground",
		"ground": Color(0.30, 0.29, 0.20),
	},
}

## Природные краски (охра, известь, уголь, кровь, глина, вайда) — узоры и крашеное дерево.
const PIGMENTS := [
	Color(0.55, 0.17, 0.08),  # красная охра
	Color(0.62, 0.43, 0.14),  # жёлтая охра
	Color(0.78, 0.75, 0.68),  # известь
	Color(0.08, 0.07, 0.06),  # уголь
	Color(0.22, 0.28, 0.40),  # вайда
	Color(0.36, 0.13, 0.10),  # бурая кровь
	Color(0.30, 0.36, 0.20),  # зелёная земля
]
const RIDGES := ["none", "horns", "crossed", "knob", "bird"]
const TOTEMS := ["rings", "horns", "bird", "heads"]
const FAITHS := ["stones", "idol", "temple", "tree"]
const LAYOUTS := ["ring", "cluster", "street"]

## Богатство: 0 лачуга, 1 обычный дом, 2 богатый дом, 3 дом вождя / правителя.
const WEALTH_SCALE := [0.72, 0.9, 1.1, 1.38]
## Время: возраст материала (wear в шейдере) и разрушение.
const AGES := ["new", "lived", "old", "abandoned", "burnt"]
const AGE_WEAR := {"new": 0.02, "lived": 0.32, "old": 0.68, "abandoned": 1.0, "burnt": 0.8}

const ROOF_THICK := 0.26
const BAND_STEP := 0.1  # высота полосы узора под крышей — ступенями (общие материалы у похожих домов)
## Материал кровли рецепта → вид материала (kit.gdshader).
const ROOF_KINDS := {
	"thatch": M_THATCH,
	"reed": M_REED,
	"leaf": M_LEAF,
	"birch": M_BIRCH,
	"bark": M_BARK,
	"turf": M_TURF,
	"planks": M_PLANKS,
	"slate": M_SLATE,
	"earth": M_EARTH,
	"felt": M_FELT,
}
const LOG_R := 0.13

var night := false
var lights := false  # источник света у горна кузни (на карте мира — нет: свет не масштабируется с домом)
var wpos_scale := 1.0  # метров в единице мира (для шума материалов; kit.gdshader)
var wear_step := 0.05  # шаг износа материалов: крупнее — меньше разных материалов (вызовов отрисовки)
var noise_tex: Texture2D
var noise_normal: Texture2D
var _lump := FastNoiseLite.new()
var _mats := {}
var _rng := RandomNumberGenerator.new()


func _init(seed_value := 1, p_noise: Texture2D = null, p_normal: Texture2D = null) -> void:
	noise_tex = p_noise
	noise_normal = p_normal
	_lump.seed = seed_value + 17
	_lump.frequency = 1.3
	_lump.fractal_octaves = 2


# =========================================================================
# Культура: почерк строителей
# =========================================================================


## Почерк культуры из её номера: общие черты народа и 3–4 «руки» (роды, мастера) — варианты деталей.
static func culture(id: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = id * 7919 + 13
	var c := {
		"id": id,
		"pitch": r.randf_range(0.8, 1.4),  # крутизна крыш
		"eave": r.randf_range(0.7, 1.35),  # свес крыш
		"roof_pref": r.randi() % 3,  # какую из допустимых природой крыш любят
		"paint": PIGMENTS[r.randi() % PIGMENTS.size()],
		"paint2": PIGMENTS[r.randi() % PIGMENTS.size()],
		"ridge": RIDGES[1 + r.randi() % (RIDGES.size() - 1)],
		"totem": TOTEMS[r.randi() % TOTEMS.size()],
		"faith": FAITHS[r.randi() % FAITHS.size()],
		"layout": LAYOUTS[r.randi() % LAYOUTS.size()],
		"band_high": r.randf() < 0.5,  # узор под крышей или у земли
		"porch": r.randf() < 0.5,  # любят навесы у входа
		"wall_tint": Color(r.randf_range(0.9, 1.1), r.randf_range(0.9, 1.05), r.randf_range(0.88, 1.05)),
		"mix": [],
	}
	var hands := []
	for h in 3 + r.randi() % 2:
		(
			hands
			. append(
				{
					"pattern": 1 + r.randi() % 5,
					"paint": c["paint"] if r.randf() < 0.6 else c["paint2"],
					"ridge": c["ridge"] if r.randf() < 0.7 else RIDGES[r.randi() % RIDGES.size()],
					"door": ["plain", "painted", "carved"][r.randi() % 3],
					"pitch": r.randf_range(0.92, 1.08),
				}
			)
		)
	c["hands"] = hands
	return c


## Смешение культур (share — доля второй культуры, 0…1). Числа (крутизна, свес, оттенок) — среднее по доле;
## отдельные черты (любимая крыша, конёк, тотем, вера, планировка, узор) — от одной из культур с вероятностью
## по доле; «руки» — из обеих (мастера обеих культур строят рядом), поэтому в смешанном поселении видны оба
## почерка, а у отдельных домов — смесь: крыша от одних, узор от других.
static func mix(a: Dictionary, b: Dictionary, share: float, seed_value := 0) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value + int(a["id"]) * 31 + int(b["id"]) * 17
	var c := a.duplicate(true)
	for k in ["pitch", "eave"]:
		c[k] = lerpf(a[k], b[k], share)
	c["wall_tint"] = (a["wall_tint"] as Color).lerp(b["wall_tint"], share)
	for k in ["roof_pref", "paint", "paint2", "ridge", "totem", "faith", "layout", "band_high", "porch"]:
		if r.randf() < share:
			c[k] = b[k]
	var hands := []
	for h in a["hands"]:
		if r.randf() >= share * 0.8:
			hands.append(h)
	for h in b["hands"]:
		if r.randf() < share + 0.2:
			hands.append(h)
	if hands.is_empty():
		hands = [a["hands"][0]]
	c["hands"] = hands
	c["mix"] = [a["id"], b["id"], share]
	return c


# =========================================================================
# Рецепт дома: правила выбора деталей
# =========================================================================


## Рецепт дома. nature — ключ NATURE, cult — culture()/mix(), wealth 0…3, age — из AGES.
static func recipe(nature: String, cult: Dictionary, wealth: int, age: String, seed_value: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var nat: Dictionary = NATURE.get(nature, NATURE["forest"])
	var hand: Dictionary = cult["hands"][r.randi() % cult["hands"].size()]
	var plan: String = nat["plans"][r.randi() % nat["plans"].size()]
	# дом вождя — всегда главной формы природы, землянки и шатры — только у бедных
	if wealth >= 2 and plan in ["pit", "tent"]:
		plan = nat["plans"][0]
	if wealth == 0 and nature in ["taiga", "forest", "steppe"] and r.randf() < 0.35:
		plan = "pit" if nature != "steppe" else "tent"
	var roofs: Array = nat["roofs"]
	var roof: String = roofs[(int(cult["roof_pref"]) + (1 if r.randf() < 0.25 else 0)) % roofs.size()]
	if plan == "round":
		roof = "cone" if roof != "flat" else "flat"
	elif roof == "cone":
		roof = "gable"
	var mats: Array = nat["roof_mats"]
	var roof_mat: String = mats[(int(cult["id"]) + r.randi() % 2) % mats.size()]
	if roof == "flat":
		roof_mat = "earth" if nature != "mountains" or r.randf() < 0.5 else "slate"
	var walls: Array = nat["walls"]
	var wall: String = walls[r.randi() % walls.size()]
	if wealth == 0 and wall == "clay":
		wall = "wattle"  # у бедных плетень не обмазан
	var size: float = WEALTH_SCALE[wealth] * r.randf_range(0.92, 1.08)
	var rec := {
		"nature": nature,
		"plan": plan,
		"wall": wall,
		"roof": roof,
		"roof_mat": roof_mat,
		"base": nat["base"],
		"size": size,
		"long": r.randf_range(1.25, 1.7) if wealth < 3 else r.randf_range(1.6, 2.0),
		"pitch": float(cult["pitch"]) * float(hand["pitch"]),
		"eave": float(cult["eave"]),
		"wealth": wealth,
		"age": age,
		"wear": float(AGE_WEAR.get(age, 0.3)) + r.randf_range(-0.05, 0.05),
		"pattern": int(hand["pattern"]) if wealth >= 1 else 0,
		"paint": hand["paint"],
		"band_high": cult["band_high"],
		"ridge": hand["ridge"] if wealth >= 1 else "none",
		"door": hand["door"] if wealth >= 1 else "plain",
		"wall_tint": cult["wall_tint"],
		"totem": cult["totem"],
		"seed": seed_value,
		"addons": [],
	}
	if cult["porch"] and wealth >= 1 and plan in ["rect", "round"]:
		rec["addons"].append("porch")
	if wealth == 0 and plan in ["rect", "round"] and r.randf() < 0.5:
		rec["addons"].append("patches")  # заплаты на крыше
	if wealth >= 2 and plan in ["rect", "round", "yurt"]:
		rec["addons"].append("leanto" if plan != "yurt" else "annex")
	if wealth >= 2:
		rec["addons"].append("fence")
	if wealth >= 3:
		rec["addons"].append_array(["annex", "totem", "banner", "palisade"])
	if wealth >= 1 and r.randf() < 0.6:
		rec["addons"].append("woodpile" if nature != "desert" else "jars")
	return rec


# =========================================================================
# Материалы
# =========================================================================


func mat(
	kind: int,
	tint := Color(1, 1, 1),
	wear := 0.3,
	burn := 0.0,
	pattern := 0,
	paint := Color(0.5, 0.2, 0.1),
	band := Vector2(0.6, 0.8)
) -> ShaderMaterial:
	wear = snappedf(clampf(wear, 0.0, 1.0), wear_step)
	var key := (
		"%d_%s_%.2f_%.1f_%d_%s_%.2f_%.2f" % [kind, tint.to_html(), wear, burn, pattern, paint.to_html(), band.x, band.y]
	)
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("noise_tex", noise_tex)
	m.set_shader_parameter("noise_normal", noise_normal)
	m.set_shader_parameter("aging", true)
	m.set_shader_parameter("wear", wear)
	m.set_shader_parameter("burn", burn)
	m.set_shader_parameter("pattern", pattern)
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("band", band)
	var arrays := Photo.build_arrays()
	m.set_shader_parameter("bld_albedo", arrays[0])
	m.set_shader_parameter("bld_normal", arrays[1])
	m.set_shader_parameter("wpos_scale", wpos_scale)
	_mats[key] = m
	return m


## Материал детали дома: износ и гарь — из рецепта.
func _m(rec: Dictionary, kind: int, tint := Color(1, 1, 1), patterned := false) -> ShaderMaterial:
	var burn := 0.0
	if rec["age"] == "burnt":
		burn = 1.0
	var pat := int(rec["pattern"]) if patterned else 0
	var band := Vector2(0.15, 0.55)
	if pat == 0:
		# без узора полоса и краска не нужны: один материал на все такие детали (меньше вызовов отрисовки, #246)
		return mat(kind, tint, rec["wear"], burn)
	if rec["band_high"]:
		var top := snappedf(float(rec.get("wall_h", 2.0)), BAND_STEP)
		band = Vector2(top - 0.55, top - 0.15)
	return mat(kind, tint, rec["wear"], burn, pat, rec["paint"], band)


func _door_mat(rec: Dictionary) -> ShaderMaterial:
	if rec["age"] in ["abandoned", "burnt"]:
		return mat(3, Color(0.15, 0.12, 0.1), 1.0)
	return mat(M_DOOR_GLOW, Color(1.0, 0.5, 0.2)) if night else mat(3, Color(0.22, 0.18, 0.14), 0.5)


# =========================================================================
# Геометрия
# =========================================================================


static func _st() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _add(st: SurfaceTool, m: Material, parent: Node3D, shadows := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Цилиндр (или конус) от a до b: бревно, столб, жердь. UV.x — вдоль (метры), UV.y — по окружности (метры).
static func cyl(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float, sides := 7, cap := false) -> void:
	var axis := b - a
	var length := axis.length()
	if length < 0.001:
		return
	var y := axis / length
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	var circ := TAU * maxf(r0, r1)
	for s in sides:
		var t0 := TAU * s / sides
		var t1 := TAU * (s + 1) / sides
		var d0 := x * cos(t0) + z * sin(t0)
		var d1 := x * cos(t1) + z * sin(t1)
		var v := [
			[a + d0 * r0, d0, Vector2(0, circ * s / sides)],
			[a + d1 * r0, d1, Vector2(0, circ * (s + 1) / sides)],
			[b + d1 * r1, d1, Vector2(length, circ * (s + 1) / sides)],
			[b + d0 * r1, d0, Vector2(length, circ * s / sides)],
		]
		for i in [0, 2, 1, 0, 3, 2]:
			st.set_normal(v[i][1])
			st.set_uv(v[i][2])
			st.add_vertex(v[i][0])
		if cap:
			for p in [[b, y, r1, 1], [a, -y, r0, 0]]:
				var c: Vector3 = p[0]
				var n: Vector3 = p[1]
				var rr: float = p[2]
				var tri := [c, c + d0 * rr, c + d1 * rr] if p[3] == 1 else [c, c + d1 * rr, c + d0 * rr]
				for q in tri:
					st.set_normal(n)
					st.set_uv(Vector2((q - c).dot(x), (q - c).dot(z)) + Vector2(0.5, 0.5))
					st.add_vertex(q)


## Четырёхугольник a-b-c-d (по часовой с лицевой стороны): UV — в метрах от a (x — вдоль a→b, y — вдоль a→d).
static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, uv0 := Vector2.ZERO) -> void:
	var nrm := (c - a).cross(b - a).normalized()
	var ex := (b - a).normalized()
	var ey := nrm.cross(ex) * -1.0
	for p in [a, b, c, a, c, d]:
		st.set_normal(nrm)
		st.set_uv(uv0 + Vector2((p - a).dot(ex), (p - a).dot(ey)))
		st.add_vertex(p)


## Брусок со всех сторон; UV — метры, у боковых граней UV.y — высота от низа бруска.
static func box(st: SurfaceTool, lo: Vector3, hi: Vector3, y0 := 0.0) -> void:
	var p := [
		Vector3(lo.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, lo.z),
		Vector3(hi.x, lo.y, hi.z),
		Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, lo.z),
		Vector3(hi.x, hi.y, hi.z),
		Vector3(lo.x, hi.y, hi.z)
	]
	var uv0 := Vector2(0, lo.y - y0)
	quad(st, p[0], p[1], p[5], p[4], uv0 + Vector2(lo.x, 0))
	quad(st, p[2], p[3], p[7], p[6], uv0 + Vector2(-hi.x, 0))
	quad(st, p[3], p[0], p[4], p[7], uv0 + Vector2(-hi.z, 0))
	quad(st, p[1], p[2], p[6], p[5], uv0 + Vector2(lo.z, 0))
	quad(st, p[4], p[5], p[6], p[7], Vector2(lo.x, lo.z))


## Тело вращения по профилю (r, y) снизу вверх; UV.x — по окружности (метры), UV.y — uv_y0…uv_y1 по профилю
## (у стен — высота в метрах). wobble — неровность по углу, lumps — бугры (снопы, лепка), sag — провис между
## стропилами (rafters штук), a0…a1 — дуга (проём двери, дыра в крыше).
# gdlint:ignore = function-arguments-number
func lathe(
	st: SurfaceTool,
	profile: PackedVector2Array,
	sides: int,
	seed_value: int,
	wobble := 0.0,
	lumps := 0.0,
	sag := 0.0,
	rafters := 0,
	a0 := 0.0,
	a1 := TAU,
	uv_y0 := 0.0,
	uv_y1 := 1.0,
	phase := 0.0
) -> void:
	var r_rng := RandomNumberGenerator.new()
	r_rng.seed = seed_value
	var full := is_equal_approx(a1 - a0, TAU)
	var jit := PackedFloat32Array()
	for k in sides + 1:
		jit.append(1.0 + r_rng.randf_range(-wobble, wobble))
	if full:
		jit[sides] = jit[0]
	var lens := PackedFloat32Array([0.0])
	for i in range(1, profile.size()):
		lens.append(lens[i - 1] + profile[i].distance_to(profile[i - 1]))
	var total := maxf(lens[lens.size() - 1], 0.001)
	var r_max := 0.0
	for q in profile:
		r_max = maxf(r_max, q.x)
	var pn: Array[Vector2] = []
	for i in profile.size():
		var d := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		pn.append(Vector2(d.y, -d.x).normalized())
	var grid: Array = []
	for i in profile.size():
		var row: Array = []
		var t := lens[i] / total
		for k in sides + 1:
			var ang := lerpf(a0, a1, float(k) / sides) + phase
			var dir := Vector3(cos(ang), 0, sin(ang))
			var r := profile[i].x * jit[k]
			if rafters > 0:
				r -= sag * (1.0 - absf(cos((ang - phase) * rafters * 0.5))) * sin(PI * clampf(t, 0.0, 1.0))
			if lumps > 0.0 and profile[i].x > 0.05:
				var p0 := dir * r + Vector3(0, profile[i].y, 0)
				r += _lump.get_noise_3d(p0.x, p0.y * 2.0, p0.z) * lumps
			var nrm := (dir * pn[i].x + Vector3(0, pn[i].y, 0)).normalized()
			row.append(
				[dir * r + Vector3(0, profile[i].y, 0), nrm, Vector2((ang - phase) * r_max, lerpf(uv_y0, uv_y1, t))]
			)
		grid.append(row)
	for i in profile.size() - 1:
		for k in sides:
			var v00: Array = grid[i][k]
			var v01: Array = grid[i][k + 1]
			var v10: Array = grid[i + 1][k]
			var v11: Array = grid[i + 1][k + 1]
			for v in [v00, v01, v10, v01, v11, v10]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])


## Скат кровли — сетка между карнизом (e0–e1) и коньком (r0–r1): провис, бугры, торец снопов по карнизу.
## holes — список прямоугольников (u0, v0, u1, v1) в долях ската, где кровли нет (ветхость, пожар).
# gdlint:ignore = function-arguments-number
func slope(
	st: SurfaceTool,
	e0: Vector3,
	e1: Vector3,
	r0: Vector3,
	r1: Vector3,
	outward: Vector3,
	sag: float,
	lumps: float,
	thick: float,
	holes := [],
	v_meters := false
) -> void:
	var nu := 12
	var nv := 6
	var base_n := (e1 - e0).cross(r0 - e0).normalized()
	if base_n.dot(outward) < 0.0:
		base_n = -base_n
	var length := e0.distance_to(e1)
	var v_scale := e0.distance_to(r0) if v_meters else 1.0  # UV.y в метрах — для досок, бересты, сланца
	var pts: Array = []
	for j in nv + 1:
		var row: Array = []
		var v := float(j) / nv
		for i in nu + 1:
			var u := float(i) / nu
			var p := e0.lerp(e1, u).lerp(r0.lerp(r1, u), v)
			var off := -sag * sin(PI * v) * (0.5 + 0.5 * sin(PI * u))
			off += _lump.get_noise_3d(p.x, p.y * 2.0, p.z) * lumps
			if j == 0:
				off = 0.0
			row.append([p + base_n * off, Vector2(u * length, v * v_scale)])
		pts.append(row)
	for j in nv:
		for i in nu:
			var cu := (i + 0.5) / nu
			var cv := (j + 0.5) / nv
			var skip := false
			for h in holes:
				if cu > h[0] and cu < h[2] and cv > h[1] and cv < h[3]:
					skip = true
			if skip:
				continue
			var q := [pts[j][i], pts[j][i + 1], pts[j + 1][i + 1], pts[j + 1][i]]
			var nrm: Vector3 = ((q[1][0] - q[0][0]) as Vector3).cross(q[3][0] - q[0][0]).normalized()
			if nrm.dot(outward) < 0.0:
				nrm = -nrm
			var order := [0, 1, 2, 0, 2, 3]
			if ((q[1][0] - q[0][0]) as Vector3).cross(q[2][0] - q[0][0]).dot(nrm) > 0.0:
				order = [0, 2, 1, 0, 3, 2]
			for k in order:
				st.set_normal(nrm)
				st.set_uv(q[k][1])
				st.add_vertex(q[k][0])
	if thick > 0.0:
		var down := Vector3(0, -thick, 0)
		var fn := (outward + Vector3(0, -0.3, 0)).normalized()
		var face := [
			[e0 + down, Vector2(0, -0.12)],
			[e1 + down, Vector2(length, -0.12)],
			[e1, Vector2(length, 0)],
			[e0, Vector2(0, 0)]
		]
		var order2 := [0, 1, 2, 0, 2, 3]
		if (face[1][0] - face[0][0]).cross(face[2][0] - face[0][0]).dot(fn) > 0.0:
			order2 = [0, 2, 1, 0, 3, 2]
		for k in order2:
			st.set_normal(fn)
			st.set_uv(face[k][1])
			st.add_vertex(face[k][0])


# =========================================================================
# Сборка дома
# =========================================================================


## Построить дом по рецепту. Возвращает узел; в meta "smoke" — точки дыма (локальные), "radius" — занятый радиус.
func build(parent: Node3D, rec: Dictionary, pos: Vector3, yaw: float) -> Node3D:
	_rng.seed = int(rec["seed"]) * 13 + 7
	var node := Node3D.new()
	node.name = "%s_%s_%s" % [rec["plan"], rec["nature"], rec["age"]]
	node.position = pos
	node.rotation.y = yaw
	parent.add_child(node)
	var body := Node3D.new()
	node.add_child(body)
	var s: float = rec["size"]
	var smoke: Array = []
	var lift := 0.0
	if rec["base"] == "stilts" and rec["plan"] in ["rect", "round"]:
		lift = _stilts(body, rec, s)
	var house := Node3D.new()
	house.position.y = lift
	body.add_child(house)
	match rec["plan"]:
		"round":
			smoke.append(_round(house, rec, s))
		"rect":
			smoke.append(_rect(house, rec, s))
		"yurt":
			smoke.append(_yurt(house, rec, s))
		"tent":
			smoke.append(_tent(house, rec, s))
		"pit":
			smoke.append(_pit(house, rec, s))
	for sp in smoke:
		if sp != null:
			sp.y += lift
	var radius := 3.0 * s * (float(rec["long"]) if rec["plan"] == "rect" else 1.0)
	_addons(node, rec, s, radius)
	if rec["age"] == "burnt":
		_ash(node, radius * 1.1)
	if rec["age"] in ["abandoned", "burnt"]:
		smoke = []
	node.set_meta("smoke", smoke.filter(func(p): return p != null))
	node.set_meta("radius", radius)
	return node


## Высота стены с учётом разрушения (сгоревший дом — неровные остатки стен).
func _wall_h(rec: Dictionary, h: float) -> float:
	rec["wall_h"] = h
	return h if rec["age"] != "burnt" else h * _rng.randf_range(0.35, 0.6)


## Круглый дом: мазанка, плетёная хижина, листовая хижина. Возвращает точку дыма.
func _round(node: Node3D, rec: Dictionary, s: float) -> Variant:
	var r := 2.5 * s
	var h := _wall_h(rec, 1.8 * clampf(s, 0.85, 1.15))
	var door := 0.5 / s
	var seed_i: int = rec["seed"]
	var tint: Color = rec["wall_tint"]
	var st := _st()
	var wall_kind := _wall_kind(rec)
	if rec["wall"] in ["clay", "adobe"]:
		var prof := PackedVector2Array(
			[Vector2(r + 0.08, -0.1), Vector2(r + 0.04, 0.25), Vector2(r, h * 0.6), Vector2(r * 0.985, h + 0.1)]
		)
		lathe(st, prof, 28, seed_i, 0.02, 0.035, 0.0, 0, door, TAU - door, -0.1, h + 0.1)
		_add(st, _m(rec, wall_kind, tint, true), node)
	else:
		var plinth := PackedVector2Array([Vector2(r + 0.12, -0.1), Vector2(r + 0.08, 0.35), Vector2(r + 0.02, 0.5)])
		lathe(st, plinth, 28, seed_i, 0.02, 0.03, 0.0, 0, door, TAU - door, -0.1, 0.5)
		_add(st, _m(rec, M_CLAY, tint), node)
		var st2 := _st()
		lathe(
			st2,
			PackedVector2Array([Vector2(r + 0.02, 0.45), Vector2(r, h + 0.1)]),
			28,
			seed_i,
			0.015,
			0.0,
			0.0,
			0,
			door,
			TAU - door,
			0.45,
			h + 0.1
		)
		_add(st2, _m(rec, wall_kind, Color(1, 1, 1), wall_kind != M_WATTLE), node)
	_door(node, rec, Vector3(r * cos(door) - 0.05, 0, 0), r * sin(door), h)
	if rec["age"] == "burnt":
		_charred_rafters(node, Vector3(0, h, 0), r, 7)
		return null
	if rec["roof"] == "flat":
		# пустыня: глиняный купол-«улей» без стрехи, дым — из отверстия наверху
		var sd := _st()
		var dh := r * 0.85
		Settlement._dome(sd, Vector3(0, h - 0.05, 0), r + 0.05, dh, 7, 28, 0.03, seed_i)
		_add(sd, _m(rec, M_ADOBE, tint), node)
		return Vector3(0, h + dh + 0.3, 0)
	var roof_h := 2.7 * float(rec["pitch"]) * clampf(s, 0.8, 1.2)
	var over := 0.75 * float(rec["eave"])
	var st4 := _st()
	var a0 := 0.0
	var a1 := TAU
	if rec["age"] == "abandoned":
		a0 = 0.9  # провал в крыше
	_cone_roof(st4, r, h, over, roof_h, seed_i + 5, rec, a0, a1)
	_add(st4, _m(rec, _roof_kind(rec)), node)
	if rec["age"] == "abandoned":
		_charred_rafters(node, Vector3(0, h, 0), r + over * 0.5, 4, roof_h, M_LOGS)
	if "patches" in rec["addons"]:
		_patches(node, rec, Vector3(0, h, 0), r + over * 0.6, roof_h)
	var rr := rec.duplicate()
	if rr["ridge"] == "crossed":
		rr["ridge"] = "knob"  # перекрестье досок — только на двускатных крышах
	_ridge_deco(node, rr, Vector3(0, h + roof_h + 0.5, 0), 0.0)
	return Vector3(0, h + roof_h + 0.4, 0)


func _wall_kind(rec: Dictionary) -> int:
	match rec["wall"]:
		"clay":
			return M_CLAY
		"wattle":
			return M_WATTLE
		"logs":
			return M_LOGS
		"stone":
			return M_SLATE
		"adobe":
			return M_ADOBE
		"felt":
			return M_FELT
		"leafwall":
			return M_LEAF
		"planks":
			return M_PLANKS
	return M_CLAY


## Материал кровли по рецепту (неизвестный — солома).
func _roof_kind(rec: Dictionary) -> int:
	return int(ROOF_KINDS.get(rec["roof_mat"], M_THATCH))


## Коническая кровля с толщиной: исподний свес → срез снопов → выпуклый скат → перевязь.
func _cone_roof(
	st: SurfaceTool,
	r_wall: float,
	y_wall: float,
	overhang: float,
	height: float,
	seed_value: int,
	rec: Dictionary,
	a0 := 0.0,
	a1 := TAU
) -> void:
	var re := r_wall + overhang
	var ye := y_wall - overhang * 0.6
	var prof := PackedVector2Array(
		[
			Vector2(r_wall - 0.08, y_wall + 0.12),
			Vector2(re - 0.05, ye - ROOF_THICK * 0.5),
			Vector2(re + 0.06, ye - ROOF_THICK * 0.2),
			Vector2(re, ye + ROOF_THICK * 0.4),
		]
	)
	var top := Vector2(0.35, y_wall + height)
	var start := prof[prof.size() - 1]
	for k in range(1, 8):
		var t := k / 8.0
		var q := start.lerp(top, t)
		q.x += sin(PI * t) * 0.12
		prof.append(q)
	prof.append(top)
	prof.append(Vector2(0.42, y_wall + height + 0.15))
	prof.append(Vector2(0.25, y_wall + height + 0.45))
	prof.append(Vector2(0.0, y_wall + height + 0.55))
	var sag := 0.1 + float(rec["wear"]) * 0.18
	var lumps := 0.06 if rec["roof_mat"] != "leaf" else 0.04
	lathe(st, prof, 36, seed_value, 0.025, lumps, sag, 10, a0, a1, -0.12, 1.0)


## Дверной проём в стене на плоскости x = p.x (дверь смотрит в +x): тёмный проём, косяки, дверь по почерку.
func _door(node: Node3D, rec: Dictionary, p: Vector3, half_w: float, wall_h: float) -> void:
	var dh := minf(1.7, wall_h - 0.1)
	if rec["age"] == "burnt":
		return
	var st := _st()
	quad(st, Vector3(p.x, 0, -half_w), Vector3(p.x, 0, half_w), Vector3(p.x, dh, half_w), Vector3(p.x, dh, -half_w))
	_add(st, _door_mat(rec), node, false)
	var st3 := _st()
	box(st3, Vector3(p.x - 0.1, 0, -half_w - 0.12), Vector3(p.x + 0.12, dh + 0.1, -half_w + 0.04))
	box(st3, Vector3(p.x - 0.1, 0, half_w - 0.04), Vector3(p.x + 0.12, dh + 0.1, half_w + 0.12))
	box(st3, Vector3(p.x - 0.1, dh - 0.02, -half_w - 0.2), Vector3(p.x + 0.15, dh + 0.14, half_w + 0.2))
	var door_kind := M_PAINTED if rec["door"] != "plain" else M_LOGS
	_add(st3, _m(rec, door_kind, rec["paint"] if door_kind == M_PAINTED else Color(0.8, 0.75, 0.7)), node)
	if rec["door"] == "carved" and rec["age"] != "abandoned":
		# резные концы притолоки — завитки культуры
		var st4 := _st()
		for sgn in [-1.0, 1.0]:
			cyl(
				st4,
				Vector3(p.x + 0.05, dh + 0.07, sgn * (half_w + 0.2)),
				Vector3(p.x + 0.05, dh + 0.35, sgn * (half_w + 0.32)),
				0.06,
				0.02,
				5
			)
		_add(st4, _m(rec, M_PAINTED, rec["paint"]), node)
	if rec["age"] != "abandoned" and not night:
		# полуоткрытая дверь из досок
		var std := _st()
		var hinge := Vector3(p.x + 0.02, 0, -half_w)
		var dir := Vector3(0.45, 0, 0.9).normalized()
		box(std, hinge + Vector3(0, 0.02, 0), hinge + dir * (half_w * 1.6) + Vector3(0.06, dh - 0.05, 0.0))
		_add(std, _m(rec, door_kind, rec["paint"] if door_kind == M_PAINTED else Color(0.7, 0.62, 0.55)), node)


## Прямоугольный дом: сруб, каменный, саманный, плетёный, дощатый, листовой. Дверь — в торце +x.
func _rect(node: Node3D, rec: Dictionary, s: float) -> Variant:
	var hw := 2.0 * s
	var hl := hw * float(rec["long"])
	var h := _wall_h(rec, (2.0 if rec["wall"] != "stone" else 1.9) * clampf(s, 0.85, 1.15))
	var wall: String = rec["wall"]
	var tint: Color = rec["wall_tint"]
	var dw := 0.55
	if rec["base"] == "stone_pad" or rec["base"] == "stone":
		var stp := _st()
		box(stp, Vector3(-hl - 0.15, -0.3, -hw - 0.15), Vector3(hl + 0.15, 0.25, hw + 0.15))
		_add(stp, _m(rec, M_STONE, Color(0.7, 0.68, 0.64)), node)
	match wall:
		"logs":
			_log_walls(node, rec, hl, hw, h, dw)
		"stone", "adobe":
			var th := 0.45 if wall == "stone" else 0.35
			var kind := M_SLATE if wall == "stone" else M_ADOBE
			var st := _st()
			_box_walls(st, hl, hw, h, th, dw, 1.75)
			_add(st, _m(rec, kind, tint, wall == "adobe"), node)
		_:
			# каркас: столбы по углам и у двери, между ними — плетень, доски или листья
			var kind := _wall_kind(rec)
			var st := _st()
			_box_walls(st, hl, hw, h, 0.12, dw, 1.75)
			_add(
				st, _m(rec, kind, Color(1, 1, 1) if kind != M_CLAY else tint, kind != M_WATTLE and kind != M_LEAF), node
			)
			var sp := _st()
			for c in [
				Vector2(-hl, -hw),
				Vector2(hl, -hw),
				Vector2(hl, hw),
				Vector2(-hl, hw),
				Vector2(hl, -dw - 0.1),
				Vector2(hl, dw + 0.1)
			]:
				cyl(sp, Vector3(c.x, -0.1, c.y), Vector3(c.x, h + 0.05, c.y), 0.1, 0.09, 6)
			_add(sp, _m(rec, M_LOGS, Color(0.75, 0.7, 0.65)), node)
	_door(node, rec, Vector3(hl + (0.0 if wall == "logs" else 0.02), 0, 0), dw, h)
	if rec["age"] == "burnt":
		_charred_rafters(node, Vector3(0, h, 0), hw, 6)
		return null
	var roof: String = rec["roof"]
	var over := 0.6 * float(rec["eave"])
	match roof:
		"flat":
			return _flat_roof(node, rec, hl, hw, h)
		"hip":
			_hip_roof(node, rec, hl, hw, h, over)
		_:
			var ridge_h := 2.3 * float(rec["pitch"]) * clampf(s, 0.8, 1.2)
			if roof == "low_gable":
				ridge_h *= 0.45
			_gable_roof(node, rec, hl, hw, h, over, ridge_h)
			return Vector3(-hl * 0.3, h + ridge_h + 0.2, 0)
	return Vector3(0, h + 2.0, 0)


## Стены-коробка с толщиной и проёмом двери в стене +x (ширина 2·dw, высота dh).
static func _box_walls(st: SurfaceTool, hl: float, hw: float, h: float, th: float, dw: float, dh: float) -> void:
	box(st, Vector3(-hl, 0, -hw), Vector3(hl, h, -hw + th))
	box(st, Vector3(-hl, 0, hw - th), Vector3(hl, h, hw))
	box(st, Vector3(-hl, 0, -hw + th), Vector3(-hl + th, h, hw - th))
	box(st, Vector3(hl - th, 0, -hw + th), Vector3(hl, h, -dw))
	box(st, Vector3(hl - th, 0, dw), Vector3(hl, h, hw - th))
	box(st, Vector3(hl - th, minf(dh, h - 0.05), -dw), Vector3(hl, h, dw))


## Сруб: брёвна венцами, концы торчат «в обло» на углах; в торце +x — проём двери.
func _log_walls(node: Node3D, rec: Dictionary, hl: float, hw: float, h: float, dw: float) -> void:
	var st := _st()
	var step := LOG_R * 1.75  # венцы врезаны друг в друга — без щелей
	var courses := int(h / step)
	var out := 0.32
	for i in courses:
		var y := LOG_R + i * step
		var y_cross := y + step * 0.5  # поперечные брёвна — на полвенца выше
		var jit := _rng.randf_range(-0.03, 0.03)
		for sz in [-1.0, 1.0]:
			cyl(st, Vector3(-hl - out, y, sz * hw), Vector3(hl + out + jit, y, sz * hw), LOG_R, LOG_R * 0.92, 7)
		if y_cross < h:
			cyl(st, Vector3(-hl, y_cross, -hw - out), Vector3(-hl, y_cross, hw + out), LOG_R, LOG_R * 0.92, 7)
			if y_cross < 1.75:
				cyl(st, Vector3(hl, y_cross, -hw - out), Vector3(hl, y_cross, -dw), LOG_R, LOG_R * 0.95, 7)
				cyl(st, Vector3(hl, y_cross, dw), Vector3(hl, y_cross, hw + out), LOG_R * 0.95, LOG_R, 7)
			else:
				cyl(st, Vector3(hl, y_cross, -hw - out), Vector3(hl, y_cross, hw + out), LOG_R, LOG_R * 0.92, 7)
	_add(st, _m(rec, M_LOGS, Color(0.95, 0.85, 0.72)), node)
	# мох и пакля между венцами — тёмная внутренняя стена
	var sf := _st()
	box(sf, Vector3(-hl + 0.05, 0, -hw + 0.05), Vector3(hl - 0.05, h - 0.05, hw - 0.05))
	_add(sf, mat(M_TURF, Color(0.5, 0.45, 0.35), rec["wear"]), node)
	# расписная доска-причелина над дверью у богатых
	if rec["pattern"] > 0 and rec["age"] != "burnt":
		var sb := _st()
		box(sb, Vector3(hl + 0.12, h - 0.45, -hw + 0.2), Vector3(hl + 0.18, h - 0.05, hw - 0.2))
		_add(
			sb,
			mat(
				M_PAINTED,
				rec["paint"],
				rec["wear"],
				0.0,
				rec["pattern"],
				(rec["paint"] as Color).lightened(0.5),
				Vector2(0.05, 0.4)
			),
			node
		)


## Двускатная крыша: скаты, торцы-фронтоны, конёк, украшение конька по почерку культуры.
func _gable_roof(node: Node3D, rec: Dictionary, hl: float, hw: float, h: float, over: float, ridge_h: float) -> void:
	var kind := _roof_kind(rec)
	var thin := kind in [M_PLANKS, M_BIRCH, M_SLATE, M_BARK]
	var thick := ROOF_THICK if not thin else 0.08
	var sag := (0.08 + float(rec["wear"]) * 0.2) * (0.4 if thin else 1.0)
	var lumps := 0.06 if kind in [M_THATCH, M_REED, M_TURF, M_LEAF] else 0.012
	var e_y := h - over * 0.55
	var r_y := h + ridge_h
	var st := _st()
	for sgn in [-1.0, 1.0]:
		var holes := []
		if rec["age"] == "abandoned" and sgn > 0.0:
			holes = [[0.25, 0.3, 0.7, 1.01]]
		elif rec["age"] == "old" and sgn > 0.0:
			holes = [[0.55, 0.45, 0.7, 0.7]]
		slope(
			st,
			Vector3(-hl - over, e_y, (hw + over) * sgn),
			Vector3(hl + over, e_y, (hw + over) * sgn),
			Vector3(-hl - over, r_y, 0),
			Vector3(hl + over, r_y, 0),
			Vector3(0, 0.3, sgn).normalized(),
			sag,
			lumps,
			thick,
			holes,
			thin
		)
	_add(st, _m(rec, kind), node)
	if rec["age"] == "abandoned":
		_charred_rafters(node, Vector3(0, h, 0), hw, 4, ridge_h, M_LOGS, hl)
	# фронтоны: у сруба — бревенчатые, у прочих — доски или стена
	var stg := _st()
	var gable_kind := M_PLANKS if rec["wall"] in ["logs", "planks", "wattle", "leafwall"] else _wall_kind(rec)
	for sx in [-1.0, 1.0]:
		var x: float = hl * sx
		var a := Vector3(x, h, -hw * sx)
		var b := Vector3(x, h, hw * sx)
		var c := Vector3(x, r_y - 0.15, 0)
		var nrm := Vector3(sx, 0, 0)
		for v in [[a, Vector2(-hw * sx, 0)], [b, Vector2(hw * sx, 0)], [c, Vector2(0, r_y - h)]]:
			stg.set_normal(nrm)
			stg.set_uv(v[1] + Vector2(0, h))
			stg.add_vertex(v[0])
	_add(stg, _m(rec, gable_kind, Color(0.9, 0.85, 0.8) if gable_kind == M_PLANKS else rec["wall_tint"]), node)
	# конёк
	var stk := _st()
	if kind in [M_THATCH, M_REED, M_TURF, M_LEAF]:
		box(stk, Vector3(-hl - over, r_y - 0.12, -0.2), Vector3(hl + over, r_y + 0.14, 0.2))
		_add(stk, _m(rec, kind, Color(0.85, 0.8, 0.75)), node)
		var stp := _st()
		for k in 5:
			var x := lerpf(-hl - over + 0.4, hl + over - 0.4, k / 4.0)
			cyl(stp, Vector3(x, r_y - 0.45, -0.55), Vector3(x, r_y + 0.25, 0.0), 0.045, 0.04, 5)
			cyl(stp, Vector3(x, r_y + 0.25, 0.0), Vector3(x, r_y - 0.45, 0.55), 0.04, 0.045, 5)
		_add(stp, _m(rec, M_LOGS, Color(0.75, 0.68, 0.6)), node)
	else:
		cyl(stk, Vector3(-hl - over - 0.1, r_y + 0.04, 0), Vector3(hl + over + 0.1, r_y + 0.04, 0), 0.16, 0.15, 8)
		_add(stk, _m(rec, M_LOGS), node)
	# причелины (доски по краю фронтона) и украшения конька
	var ridge_kind := M_PAINTED if rec["pattern"] > 0 else M_PLANKS
	var stb := _st()
	for sx in [-1.0, 1.0]:
		var x: float = (hl + over) * sx + 0.02 * sx
		for sz in [-1.0, 1.0]:
			var e := Vector3(x, e_y + 0.05, (hw + over) * sz)
			var t := Vector3(x, r_y + 0.1, 0)
			_plank(stb, e, t, 0.22, 0.05, Vector3(sx, 0, 0))
	_add(stb, _m(rec, ridge_kind, rec["paint"]), node)
	for sx in [-1.0, 1.0]:
		_ridge_deco(node, rec, Vector3((hl + over) * sx, r_y + 0.1, 0), 0.0 if sx > 0 else PI)


## Доска от a до b шириной w и толщиной t, плашмя к нормали n.
static func _plank(st: SurfaceTool, a: Vector3, b: Vector3, w: float, t: float, n: Vector3) -> void:
	var along := (b - a).normalized()
	var side := n.cross(along).normalized() * w * 0.5
	var nn := n * t * 0.5
	quad(st, a - side + nn, b - side + nn, b + side + nn, a + side + nn)
	quad(st, a + side - nn, b + side - nn, b - side - nn, a - side - nn)
	quad(st, a + side + nn, b + side + nn, b + side - nn, a + side - nn)
	quad(st, a - side - nn, b - side - nn, b - side + nn, a - side + nn)


## Вальмовая (четырёхскатная) крыша: пирамида с коньком, свес большой (тропики, побережье).
func _hip_roof(node: Node3D, rec: Dictionary, hl: float, hw: float, h: float, over: float) -> void:
	var kind := _roof_kind(rec)
	var over2 := over * 1.4
	var e_y := h - over2 * 0.6
	var ridge_h := 2.6 * float(rec["pitch"])
	var r_y := h + ridge_h
	var rl := maxf(hl - hw, 0.2)
	var eaves := [
		Vector3(-hl - over2, e_y, -hw - over2),
		Vector3(hl + over2, e_y, -hw - over2),
		Vector3(hl + over2, e_y, hw + over2),
		Vector3(-hl - over2, e_y, hw + over2)
	]
	var ridge := [Vector3(-rl, r_y, 0), Vector3(rl, r_y, 0)]
	var st := _st()
	var sag := 0.1 + float(rec["wear"]) * 0.15
	var holes := [] if rec["age"] != "abandoned" else [[0.3, 0.2, 0.65, 1.01]]
	slope(st, eaves[0], eaves[1], ridge[0], ridge[1], Vector3(0, 0.3, -1).normalized(), sag, 0.05, ROOF_THICK)
	slope(st, eaves[2], eaves[3], ridge[1], ridge[0], Vector3(0, 0.3, 1).normalized(), sag, 0.05, ROOF_THICK, holes)
	slope(st, eaves[3], eaves[0], ridge[0], ridge[0], Vector3(-1, 0.3, 0).normalized(), sag * 0.6, 0.05, ROOF_THICK)
	slope(st, eaves[1], eaves[2], ridge[1], ridge[1], Vector3(1, 0.3, 0).normalized(), sag * 0.6, 0.05, ROOF_THICK)
	_add(st, _m(rec, kind), node)
	var stk := _st()
	box(stk, Vector3(-rl - 0.2, r_y - 0.12, -0.2), Vector3(rl + 0.2, r_y + 0.15, 0.2))
	_add(stk, _m(rec, kind, Color(0.8, 0.75, 0.7)), node)
	for sx in [-1.0, 1.0]:
		_ridge_deco(node, rec, Vector3(rl * sx, r_y + 0.1, 0), 0.0 if sx > 0 else PI)


## Плоская крыша (пустыня, горы): балки-«виги» торчат из стены, глиняный настил, бортик, водостоки;
## у богатых — второй ярус уступом и лестница. Возвращает точку дыма (дымоход).
func _flat_roof(node: Node3D, rec: Dictionary, hl: float, hw: float, h: float) -> Vector3:
	var st := _st()
	var slab_kind := M_EARTH if rec["roof_mat"] == "earth" else M_SLATE
	box(st, Vector3(-hl - 0.08, h, -hw - 0.08), Vector3(hl + 0.08, h + 0.18, hw + 0.08))
	_add(st, _m(rec, slab_kind), node)
	var wall_kind := _wall_kind(rec)
	var sp := _st()
	var par := 0.35
	box(sp, Vector3(-hl - 0.08, h + 0.18, -hw - 0.08), Vector3(hl + 0.08, h + 0.18 + par, -hw + 0.12))
	box(sp, Vector3(-hl - 0.08, h + 0.18, hw - 0.12), Vector3(hl + 0.08, h + 0.18 + par, hw + 0.08))
	box(sp, Vector3(-hl - 0.08, h + 0.18, -hw + 0.12), Vector3(-hl + 0.12, h + 0.18 + par, hw - 0.12))
	box(sp, Vector3(hl - 0.12, h + 0.18, -hw + 0.12), Vector3(hl + 0.08, h + 0.18 + par, hw - 0.12))
	_add(sp, _m(rec, wall_kind, rec["wall_tint"]), node)
	var sv := _st()
	var n := int(hl * 2.0 / 0.7)
	for k in n:
		var x := -hl + 0.35 + k * 0.7
		cyl(sv, Vector3(x, h - 0.12, -hw - 0.45), Vector3(x, h - 0.12, hw + 0.45), 0.09, 0.08, 6, true)
	# водостоки
	cyl(sv, Vector3(-hl * 0.4, h + 0.25, hw), Vector3(-hl * 0.4, h + 0.2, hw + 0.6), 0.1, 0.1, 5)
	_add(sv, _m(rec, M_LOGS, Color(0.85, 0.78, 0.7)), node)
	var smoke := Vector3(-hl * 0.5, h + 1.2, -hw * 0.4)
	var sc := _st()
	box(sc, Vector3(-hl * 0.5 - 0.3, h + 0.18, -hw * 0.4 - 0.3), Vector3(-hl * 0.5 + 0.3, h + 1.0, -hw * 0.4 + 0.3))
	_add(sc, _m(rec, wall_kind, rec["wall_tint"]), node)
	if rec["wealth"] >= 2 and rec["age"] != "burnt":
		# второй ярус уступом
		var h2 := h * 0.85
		var up := Node3D.new()
		up.position = Vector3(-hl * 0.35, h + 0.18, 0)
		node.add_child(up)
		var hl2 := hl * 0.5
		var hw2 := hw * 0.7
		var s2 := _st()
		_box_walls(s2, hl2, hw2, h2, 0.3, 0.4, 1.6)
		_add(s2, _m(rec, wall_kind, rec["wall_tint"], true), up)
		_door(up, rec, Vector3(hl2 + 0.02, 0, 0), 0.4, h2)
		var s3 := _st()
		box(s3, Vector3(-hl2 - 0.08, h2, -hw2 - 0.08), Vector3(hl2 + 0.08, h2 + 0.18, hw2 + 0.08))
		box(s3, Vector3(-hl2 - 0.08, h2 + 0.18, -hw2 - 0.08), Vector3(hl2 + 0.08, h2 + 0.45, -hw2 + 0.1))
		box(s3, Vector3(-hl2 - 0.08, h2 + 0.18, hw2 - 0.1), Vector3(hl2 + 0.08, h2 + 0.45, hw2 + 0.08))
		_add(s3, _m(rec, slab_kind), up)
		var s4 := _st()
		for k in int(hw2 * 2.0 / 0.7):
			var z := -hw2 + 0.35 + k * 0.7
			cyl(s4, Vector3(-hl2 - 0.4, h2 - 0.12, z), Vector3(hl2 + 0.4, h2 - 0.12, z), 0.08, 0.07, 6, true)
		# лестница с земли на крышу
		var lx := hl * 0.55
		for sz in [-0.3, 0.3]:
			cyl(
				s4, Vector3(lx + 1.2, -0.05, hw * 0.55 + sz), Vector3(lx + 0.2, h + 0.9, hw * 0.55 + sz), 0.05, 0.045, 5
			)
		for k in 7:
			var t := (k + 0.5) / 7.0
			var p := Vector3(lerpf(lx + 1.2, lx + 0.2, t), lerpf(-0.05, h + 0.9, t), hw * 0.55)
			cyl(s4, p + Vector3(0, 0, -0.33), p + Vector3(0, 0, 0.33), 0.035, 0.035, 5)
		_add(s4, _m(rec, M_LOGS, Color(0.85, 0.78, 0.7)), node)
		smoke = up.position + Vector3(-hl2 * 0.4, h2 + 1.0, 0)
	return smoke


## Юрта: решётчатая стена под войлоком, купол на жердях, верхний круг (тундук), перевязь, расписная дверь.
func _yurt(node: Node3D, rec: Dictionary, s: float) -> Variant:
	var r := 2.9 * s
	var h := _wall_h(rec, 1.55)
	var seed_i: int = rec["seed"]
	var door := 0.38 / s
	var felt_tint := Color(1.0, 0.98, 0.94) if rec["wealth"] >= 2 else Color(0.82, 0.78, 0.72)
	rec["band_high"] = true
	var st := _st()
	lathe(
		st,
		PackedVector2Array([Vector2(r + 0.04, -0.05), Vector2(r, h * 0.5), Vector2(r * 0.99, h)]),
		32,
		seed_i,
		0.012,
		0.02,
		0.0,
		0,
		door,
		TAU - door,
		-0.05,
		h
	)
	_add(st, _m(rec, M_FELT, felt_tint, rec["wealth"] >= 1), node)
	_door(node, rec, Vector3(r * cos(door) - 0.02, 0, 0), r * sin(door), h)
	if rec["age"] == "burnt":
		_charred_rafters(node, Vector3(0, h, 0), r, 9)
		return null
	# купол из жердей под войлоком: пологий
	var dome_h := 1.25 * clampf(float(rec["pitch"]), 0.85, 1.15) * clampf(s, 0.9, 1.2)
	var crown := 0.55 * s
	var sr := _st()
	var prof := PackedVector2Array(
		[
			Vector2(r - 0.05, h - 0.05),
			Vector2(r + 0.08, h - 0.02),
			Vector2(r * 0.7, h + dome_h * 0.55),
			Vector2(crown + 0.1, h + dome_h)
		]
	)
	var a0 := 0.0
	if rec["age"] == "abandoned":
		a0 = 1.2
	lathe(sr, prof, 32, seed_i + 3, 0.01, 0.025, 0.05 + float(rec["wear"]) * 0.08, 16, a0, TAU, 0.0, 1.0)
	_add(sr, _m(rec, M_FELT, felt_tint.darkened(0.06)), node)
	# тундук — деревянный круг наверху и перекрестье
	var sw := _st()
	lathe(
		sw,
		PackedVector2Array(
			[
				Vector2(crown + 0.1, h + dome_h - 0.05),
				Vector2(crown + 0.08, h + dome_h + 0.1),
				Vector2(crown - 0.05, h + dome_h + 0.1)
			]
		),
		20,
		1,
		0.0
	)
	for k in 2:
		var a := PI * 0.5 * k
		var d := Vector3(cos(a), 0, sin(a)) * crown
		cyl(sw, Vector3(0, h + dome_h + 0.18, 0) - d, Vector3(0, h + dome_h + 0.18, 0) + d, 0.04, 0.04, 5)
	_add(sw, _m(rec, M_PAINTED if rec["wealth"] >= 1 else M_LOGS, rec["paint"]), node)
	# перевязь: волосяные верёвки по стене и куполу
	var sb := _st()
	for y in [h * 0.3, h * 0.75]:
		lathe(
			sb,
			PackedVector2Array([Vector2(r + 0.05, y), Vector2(r + 0.05, y + 0.07)]),
			32,
			seed_i,
			0.012,
			0.0,
			0.0,
			0,
			door + 0.05,
			TAU - door - 0.05,
			0.0,
			0.1
		)
	for k in 4:
		var a := TAU * (k + 0.5) / 4.0
		var d := Vector3(cos(a), 0, sin(a))
		cyl(
			sb,
			d * (r + 0.12) + Vector3(0, h + 0.02, 0),
			d * (crown + 0.2) + Vector3(0, h + dome_h + 0.03, 0),
			0.025,
			0.025,
			4
		)
	_add(sb, mat(M_CLOTH, Color(0.25, 0.2, 0.15)), node)
	if "patches" in rec["addons"] or rec["wealth"] == 0:
		_patches(node, rec, Vector3(0, h, 0), r * 0.85, dome_h * 0.6, M_FELT)
	return Vector3(0, h + dome_h + 0.4, 0)


## Чум / шатёр из шкур на жердях (бедные кочевники, охотники).
func _tent(node: Node3D, rec: Dictionary, s: float) -> Variant:
	var r := 2.0 * s + 0.4
	var h := 3.6 * clampf(s, 0.8, 1.1)
	var door := 0.35
	var seed_i: int = rec["seed"]
	if rec["age"] == "burnt":
		_charred_rafters(node, Vector3(0, 0.1, 0), r, 9, h * 0.6)
		return null
	var st := _st()
	var prof := PackedVector2Array([Vector2(r, -0.05), Vector2(r * 0.6, h * 0.4), Vector2(0.15, h * 0.92)])
	var a0 := door if rec["age"] != "abandoned" else 1.4
	lathe(st, prof, 14, seed_i, 0.05, 0.02, 0.05, 7, a0, TAU - door, 0.0, h)
	_add(st, _m(rec, M_LEATHER, Color(1, 1, 1), rec["wealth"] >= 1), node)
	var sp := _st()
	for k in 10:
		var a := TAU * k / 10.0 + 0.2
		cyl(
			sp,
			Vector3(cos(a) * (r + 0.05), -0.05, sin(a) * (r + 0.05)),
			Vector3(cos(a + 3.0) * 0.4, h + 0.7, sin(a + 3.0) * 0.4),
			0.04,
			0.025,
			5
		)
	_add(sp, _m(rec, M_LOGS, Color(0.6, 0.52, 0.45)), node)
	var sd := _st()
	var dx := r * cos(door) * 0.9
	var dz := r * sin(door) * 0.9
	quad(
		sd, Vector3(dx, -0.05, -dz), Vector3(dx, -0.05, dz), Vector3(0.5, 1.5, dz * 0.25), Vector3(0.5, 1.5, -dz * 0.25)
	)
	_add(sd, _door_mat(rec), node, false)
	return Vector3(0, h + 0.2, 0)


## Землянка: холм дёрна (или земли), вход из жердей, дымоход.
func _pit(node: Node3D, rec: Dictionary, s: float) -> Variant:
	var r := 3.0 * s
	var st := _st()
	var kind := M_TURF if rec["nature"] != "steppe" else M_EARTH
	Settlement._dome(st, Vector3(0, -0.2, 0), r, 1.35 * s + 0.1, 6, 24, 0.07, int(rec["seed"]))
	_add(st, _m(rec, kind), node)
	var ste := _st()
	if rec["age"] != "burnt":
		box(ste, Vector3(r - 0.9, 0, -0.55), Vector3(r + 0.4, 0.12, 0.55))
		box(ste, Vector3(r - 0.3, 0, -0.62), Vector3(r - 0.15, 1.15, -0.48))
		box(ste, Vector3(r - 0.3, 0, 0.48), Vector3(r - 0.15, 1.15, 0.62))
		box(ste, Vector3(r - 0.9, 1.05, -0.7), Vector3(r - 0.1, 1.2, 0.7))
		_add(ste, _m(rec, M_LOGS, Color(0.85, 0.8, 0.75)), node)
		var sd := _st()
		quad(
			sd,
			Vector3(r - 0.35, 0, -0.48),
			Vector3(r - 0.35, 0, 0.48),
			Vector3(r - 0.35, 1.05, 0.48),
			Vector3(r - 0.35, 1.05, -0.48)
		)
		_add(sd, _door_mat(rec), node, false)
	else:
		_charred_rafters(node, Vector3(0, 0.6 * s, 0), r * 0.7, 5)
	var sc := _st()
	cyl(sc, Vector3(-r * 0.25, 0.8 * s, 0), Vector3(-r * 0.25, 1.75 * s, 0), 0.22, 0.18, 7)
	_add(sc, _m(rec, M_STONE if rec["nature"] != "steppe" else M_CLAY), node)
	return Vector3(-r * 0.25, 1.9 * s, 0)


## Сваи (тропики, болота, у воды): столбы, настил, лестница. Возвращает высоту пола.
func _stilts(node: Node3D, rec: Dictionary, s: float) -> float:
	var lift := 1.6 + s * 0.4
	var hw := 2.0 * s + 0.4
	var hl := hw * float(rec["long"]) if rec["plan"] == "rect" else hw + 0.3
	if rec["plan"] == "round":
		hw = 2.5 * s + 0.6
		hl = hw
	var st := _st()
	var nx := maxi(2, int(hl / 1.3) + 1)
	for i in nx + 1:
		for sz in [-1.0, 0.0, 1.0]:
			var x := lerpf(-hl, hl, float(i) / nx)
			var lean := Vector3(_rng.randf_range(-0.06, 0.06), 0, _rng.randf_range(-0.06, 0.06))
			cyl(st, Vector3(x, -0.4, sz * hw) + lean, Vector3(x, lift, sz * hw), 0.11, 0.09, 6)
	# ригели и лестница
	for sz in [-1.0, 1.0]:
		cyl(st, Vector3(-hl - 0.2, lift - 0.15, sz * hw), Vector3(hl + 0.2, lift - 0.15, sz * hw), 0.08, 0.08, 6)
	var lx := hl + 0.3
	for sz in [-0.32, 0.32]:
		cyl(st, Vector3(lx + 1.3, -0.05, sz), Vector3(lx + 0.1, lift + 0.1, sz), 0.05, 0.045, 5)
	for k in 6:
		var t := (k + 0.5) / 6.0
		var p := Vector3(lerpf(lx + 1.3, lx + 0.1, t), lerpf(-0.05, lift + 0.1, t), 0)
		cyl(st, p + Vector3(0, 0, -0.36), p + Vector3(0, 0, 0.36), 0.035, 0.035, 5)
	_add(st, _m(rec, M_LOGS, Color(0.8, 0.74, 0.66)), node)
	var sd := _st()
	box(sd, Vector3(-hl - 0.3, lift - 0.06, -hw - 0.3), Vector3(hl + 0.6, lift + 0.04, hw + 0.3))
	_add(sd, _m(rec, M_PLANKS, Color(0.9, 0.85, 0.8)), node)
	return lift + 0.04


## Обгоревшие или оголённые стропила: торчат из остатков стен (пожар) или из дыры в крыше (заброшено).
func _charred_rafters(node: Node3D, c: Vector3, r: float, n: int, h := 1.8, kind := M_CHAR, hl := 0.0) -> void:
	var st := _st()
	for k in n:
		var a := TAU * k / n + _rng.randf_range(-0.2, 0.2)
		var foot := c + Vector3(cos(a) * r, 0, sin(a) * r)
		if hl > 0.0:
			foot = c + Vector3(_rng.randf_range(-hl, hl), 0, r * (1.0 if k % 2 == 0 else -1.0))
		var top := c + Vector3(cos(a) * r * 0.3, h * _rng.randf_range(0.5, 1.0), sin(a) * r * 0.3)
		if hl > 0.0:
			top = Vector3(foot.x, c.y + h * 0.95, 0)
		if kind == M_CHAR and _rng.randf() < 0.4:
			top = foot + Vector3(_rng.randf_range(-0.8, 0.8), 0.2, _rng.randf_range(-0.8, 0.8))  # упавшая балка
		cyl(st, foot, top, 0.09, 0.06, 6)
	_add(st, mat(kind, Color(0.7, 0.65, 0.6), 1.0), node)


## Заплаты на кровле (бедный дом): пятна другого материала.
func _patches(node: Node3D, _rec: Dictionary, c: Vector3, r: float, h: float, kind := M_BARK) -> void:
	var st := _st()
	for k in 3:
		var a := _rng.randf() * TAU
		var d := Vector3(cos(a), 0, sin(a))
		var p := c + d * r * 0.75 + Vector3(0, h * 0.3, 0)
		var side := Vector3(-d.z, 0, d.x) * 0.5
		var up := (Vector3(0, h, 0) - d * r).normalized() * 0.55
		quad(st, p - side - up + d * 0.12, p + side - up + d * 0.12, p + side + up + d * 0.05, p - side + up + d * 0.05)
	_add(st, mat(kind, Color(0.9, 0.85, 0.8), 0.8), node)


## Украшение конька по почерку культуры: рога, перекрестье досок, шар-навершие, птица.
func _ridge_deco(node: Node3D, rec: Dictionary, p: Vector3, yaw: float) -> void:
	var kind: String = rec["ridge"]
	if kind == "none" or rec["age"] in ["burnt"]:
		return
	var st := _st()
	var b := Basis(Vector3.UP, yaw)
	match kind:
		"horns":
			for sz in [-1.0, 1.0]:
				var a := p + b * Vector3(0.05, 0.0, 0.1 * sz)
				var m := p + b * Vector3(0.15, 0.45, 0.35 * sz)
				var t := p + b * Vector3(0.35, 0.75, 0.2 * sz)
				cyl(st, a, m, 0.07, 0.05, 6)
				cyl(st, m, t, 0.05, 0.01, 6)
		"crossed":
			for sz in [-1.0, 1.0]:
				_plank(
					st,
					p + b * Vector3(0, -0.15, -0.25 * sz),
					p + b * Vector3(0, 0.5, 0.3 * sz),
					0.12,
					0.04,
					b * Vector3(1, 0, 0)
				)
		"knob":
			cyl(st, p, p + Vector3(0, 0.35, 0), 0.06, 0.06, 6)
			Settlement._dome(st, p + Vector3(0, 0.33, 0), 0.16, 0.22, 3, 10, 0.0, 1)
			Settlement._dome(st, p + Vector3(0, 0.35, 0), 0.16, -0.12, 2, 10, 0.0, 1)
		"bird":
			cyl(st, p, p + Vector3(0, 0.4, 0), 0.05, 0.04, 5)
			var c := p + Vector3(0, 0.5, 0)
			cyl(st, c - b * Vector3(0.25, 0, 0), c + b * Vector3(0.3, 0.05, 0), 0.07, 0.03, 6)
			cyl(st, c + b * Vector3(0.22, 0.02, 0), c + b * Vector3(0.32, 0.2, 0), 0.04, 0.035, 5)
			for sz in [-1.0, 1.0]:
				_plank(st, c, c + b * Vector3(-0.1, 0.18, 0.4 * sz), 0.14, 0.03, Vector3.UP)
	var deco := M_PAINTED if rec["wealth"] >= 2 else M_LOGS
	_add(st, _m(rec, deco, rec["paint"] if deco == M_PAINTED else Color(0.8, 0.72, 0.62)), node)


# =========================================================================
# Пристройки и убранство по богатству
# =========================================================================


func _addons(node: Node3D, rec: Dictionary, _s: float, radius: float) -> void:
	var adds: Array = rec["addons"]
	var burnt: bool = rec["age"] == "burnt"
	if "porch" in adds and not burnt and rec["base"] != "stilts":
		_porch(node, rec, radius)
	if "leanto" in adds:
		_leanto(node, rec, radius)
	if "annex" in adds and not burnt:
		var sub := rec.duplicate(true)
		sub["size"] = float(rec["size"]) * 0.62
		sub["addons"] = []
		sub["wealth"] = 1
		sub["seed"] = int(rec["seed"]) + 101
		if sub["plan"] in ["pit", "tent"]:
			sub["plan"] = "rect"
		var off := Vector3(-radius * 0.35, 0, radius * 1.05 + 1.2)
		var child := build(node, sub, off, 0.3)
		child.position.y = 0.0
	if "fence" in adds:
		_fence(node, rec, radius + 3.0, "palisade" in adds)
	if "totem" in adds and not burnt:
		totem(node, rec["totem"], Vector3(radius + 2.2, 0, -radius * 0.6), rec["paint"], rec["wear"])
	if "banner" in adds and not burnt:
		_banner(node, rec, Vector3(radius + 2.0, 0, radius * 0.6))
	if "woodpile" in adds and not burnt:
		_woodpile(node, rec, Vector3(-radius * 0.2, 0, -radius - 0.6))
	if "jars" in adds and not burnt:
		_jars(node, rec, Vector3(radius * 0.4, 0, -radius - 0.4))
	if rec["age"] == "abandoned":
		_weeds(node, radius)


## Навес над входом на двух столбах.
func _porch(node: Node3D, rec: Dictionary, radius: float) -> void:
	var x0 := radius * (0.72 if rec["plan"] == "round" else 0.68)
	if rec["plan"] == "yurt":
		return
	var st := _st()
	for sz in [-1.0, 1.0]:
		cyl(st, Vector3(x0 + 1.4, -0.05, sz * 1.0), Vector3(x0 + 1.4, 2.0, sz * 1.0), 0.07, 0.06, 6)
	cyl(st, Vector3(x0 + 1.4, 2.0, -1.2), Vector3(x0 + 1.4, 2.0, 1.2), 0.07, 0.07, 6)
	_add(st, _m(rec, M_PAINTED if rec["pattern"] > 0 else M_LOGS, rec["paint"]), node)
	var sr := _st()
	slope(
		sr,
		Vector3(x0 + 1.7, 1.95, -1.4),
		Vector3(x0 + 1.7, 1.95, 1.4),
		Vector3(x0 - 0.2, 2.45, -1.4),
		Vector3(x0 - 0.2, 2.45, 1.4),
		Vector3(1, 1, 0).normalized(),
		0.05,
		0.03,
		0.1
	)
	_add(sr, _m(rec, _roof_kind(rec) if rec["roof_mat"] not in ["earth", "felt"] else M_PLANKS), node)


## Пристройка-сарай под односкатной крышей у задней стены.
func _leanto(node: Node3D, rec: Dictionary, radius: float) -> void:
	var x1 := -radius * 0.75
	var x0 := x1 - 2.4
	var hz := 1.6
	var h := 1.5 if rec["age"] != "burnt" else 0.7
	var st := _st()
	var kind := _wall_kind(rec)
	if kind == M_FELT:
		kind = M_WATTLE
	box(st, Vector3(x0, 0, -hz), Vector3(x0 + 0.15, h, hz))
	box(st, Vector3(x0, 0, -hz), Vector3(x1, h, -hz + 0.12))
	_add(st, _m(rec, kind, rec["wall_tint"]), node)
	if rec["age"] == "burnt":
		return
	var sr := _st()
	slope(
		sr,
		Vector3(x0 - 0.4, h, -hz - 0.3),
		Vector3(x0 - 0.4, h, hz + 0.3),
		Vector3(x1 + 0.2, h + 1.0, -hz - 0.3),
		Vector3(x1 + 0.2, h + 1.0, hz + 0.3),
		Vector3(-1, 1, 0).normalized(),
		0.06,
		0.04,
		0.15
	)
	var rk := _roof_kind(rec)
	if rk in [M_EARTH, M_FELT, M_SLATE]:
		rk = M_PLANKS
	_add(sr, _m(rec, rk), node)
	var sp := _st()
	for z in [-hz, hz]:
		cyl(sp, Vector3(x0 - 0.2, -0.05, z), Vector3(x0 - 0.2, h + 0.05, z), 0.07, 0.06, 5)
	_add(sp, _m(rec, M_LOGS), node)


## Ограда двора (богатые): плетень или жердяная; у правителя — частокол из заострённых брёвен.
func _fence(node: Node3D, rec: Dictionary, r: float, palisade: bool) -> void:
	var st := _st()
	var gate := 0.35
	var n := int(TAU * r / (0.32 if palisade else 1.6))
	var stb := _st()
	var broken: bool = rec["age"] in ["abandoned", "burnt"]
	for k in n:
		var a := lerpf(gate, TAU - gate, float(k) / (n - 1))
		if broken and _rng.randf() < 0.35:
			continue
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		if palisade:
			var hh := _rng.randf_range(2.4, 2.9)
			cyl(st, p + Vector3(0, -0.2, 0), p + Vector3(0, hh, 0), 0.15, 0.14, 6)
			cyl(st, p + Vector3(0, hh, 0), p + Vector3(0, hh + 0.35, 0), 0.14, 0.01, 6)
		else:
			cyl(st, p + Vector3(0, -0.1, 0), p + Vector3(0, 1.15, 0), 0.06, 0.05, 5)
			if k < n - 1:
				var a2 := lerpf(gate, TAU - gate, float(k + 1) / (n - 1))
				var p2 := Vector3(cos(a2) * r, 0, sin(a2) * r)
				var side := (p2 - p).cross(Vector3.UP).normalized() * 0.04
				quad(
					stb,
					p + side + Vector3(0, 0.15, 0),
					p2 + side + Vector3(0, 0.15, 0),
					p2 + side + Vector3(0, 1.0, 0),
					p + side + Vector3(0, 1.0, 0)
				)
				quad(
					stb,
					p2 - side + Vector3(0, 0.15, 0),
					p - side + Vector3(0, 0.15, 0),
					p - side + Vector3(0, 1.0, 0),
					p2 - side + Vector3(0, 1.0, 0)
				)
	_add(st, _m(rec, M_LOGS, Color(0.8, 0.74, 0.66)), node)
	if not palisade:
		_add(stb, _m(rec, M_WATTLE), node)


## Тотемный столб: кольца резьбы, навершие (рога, птица, лики), краска культуры.
func totem(node: Node3D, kind: String, p: Vector3, paint: Color, wear := 0.3) -> void:
	var st := _st()
	var h := 4.2
	cyl(st, p + Vector3(0, -0.3, 0), p + Vector3(0, h, 0), 0.2, 0.17, 8)
	var sp := _st()
	match kind:
		"rings":
			for k in 4:
				var y := 1.2 + k * 0.7
				Settlement._ring(sp, p + Vector3(0, y, 0), 0.26, 0.26, 0.18, 10)
		"heads":
			for k in 3:
				var y := 1.4 + k * 0.95
				Settlement._dome(sp, p + Vector3(0, y, 0), 0.28, 0.4, 3, 10, 0.05, k)
				Settlement._dome(sp, p + Vector3(0, y + 0.01, 0), 0.28, -0.3, 2, 10, 0.05, k)
				box(sp, p + Vector3(0.18, y + 0.05, -0.18), p + Vector3(0.3, y + 0.12, 0.18))  # рот
		"horns":
			for sz in [-1.0, 1.0]:
				cyl(sp, p + Vector3(0, h - 0.1, 0), p + Vector3(0, h + 0.5, 0.6 * sz), 0.1, 0.06, 6)
				cyl(sp, p + Vector3(0, h + 0.5, 0.6 * sz), p + Vector3(0, h + 1.1, 0.45 * sz), 0.06, 0.01, 6)
		"bird":
			var c := p + Vector3(0, h + 0.2, 0)
			cyl(sp, c - Vector3(0.4, 0, 0), c + Vector3(0.45, 0.1, 0), 0.14, 0.05, 7)
			for sz in [-1.0, 1.0]:
				_plank(sp, c, c + Vector3(-0.2, 0.35, 0.9 * sz), 0.3, 0.05, Vector3.UP)
	_add(st, mat(M_LOGS, Color(0.85, 0.78, 0.7), wear), node)
	_add(sp, mat(M_PAINTED, paint, wear), node)


func _banner(node: Node3D, rec: Dictionary, p: Vector3) -> void:
	var st := _st()
	cyl(st, p + Vector3(0, -0.3, 0), p + Vector3(0, 5.5, 0), 0.08, 0.06, 6)
	_add(st, _m(rec, M_LOGS), node)
	var sb := _st()
	var top := p + Vector3(0, 5.3, 0)
	# полотнище с изгибом от ветра
	var pts := []
	for i in 6:
		var u := i / 5.0
		pts.append(top + Vector3(sin(u * 3.0) * 0.15, -0.05 * u, u * 1.5))
	for i in 5:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		quad(sb, a + Vector3(0, -1.1, 0), b + Vector3(0, -1.1, 0), b, a, Vector2(i * 0.3, 0))
		quad(sb, b + Vector3(0, -1.1, 0), a + Vector3(0, -1.1, 0), a, b, Vector2(i * 0.3, 0))
	_add(sb, mat(M_CLOTH, rec["paint"], rec["wear"]), node, true)


func _woodpile(node: Node3D, rec: Dictionary, base: Vector3) -> void:
	var st := _st()
	for row in 3:
		for k in 7 - row:
			var c := base + Vector3(-0.8 + k * 0.23 + row * 0.11, 0.12 + row * 0.21, 0)
			cyl(st, c + Vector3(0, 0, -0.5), c + Vector3(0, 0, 0.5), 0.11, 0.1, 6, true)
	_add(st, _m(rec, M_LOGS, Color(0.95, 0.85, 0.72)), node)


func _jars(node: Node3D, rec: Dictionary, base: Vector3) -> void:
	var st := _st()
	for k in 4:
		var c := base + Vector3(k * 0.55 - 0.8, 0, _rng.randf_range(-0.2, 0.2))
		var s := _rng.randf_range(0.25, 0.38)
		Settlement._ring(st, c, s * 0.6, s, s * 1.1, 10)
		Settlement._ring(st, c + Vector3(0, s * 1.1, 0), s, s * 0.45, s * 0.7, 10)
	_add(st, mat(M_CLAY, Color(1.2, 0.85, 0.65), rec["wear"]), node)


## Бурьян у заброшенного дома: пучки высокой сухой травы (по 6 травинок).
func _weeds(node: Node3D, radius: float) -> void:
	var st := _st()
	for k in 40:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(radius * 0.55, radius * 1.25)
		var c := Vector3(cos(a) * r, 0, sin(a) * r)
		var h := _rng.randf_range(0.5, 1.1)
		for b in 6:
			var ang := _rng.randf() * TAU
			var d := Vector3(cos(ang), 0, sin(ang))
			var side := Vector3(-d.z, 0, d.x) * 0.03
			var tip := c + d * _rng.randf_range(0.1, 0.3) + Vector3(0, h * _rng.randf_range(0.7, 1.0), 0)
			for v in [
				[c - side, Vector2(0, 0)],
				[tip, Vector2(0.5, 1)],
				[c + side, Vector2(1, 0)],
				[c + side, Vector2(1, 0)],
				[tip, Vector2(0.5, 1)],
				[c - side, Vector2(0, 0)]
			]:
				st.set_normal(Vector3(d.x, 0.6, d.z).normalized())
				st.set_uv(v[1])
				st.add_vertex(v[0])
	_add(st, mat(8, Color(0.26, 0.24, 0.13)), node, false)


## Пепелище: тёмное пятно золы с углями.
func _ash(node: Node3D, r: float) -> void:
	var st := _st()
	Settlement._dome(st, Vector3(0, -0.05, 0), r, 0.12, 2, 20, 0.15, 3)
	_add(st, mat(M_CHAR, Color(1, 1, 1), 1.0), node, false)


# =========================================================================
# Мастерские по занятиям и святилища
# =========================================================================


## Постройка занятия рядом с домом. trade: hunter, potter, smith, farmer, herder, priest, fisher.
func workshop(
	parent: Node3D,
	trade: String,
	cult: Dictionary,
	nature: String,
	age: String,
	pos: Vector3,
	yaw: float,
	seed_value: int
) -> Node3D:
	_rng.seed = seed_value
	var node := Node3D.new()
	node.name = "work_%s" % trade
	node.position = pos
	node.rotation.y = yaw
	parent.add_child(node)
	var rec := recipe(nature, cult, 1, age, seed_value)
	var smoke: Array = []
	match trade:
		"hunter":
			_hide_frame(node, rec, Vector3(0, 0, 0))
			_hide_frame(node, rec, Vector3(0.4, 0, 2.2))
			smoke.append(_smokehouse(node, rec, Vector3(-2.8, 0, 0.8)))
		"potter":
			smoke.append(_kiln(node, rec, Vector3(0, 0, 0)))
			_pottery_shelf(node, rec, Vector3(-2.6, 0, 1.0))
		"smith":
			smoke.append(_forge(node, rec, Vector3.ZERO))
		"farmer":
			_granary(node, rec, Vector3(0, 0, 0))
			_threshing(node, rec, Vector3(3.4, 0, 0.5))
		"herder":
			_pen(node, rec, Vector3(0, 0, 0), 4.2)
		"priest":
			smoke.append(shrine(node, cult["faith"], cult, rec, Vector3.ZERO))
		"fisher":
			_boat(node, rec, Vector3(0, 0, 4.2), 0.2)  # лодки — на воде перед берегом (+z)
			_boat(node, rec, Vector3(0.6, 0, 5.8), -0.15)
			_net_rack(node, rec, Vector3(-2.6, 0, 0.5))
			_fish_rack(node, rec, Vector3(-0.5, 0, -2.6))
	if age in ["abandoned", "burnt"]:
		smoke = []
	node.set_meta("smoke", smoke.filter(func(p): return p != null))
	return node


func _hide_frame(node: Node3D, rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	cyl(st, c + Vector3(-1.1, -0.1, 0), c + Vector3(-0.9, 2.0, 0), 0.05, 0.04, 5)
	cyl(st, c + Vector3(1.1, -0.1, 0), c + Vector3(0.9, 2.0, 0), 0.05, 0.04, 5)
	cyl(st, c + Vector3(-1.2, 1.9, 0), c + Vector3(1.2, 1.9, 0), 0.045, 0.045, 5)
	cyl(st, c + Vector3(-1.1, 0.35, 0), c + Vector3(1.1, 0.35, 0), 0.04, 0.04, 5)
	_add(st, _m(rec, M_LOGS, Color(0.7, 0.62, 0.55)), node)
	var sh := _st()
	# растянутая шкура: неровный контур
	var pts := PackedVector3Array()
	for k in 12:
		var a := TAU * k / 12.0
		var rr := Vector2(0.75 + 0.12 * sin(a * 3.0), 0.62 + 0.08 * cos(a * 2.0))
		pts.append(c + Vector3(cos(a) * rr.x, 1.12 + sin(a) * rr.y, 0.02))
	for k in 12:
		var a := pts[k]
		var b := pts[(k + 1) % 12]
		for tri in [[c + Vector3(0, 1.12, 0.02), a, b], [c + Vector3(0, 1.12, 0.0), b, a]]:
			var n := ((tri[1] - tri[0]) as Vector3).cross(tri[2] - tri[0]).normalized()
			for v in tri:
				sh.set_normal(n)
				sh.set_uv(Vector2(v.x, v.y))
				sh.add_vertex(v)
	_add(sh, _m(rec, M_LEATHER, Color(1.15, 1.0, 0.85)), node)


func _smokehouse(node: Node3D, rec: Dictionary, c: Vector3) -> Vector3:
	var nd := Node3D.new()
	nd.position = c
	node.add_child(nd)
	var st := _st()
	lathe(
		st,
		PackedVector2Array([Vector2(1.1, -0.05), Vector2(0.75, 1.1), Vector2(0.2, 2.1)]),
		12,
		3,
		0.07,
		0.06,
		0.04,
		6,
		0.4,
		TAU - 0.4,
		0.0,
		1.0
	)
	_add(st, _m(rec, M_BARK), nd)
	var sd := _st()
	quad(
		sd, Vector3(0.95, -0.05, -0.35), Vector3(0.95, -0.05, 0.35), Vector3(0.55, 1.0, 0.25), Vector3(0.55, 1.0, -0.25)
	)
	_add(sd, mat(3, Color(0.1, 0.08, 0.07), 0.8), nd, false)
	return c + Vector3(0, 2.2, 0)


func _kiln(node: Node3D, rec: Dictionary, c: Vector3) -> Vector3:
	var st := _st()
	Settlement._dome(st, c + Vector3(0, -0.1, 0), 1.3, 1.6, 6, 22, 0.04, 9)
	_add(st, _m(rec, M_CLAY, Color(0.95, 0.8, 0.7)), node)
	var sm := _st()
	box(sm, c + Vector3(1.05, 0, -0.32), c + Vector3(1.4, 0.65, 0.32))
	_add(sm, _m(rec, M_STONE), node)
	var sd := _st()
	quad(
		sd,
		c + Vector3(1.41, 0.05, -0.22),
		c + Vector3(1.41, 0.05, 0.22),
		c + Vector3(1.41, 0.5, 0.22),
		c + Vector3(1.41, 0.5, -0.22)
	)
	_add(
		sd,
		mat(M_DOOR_GLOW, Color(1.0, 0.45, 0.15)) if night or rec["age"] == "new" else mat(3, Color(0.1, 0.08, 0.07)),
		node,
		false
	)
	var sc := _st()
	cyl(sc, c + Vector3(0, 1.4, 0), c + Vector3(0, 1.75, 0), 0.25, 0.2, 8)
	_add(sc, _m(rec, M_CLAY, Color(0.9, 0.7, 0.6)), node)
	return c + Vector3(0, 1.9, 0)


func _pottery_shelf(node: Node3D, rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	for x in [-1.0, 1.0]:
		for z in [-0.3, 0.3]:
			cyl(st, c + Vector3(x, -0.05, z), c + Vector3(x, 1.2, z), 0.04, 0.04, 5)
	box(st, c + Vector3(-1.15, 0.55, -0.35), c + Vector3(1.15, 0.6, 0.35))
	box(st, c + Vector3(-1.15, 1.1, -0.35), c + Vector3(1.15, 1.15, 0.35))
	_add(st, _m(rec, M_PLANKS), node)
	var sp := _st()
	for y in [0.6, 1.15]:
		for k in 5:
			var p := c + Vector3(-0.9 + k * 0.45, y, _rng.randf_range(-0.1, 0.1))
			var s := _rng.randf_range(0.12, 0.18)
			Settlement._ring(sp, p, s * 0.6, s, s, 9)
			Settlement._ring(sp, p + Vector3(0, s, 0), s, s * 0.5, s * 0.7, 9)
	for k in 6:
		var p := c + Vector3(_rng.randf_range(-1.5, 1.5), 0, _rng.randf_range(0.7, 1.5))
		var s := _rng.randf_range(0.2, 0.35)
		Settlement._ring(sp, p, s * 0.6, s, s, 9)
		Settlement._ring(sp, p + Vector3(0, s, 0), s, s * 0.5, s * 0.7, 9)
	_add(sp, mat(M_CLAY, Color(1.1, 0.75, 0.55), 0.1), node)


## Кузница: каменный горн с мехами, навес на столбах, наковальня-камень. Ночью горн светится.
func _forge(node: Node3D, rec: Dictionary, c: Vector3) -> Vector3:
	var st := _st()
	box(st, c + Vector3(-0.9, 0, -0.7), c + Vector3(0.6, 0.85, 0.7))
	cyl(st, c + Vector3(-0.6, 0.85, 0), c + Vector3(-0.55, 2.6, 0), 0.35, 0.25, 8)
	_add(st, _m(rec, M_STONE), node)
	var sg := _st()
	quad(
		sg,
		c + Vector3(-0.5, 0.86, -0.4),
		c + Vector3(0.4, 0.86, -0.4),
		c + Vector3(0.4, 0.86, 0.4),
		c + Vector3(-0.5, 0.86, 0.4)
	)
	_add(sg, mat(M_DOOR_GLOW, Color(1.0, 0.4, 0.12)), node, false)
	var sb := _st()
	Settlement._dome(sb, c + Vector3(-0.2, 0.0, 1.1), 0.45, 0.55, 3, 10, 0.08, 4)  # мехи
	_add(sb, _m(rec, M_LEATHER), node)
	var sa := _st()
	box(sa, c + Vector3(1.4, 0, -0.3), c + Vector3(2.0, 0.55, 0.3))
	_add(sa, _m(rec, M_STONE, Color(0.8, 0.8, 0.8)), node)
	var sk := _st()
	box(sk, c + Vector3(1.55, 0.55, -0.1), c + Vector3(1.85, 0.7, 0.1))
	_add(sk, mat(8, Color(0.06, 0.055, 0.05)), node)
	# навес
	var sp := _st()
	for x in [-1.6, 2.4]:
		for z in [-1.7, 1.7]:
			cyl(sp, c + Vector3(x, -0.05, z), c + Vector3(x, 2.3, z), 0.09, 0.08, 6)
	_add(sp, _m(rec, M_LOGS), node)
	var sr := _st()
	var rk := _roof_kind(rec)
	if rk in [M_EARTH, M_FELT]:
		rk = M_PLANKS
	slope(
		sr,
		c + Vector3(-2.0, 2.2, -2.1),
		c + Vector3(2.8, 2.2, -2.1),
		c + Vector3(-2.0, 3.1, 0),
		c + Vector3(2.8, 3.1, 0),
		Vector3(0, 1, -1).normalized(),
		0.05,
		0.03,
		0.1
	)
	slope(
		sr,
		c + Vector3(2.8, 2.2, 2.1),
		c + Vector3(-2.0, 2.2, 2.1),
		c + Vector3(2.8, 3.1, 0),
		c + Vector3(-2.0, 3.1, 0),
		Vector3(0, 1, 1).normalized(),
		0.05,
		0.03,
		0.1,
		[[0.0, 0.85, 1.0, 1.01]] if false else []
	)
	_add(sr, _m(rec, rk), node)
	if lights and rec["age"] not in ["abandoned", "burnt"]:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.45, 0.15)
		light.light_energy = 1.5 if not night else 3.0
		light.omni_range = 5.0
		light.position = c + Vector3(-0.1, 1.2, 0)
		node.add_child(light)
	return c + Vector3(-0.55, 2.8, 0)


## Амбар на столбах с каменными «грибками» от мышей.
func _granary(node: Node3D, rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	for p in [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)]:
		cyl(st, c + Vector3(p.x, -0.1, p.y), c + Vector3(p.x, 0.9, p.y), 0.11, 0.09, 7)
	box(st, c + Vector3(-1.15, 0.9, -1.15), c + Vector3(1.15, 1.02, 1.15))
	_add(st, _m(rec, M_LOGS, Color(0.85, 0.78, 0.7)), node)
	var ss := _st()
	for p in [Vector2(-0.8, -0.8), Vector2(0.8, -0.8), Vector2(0.8, 0.8), Vector2(-0.8, 0.8)]:
		Settlement._ring(ss, c + Vector3(p.x, 0.78, p.y), 0.1, 0.26, 0.12, 9)
	_add(ss, _m(rec, M_STONE), node)
	var nd := Node3D.new()
	nd.position = c
	node.add_child(nd)
	var sb := _st()
	var wk := _wall_kind(rec)
	if wk in [M_FELT, M_SLATE, M_ADOBE, M_CLAY]:
		wk = M_WATTLE if wk != M_ADOBE else M_ADOBE
	lathe(
		sb,
		PackedVector2Array([Vector2(0.95, 1.0), Vector2(1.02, 1.6), Vector2(0.98, 2.2)]),
		22,
		5,
		0.02,
		0.0,
		0.0,
		0,
		0.0,
		TAU,
		1.0,
		2.2
	)
	_add(sb, _m(rec, wk), nd)
	var sr := _st()
	var rr := rec.duplicate()
	_cone_roof(sr, 0.98, 2.15, 0.45, 1.3 * float(rec["pitch"]), 7, rr)
	var rk := _roof_kind(rec)
	if rk in [M_EARTH, M_FELT, M_SLATE, M_PLANKS, M_BIRCH]:
		rk = M_THATCH
	_add(sr, _m(rec, rk), nd)


## Ток: круг утоптанной земли со снопами.
func _threshing(node: Node3D, _rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	Settlement._dome(st, c + Vector3(0, -0.06, 0), 2.2, 0.1, 2, 24, 0.04, 2)
	_add(st, mat(M_EARTH, Color(1.1, 1.0, 0.9), 0.3), node, false)
	var ss := _st()
	for k in 7:
		var a := _rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(1.4, 2.8)
		Settlement._ring(ss, p, 0.22, 0.12, 0.5, 8, 0.1, k)
		Settlement._ring(ss, p + Vector3(0, 0.5, 0), 0.12, 0.25, 0.4, 8, 0.15, k + 1)
	_add(ss, mat(M_THATCH, Color(1.15, 1.05, 0.8), 0.1), node)


## Загон для скота: кольцо кольев с жердями, стог, колода-поилка.
func _pen(node: Node3D, rec: Dictionary, c: Vector3, r: float) -> void:
	var st := _st()
	var n := 14
	for k in n:
		var a := TAU * k / n
		var p := c + Vector3(cos(a) * r, 0, sin(a) * r)
		cyl(st, p + Vector3(0, -0.1, 0), p + Vector3(0, 1.3, 0), 0.07, 0.06, 5)
		if k == 0:
			continue  # ворота
		var a2 := TAU * (k + 1) / n
		var p2 := c + Vector3(cos(a2) * r, 0, sin(a2) * r)
		for y in [0.55, 1.1]:
			cyl(st, p + Vector3(0, y, 0), p2 + Vector3(0, y + _rng.randf_range(-0.05, 0.05), 0), 0.045, 0.045, 5)
	_add(st, _m(rec, M_LOGS, Color(0.8, 0.72, 0.64)), node)
	var sh := _st()
	Settlement._ring(sh, c + Vector3(r + 2.0, 0, 0), 1.0, 1.1, 0.8, 14, 0.05, 2)
	Settlement._ring(sh, c + Vector3(r + 2.0, 0.8, 0), 1.1, 0.0, 1.4, 14, 0.07, 3)
	_add(sh, mat(M_THATCH, Color(1.05, 1.0, 0.85), rec["wear"]), node)
	var sw := _st()
	box(sw, c + Vector3(-0.9, 0, -0.25), c + Vector3(0.9, 0.35, 0.25))
	_add(sw, _m(rec, M_LOGS), node)
	# навоз и вытоптанная земля в загоне
	var sg := _st()
	Settlement._dome(sg, c + Vector3(0, -0.05, 0), r - 0.1, 0.08, 2, 20, 0.05, 5)
	_add(sg, mat(M_EARTH, Color(0.7, 0.62, 0.5), 0.6), node, false)


## Святилище по вере: каменный круг с алтарём, идол в ограде, малый храм на помосте, священное дерево.
func shrine(node: Node3D, faith: String, cult: Dictionary, rec: Dictionary, c: Vector3) -> Variant:
	match faith:
		"stones":
			var st := _st()
			for k in 9:
				var a := TAU * k / 9.0
				var p := c + Vector3(cos(a), 0, sin(a)) * 3.2
				var h := _rng.randf_range(1.4, 2.4)
				var tw := Basis(Vector3.UP, a)
				var lo := Vector3(-0.25, -0.2, -0.4)
				var hi := Vector3(0.25, h, 0.4)
				var sb := _st()
				box(sb, lo, hi)
				st.append_from(
					sb.commit(),
					0,
					Transform3D(
						tw.rotated(
							Vector3(cos(a), 0, sin(a)).cross(Vector3.UP).normalized(), _rng.randf_range(-0.08, 0.08)
						),
						p
					)
				)
			box(st, c + Vector3(-0.8, 0, -0.5), c + Vector3(0.8, 0.7, 0.5))
			_add(st, mat(M_STONE, Color(0.62, 0.62, 0.6), 0.7), node)
			var sf := _st()
			Settlement._dome(sf, c + Vector3(0, 0.7, 0), 0.3, 0.05, 2, 10, 0.1, 1)
			_add(sf, mat(M_CHAR), node, false)
			return c + Vector3(0, 1.0, 0)
		"idol":
			totem(node, cult["totem"], c, cult["paint"], rec["wear"])
			var sub := rec.duplicate()
			sub["addons"] = []
			_fence(node, sub, 2.6, false)
			var sa := _st()
			box(sa, c + Vector3(1.0, 0, -0.4), c + Vector3(1.6, 0.5, 0.4))
			_add(sa, mat(M_STONE, Color(1, 1, 1), 0.6), node)
			return null
		"temple":
			var sub := rec.duplicate(true)
			sub["plan"] = "rect"
			sub["size"] = 0.85
			sub["long"] = 1.3
			sub["wealth"] = 3
			sub["pattern"] = cult["hands"][0]["pattern"]
			sub["paint"] = cult["paint"]
			sub["ridge"] = cult["ridge"]
			sub["door"] = "carved"
			sub["addons"] = []
			if sub["roof"] == "flat":
				sub["roof"] = "flat"
			var st := _st()
			box(st, c + Vector3(-3.4, -0.3, -2.6), c + Vector3(3.6, 0.5, 2.6))
			_add(st, mat(M_STONE, Color(0.6, 0.58, 0.55), rec["wear"]), node)
			var h := build(node, sub, c + Vector3(0, 0.5, 0), 0.0)
			h.name = "temple"
			totem(node, cult["totem"], c + Vector3(4.6, 0, -1.8), cult["paint"], rec["wear"])
			totem(node, cult["totem"], c + Vector3(4.6, 0, 1.8), cult["paint"], rec["wear"])
			return null
		"tree":
			# старое священное дерево (сухое) с лентами и камнем-жертвенником
			var st := _st()
			cyl(st, c + Vector3(0, -0.2, 0), c + Vector3(0.1, 3.2, 0), 0.55, 0.32, 10)
			for k in 5:
				var a := TAU * k / 5.0 + 0.3
				var d := Vector3(cos(a), 0, sin(a))
				var p0 := c + Vector3(0.05, 2.2 + k * 0.25, 0)
				var p1 := p0 + d * 1.6 + Vector3(0, 0.9, 0)
				cyl(st, p0, p1, 0.16, 0.07, 7)
				cyl(st, p1, p1 + d * 0.8 + Vector3(0, 0.7, 0) + d.cross(Vector3.UP) * 0.4, 0.07, 0.02, 5)
			_add(st, mat(M_BARK, Color(0.75, 0.72, 0.68), 0.8), node)
			var sr := _st()
			for k in 14:
				var a := _rng.randf() * TAU
				var d := Vector3(cos(a), 0, sin(a))
				var p := c + d * _rng.randf_range(0.9, 2.0) + Vector3(0, _rng.randf_range(2.6, 3.6), 0)
				var w := d.cross(Vector3.UP) * 0.06
				quad(sr, p - w, p + w, p + w + Vector3(0.05, -0.7, 0), p - w + Vector3(0.05, -0.7, 0))
				quad(sr, p + w, p - w, p - w + Vector3(0.05, -0.7, 0), p + w + Vector3(0.05, -0.7, 0))
			_add(sr, mat(M_CLOTH, PIGMENTS[_rng.randi() % 3] if true else cult["paint"]), node, false)
			var sa := _st()
			box(sa, c + Vector3(1.4, 0, -0.5), c + Vector3(2.2, 0.45, 0.5))
			_add(sa, mat(M_STONE, Color(1, 1, 1), 0.6), node)
			return null
	return null


## Долблёнка у воды.
func _boat(node: Node3D, rec: Dictionary, c: Vector3, yaw: float) -> void:
	var nd := Node3D.new()
	nd.position = c
	nd.rotation.y = yaw
	node.add_child(nd)
	var st := _st()
	var hl := 2.4
	var hw := 0.38
	var steps := 10
	var prof := []
	for i in steps + 1:
		var u := float(i) / steps
		var x := lerpf(-hl, hl, u)
		var w := hw * pow(sin(PI * u), 0.5)
		prof.append([x, w, 0.05 + 0.2 * (1.0 - pow(sin(PI * u), 0.6))])
	for i in steps:
		var a: Array = prof[i]
		var b: Array = prof[i + 1]
		for sz in [-1.0, 1.0]:
			var p0 := Vector3(a[0], 0.0 + a[2] * 0.3, 0)
			var p1 := Vector3(b[0], 0.0 + b[2] * 0.3, 0)
			var q0 := Vector3(a[0], 0.45 + a[2], a[1] * sz)
			var q1 := Vector3(b[0], 0.45 + b[2], b[1] * sz)
			if sz > 0.0:
				quad(st, p0, p1, q1, q0)
				quad(
					st,
					q1 - Vector3(0, 0.0, 0.06),
					p1 + Vector3(0, 0.1, 0),
					p0 + Vector3(0, 0.1, 0),
					q0 - Vector3(0, 0, 0.06)
				)
			else:
				quad(st, p1, p0, q0, q1)
				quad(
					st,
					p0 + Vector3(0, 0.1, 0),
					p1 + Vector3(0, 0.1, 0),
					q1 + Vector3(0, 0, 0.06),
					q0 + Vector3(0, 0, 0.06)
				)
	_add(st, _m(rec, M_LOGS, Color(0.8, 0.7, 0.6)), nd)
	var so := _st()
	cyl(so, Vector3(-0.5, 0.25, 0.1), Vector3(1.6, 0.55, -0.3), 0.035, 0.035, 5)
	box(so, Vector3(1.6, 0.5, -0.42), Vector3(2.1, 0.55, -0.2))
	_add(so, _m(rec, M_PLANKS), nd)


## Сети на шестах сушатся.
func _net_rack(node: Node3D, rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	for z in [-1.5, 0.0, 1.5]:
		cyl(st, c + Vector3(0, -0.1, z), c + Vector3(0, 2.0, z), 0.05, 0.04, 5)
	cyl(st, c + Vector3(0, 1.95, -1.7), c + Vector3(0, 1.95, 1.7), 0.04, 0.04, 5)
	_add(st, _m(rec, M_LOGS, Color(0.7, 0.62, 0.55)), node)
	var sn := _st()
	var pts := []
	for i in 7:
		var z := lerpf(-1.6, 1.6, i / 6.0)
		pts.append(c + Vector3(0.02, 1.9 - 0.25 * sin(PI * i / 6.0), z))
	for i in 6:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var lo := Vector3(0.05, -1.2, 0)
		quad(sn, a + lo, b + lo, b, a, Vector2(i * 0.53, 0))
		quad(sn, b + lo, a + lo, a, b, Vector2(i * 0.53, 0))
	_add(sn, mat(21, Color(0.3, 0.27, 0.22), 0.4), node, true)


## Вешала для вяления рыбы.
func _fish_rack(node: Node3D, rec: Dictionary, c: Vector3) -> void:
	var st := _st()
	for x in [-1.4, 1.4]:
		cyl(st, c + Vector3(x - 0.3, -0.1, 0), c + Vector3(x, 1.7, 0), 0.05, 0.04, 5)
		cyl(st, c + Vector3(x + 0.3, -0.1, 0), c + Vector3(x, 1.7, 0), 0.05, 0.04, 5)
	cyl(st, c + Vector3(-1.6, 1.65, 0), c + Vector3(1.6, 1.65, 0), 0.04, 0.04, 5)
	cyl(st, c + Vector3(-1.5, 1.15, 0), c + Vector3(1.5, 1.15, 0), 0.035, 0.035, 5)
	_add(st, _m(rec, M_LOGS, Color(0.7, 0.62, 0.55)), node)
	var sf := _st()
	for y in [1.65, 1.15]:
		for k in 9:
			var x := -1.2 + k * 0.3
			var top := c + Vector3(x, y - 0.04, 0)
			cyl(sf, top, top + Vector3(0, -0.42, 0), 0.03, 0.07, 5)
			cyl(sf, top + Vector3(0, -0.42, 0), top + Vector3(0, -0.5, 0), 0.07, 0.01, 5)
	_add(sf, mat(8, Color(0.42, 0.36, 0.28)), node)


## Склеить все детали построек под root в один меш на материал (вызовов отрисовки в десятки раз меньше).
## Узлы-детали удаляются; свет, частицы и прочие узлы остаются. Вызывать после того, как всё построено.
static func merge(root: Node3D) -> int:
	var groups := {}
	var parts: Array[MeshInstance3D] = []
	_collect(root, parts)
	for mi in parts:
		var key := "%d_%d" % [mi.material_override.get_instance_id(), mi.cast_shadow]
		if not groups.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			groups[key] = [st, mi.material_override, mi.cast_shadow]
		(groups[key][0] as SurfaceTool).append_from(mi.mesh, 0, _local_to(root, mi))
	for mi in parts:
		mi.get_parent().remove_child(mi)
		mi.queue_free()
	for key in groups:
		var g: Array = groups[key]
		var out := MeshInstance3D.new()
		out.mesh = (g[0] as SurfaceTool).commit()
		out.material_override = g[1]
		out.cast_shadow = g[2]
		root.add_child(out)
	return groups.size()


## Положение узла n в системе root (по цепочке родителей; узлы могут быть ещё не в дереве сцены).
static func _local_to(root: Node3D, n: Node3D) -> Transform3D:
	var t := n.transform
	var p := n.get_parent()
	while p != null and p != root:
		if p is Node3D:
			t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	for ch in node.get_children():
		if ch is MeshInstance3D and ch.material_override is ShaderMaterial and ch.mesh is ArrayMesh:
			out.append(ch)
		_collect(ch, out)

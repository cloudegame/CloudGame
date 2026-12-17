extends RefCounted
## Переходные зоны природы (экотоны): что растёт и что лежит на земле в точке
## по её параметрам — влажности, температуре, высоте, плодородию и крутизне склона.
##
## Те же формулы считает шейдер земли assets/shaders/terrain.gdshader. Пороги — константы ниже;
## shader_params() передаёт их в шейдер, поэтому они задаются только здесь.
## Формулу (не порог) меняешь — поменяй и в шейдере (функция layer_weights).
##
## Все параметры 0..1. Температура — «климатическая» (0 — полюс, 1 — жаркая пустыня);
## на высоте становится холоднее (LAPSE). Высота: ниже SEA_LEVEL — море.

const NatureNoise = preload("res://scripts/view/nature_noise.gd")
const TerrainField = preload("res://scripts/view/terrain_field.gd")

const SEA_LEVEL := 0.3
const LAPSE := 0.6  # насколько холоднее на вершине (высота 1) по сравнению с берегом
# Пороги smoothstep: (начало, конец).
const SNOW_TE := Vector2(0.02, 0.09)  # снег ниже этой температуры
const SNOW_SLOPE := Vector2(0.45, 0.8)  # снег не держится на крутых склонах
const ROCK_SLOPE := Vector2(0.5, 0.9)  # камень на кручах
const ROCK_COLD := Vector2(0.06, 0.14)  # и высоко в холоде (над лугами)
const ROCK_ALT := Vector2(0.45, 0.75)
const FOREST_M := Vector2(0.42, 0.66)  # лесу нужна влага
const FOREST_TE := Vector2(0.1, 0.32)  # и тепло (граница леса на севере и в горах)
const FOREST_SLOPE := Vector2(0.35, 0.65)
const GRASS_M := Vector2(0.08, 0.3)  # трава редеет к пустыне
const GREEN_M := Vector2(0.3, 0.6)  # трава зеленеет с влагой (иначе выгорает)
const WARM_TE := Vector2(0.06, 0.18)  # трава и пески — где не тундра
const TUNDRA_TE := Vector2(0.1, 0.22)
const SAND_M := Vector2(0.03, 0.2)  # пески пустыни
const EARTH_RISE := Vector2(0.05, 0.14)  # сухая земля полупустыни: между песком и степью
const EARTH_FALL := Vector2(0.18, 0.32)
const EARTH_MAX := 0.7  # сухая земля не забивает редкие пучки травы
const SWAMP_M := Vector2(0.72, 0.88)  # болото: очень влажно,
const SWAMP_ALT := Vector2(0.04, 0.12)  # низко над морем
const SWAMP_SLOPE := Vector2(0.08, 0.2)  # и ровно
const BEACH_FLAT := 0.03  # ширина пляжа (в долях высоты) у пологого берега
const BEACH_STEEP := 0.008  # и у крутого
const BEACH_SLOPE := Vector2(0.1, 0.5)
const CONIFER_TE := Vector2(0.32, 0.5)  # холоднее — больше елей и пихт
const TREE_SIZE_TE := Vector2(0.13, 0.34)  # у границы леса деревья мельчают
const TREE_SIZE_MIN := 0.5
# Тропики (задача #57): жарко — вместо леса джунгли, вместо степи саванна, в пустыне — каменистая пустыня.
const TROPIC_TE := Vector2(0.74, 0.86)  # примерно +20…+27 °C на уровне моря
const JUNGLE_M := Vector2(0.5, 0.84)  # джунглям нужно очень влажно; суше — саванна
const SAVANNA_OPEN := 0.9  # насколько саванна разрежает рощи (деревья там — редкие акации)
const ACACIA_M := Vector2(0.12, 0.5)  # чем влажнее саванна, тем больше акаций
const HAMADA_TE := Vector2(0.68, 0.8)  # каменистая пустыня — в жаркой пустыне (плато прохладнее низин)
const HAMADA_M := Vector2(0.1, 0.3)  # в сухом
const HAMADA_ALT := Vector2(0.08, 0.26)  # и повыше: пески лежат в низинах, щебень — на плато
const SALT_FERT := Vector2(0.003, 0.012)  # солончак: плодородие ровно 0 — метка котловины солёного озера,
const SALT_M := Vector2(0.12, 0.28)  # сухо
const SALT_SLOPE := Vector2(0.04, 0.14)  # и ровно (дно высохших солёных озёр)
const CLUMP_PX := 90.0  # размер рощ и перелесков, пиксели
const CLUMP_EDGE := 0.07  # мягкость края рощи
const CLUMP_STRETCH := 1.8  # растяжка шума рощ, чтобы значения шли почти от 0 до 1


static func _ss(e: Vector2, x: float) -> float:
	return smoothstep(e.x, e.y, x)


## Пятна рощ: тот же шум, что в шейдере (nz_fbm4(p / CLUMP_PX + 71.3)).
static func clump_at(p: Vector2) -> float:
	var n := NatureNoise.fbm4(p.x / CLUMP_PX + 71.3, p.y / CLUMP_PX + 71.3)
	return clampf((n - 0.5) * CLUMP_STRETCH + 0.5, 0.0, 1.0)


## Всё о точке. v — параметры поля (x влажность, y температура, z высота, w плодородие), s — крутизна,
## p — пиксели поля (для пятен рощ). Возвращает словарь:
##   water — море, alt — высота над морем, te — температура с учётом высоты,
##   forest — лесистость местности 0..1, canopy — есть ли тут сама роща (0..1, с учётом пятен),
##   conifer — доля хвойных, tree_size — размер деревьев, grass — травяной покров, dryness — сухость травы,
##   tundra, sand, earth, rock, snow, beach, swamp, hamada, salt — веса покрытия земли;
##   tropic — насколько жарко (тропики), jungle / savanna — доля джунглей и саванны,
##   acacia — густота редких акаций саванны (0..1).
static func describe(v: Vector4, s: float, p: Vector2) -> Dictionary:
	var m := v.x
	var alt := clampf((v.z - SEA_LEVEL) / (1.0 - SEA_LEVEL), 0.0, 1.0)
	var te := v.y - alt * LAPSE
	var snow := (1.0 - _ss(SNOW_TE, te)) * (1.0 - _ss(SNOW_SLOPE, s))
	var rock := maxf(_ss(ROCK_SLOPE, s), (1.0 - _ss(ROCK_COLD, te)) * _ss(ROCK_ALT, alt))
	var beach_w := lerpf(BEACH_FLAT, BEACH_STEEP, _ss(BEACH_SLOPE, s))
	var warm := _ss(WARM_TE, te)
	var tropic := _ss(TROPIC_TE, te)
	var jungle := tropic * _ss(JUNGLE_M, m)
	var savanna := tropic * (1.0 - _ss(JUNGLE_M, m))
	# Болото вытесняет пляж: у очень влажного низкого берега — топь и камыш, а не песок.
	var swamp := _ss(SWAMP_M, m) * (1.0 - _ss(SWAMP_ALT, alt)) * (1.0 - _ss(SWAMP_SLOPE, s)) * warm
	var beach := (1.0 - smoothstep(beach_w * 0.5, beach_w, alt)) * (1.0 - snow) * (1.0 - swamp)
	var salt := (1.0 - _ss(SALT_FERT, v.w)) * (1.0 - _ss(SALT_M, m)) * (1.0 - _ss(SALT_SLOPE, s)) * warm * (1.0 - beach)
	var hamada := (1.0 - _ss(HAMADA_M, m)) * _ss(HAMADA_TE, te) * _ss(HAMADA_ALT, alt) * (1.0 - salt) * (1.0 - beach)
	# Лесистость по влаге даёт рощи и перелески (пятна), холод — редкий низкий лес (деревья поодиночке).
	# В тропиках: саванна разрежает рощи, джунгли — сплошной лес.
	var woods := maxf(_ss(FOREST_M, m) * (1.0 - savanna * SAVANNA_OPEN), jungle) * (1.0 - _ss(FOREST_SLOPE, s))
	woods *= (1.0 - beach) * (1.0 - swamp * 0.85) * (1.0 - snow) * lerpf(0.85, 1.0, v.w)
	var earth := _ss(EARTH_RISE, m) * (1.0 - _ss(EARTH_FALL, m)) * warm * EARTH_MAX
	var density := _ss(FOREST_TE, te)
	var canopy := 0.0
	if woods > 0.02:
		canopy = smoothstep(1.0 - woods - CLUMP_EDGE, 1.0 - woods + CLUMP_EDGE, clump_at(p)) * density
	return {
		"water": v.z < SEA_LEVEL,
		"alt": alt,
		"te": te,
		"forest": woods * density,
		"canopy": canopy,
		"conifer": 1.0 - _ss(CONIFER_TE, te),
		"tree_size": lerpf(TREE_SIZE_MIN, 1.0, _ss(TREE_SIZE_TE, te)),
		"grass": _ss(GRASS_M, m) * warm * (1.0 - swamp * 0.7) * (1.0 - beach) * (1.0 - salt),
		"dryness": 1.0 - _ss(GREEN_M, m),
		"tundra": (1.0 - _ss(TUNDRA_TE, te)) * (1.0 - beach),
		"sand": (1.0 - _ss(SAND_M, m)) * warm * (1.0 - hamada) * (1.0 - salt),
		"earth": earth * (1.0 - beach) * (1.0 - hamada) * (1.0 - salt),
		"rock": rock,
		"snow": snow,
		"beach": beach,
		"swamp": swamp,
		"hamada": hamada,
		"salt": salt,
		"tropic": tropic,
		"jungle": jungle,
		"savanna": savanna,
		"acacia": savanna * _ss(ACACIA_M, m) * (1.0 - _ss(FOREST_SLOPE, s)) * (1.0 - beach),
		"fertility": v.w,
	}


## Пороги для шейдера terrain.gdshader (имена uniform совпадают).
static func shader_params() -> Dictionary:
	return {
		"sea_level": SEA_LEVEL,
		"lapse": LAPSE,
		"snow_te": SNOW_TE,
		"snow_slope": SNOW_SLOPE,
		"rock_slope": ROCK_SLOPE,
		"rock_cold": ROCK_COLD,
		"rock_alt": ROCK_ALT,
		"forest_m": FOREST_M,
		"forest_te": FOREST_TE,
		"forest_slope": FOREST_SLOPE,
		"grass_m": GRASS_M,
		"green_m": GREEN_M,
		"warm_te": WARM_TE,
		"tundra_te": TUNDRA_TE,
		"sand_m": SAND_M,
		"earth_rise": EARTH_RISE,
		"earth_fall": EARTH_FALL,
		"swamp_m": SWAMP_M,
		"swamp_alt": SWAMP_ALT,
		"swamp_slope": SWAMP_SLOPE,
		"beach_flat": BEACH_FLAT,
		"beach_steep": BEACH_STEEP,
		"beach_slope": BEACH_SLOPE,
		"earth_max": EARTH_MAX,
		"tropic_te": TROPIC_TE,
		"jungle_m": JUNGLE_M,
		"savanna_open": SAVANNA_OPEN,
		"hamada_te": HAMADA_TE,
		"hamada_m": HAMADA_M,
		"hamada_alt": HAMADA_ALT,
		"salt_fert": SALT_FERT,
		"salt_m": SALT_M,
		"salt_slope": SALT_SLOPE,
		"clump_px": CLUMP_PX,
		"clump_edge": CLUMP_EDGE,
		"clump_stretch": CLUMP_STRETCH,
		"slope_step_px": TerrainField.SLOPE_STEP_PX,
		"slope_k": TerrainField.SLOPE_K,
	}

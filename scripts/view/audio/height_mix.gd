extends RefCounted
## Слои звука по высоте камеры (#222, 3D): над картой — ветер и общий шум мира, у земли — детали.
##   details — события (птицы, плеск, треск) и источники вблизи: у земли полностью, к DETAIL_FADE_M стихают;
##   bed     — фон биома: у земли полностью, высоко — тише, но не до нуля (BED_MIN);
##   air     — ветер высоты (слой сильного ветра NatureAmbience.set_air): с AIR_START_M нарастает до AIR_MAX.
## Высота — метры над землёй под камерой. Плавно (smoothstep), без скачков.
## Для 2D-карты то же самое по масштабу камеры — WorldAmbience.zoom_gain / detail_gain.
##
## Использование (3D): var m := HeightMix.mix(cam_height)
##   ambience.set_gain(m.bed); ambience.set_air(m.air); ambience.set_detail(m.details)

const DETAIL_FULL_M := 25.0  # ниже — детали в полную силу
const DETAIL_FADE_M := 300.0  # к этой высоте деталей не слышно
const BED_FADE_START_M := 150.0
const BED_FADE_END_M := 3000.0
const BED_MIN := 0.35  # фон биома высоко над землёй (доля)
const AIR_START_M := 200.0
const AIR_FULL_M := 2500.0
const AIR_MAX := 0.8  # ветер высоты не громче этой доли слоя сильного ветра


## Громкости слоёв (0..1) на высоте height_m.
static func mix(height_m: float) -> Dictionary:
	return {
		"details": 1.0 - smoothstep(DETAIL_FULL_M, DETAIL_FADE_M, height_m),
		"bed": lerpf(1.0, BED_MIN, smoothstep(BED_FADE_START_M, BED_FADE_END_M, height_m)),
		"air": AIR_MAX * smoothstep(AIR_START_M, AIR_FULL_M, height_m),
	}

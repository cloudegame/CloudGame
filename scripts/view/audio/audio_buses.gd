extends RefCounted
## Шины звука игры. Основная раскладка — res://default_bus_layout.tres (Godot грузит её сам);
## ensure() досоздаёт недостающие шины, если раскладку не загрузили (тесты, старые проекты).
##   Nature      — природа: фоны биомов, время суток, погода
##   Settlements — поселения: работа, голоса, скот
##   UI          — щелчки интерфейса
##   Music       — музыка и эмбиент
##   EchoForest   — события природы в лесу, болоте, джунглях: короткие густые отражения (#222), идёт в Nature
##   EchoMountain — события в горах и тундре: долгий хвост и два глухих повтора от склонов (#222), идёт в Nature
## На шине Master — мягкий компрессор и лимитер (#200): ничего не «выстреливает» и не перегружается.
## На шине UI — фильтр высоких частот: щелчки интерфейса мягче, без резкого верха.

const NATURE := "Nature"
const SETTLEMENTS := "Settlements"
const UI := "UI"
const MUSIC := "Music"
const ECHO_FOREST := "EchoForest"
const ECHO_MOUNTAIN := "EchoMountain"
const ALL := [NATURE, SETTLEMENTS, UI, MUSIC, ECHO_FOREST, ECHO_MOUNTAIN]
## Куда шина отправляет звук (по умолчанию — Master): эхо — в природу, чтобы ползунок природы управлял и им.
const SEND := {ECHO_FOREST: NATURE, ECHO_MOUNTAIN: NATURE}

# --- Мастер: компрессор и лимитер ---
const MASTER := "Master"
const COMPRESSOR_THRESHOLD_DB := -14.0  # громче этого звук мягко прижимается
const COMPRESSOR_RATIO := 3.0
const COMPRESSOR_ATTACK_US := 20000.0  # 20 мс: без «щелчка» от самого компрессора
const COMPRESSOR_RELEASE_MS := 300.0
const LIMITER_CEILING_DB := -1.0  # выше этого общий звук не поднимается
# --- Интерфейс: мягче ---
const UI_LOWPASS_HZ := 3500.0  # выше этой частоты звуки интерфейса приглушены
# --- Эхо леса: плотная короткая реверберация ---
const FOREST_ROOM := 0.45
const FOREST_DAMPING := 0.7  # листва глушит верх
const FOREST_WET := 0.22
const FOREST_PREDELAY_MS := 25.0
# --- Эхо гор: долгий хвост и повторы от склонов ---
const MOUNTAIN_ROOM := 0.85
const MOUNTAIN_DAMPING := 0.45
const MOUNTAIN_WET := 0.25
const MOUNTAIN_PREDELAY_MS := 80.0
const MOUNTAIN_ECHO_MS := [420.0, 780.0]  # задержки повторов
const MOUNTAIN_ECHO_DB := [-12.0, -18.0]  # громкость повторов


## Создать недостающие шины (все отправляют звук в Master). Повторный вызов ничего не меняет.
static func ensure() -> void:
	for bus_name in ALL:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, SEND.get(bus_name, MASTER))
	_ensure_effects()


## Эффекты шин (компрессор и лимитер мастера, фильтр интерфейса) — по одному, повторно не добавляются.
static func _ensure_effects() -> void:
	var master := AudioServer.get_bus_index(MASTER)
	if _effect_of(master, "AudioEffectCompressor") == null:
		var comp := AudioEffectCompressor.new()
		comp.threshold = COMPRESSOR_THRESHOLD_DB
		comp.ratio = COMPRESSOR_RATIO
		comp.attack_us = COMPRESSOR_ATTACK_US
		comp.release_ms = COMPRESSOR_RELEASE_MS
		AudioServer.add_bus_effect(master, comp)
	if _effect_of(master, "AudioEffectHardLimiter") == null:
		var lim := AudioEffectHardLimiter.new()
		lim.ceiling_db = LIMITER_CEILING_DB
		AudioServer.add_bus_effect(master, lim)
	var ui := AudioServer.get_bus_index(UI)
	if ui != -1 and _effect_of(ui, "AudioEffectLowPassFilter") == null:
		var lp := AudioEffectLowPassFilter.new()
		lp.cutoff_hz = UI_LOWPASS_HZ
		AudioServer.add_bus_effect(ui, lp)
	var forest := AudioServer.get_bus_index(ECHO_FOREST)
	if forest != -1 and _effect_of(forest, "AudioEffectReverb") == null:
		AudioServer.add_bus_effect(forest, _reverb(FOREST_ROOM, FOREST_DAMPING, FOREST_WET, FOREST_PREDELAY_MS))
	var mountain := AudioServer.get_bus_index(ECHO_MOUNTAIN)
	if mountain != -1 and _effect_of(mountain, "AudioEffectDelay") == null:
		var delay := AudioEffectDelay.new()
		delay.dry = 1.0
		delay.tap1_active = true
		delay.tap1_delay_ms = MOUNTAIN_ECHO_MS[0]
		delay.tap1_level_db = MOUNTAIN_ECHO_DB[0]
		delay.tap1_pan = -0.3
		delay.tap2_active = true
		delay.tap2_delay_ms = MOUNTAIN_ECHO_MS[1]
		delay.tap2_level_db = MOUNTAIN_ECHO_DB[1]
		delay.tap2_pan = 0.3
		delay.feedback_active = false
		AudioServer.add_bus_effect(mountain, delay)
		AudioServer.add_bus_effect(
			mountain, _reverb(MOUNTAIN_ROOM, MOUNTAIN_DAMPING, MOUNTAIN_WET, MOUNTAIN_PREDELAY_MS)
		)


## Реверберация для шины-посыла: сухой звук остаётся целиком, добавляются отражения.
static func _reverb(room: float, damping: float, wet: float, predelay_ms: float) -> AudioEffectReverb:
	var r := AudioEffectReverb.new()
	r.room_size = room
	r.damping = damping
	r.wet = wet
	r.dry = 1.0
	r.predelay_msec = predelay_ms
	r.hipass = 0.15  # низы в хвосте не копятся (без гула)
	return r


## Эффект класса cls на шине idx или null.
static func _effect_of(idx: int, cls: String) -> AudioEffect:
	if idx == -1:
		return null
	for k in AudioServer.get_bus_effect_count(idx):
		var e := AudioServer.get_bus_effect(idx, k)
		if e.get_class() == cls:
			return e
	return null


## Громкость шины в долях (0..1) — для ползунков; 0 = тишина.
static func set_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.0001)


static func get_volume(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))

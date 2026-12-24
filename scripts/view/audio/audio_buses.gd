extends RefCounted
## Шины звука игры. Основная раскладка — res://default_bus_layout.tres (Godot грузит её сам);
## ensure() досоздаёт недостающие шины, если раскладку не загрузили (тесты, старые проекты).
##   Nature      — природа: фоны биомов, время суток, погода
##   Settlements — поселения: работа, голоса, скот
##   UI          — щелчки интерфейса
##   Music       — музыка и эмбиент
## На шине Master — мягкий компрессор и лимитер (#200): ничего не «выстреливает» и не перегружается.
## На шине UI — фильтр высоких частот: щелчки интерфейса мягче, без резкого верха.

const NATURE := "Nature"
const SETTLEMENTS := "Settlements"
const UI := "UI"
const MUSIC := "Music"
const ALL := [NATURE, SETTLEMENTS, UI, MUSIC]

# --- Мастер: компрессор и лимитер ---
const MASTER := "Master"
const COMPRESSOR_THRESHOLD_DB := -14.0  # громче этого звук мягко прижимается
const COMPRESSOR_RATIO := 3.0
const COMPRESSOR_ATTACK_US := 20000.0  # 20 мс: без «щелчка» от самого компрессора
const COMPRESSOR_RELEASE_MS := 300.0
const LIMITER_CEILING_DB := -1.0  # выше этого общий звук не поднимается
# --- Интерфейс: мягче ---
const UI_LOWPASS_HZ := 3500.0  # выше этой частоты звуки интерфейса приглушены


## Создать недостающие шины (все отправляют звук в Master). Повторный вызов ничего не меняет.
static func ensure() -> void:
	for bus_name in ALL:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, MASTER)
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

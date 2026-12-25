extends RefCounted
## Тесты звука (этап K): файлы загружаются, шины есть, логика смены фонов.
## Подключены в run_tests.gd (test_audio). Результаты — через runner._check().

const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const WorldAmbience = preload("res://scripts/view/audio/world_ambience.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")
const SettlementAmbience = preload("res://scripts/view/audio/settlement_ambience.gd")
const UiSounds = preload("res://scripts/view/audio/ui_sounds.gd")
const UiEvents = preload("res://scripts/view/audio/ui_events.gd")
const SettlementPick = preload("res://scripts/view/audio/settlement_pick.gd")
const WorldView = preload("res://scripts/view/world_view.gd")
const GameWorld = preload("res://scripts/sim/game_world.gd")
const SoundBank = preload("res://scripts/view/audio/sound_bank.gd")
const BiomeSoundscape = preload("res://scripts/view/audio/biome_soundscape.gd")
const NatureEvents = preload("res://scripts/view/audio/nature_events.gd")
const SpatialSound = preload("res://scripts/view/audio/spatial_sound.gd")
const HeightMix = preload("res://scripts/view/audio/height_mix.gd")
const LiveSounds = preload("res://scripts/view/audio/live_sounds.gd")

const AUDIO_ROOT := "res://assets/audio"
const MIN_LOOP_SEC := 20.0
const MAX_LOOP_SEC := 60.0
const UI_MAX_SEC := 2.5  # звуки интерфейса — короткие
const EVENT_MAX_SEC := 8.0  # звуки-события (#222) — короткие, не циклы
const MIN_VARIANTS := 4  # у каждого повторяющегося звука 4–8 вариантов (#222)
const MAX_VARIANTS := 8
## Плавность (#200): за кадр (1/60 с) громкость любого звука (в долях полной, амплитуда) меняется не больше
## этого — при любых скачках масштаба камеры, смене биома, поселения, часа суток, паузе и запуске.
const FRAME := 1.0 / 60.0
const MAX_AMP_STEP := 0.03

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_all_audio_files_load()
	test_ambience_sounds_exist()
	test_buses()
	test_phase_for_hour()
	test_targets()
	test_crossfade()
	test_world_sound_at()
	test_world_zoom_gain()
	test_world_no_flicker()
	test_ambience_gain()
	test_settlement_sounds_exist()
	test_settlement_eras()
	test_settlement_night()
	test_settlement_size()
	test_settlement_professions()
	test_settlement_gain()
	test_ui_sounds()
	test_settlement_pick()
	test_ui_events()
	test_master_effects()
	test_no_volume_jumps_nature()
	test_no_volume_jumps_settlement()
	test_slow_day_night()
	test_event_sets()
	test_bank_no_repeat()
	test_soundscape_tables()
	test_soundscape_rates()
	test_soundscape_weather()
	test_echo_buses()
	test_spatial_sources()
	test_height_mix()
	test_new_biomes_and_detail()
	test_live_recordings()


## Все аудиофайлы проекта загружаются, фоны природы — бесшовные циклы нужной длины.
func test_all_audio_files_load() -> void:
	var files := _audio_files(AUDIO_ROOT)
	runner._check(files.size() > 0, "в %s есть аудиофайлы" % AUDIO_ROOT)
	for path in files:
		var stream = load(path)
		runner._check(stream is AudioStream, "файл загружается как звук: " + path)
		if not stream is AudioStream:
			continue
		var length: float = stream.get_length()
		runner._check(length > 0.0, "у звука есть длина: " + path)
		if path.begins_with(UiSounds.UI_DIR):
			runner._check(length <= UI_MAX_SEC, "звук интерфейса %s короткий (%.2f с)" % [path, length])
			if stream is AudioStreamOggVorbis:
				runner._check(not stream.loop, "звук интерфейса не зациклен: " + path)
		elif path.begins_with(NatureAmbience.NATURE_DIR) or path.begins_with(SettlementAmbience.SETTLEMENT_DIR):
			runner._check(
				length >= MIN_LOOP_SEC and length <= MAX_LOOP_SEC,
				"фон %s длиной %.1f с (нужно %d–%d)" % [path, length, MIN_LOOP_SEC, MAX_LOOP_SEC]
			)
			if stream is AudioStreamOggVorbis:
				runner._check(stream.loop, "фон зациклен при импорте: " + path)
		elif path.begins_with(SoundBank.EVENTS_DIR):
			runner._check(length <= EVENT_MAX_SEC, "событие %s короткое (%.2f с)" % [path, length])
			if stream is AudioStreamOggVorbis:
				runner._check(not stream.loop, "событие не зациклено: " + path)
		elif path.begins_with(SpatialSound.SPATIAL_DIR):
			runner._check(
				length >= MIN_LOOP_SEC and length <= MAX_LOOP_SEC, "источник %s длиной %.1f с" % [path, length]
			)


## Каждый звук, который включает микшер природы, есть на диске.
func test_ambience_sounds_exist() -> void:
	for sound in NatureAmbience.BIOMES + NatureAmbience.PHASES + NatureAmbience.WEATHERS.slice(1):
		var path: String = NatureAmbience.file_of(sound)
		runner._check(ResourceLoader.exists(path), "есть звук " + path)
		runner._check(NatureAmbience.SOUND_DB.has(sound), "у звука %s задана громкость" % sound)


## Шины природы, поселений, интерфейса и музыки есть и уходят в Master; ensure() не плодит дубли.
func test_buses() -> void:
	AudioBuses.ensure()
	var count := AudioServer.bus_count
	AudioBuses.ensure()
	runner._check(AudioServer.bus_count == count, "повторный ensure() не добавляет шин")
	for bus_name in AudioBuses.ALL:
		var idx := AudioServer.get_bus_index(bus_name)
		runner._check(idx != -1, "есть шина " + bus_name)
		if idx != -1:
			var send: String = AudioBuses.SEND.get(bus_name, "Master")
			runner._check(AudioServer.get_bus_send(idx) == StringName(send), "шина %s уходит в %s" % [bus_name, send])
	var layout = load("res://default_bus_layout.tres")
	runner._check(layout is AudioBusLayout, "раскладка шин default_bus_layout.tres загружается")
	AudioBuses.set_volume(AudioBuses.MUSIC, 0.5)
	runner._check(absf(AudioBuses.get_volume(AudioBuses.MUSIC) - 0.5) < 0.01, "громкость шины ставится и читается")
	AudioBuses.set_volume(AudioBuses.MUSIC, 1.0)


func test_phase_for_hour() -> void:
	var cases := {6.0: "morning", 13.0: "day", 20.0: "evening", 23.0: "night", 2.0: "night", 30.0: "morning"}
	for hour in cases:
		var got := NatureAmbience.phase_for_hour(hour)
		runner._check(got == cases[hour], "час %.1f — %s, получилось %s" % [hour, cases[hour], got])
	runner._check(NatureAmbience.phase_for_hour(NatureAmbience.MORNING_HOUR) == "morning", "утро с MORNING_HOUR")
	runner._check(NatureAmbience.phase_for_hour(NatureAmbience.NIGHT_HOUR) == "night", "ночь с NIGHT_HOUR")


## Звучат ровно биом, время суток и погода; в тундре ночью сверчков почти не слышно.
func test_targets() -> void:
	var t := NatureAmbience.targets_for("forest", "morning", "clear")
	runner._check(t["forest"] == 1.0 and t["morning"] == 1.0, "в лесу утром звучат лес и утро")
	runner._check(t["taiga"] == 0.0 and t["night"] == 0.0 and t["rain"] == 0.0, "лишние звуки выключены")
	t = NatureAmbience.targets_for("swamp", "day", "rain")
	runner._check(t["rain"] == 1.0, "дождь звучит")
	runner._check(t["day"] < 1.0, "под дождём живность тише")
	t = NatureAmbience.targets_for("tundra", "night", "clear")
	runner._check(t["night"] < 0.1, "в тундре ночью сверчков почти нет")
	for biome in NatureAmbience.BIOMES:
		runner._check(NatureAmbience.PHASE_GAIN_BY_BIOME.has(biome), "для биома %s задана слышимость живности" % biome)


## Переход идёт FADE_SECONDS; при перекрёстном переходе общая мощность не проседает.
func test_crossfade() -> void:
	var level := 0.0
	var dt := 1.0 / 60.0
	var frames := 0
	while level < 1.0 and frames < 10000:
		level = NatureAmbience.step_level(level, 1.0, dt)
		frames += 1
	var seconds := frames * dt
	runner._check(
		absf(seconds - NatureAmbience.FADE_SECONDS) < 0.1,
		"переход 0→1 за %.2f с (нужно %.1f)" % [seconds, NatureAmbience.FADE_SECONDS]
	)
	runner._check(NatureAmbience.volume_db_for("forest", 0.0) <= -79.0, "нулевой уровень — тишина")
	var base_db: float = NatureAmbience.SOUND_DB["forest"]
	for i in 11:
		var a := i / 10.0
		var p := 0.0
		for lv in [a, 1.0 - a]:
			if lv > NatureAmbience.SILENT_LEVEL:
				var gain := db_to_linear(NatureAmbience.volume_db_for("forest", lv) - base_db)
				p += gain * gain
		runner._check(absf(p - 1.0) < 0.02, "мощность при переходе %.1f/%.1f = %.3f (нужно 1)" % [a, 1.0 - a, p])


func _audio_files(dir_path: String) -> Array:
	var result := []
	for f in DirAccess.get_files_at(dir_path):
		if f.ends_with(".ogg") or f.ends_with(".wav"):
			result.append(dir_path + "/" + f)
	for d in DirAccess.get_directories_at(dir_path):
		result += _audio_files(dir_path + "/" + d)
	return result


## Карта 20×10 для звука мира: слева лес, справа степь, сверху море, озеро и река.
func _sound_map() -> WorldMap:
	var m := WorldMap.new(20, 10, 10)
	for y in 10:
		for x in 20:
			m.biome[m.index(x, y)] = WorldMap.BIOME_MIXED_FOREST if x < 10 else WorldMap.BIOME_STEPPE
	for x in 20:
		m.water[m.index(x, 0)] = WorldMap.WATER_SEA
		m.water[m.index(x, 1)] = WorldMap.WATER_SEA
	for y in range(6, 10):
		for x in range(0, 4):
			m.water[m.index(x, y)] = WorldMap.WATER_LAKE
	for y in range(2, 10):
		m.water[m.index(16, y)] = WorldMap.WATER_RIVER
	return m


## Звук места в центре экрана: лес, степь, берег, озеро, река (#65).
func test_world_sound_at() -> void:
	var m := _sound_map()
	runner._check(WorldAmbience.sound_at(m, Vector2i(6, 5)) == "forest", "в лесу слышен лес")
	runner._check(WorldAmbience.sound_at(m, Vector2i(12, 5)) == "steppe", "в степи — степь")
	runner._check(WorldAmbience.sound_at(m, Vector2i(6, 2)) == "coast", "у моря — прибой")
	runner._check(WorldAmbience.sound_at(m, Vector2i(2, 8)) == "lake", "у озера — озеро")
	runner._check(WorldAmbience.sound_at(m, Vector2i(15, 6)) == "river", "у реки — река")
	runner._check(WorldAmbience.sound_at(m, Vector2i(13, 6)) == "steppe", "река в двух клетках не слышна")
	m.biome[m.index(12, 5)] = 200  # биом без своего звука
	runner._check(WorldAmbience.sound_at(m, Vector2i(12, 5)) == "steppe", "неизвестный биом не ломает выбор")
	for b in WorldAmbience.LAND_SOUND.values():
		runner._check(b in NatureAmbience.BIOMES, "звук суши %s есть в микшере" % b)


## Громкость от масштаба: на всей карте тихо, вблизи полная, по дороге растёт.
func test_world_zoom_gain() -> void:
	runner._check(WorldAmbience.zoom_gain(0.4) == 0.0, "карта целиком — природы не слышно")
	runner._check(WorldAmbience.zoom_gain(4.0) == 1.0, "вблизи — полная громкость")
	var mid := WorldAmbience.zoom_gain(1.5)
	runner._check(mid > 0.0 and mid < 1.0, "на среднем масштабе — тише (%.2f)" % mid)
	runner._check(WorldAmbience.zoom_gain(2.0) > mid, "чем ближе, тем громче")


## Без «дребезга»: камера качается на границе биомов каждый кадр — звук не переключается;
## камера ушла на новый биом и стоит — звук сменился через HOLD_SECONDS.
func test_world_no_flicker() -> void:
	var pick := WorldAmbience.new()
	var dt := 1.0 / 60.0
	runner._check(pick.update("forest", dt) == "forest", "первый звук включается сразу")
	var switches := 0
	var last := "forest"
	for i in 600:  # 10 секунд, каждый кадр — другой биом
		var now := pick.update("steppe" if i % 2 == 0 else "forest", dt)
		if now != last:
			switches += 1
			last = now
	runner._check(switches == 0, "на границе биомов звук не переключается каждый кадр (%d)" % switches)
	for i in 30:  # 4 кадра здесь, 1 там — тоже не переключается
		for k in 4:
			pick.update("steppe", dt)
		pick.update("forest", dt)
	runner._check(pick.current == "forest", "короткие заходы на соседний биом звук не меняют")
	var t := 0.0
	while pick.update("steppe", dt) != "steppe" and t < 10.0:
		t += dt
	runner._check(
		t >= WorldAmbience.HOLD_SECONDS - 2.0 * dt and t <= WorldAmbience.HOLD_SECONDS + 2.0 * dt,
		"новый биом включается через %.1f с (%.2f)" % [WorldAmbience.HOLD_SECONDS, t]
	)


## Общая громкость микшера: 0 — звуки остановлены, иначе громкость ниже на столько же.
func test_ambience_gain() -> void:
	var full := NatureAmbience.player_db("forest", 1.0, 1.0)
	runner._check(full == NatureAmbience.volume_db_for("forest", 1.0), "полная громкость — как без общей громкости")
	var half := NatureAmbience.player_db("forest", 1.0, 0.5)
	runner._check(absf(half - (full + linear_to_db(0.5))) < 0.01, "вдвое тише — на 6 дБ ниже")
	runner._check(NatureAmbience.player_db("forest", 1.0, 0.0) <= -80.0, "громкость 0 — звук остановлен")
	runner._check(NatureAmbience.player_db("forest", 0.0, 1.0) <= -80.0, "уровень 0 — звук остановлен")
	var amb := NatureAmbience.new()
	amb.set_gain(0.3)
	amb.set_gain(2.0)
	runner._check(amb.gain == 1.0, "общая громкость не больше 1")
	amb.free()


# ---------- Поселения и интерфейс (этап K2, #159) ----------


## Каждый слой поселения и каждое событие интерфейса есть на диске и имеют громкость.
func test_settlement_sounds_exist() -> void:
	for layer in SettlementAmbience.LAYERS:
		runner._check(ResourceLoader.exists(SettlementAmbience.file_of(layer)), "есть звук поселения " + layer)
		runner._check(SettlementAmbience.SOUND_DB.has(layer), "у слоя %s задана громкость" % layer)
		runner._check(SettlementAmbience.LAYER_GROUP.has(layer), "у слоя %s задана группа" % layer)
		runner._check(
			SettlementAmbience.SOUND_DB[layer] < NatureAmbience.SOUND_DB["forest"], "слой %s тише фона природы" % layer
		)
	for event in UiSounds.EVENTS:
		runner._check(ResourceLoader.exists(UiSounds.file_of(event)), "есть звук интерфейса " + event)
	for era in SettlementAmbience.ERAS:
		runner._check(SettlementAmbience.ERA_LAYERS.has(era), "для эпохи %s заданы слои" % era)
		runner._check(SettlementAmbience.FLINT_BY_ERA.has(era), "для эпохи %s задан камень" % era)
	for phase in NatureAmbience.PHASES:
		runner._check(SettlementAmbience.PHASE_GAIN.has(phase), "для времени суток %s заданы множители" % phase)
	# Эпохи симуляции (data/tech/techs.json) все озвучены.
	var file := FileAccess.open("res://data/tech/techs.json", FileAccess.READ)
	if file != null:
		var data = JSON.parse_string(file.get_as_text())
		if data is Dictionary:
			for e in data.get("eras", []):
				runner._check(SettlementAmbience.ERA_LAYERS.has(e["id"]), "эпоха %s озвучена" % e["id"])


## Эпоха: у родовой общины — костёр и камень, без зерна, скота и меди; в медном веке — медники.
func test_settlement_eras() -> void:
	var t := SettlementAmbience.targets_for("clan", 20, {}, "day")
	runner._check(t["fire"] > 0.0 and t["flint"] > 0.0, "у стоянки слышны костёр и обработка камня")
	var farm_sounds: float = t["quern"] + t["livestock"] + t["copper"]
	runner._check(farm_sounds == 0.0, "у стоянки нет зерна, скота и меди")
	runner._check(t["voices_few"] > 0.0, "у стоянки слышны голоса")
	t = SettlementAmbience.targets_for("farmers", 100, {}, "day")
	runner._check(t["quern"] > 0.0 and t["livestock"] > 0.0, "у земледельцев — зернотёрка и скот")
	runner._check(t["copper"] == 0.0, "у первых земледельцев меди ещё нет")
	t = SettlementAmbience.targets_for("copper", 100, {}, "day")
	runner._check(t["copper"] > 0.0, "в медном веке слышны медники")
	var clan_flint: float = SettlementAmbience.targets_for("clan", 20, {}, "day")["flint"]
	runner._check(t["flint"] < clan_flint, "в медном веке камень звучит реже")
	var unknown := SettlementAmbience.targets_for("iron", 20, {}, "day")
	var clan := SettlementAmbience.targets_for("clan", 20, {}, "day")
	runner._check(unknown["fire"] == clan["fire"], "неизвестная эпоха — как стоянка")


## Ночью работа стоит и дети спят; костёр горит, голоса тише.
func test_settlement_night() -> void:
	var day := SettlementAmbience.targets_for("copper", 100, {}, "day")
	var night := SettlementAmbience.targets_for("copper", 100, {}, "night")
	for layer in ["flint", "chopping", "pottery", "quern", "copper", "children"]:
		runner._check(night[layer] == 0.0, "ночью тихо: %s" % layer)
	runner._check(night["fire"] > 0.0, "ночью горит костёр")
	var night_voices: float = night["voices_few"] + night["voices_crowd"]
	runner._check(night_voices < day["voices_few"] + day["voices_crowd"], "ночью голоса тише")
	var evening := SettlementAmbience.targets_for("copper", 100, {}, "evening")
	runner._check(evening["chopping"] < day["chopping"], "вечером работа стихает")


## Размер: малая стоянка — разговор у костра, большое поселение — гул толпы и громче.
func test_settlement_size() -> void:
	var small := SettlementAmbience.targets_for("tribe", 15, {}, "day")
	runner._check(small["voices_few"] == 1.0 and small["voices_crowd"] == 0.0, "15 человек — разговор у костра")
	var big := SettlementAmbience.targets_for("tribe", 400, {}, "day")
	runner._check(big["voices_crowd"] == 1.0 and big["voices_few"] == 0.0, "400 человек — гул толпы")
	var mid := SettlementAmbience.targets_for("tribe", 100, {}, "day")
	runner._check(mid["voices_few"] > 0.0 and mid["voices_crowd"] > 0.0, "100 человек — и то и другое")
	runner._check(SettlementAmbience.size_gain(5) == SettlementAmbience.SIZE_GAIN_MIN, "маленькая стоянка тише")
	runner._check(SettlementAmbience.size_gain(1000) == 1.0, "большое поселение — полная громкость")
	runner._check(SettlementAmbience.size_gain(50) > SettlementAmbience.size_gain(20), "чем больше людей, тем громче")


## Занятия общины задают слои работы: скотоводы — скот, без земледельцев — без зернотёрки.
func test_settlement_professions() -> void:
	var herders := {"gatherer": 0.3, "hunter": 0.2, "herder": 0.5}
	var t := SettlementAmbience.targets_for("tribe", 60, herders, "day")
	runner._check(t["livestock"] == SettlementAmbience.PROFESSION_MAX, "у скотоводов слышен скот")
	runner._check(t["quern"] == 0.0, "без земледельцев нет зернотёрки")
	runner._check(t["pottery"] == 0.0, "без гончаров нет гончаров")
	var farmers := {"farmer": 0.2, "potter": 0.06}
	t = SettlementAmbience.targets_for("farmers", 60, farmers, "day")
	runner._check(t["quern"] > 0.0 and t["quern"] < SettlementAmbience.PROFESSION_MAX, "мало земледельцев — тише")
	runner._check(t["pottery"] == SettlementAmbience.PROFESSION_MAX, "гончары слышны")
	runner._check(t["livestock"] == 0.0, "без скотоводов нет скота")


## Громкость: масштаб, расстояние, приглушение природы.
func test_settlement_gain() -> void:
	runner._check(SettlementAmbience.zoom_gain(1.0) == 0.0, "издалека поселения не слышно")
	runner._check(SettlementAmbience.zoom_gain(8.0) == 1.0, "вблизи — полная громкость")
	runner._check(
		SettlementAmbience.zoom_gain(1.5) <= WorldAmbience.zoom_gain(1.5), "поселение проявляется позже природы"
	)
	runner._check(SettlementAmbience.distance_gain(0.0) == 1.0, "поселение в центре экрана — полная громкость")
	runner._check(SettlementAmbience.distance_gain(1.5) == 0.0, "поселение за краем экрана не слышно")
	runner._check(SettlementAmbience.audible_gain(8.0, 0.0, 1000) == 1.0, "большое поселение вблизи — полная громкость")
	runner._check(SettlementAmbience.nature_duck(0.0) == 1.0, "без поселения природа как есть")
	var duck_db := linear_to_db(SettlementAmbience.nature_duck(1.0))
	runner._check(absf(duck_db - SettlementAmbience.NATURE_DUCK_DB) < 0.01, "природа тише на %.1f дБ" % duck_db)
	runner._check(SettlementAmbience.player_db("fire", 1.0, 0.0) <= -80.0, "громкость 0 — звук остановлен")
	var amb := SettlementAmbience.new()
	amb.set_place("nonsense", -5, {})
	runner._check(amb.era == SettlementAmbience.DEFAULT_ERA and amb.population == 0.0, "неверные данные не ломают")
	amb.set_gain(3.0)
	runner._check(amb.gain == 1.0, "общая громкость не больше 1")
	amb.free()


## Интерфейс: звуки тихие, частые повторы гасятся (летопись на большой скорости не звенит без конца).
func test_ui_sounds() -> void:
	for event in UiSounds.EVENTS:
		var info: Dictionary = UiSounds.EVENTS[event]
		runner._check(info["db"] <= -10.0, "звук интерфейса %s тихий (%.0f дБ)" % [event, info["db"]])
	runner._check(UiSounds.can_play(-1000.0, 0.0, 0.1), "первый раз звук играет")
	runner._check(not UiSounds.can_play(1.0, 1.05, 0.1), "повтор раньше промежутка гасится")
	var ui := UiSounds.new()
	var played := 0
	for i in 100:  # 100 событий летописи за 10 секунд
		if ui.play("chronicle", i * 0.1):
			played += 1
	runner._check(played == 3, "летопись: из 100 событий за 10 с звучит 3 (%d)" % played)
	runner._check(ui.play("click", 0.0) and ui.play("click", 0.05), "быстрые клики слышны")
	ui.free()


## Подключение к игре (#175): поселение у центра экрана и его громкость.
func test_settlement_pick() -> void:
	var screen := Vector2(1280, 720)
	runner._check(is_zero_approx(SettlementPick.dist_frac(screen * 0.5, screen)), "в центре экрана — расстояние 0")
	runner._check(
		is_equal_approx(SettlementPick.dist_frac(Vector2(640, 0), screen), 1.0), "у края меньшей стороны — расстояние 1"
	)
	var pts := [Vector2(100, 100), Vector2(700, 380), Vector2(640, 600)]
	var best: Array = SettlementPick.nearest(pts, screen)
	runner._check(best[0] == 1, "ближайшая к центру точка (%d)" % best[0])
	runner._check(SettlementPick.nearest([Vector2(0, 0)], screen, 1.0)[0] == -1, "дальше предела — никого")
	runner._check(SettlementPick.nearest([], screen)[0] == -1, "точек нет — никого")
	# Общины мира: ближайшая к центру экрана — та, на чью клетку смотрит камера.
	var w = GameWorld.new({"seed": 2, "width": 128, "height": 64, "chunk_size": 16})
	var list: Array = w.people.alive_communities()
	if list.size() < 2:
		runner._check(false, "в мире хотя бы две общины")
		return
	var target = list[1]
	var z := 6.0
	var center := (Vector2(target.cell) + Vector2(0.5, 0.5)) * WorldView.CELL_PX
	var view := Transform2D(0.0, Vector2(z, z), 0.0, screen * 0.5 - center * z)
	var heard: Array = WorldView.nearest_community(list, view, screen, SettlementAmbience.DIST_SILENT)
	runner._check(heard[0] == target, "слышна община под камерой")
	runner._check(is_zero_approx(heard[1]), "она в центре экрана (%f)" % heard[1])
	var g := SettlementAmbience.audible_gain(z, heard[1], target.headcount())
	runner._check(g > 0.4, "вблизи поселение слышно (%.2f)" % g)
	runner._check(SettlementAmbience.nature_duck(g) < 1.0, "природа под поселением притихает")
	runner._check(SettlementAmbience.audible_gain(1.0, 0.0, 100) == 0.0, "издалека поселения не слышно")
	runner._check(
		SettlementAmbience.audible_gain(z, 0.5, 100) < SettlementAmbience.audible_gain(z, 0.0, 100),
		"дальше от центра экрана — тише"
	)


## Подключение к игре (#175): какие звуки интерфейса звучат при изменениях состояния интерфейса.
func test_ui_events() -> void:
	var base := {"paused": false, "speed": 0, "political": false, "legend": false, "card": "", "chronicle": 0}
	var ev := UiEvents.new()
	runner._check(ev.events(base).is_empty(), "первый кадр — тишина")
	runner._check(ev.events(base).is_empty(), "ничего не изменилось — тишина")
	runner._check(ev.events(base, true) == ["click"], "нажатие без изменений — щелчок")
	var steps := [
		[{"paused": true}, ["pause"]],
		[{"paused": false}, ["resume"]],
		[{"speed": 2}, ["speed_up"]],
		[{"speed": 1}, ["speed_down"]],
		[{"political": true}, ["map_mode"]],
		[{"legend": true}, ["map_mode"]],
		[{"card": "c5", "chronicle": 3}, ["card_open"]],
		[{"chronicle": 4}, ["chronicle"]],
		[{"card": "s2", "chronicle": 9}, ["card_open"]],
		[{"card": ""}, ["card_close"]],
	]
	var state := base.duplicate()
	for step in steps:
		state.merge(step[0], true)
		var got: Array = ev.events(state.duplicate(), true)  # и с нажатой кнопкой — без лишнего щелчка
		runner._check(got == step[1], "%s → %s (получено %s)" % [step[0], step[1], got])
	# Все события интерфейса, которые шлёт подключение, есть в UiSounds; счётчик считает прозвучавшие.
	var ui := UiSounds.new()
	for e in ["click", "pause", "resume", "speed_up", "speed_down", "map_mode", "card_open", "card_close", "chronicle"]:
		runner._check(UiSounds.EVENTS.has(e), "есть звук события " + e)
		ui.play(e, 100.0)
	runner._check(ui.counts.size() == 9, "счётчик: прозвучали все 9 событий (%d)" % ui.counts.size())
	ui.free()


# ---------- Плавность звука (#200) ----------


## На мастере — компрессор и лимитер, на интерфейсе — фильтр высоких частот; повторный ensure() их не множит.
func test_master_effects() -> void:
	AudioBuses.ensure()
	AudioBuses.ensure()
	var master := AudioServer.get_bus_index(AudioBuses.MASTER)
	var kinds := {}
	for k in AudioServer.get_bus_effect_count(master):
		var cls := AudioServer.get_bus_effect(master, k).get_class()
		kinds[cls] = kinds.get(cls, 0) + 1
	runner._check(kinds.get("AudioEffectCompressor", 0) == 1, "на мастере один компрессор (%s)" % str(kinds))
	runner._check(kinds.get("AudioEffectHardLimiter", 0) == 1, "на мастере один лимитер (%s)" % str(kinds))
	var ui := AudioServer.get_bus_index(AudioBuses.UI)
	var lp := 0
	for k in AudioServer.get_bus_effect_count(ui):
		if AudioServer.get_bus_effect(ui, k) is AudioEffectLowPassFilter:
			lp += 1
	runner._check(lp == 1, "на шине интерфейса фильтр высоких частот")


## Амплитуды (доли полной громкости) звуков микшера сейчас.
func _amps(mix, sounds: Array) -> Dictionary:
	var out := {}
	for sname in sounds:
		var db: float = mix.db_of(sname)
		out[sname] = 0.0 if db <= -80.0 else db_to_linear(db)
	return out


## Прогнать микшер frames кадров; вернуть самый большой скачок амплитуды за кадр (и звук).
func _run_mix(mix, sounds: Array, frames: int, worst: Array) -> void:
	var prev := _amps(mix, sounds)
	for f in frames:
		mix.mix_step(FRAME)
		var now := _amps(mix, sounds)
		for sname in sounds:
			var d := absf(now[sname] - prev[sname])
			if d > worst[0]:
				worst[0] = d
				worst[1] = sname
		prev = now


## Природа: запуск, резкие скачки масштаба (колесо), смена биома, дождь, ночь — без скачков громкости.
func test_no_volume_jumps_nature() -> void:
	var amb := NatureAmbience.new()
	var sounds: Array = NatureAmbience.BIOMES + NatureAmbience.PHASES + ["rain", "wind_strong"]
	var worst := [0.0, ""]
	amb.set_biome("forest")
	amb.set_gain(1.0)  # запуск: сразу полная громкость — а звук всё равно проявляется
	_run_mix(amb, sounds, 30, worst)
	runner._check(amb.gain_now < 1.0, "в начале игры природа проявляется, а не включается (%.2f)" % amb.gain_now)
	_run_mix(amb, sounds, 300, worst)
	for step in [0.0, 1.0, 0.1, 1.0, 0.0, 0.7]:  # прокрутка колеса: громкость прыгает каждые 10 кадров
		amb.set_gain(step)
		_run_mix(amb, sounds, 10, worst)
	amb.set_gain(1.0)
	_run_mix(amb, sounds, 120, worst)
	for b in ["steppe", "forest", "ocean", "coast", "steppe"]:  # камера быстро летит над биомами
		amb.set_biome(b)
		_run_mix(amb, sounds, 15, worst)
	amb.set_weather("rain")
	amb.set_hour(23.0)
	_run_mix(amb, sounds, 600, worst)
	amb.set_weather("clear")
	amb.set_hour(12.0)
	_run_mix(amb, sounds, 600, worst)
	runner._check(
		worst[0] <= MAX_AMP_STEP, "природа: за кадр громкость меняется плавно (%.3f, %s)" % [worst[0], worst[1]]
	)
	amb.free()


## Поселение: приближение камеры, другое поселение, ночь, исчезновение из кадра — без скачков.
func test_no_volume_jumps_settlement() -> void:
	var s := SettlementAmbience.new()
	var sounds: Array = SettlementAmbience.LAYERS
	var worst := [0.0, ""]
	s.set_place("farmers", 150, {})
	s.set_hour(12.0)
	for z in [1.0, 2.0, 5.0, 8.0]:  # быстрое приближение
		s.set_gain(SettlementAmbience.audible_gain(z, 0.0, 150))
		_run_mix(s, sounds, 5, worst)
	runner._check(s.gain_now < s.gain, "поселение проявляется при приближении, а не включается")
	_run_mix(s, sounds, 240, worst)
	s.set_place("clan", 20, {})  # камера перешла к стоянке
	_run_mix(s, sounds, 60, worst)
	s.set_hour(23.5)
	_run_mix(s, sounds, 300, worst)
	s.set_gain(0.0)  # стоянка ушла из кадра
	_run_mix(s, sounds, 200, worst)
	runner._check(s.gain_now == 0.0, "ушла из кадра — затихла")
	runner._check(
		worst[0] <= MAX_AMP_STEP, "поселение: за кадр громкость меняется плавно (%.3f, %s)" % [worst[0], worst[1]]
	)
	s.free()


## День и ночь: ночной слой нарастает 20–40 с, вместе со светом; смена фона биома — 3–5 с; пауза — тише.
func test_slow_day_night() -> void:
	runner._check(
		NatureAmbience.fade_seconds("night") >= 20.0 and NatureAmbience.fade_seconds("night") <= 40.0,
		"ночной слой природы нарастает за %.0f с" % NatureAmbience.fade_seconds("night")
	)
	runner._check(
		NatureAmbience.fade_seconds("forest") >= 3.0 and NatureAmbience.fade_seconds("forest") <= 5.0,
		"фон биома сменяется за %.0f с" % NatureAmbience.fade_seconds("forest")
	)
	runner._check(WorldView.pause_gain(true) < 1.0 and WorldView.pause_gain(false) == 1.0, "на паузе мир притихает")
	var amb := NatureAmbience.new()
	amb.set_biome("forest")
	amb.set_hour(12.0)
	for f in 60 * 60:
		amb.mix_step(FRAME)
	amb.set_hour(23.0)
	for f in 60 * 10:  # через 10 с ночь ещё не наступила полностью
		amb.mix_step(FRAME)
	var night := amb.level_of("night")
	runner._check(night > 0.05 and night < 0.6, "через 10 с сверчки слышны лишь отчасти (%.2f)" % night)
	amb.free()


# ---------------------------------------------------------------- наборы, слои биомов, 3D (#222)


## У каждого набора 4–8 вариантов, все файлы на месте, лишних нет.
func test_event_sets() -> void:
	for set_name in SoundBank.SETS:
		var count := SoundBank.count_of(set_name)
		runner._check(count >= MIN_VARIANTS and count <= MAX_VARIANTS, "у набора %s %d вариантов" % [set_name, count])
		for i in count:
			var path := SoundBank.path_of(set_name, i)
			runner._check(ResourceLoader.exists(path), "есть вариант " + path)
		runner._check(
			not ResourceLoader.exists(SoundBank.path_of(set_name, count)), "у набора %s нет лишних файлов" % set_name
		)
	var dirs := DirAccess.get_directories_at(SoundBank.EVENTS_DIR)
	for d in dirs:
		runner._check(SoundBank.SETS.has(d), "папка событий %s описана в SoundBank.SETS" % d)


## Вариант не повторяется подряд, все варианты звучат, разброс высоты и громкости — небольшой.
func test_bank_no_repeat() -> void:
	var bank := SoundBank.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for set_name in ["wolf", "fire_pop", "thunder"]:
		var seen := {}
		var last := -1
		var repeats := 0
		for k in 300:
			var e := bank.next(set_name, rng)
			if e["index"] == last:
				repeats += 1
			last = e["index"]
			seen[last] = true
			var info: Dictionary = SoundBank.SETS[set_name]
			var ok_pitch: bool = absf(e["pitch_scale"] - 1.0) <= info["pitch"] + 1e-6
			var ok_db: bool = absf(e["volume_db"] - info["db"]) <= info["vol"] + 1e-6
			if not (ok_pitch and ok_db):
				runner._check(false, "разброс %s в пределах: %s" % [set_name, e])
				break
		runner._check(repeats == 0, "набор %s: один и тот же вариант подряд не звучит" % set_name)
		runner._check(seen.size() == SoundBank.count_of(set_name), "набор %s: звучат все варианты" % set_name)
	runner._check(bank.next("нет такого", rng).is_empty(), "неизвестный набор — пустой ответ")


## Свой набор событий у каждого биома; все наборы из таблиц есть в банке.
func test_soundscape_tables() -> void:
	for b in NatureAmbience.BIOMES:
		runner._check(BiomeSoundscape.EVENTS.has(b), "у биома %s есть события" % b)
	var all_events: Array = BiomeSoundscape.EVENTS.values() + [BiomeSoundscape.SETTLEMENT_EVENTS]
	for table in all_events:
		for set_name in table:
			runner._check(SoundBank.SETS.has(set_name), "набор %s есть в банке" % set_name)
	for b in ["taiga", "steppe", "jungle", "savanna", "desert", "mountain", "coast", "swamp"]:
		runner._check(BiomeSoundscape.EVENTS[b].size() >= 2, "у биома %s несколько видов событий" % b)
	runner._check(BiomeSoundscape.EVENTS["jungle"] != BiomeSoundscape.EVENTS["taiga"], "джунгли звучат не как тайга")


## Частоты: в лесу днём птицы (~6 в минуту), ночью — совы и ни одной певчей; одно зерно — одинаковое расписание.
func test_soundscape_rates() -> void:
	var day := _run_scape("forest", "day", "clear", 600.0, 11)
	var birds: int = day["counts"].get("bird_song", 0)
	runner._check(birds >= 30 and birds <= 90, "лес днём: птиц за 10 мин %d (ждём ~60)" % birds)
	runner._check(day["counts"].get("owl", 0) == 0, "днём сова молчит")
	runner._check(day["min_gap"] >= BiomeSoundscape.MIN_GAP_SECONDS - 0.02, "события одного набора не чаще порога")
	var night := _run_scape("forest", "night", "clear", 600.0, 11)
	runner._check(night["counts"].get("owl", 0) > 0, "ночью ухает сова")
	runner._check(night["counts"].get("bird_song", 0) == 0, "ночью певчие птицы молчат")
	var again := _run_scape("forest", "day", "clear", 600.0, 11)
	runner._check(again["log"] == day["log"], "одно зерно — одно расписание")
	var jungle := _run_scape("jungle", "night", "clear", 600.0, 3)
	runner._check(jungle["counts"].get("frog", 0) > 0, "в джунглях ночью квакают лягушки")
	for e in jungle["events"]:
		if e["distance"] < BiomeSoundscape.NEAR_MIN or e["distance"] > 1.0 or absf(e["pan"]) > 1.0:
			runner._check(false, "даль и сторона события в пределах: %s" % e)
			break


## Дождь приглушает живность и приносит далёкий гром.
func test_soundscape_weather() -> void:
	var clear := _run_scape("forest", "day", "clear", 600.0, 5)
	var rain := _run_scape("forest", "day", "rain", 600.0, 5)
	var clear_birds: int = clear["counts"].get("bird_song", 0)
	var rain_birds: int = rain["counts"].get("bird_song", 0)
	runner._check(rain_birds < clear_birds, "в дождь птиц меньше (%d < %d)" % [rain_birds, clear_birds])
	runner._check(rain["counts"].get("thunder", 0) > 0, "в дождь гремит гром")
	runner._check(clear["counts"].get("thunder", 0) == 0, "в ясную погоду грома нет")
	for e in rain["events"]:
		if e["set"] == "thunder" and e["distance"] < 1.0:
			runner._check(false, "гром всегда далеко")
			break


## Шины эха: есть, уходят в природу, с отражениями; лес и горы — свои.
func test_echo_buses() -> void:
	AudioBuses.ensure()
	for bus_name in [AudioBuses.ECHO_FOREST, AudioBuses.ECHO_MOUNTAIN]:
		var idx := AudioServer.get_bus_index(bus_name)
		runner._check(idx != -1, "есть шина эха " + bus_name)
		if idx == -1:
			continue
		runner._check(AudioServer.get_bus_send(idx) == &"Nature", "эхо %s уходит в природу" % bus_name)
		var has_reverb := false
		for k in AudioServer.get_bus_effect_count(idx):
			has_reverb = has_reverb or AudioServer.get_bus_effect(idx, k) is AudioEffectReverb
		runner._check(has_reverb, "на шине %s есть отражения" % bus_name)
	runner._check(NatureEvents.bus_for("taiga") == AudioBuses.ECHO_FOREST, "в тайге — лесное эхо")
	runner._check(NatureEvents.bus_for("mountain") == AudioBuses.ECHO_MOUNTAIN, "в горах — горное эхо")
	runner._check(NatureEvents.bus_for("steppe") == AudioBuses.NATURE, "в степи эха нет")


## Источники в 3D: циклы на месте, пресеты разумные, плеер и зона эха собираются.
func test_spatial_sources() -> void:
	for kind in SpatialSound.LOOPS:
		var path: String = SpatialSound.SPATIAL_DIR + kind + ".ogg"
		runner._check(ResourceLoader.exists(path), "есть источник " + path)
		runner._check(SpatialSound.PRESETS.has(kind), "у источника %s есть пресет" % kind)
		var player := SpatialSound.make_loop(kind)
		runner._check(player.stream != null and player.stream.loop, "источник %s зациклен" % kind)
		runner._check(AudioServer.get_bus_index(player.bus) != -1, "шина источника %s есть" % kind)
		player.free()
	for kind in SpatialSound.PRESETS:
		var p: Dictionary = SpatialSound.PRESETS[kind]
		runner._check(p["unit_size"] > 0.0 and p["unit_size"] < p["max_distance"], "пресет %s: ближе — громче" % kind)
	var p_fire: Dictionary = SpatialSound.PRESETS["fire"]
	var p_fall: Dictionary = SpatialSound.PRESETS["waterfall"]
	runner._check(p_fall["max_distance"] > p_fire["max_distance"], "водопад слышно дальше костра")
	var zone := SpatialSound.make_echo_zone("mountain", Vector3(100, 50, 100))
	runner._check(zone != null and zone.reverb_bus_enabled, "в горах есть зона эха")
	runner._check(zone != null and zone.reverb_bus_name == &"EchoMountain", "зона гор — на горное эхо")
	if zone != null:
		zone.free()
	runner._check(SpatialSound.make_echo_zone("steppe", Vector3.ONE) == null, "в степи зоны эха нет")


## Слои по высоте камеры: у земли — фон и детали, высоко — ветер; без скачков.
func test_height_mix() -> void:
	var ground := HeightMix.mix(0.0)
	runner._check(ground["details"] == 1.0 and ground["bed"] == 1.0 and ground["air"] == 0.0, "у земли всё слышно")
	var high := HeightMix.mix(5000.0)
	runner._check(high["details"] == 0.0, "высоко деталей не слышно")
	runner._check(high["bed"] >= HeightMix.BED_MIN - 1e-6 and high["bed"] < 1.0, "высоко фон тише, но есть")
	runner._check(high["air"] > 0.5, "высоко дует ветер")
	var prev := ground
	var worst := 0.0
	for h in range(0, 5001, 5):
		var m := HeightMix.mix(float(h))
		for key in m:
			worst = maxf(worst, absf(m[key] - prev[key]))
		runner._check(m["details"] <= prev["details"] and m["air"] >= prev["air"], "слои монотонны на %d м" % h)
		prev = m
	runner._check(worst < 0.05, "за 5 м высоты громкость слоя меняется плавно (%.3f)" % worst)
	var amb := NatureAmbience.new()
	amb.set_air(0.7)
	for f in 60 * 20:
		amb.mix_step(FRAME)
	runner._check(amb.level_of("wind_strong") > 0.65, "ветер высоты поднимает слой сильного ветра")
	amb.free()


## Новые биомы на карте мира звучат своими фонами; события — только вблизи.
func test_new_biomes_and_detail() -> void:
	var expect := {
		WorldMap.BIOME_JUNGLE: "jungle",
		WorldMap.BIOME_SAVANNA: "savanna",
		WorldMap.BIOME_HOT_DESERT: "desert",
		WorldMap.BIOME_MOUNTAIN: "mountain",
	}
	for b in expect:
		runner._check(WorldAmbience.LAND_SOUND.get(b) == expect[b], "биом %d звучит как %s" % [b, expect[b]])
	runner._check(WorldAmbience.detail_gain(0.4) == 0.0, "на всей карте событий не слышно")
	runner._check(WorldAmbience.detail_gain(8.0) == 1.0, "вблизи события слышны")


## Прогнать расписание биома time секунд кадрами по 1/60 с: число событий по наборам, лог, минимальный интервал.
func _run_scape(biome: String, phase: String, weather: String, time: float, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var scape := BiomeSoundscape.new()
	scape.set_place(biome, phase, weather, rng)
	var counts := {}
	var order: Array = []
	var events: Array = []
	var last_at := {}
	var min_gap := INF
	var t := 0.0
	while t < time:
		t += FRAME
		for e in scape.tick(FRAME, rng):
			counts[e["set"]] = counts.get(e["set"], 0) + 1
			order.append("%s@%.2f" % [e["set"], t])
			events.append(e)
			if last_at.has(e["set"]):
				min_gap = minf(min_gap, t - last_at[e["set"]])
			last_at[e["set"]] = t
	return {"counts": counts, "log": order, "events": events, "min_gap": min_gap}


## Живые записи (#231): у каждого заменённого звука есть и запись, и прежняя синтетика (для «было/стало»),
## у набора — столько вариантов, сколько знает SoundBank; каждая запись freesound указана в CREDITS.md.
func test_live_recordings() -> void:
	var credits := FileAccess.get_file_as_string("res://assets/CREDITS.md")
	var seen := {}
	for entry in LiveSounds.REPLACED:
		runner._check(not seen.has(entry["path"]), "звук %s в списке один раз" % entry["path"])
		seen[entry["path"]] = true
		var live := LiveSounds.files_of(entry, true)
		var synth := LiveSounds.files_of(entry, false)
		runner._check(not live.is_empty() and not synth.is_empty(), "у %s есть «было» и «стало»" % entry["path"])
		for path in live + synth:
			runner._check(load(path) is AudioStream, "загружается " + path)
		if LiveSounds.is_set(entry):
			var set_name := LiveSounds.set_name_of(entry)
			runner._check(SoundBank.SETS.has(set_name), "набор %s есть в SoundBank" % set_name)
			runner._check(live.size() == SoundBank.count_of(set_name), "у набора %s все варианты живые" % set_name)
		var bus := LiveSounds.bus_of(entry)
		runner._check(AudioServer.get_bus_index(bus) >= 0 or bus in AudioBuses.ALL, "шина %s есть" % bus)
		var numbers := RegEx.create_from_string("#(\\d+)")
		for m in numbers.search_all(String(entry["source"])):
			runner._check(
				credits.contains("(#%s)" % m.get_string(1)), "запись #%s указана в CREDITS.md" % m.get_string(1)
			)
	runner._check(credits.contains("CC0"), "в CREDITS.md указана лицензия CC0")

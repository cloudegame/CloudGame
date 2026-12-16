extends RefCounted
## Тесты звука (этап K): файлы загружаются, шины есть, логика смены фонов.
## Подключены в run_tests.gd (test_audio). Результаты — через runner._check().

const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")

const AUDIO_ROOT := "res://assets/audio"
const MIN_LOOP_SEC := 20.0
const MAX_LOOP_SEC := 60.0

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
		if path.begins_with(NatureAmbience.NATURE_DIR):
			runner._check(
				length >= MIN_LOOP_SEC and length <= MAX_LOOP_SEC,
				"фон %s длиной %.1f с (нужно %d–%d)" % [path, length, MIN_LOOP_SEC, MAX_LOOP_SEC]
			)
			if stream is AudioStreamOggVorbis:
				runner._check(stream.loop, "фон зациклен при импорте: " + path)


## Каждый звук, который включает микшер природы, есть на диске.
func test_ambience_sounds_exist() -> void:
	for sound in NatureAmbience.BIOMES + NatureAmbience.PHASES + NatureAmbience.WEATHERS.slice(1):
		var path: String = NatureAmbience.NATURE_DIR + sound + ".ogg"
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
			runner._check(AudioServer.get_bus_send(idx) == &"Master", "шина %s уходит в Master" % bus_name)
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

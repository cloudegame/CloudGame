extends RefCounted
## Тесты музыки (#234): файлы есть, план фона и акцентов — паузы, кроссфейд эпох, приглушение, ночь.
## Подключены в run_tests.gd (test_music). Результаты — через runner._check().

const MusicPlan = preload("res://scripts/view/audio/music_plan.gd")
const SettlementAmbience = preload("res://scripts/view/audio/settlement_ambience.gd")
const Chronicle = preload("res://scripts/sim/chronicle.gd")
const Settings = preload("res://scripts/view/settings.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const MusicHook = preload("res://scripts/view/audio/music_hook.gd")
const MusicDirector = preload("res://scripts/view/audio/music_director.gd")

const FRAME := 1.0 / 60.0
const MAX_AMP_STEP := 0.03  # как у звуков природы (#200): за кадр громкость не прыгает
const TRACK_MIN_SEC := 25.0
const ACCENT_MIN_SEC := 5.0  # акценты — короткие, 5–20 с (задача #234)
const ACCENT_MAX_SEC := 20.0
const CLAN := {"id": 1, "name": "Ацин", "cell": Vector2i(3, 4)}  # род для событий летописи (#249)
const TEST_LENGTH := 100.0  # длина трека в проверках плана, с

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_files()
	test_eras_have_music()
	test_chronicle_accents()
	test_first_track_and_gap()
	test_no_repeat()
	test_era_crossfade()
	test_accent_duck_and_cooldown()
	test_night_quieter()
	test_no_volume_jumps()
	test_settings_music_volume()
	test_sound_lab_compiles()
	test_hook_era_and_accents()
	test_hook_skip_no_backlog()
	test_director_in_game()
	test_world_view_wires_music()


## Треки эпох и акценты загружаются; треки — не циклы (после трека пауза), акценты — 5–20 с.
func test_files() -> void:
	for folder in MusicPlan.TRACKS:
		for track_name in MusicPlan.TRACKS[folder]:
			var path := MusicPlan.track_path(folder, track_name)
			var s = load(path) if ResourceLoader.exists(path) else null
			runner._check(s is AudioStream, "есть трек " + path)
			if s is AudioStream:
				runner._check(s.get_length() >= TRACK_MIN_SEC, "трек %s длиннее %d с" % [path, TRACK_MIN_SEC])
				if s is AudioStreamOggVorbis:
					runner._check(not s.loop, "трек не зациклен: " + path)
	var credits := FileAccess.get_file_as_string("res://assets/CREDITS.md")
	for folder in MusicPlan.TRACKS:
		for track_name in MusicPlan.TRACKS[folder]:
			runner._check(
				credits.contains("`music/%s/%s`" % [folder, track_name]), "трек %s указан в CREDITS.md" % track_name
			)
	for accent_name in MusicPlan.ACCENTS:
		var path := MusicPlan.accent_path(accent_name)
		var s = load(path) if ResourceLoader.exists(path) else null
		runner._check(s is AudioStream, "есть акцент " + path)
		if s is AudioStream:
			var length: float = s.get_length()
			runner._check(length >= ACCENT_MIN_SEC and length <= ACCENT_MAX_SEC, "акцент %s: %.1f с" % [path, length])


## У каждой эпохи игры есть папка с треками.
func test_eras_have_music() -> void:
	for era in SettlementAmbience.ERAS:
		runner._check(MusicPlan.ERA_FOLDER.has(era), "у эпохи %s есть музыка" % era)
		runner._check(MusicPlan.TRACKS.has(MusicPlan.folder_of(era)), "папка эпохи %s описана" % era)
	runner._check(
		MusicPlan.folder_of("unknown_era") == MusicPlan.DEFAULT_FOLDER, "неизвестная эпоха — музыка по умолчанию"
	)


## Важные записи летописи дают акцент; обычные — нет.
func test_chronicle_accents() -> void:
	runner._check(MusicPlan.accent_for(Chronicle.STATE_FOUNDED) == "state_founded", "основание государства")
	runner._check(MusicPlan.accent_for(Chronicle.RULER_CHANGED) == "ruler_death", "смена правителя")
	runner._check(MusicPlan.accent_for(Chronicle.ERA_FIRST) == "era_change", "новая эпоха")
	runner._check(MusicPlan.accent_for(Chronicle.DROUGHT) == "disaster", "засуха")
	runner._check(MusicPlan.accent_for(Chronicle.SETTLED) == "", "основание поселения — без музыки")
	for kind in MusicPlan.CHRONICLE_ACCENT:
		runner._check(MusicPlan.CHRONICLE_ACCENT[kind] in MusicPlan.ACCENTS, "акцент события %s есть" % kind)


func _plan() -> MusicPlan:
	var plan := MusicPlan.new(1)
	for folder in MusicPlan.TRACKS:
		for track_name in MusicPlan.TRACKS[folder]:
			plan.set_length(MusicPlan.track_path(folder, track_name), TEST_LENGTH)
	return plan


## Шаги по секунде, пока не начнётся трек; сколько секунд прошло (-1 — не начался за limit).
func _until_start(plan: MusicPlan, limit: float) -> float:
	var t := 0.0
	while t < limit:
		t += 1.0
		if plan.step(1.0) != "":
			return t
	return -1.0


## Музыка вступает не сразу; после доигранного трека — пауза тишины GAP_MIN–GAP_MAX.
func test_first_track_and_gap() -> void:
	var plan := _plan()
	var first := _until_start(plan, 600.0)
	runner._check(
		absf(first - MusicPlan.FIRST_GAP) <= 1.0, "первый трек через ~%d с (%.0f)" % [MusicPlan.FIRST_GAP, first]
	)
	var gap := _until_start(plan, 600.0) - TEST_LENGTH
	runner._check(gap >= MusicPlan.GAP_MIN - 1.0 and gap <= MusicPlan.GAP_MAX + 1.0, "пауза между треками %.0f с" % gap)


## Один и тот же трек подряд не звучит.
func test_no_repeat() -> void:
	var plan := _plan()
	var last := ""
	var repeats := 0
	for i in 40:
		var path := plan.pick_track()
		if path == last:
			repeats += 1
		last = path
	runner._check(repeats == 0, "трек не повторяется подряд (%d повторов)" % repeats)


## Смена эпохи: трек прежней эпохи затихает, новой — вступает, за CROSSFADE_SEC (5–10 с).
func test_era_crossfade() -> void:
	runner._check(MusicPlan.CROSSFADE_SEC >= 5.0 and MusicPlan.CROSSFADE_SEC <= 10.0, "кроссфейд 5–10 с")
	var plan := _plan()
	plan.set_era("clan")
	_until_start(plan, 600.0)
	for i in 30:
		plan.step(1.0)
	runner._check(plan.level > 0.99, "трек звучит в полную силу")
	plan.set_era("farmers")
	var started := plan.step(FRAME)
	runner._check(started.contains("/farmers/"), "сразу вступает трек новой эпохи: " + started)
	runner._check(plan.old_track.contains("/primitive/"), "прежний трек затихает")
	var t := 0.0
	while plan.old_track != "" and t < 30.0:
		plan.step(FRAME)
		t += FRAME
	runner._check(absf(t - MusicPlan.CROSSFADE_SEC) < 1.0, "прежний трек затих за %.1f с" % t)
	runner._check(plan.level > 0.95, "новый трек в полную силу к концу перехода (%.2f)" % plan.level)
	plan.set_era("copper")
	runner._check(plan.old_track == "", "медный век — та же музыка, что у земледельцев, без перехода")


## Акцент приглушает фон и потом отпускает; второй акцент сразу — пропускается.
func test_accent_duck_and_cooldown() -> void:
	var plan := _plan()
	_until_start(plan, 600.0)
	for i in 20:
		plan.step(1.0)
	runner._check(plan.accent("state_founded", 10.0) != "", "акцент звучит")
	runner._check(plan.accent("war", 10.0) == "", "второй акцент подряд пропущен")
	runner._check(plan.accent("nonexistent", 10.0) == "", "неизвестный акцент — тишина")
	for i in 120:
		plan.step(FRAME)
	runner._check(plan.duck < db_to_linear(MusicPlan.ACCENT_DUCK_DB) + 0.05, "фон под акцентом приглушён")
	for i in 20:
		plan.step(1.0)
	runner._check(plan.duck > 0.99, "после акцента фон вернулся")
	for i in 30:
		plan.step(1.0)
	runner._check(plan.accent("war", 10.0) != "", "после паузы — снова можно")


## Ночью музыка и акценты тише, переход — плавный.
func test_night_quieter() -> void:
	runner._check(is_equal_approx(MusicPlan.night_gain(13.0), 1.0), "днём — полная громкость")
	runner._check(MusicPlan.night_gain(23.0) < 0.7, "ночью тише")
	runner._check(
		MusicPlan.night_gain(20.5) < 1.0 and MusicPlan.night_gain(20.5) > MusicPlan.night_gain(23.0), "вечер — переход"
	)
	var plan := _plan()
	plan.set_hour(23.0)
	runner._check(plan.accent_gain() < 1.0, "акцент ночью тише")
	var prev := MusicPlan.night_gain(0.0)
	var h := 0.0
	while h < 24.0:
		h += 0.05
		var g := MusicPlan.night_gain(h)
		runner._check(absf(g - prev) < 0.05, "ночь наступает плавно (%.2f ч)" % h)
		prev = g


## За кадр громкость фона не прыгает: вступление, переход эпох, акцент, конец трека.
func test_no_volume_jumps() -> void:
	var plan := _plan()
	var prev := 0.0
	var prev_old := 0.0
	var prev_track := ""
	var prev_old_track := ""
	var worst := 0.0
	for i in int(400.0 / FRAME):
		if i == int(60.0 / FRAME):
			plan.set_era("farmers")
		if i == int(90.0 / FRAME):
			plan.accent("era_change", 12.0)
		plan.step(FRAME)
		var g := plan.music_gain()
		var go := plan.old_gain()
		# Каждый трек сравниваем с ним же в прошлом кадре: новый начинается с нуля, старый уходит на свой
		# плеер; конец трека — плавный в самом файле (gen_music.py), его план не обязан гасить.
		if plan.track != "" and plan.track == prev_track:
			worst = maxf(worst, absf(g - prev))
		elif plan.track != "":
			worst = maxf(worst, g)
		if plan.old_track != "" and plan.old_track == prev_old_track:
			worst = maxf(worst, absf(go - prev_old))
		prev = g
		prev_old = go
		prev_track = plan.track
		prev_old_track = plan.old_track
	runner._check(worst <= MAX_AMP_STEP, "громкость музыки без скачков (худший шаг %.3f)" % worst)


## В настройках есть громкость музыки, по умолчанию — негромко.
func test_settings_music_volume() -> void:
	var has := false
	for v in Settings.VOLUMES:
		has = has or v[0] == AudioBuses.MUSIC
	runner._check(has, "в настройках есть ползунок «Музыка»")
	var s := Settings.new()
	runner._check(s.volumes[AudioBuses.MUSIC] < 0.6, "музыка по умолчанию негромкая")
	runner._check(s.volumes[AudioBuses.NATURE] == Settings.DEFAULT_VOLUME, "природа по умолчанию — как была")


## Звуковая лаборатория (страницы «Живые записи» и «Музыка») собирается: ошибку в ней иначе видно только на кадрах.
func test_sound_lab_compiles() -> void:
	var script = load("res://scripts/view/sound_lab.gd")
	runner._check(script is GDScript and script.can_instantiate(), "sound_lab.gd без ошибок разбора")


# ---------------------------------------------------------------- подключение к игре (#249)


## Мир для проверок связки: настоящая летопись, достигнутые эпохи и их порядок.
class FakeStates:
	const RANK := {"clan": 0, "tribe": 1, "farmers": 2, "copper": 3}

	func era_rank(id: String) -> int:
		return RANK.get(id, 0)


class FakePeople:
	var eras_reached := {}


class FakeWorld:
	var chronicle = Chronicle.new()
	var people = FakePeople.new()
	var states = FakeStates.new()


## Эпоха мира — по событию «первым в мире» и по достигнутым эпохам; акцент — один, самый свежий;
## мелкие засухи и голод — без музыки.
func test_hook_era_and_accents() -> void:
	var w := FakeWorld.new()
	var hook := MusicHook.new()
	hook.skip(w)
	runner._check(hook.era == MusicHook.DEFAULT_ERA, "мир без эпох — музыка первой эпохи")
	runner._check(hook.poll(w) == "", "нет новых событий — нет акцента")
	w.chronicle.add(10, Chronicle.TECH, CLAN)
	runner._check(hook.poll(w) == "", "обычное событие — без музыки")
	w.chronicle.add(11, Chronicle.ERA_FIRST, CLAN, {"era": "farmers", "era_title": "земледельцы"})
	runner._check(hook.poll(w) == "era_change", "новая эпоха мира — акцент era_change")
	runner._check(hook.era == "farmers", "эпоха мира сменилась по летописи")
	runner._check(MusicPlan.folder_of(hook.era) == "farmers", "у земледельцев — своя музыка")
	w.chronicle.add(12, Chronicle.STATE_FOUNDED, CLAN, {"state": 1})
	w.chronicle.add(12, Chronicle.RULER_CHANGED, CLAN, {"state": 1})
	runner._check(hook.poll(w) == "ruler_death", "из нескольких событий — один акцент, самый свежий")
	w.chronicle.add(13, Chronicle.DROUGHT, CLAN, {"names": ["Ацин"]})
	w.chronicle.add(13, Chronicle.FAMINE, CLAN, {"deaths": 2})
	runner._check(hook.poll(w) == "", "засуха у одного рода и мелкий голод — без музыки")
	w.chronicle.add(14, Chronicle.COLD_WINTER, CLAN, {"names": ["Ацин", "Енсин"]})
	runner._check(hook.poll(w) == "disaster", "холодная зима у нескольких родов — акцент катастрофы")
	w.chronicle.add(15, Chronicle.FAMINE, CLAN, {"deaths": MusicHook.FAMINE_MIN_DEATHS})
	runner._check(hook.poll(w) == "disaster", "большой голод — акцент катастрофы")
	w.people.eras_reached = {"clan": 0, "copper": 90, "tribe": 30}
	runner._check(MusicHook.era_of(w) == "copper", "эпоха мира — самая поздняя из достигнутых")


## Открытие мира и конец перемотки: акценты за прошлое не играют, эпоха — по миру.
func test_hook_skip_no_backlog() -> void:
	var w := FakeWorld.new()
	for y in 50:
		w.chronicle.add(y, Chronicle.STATE_FOUNDED, CLAN, {"state": y})
	w.chronicle.add(60, Chronicle.ERA_FIRST, CLAN, {"era": "tribe", "era_title": "племя"})
	var hook := MusicHook.new()
	hook.skip(w)
	runner._check(hook.era == "tribe", "после перемотки — эпоха по летописи")
	runner._check(hook.poll(w) == "", "после перемотки акценты не копятся")


## Узел музыки в игре: эпоха → плавный переход, событие → акцент (один, второй сразу — пропущен),
## ночь — тише; громкость — шина Music.
func test_director_in_game() -> void:
	var d := MusicDirector.new()
	runner.root.add_child(d)
	if not d.is_node_ready():
		d._ready()  # раннер тестов — в _initialize: _ready узлов ещё не вызывается
	d.set_era("clan")
	d.plan.gap_left = 0.0
	d._process(FRAME)
	runner._check(d.plan.track.begins_with(MusicPlan.MUSIC_DIR + "primitive/"), "фон первобытной эпохи")
	for i in 600:
		d._process(FRAME)
	d.set_era("farmers")
	runner._check(d.plan.old_track != "", "смена эпохи — прежний трек затихает (кроссфейд)")
	runner._check(d.plan.track.begins_with(MusicPlan.MUSIC_DIR + "farmers/"), "вступает музыка земледельцев")
	var played := d.plan.track
	d.set_era("copper")
	runner._check(d.plan.track == played, "эпоха с той же музыкой — фон не перезапускается")
	d.on_chronicle(Chronicle.STATE_FOUNDED)
	runner._check(d.plan.accent_left > 0.0, "событие летописи — акцент")
	var left := d.plan.accent_left
	d.on_chronicle(Chronicle.RULER_CHANGED)
	runner._check(is_equal_approx(d.plan.accent_left, left), "второй акцент сразу — пропущен, не в очередь")
	d.on_chronicle(Chronicle.TECH)
	d.set_hour(23.0)
	for i in 120:
		d._process(FRAME)
	runner._check(d.plan.level > 0.0, "новый трек вступает")
	runner._check(d.plan.music_gain() < d.plan.level * d.plan.duck, "ночью музыка тише")
	runner._check(d._players[0].bus == AudioBuses.MUSIC and d._accent.bus == AudioBuses.MUSIC, "музыка — на шине Music")
	d.queue_free()


## Карта мира создаёт музыку (вне кадра скриншота) и сбрасывает связку после перемотки.
func test_world_view_wires_music() -> void:
	var src := FileAccess.get_file_as_string("res://scripts/view/world_view.gd")
	runner._check(src.contains("func _update_music()"), "у карты мира есть музыка")
	runner._check(src.contains("music_hook.skip(world)"), "после перемотки и открытия мира акценты не копятся")

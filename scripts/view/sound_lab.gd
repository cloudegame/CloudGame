extends Control
## Звуковая лаборатория (этап K): три страницы.
##   «Природа» — фоны биомов, время суток, погода и шины звука (#31).
##   «Поселения и интерфейс» — звуки стоянок и поселений по эпохе, занятиям, размеру, часу
##   и масштабу камеры, сведение с природой, звуки интерфейса (#159).
##   «Наборы и 3D» — наборы звуков-событий с вариантами, события биома поверх фона, слои по высоте
##   камеры и пресеты источников в пространстве (#222).
##   «Живые записи» — «было/стало»: прежняя синтетика и записи CC0 с freesound.org, что её заменили (#231).
##   «Музыка» — тихий фон по эпохам с паузами и переходами, акценты событий, ночь (#234).
## Запуск:   godot --path . -- --sound-lab
## Скриншот: godot --path . -- --sound-lab --screenshot=res://shots/sound_lab.png
##           [--biome=swamp] [--hour=22] [--weather=rain]
##           [--view=settlements] [--era=farmers] [--pop=150] [--zoom=6] [--jobs=herders]
##           [--view=sets] [--height=40]
##           [--view=live]
##           [--view=music] [--era=farmers]
## Клавиши: Tab — следующая страница; 1–9 — биом, B — следующий биом, T — время суток, W — погода.
## Звуки лежат в assets/audio/, генераторы — tools/audio/.

const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const SettlementAmbience = preload("res://scripts/view/audio/settlement_ambience.gd")
const UiSounds = preload("res://scripts/view/audio/ui_sounds.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")
const SoundBank = preload("res://scripts/view/audio/sound_bank.gd")
const BiomeSoundscape = preload("res://scripts/view/audio/biome_soundscape.gd")
const HeightMix = preload("res://scripts/view/audio/height_mix.gd")
const SpatialSound = preload("res://scripts/view/audio/spatial_sound.gd")
const LiveSounds = preload("res://scripts/view/audio/live_sounds.gd")
const MusicDirector = preload("res://scripts/view/audio/music_director.gd")
const MusicPlan = preload("res://scripts/view/audio/music_plan.gd")

const BIOME_NAMES := {
	"forest": "Лес",
	"taiga": "Тайга",
	"steppe": "Степь",
	"tundra": "Тундра и снега",
	"swamp": "Болото",
	"coast": "Побережье",
	"river": "Река",
	"lake": "Озеро",
	"ocean": "Открытое море",
	"jungle": "Джунгли",
	"savanna": "Саванна",
	"desert": "Пустыня",
	"mountain": "Горы",
}
const PHASE_NAMES := {"morning": "Утро", "day": "День", "evening": "Вечер", "night": "Ночь"}
const PHASE_HOURS := {"morning": 6.0, "day": 13.0, "evening": 20.0, "night": 1.0}
const WEATHER_NAMES := {"clear": "Ясно", "rain": "Дождь", "wind_strong": "Сильный ветер"}
const BUS_NAMES := {
	"Master": "Общая",
	"Nature": "Природа",
	"Settlements": "Поселения",
	"UI": "Интерфейс",
	"Music": "Музыка",
}
## Эпохи — как в data/tech/techs.json.
const ERA_NAMES := {"clan": "Родовая община", "tribe": "Племя", "farmers": "Первые земледельцы", "copper": "Медный век"}
## Наборы занятий для витрины (доли взрослых, как Community.professions); пустой — слои по эпохе.
const JOB_PRESETS := {
	"era": {},
	"hunters": {"gatherer": 0.55, "hunter": 0.45},
	"farmers": {"farmer": 0.6, "gatherer": 0.2, "hunter": 0.14, "potter": 0.06},
	"herders": {"herder": 0.5, "gatherer": 0.25, "hunter": 0.25},
}
const JOB_NAMES := {
	"era": "По эпохе",
	"hunters": "Охотники и собиратели",
	"farmers": "Земледельцы и гончары",
	"herders": "Скотоводы",
}
const LAYER_NAMES := {
	"fire": "костёр",
	"voices_few": "разговор",
	"voices_crowd": "гул толпы",
	"children": "дети",
	"dogs": "собаки",
	"flint": "камень",
	"chopping": "топор",
	"pottery": "гончары",
	"quern": "зернотёрка",
	"livestock": "скот",
	"copper": "медники",
}
const UI_NAMES := {
	"click": "Клик",
	"card_open": "Открыть карточку",
	"card_close": "Закрыть карточку",
	"pause": "Пауза",
	"resume": "Снять паузу",
	"speed_up": "Быстрее",
	"speed_down": "Медленнее",
	"map_mode": "Режим карты",
	"chronicle": "Летопись",
	"hover": "Наведение (меню)",
}

## Цвет фона по биому (под стиль карты) и затемнение по времени суток — просто для наглядности.
const BIOME_COLORS := {
	"forest": Color(0.25, 0.42, 0.24),
	"taiga": Color(0.2, 0.33, 0.27),
	"steppe": Color(0.66, 0.6, 0.36),
	"tundra": Color(0.75, 0.79, 0.8),
	"swamp": Color(0.3, 0.36, 0.25),
	"coast": Color(0.33, 0.52, 0.62),
	"river": Color(0.3, 0.5, 0.55),
	"lake": Color(0.36, 0.55, 0.6),
	"ocean": Color(0.2, 0.36, 0.5),
	"jungle": Color(0.16, 0.38, 0.2),
	"savanna": Color(0.7, 0.6, 0.3),
	"desert": Color(0.8, 0.68, 0.45),
	"mountain": Color(0.5, 0.5, 0.52),
}
## Фон страницы поселений по эпохе: от тёмной земли стоянки к светлой глине поселения.
const ERA_COLORS := {
	"clan": Color(0.4, 0.3, 0.22),
	"tribe": Color(0.45, 0.34, 0.24),
	"farmers": Color(0.55, 0.45, 0.3),
	"copper": Color(0.58, 0.42, 0.3),
}
const PHASE_TINT := {
	"morning": Color(1.0, 0.9, 0.8),
	"day": Color(1.0, 1.0, 1.0),
	"evening": Color(0.85, 0.65, 0.55),
	"night": Color(0.3, 0.33, 0.5),
}
## Наборы событий по-русски (страница «Наборы и 3D»).
const SET_NAMES := {
	"footstep": "шаги",
	"axe": "топор",
	"fire_pop": "треск костра",
	"branch_crack": "треск ветки",
	"voice": "голоса",
	"herd": "стадо",
	"bird_song": "певчие птицы",
	"bird_tropic": "птицы тропиков",
	"raven": "ворон",
	"eagle": "орёл",
	"gull": "чайки",
	"owl": "сова",
	"wolf": "волк",
	"frog": "лягушки",
	"insect": "цикады",
	"fish_splash": "плеск рыбы",
	"water_drip": "капель",
	"pebbles": "осыпь камней",
	"sand_gust": "песок в порыве",
	"thunder": "гром",
}
const PAGES := ["nature", "settlements", "sets", "live", "music"]
## Акценты музыки — подписи кнопок (#234).
const ACCENT_NAMES := {
	"war": "Начало войны",
	"state_founded": "Основание государства",
	"ruler_death": "Смерть правителя",
	"era_change": "Смена эпохи",
	"disaster": "Катастрофа",
}
const HEIGHT_MAX := 3000.0  # высота камеры на ползунке витрины, м
const LEVEL_BAR_WIDTH := 24  # символов в полоске уровня
const POP_MIN := 5.0  # люди на ползунке витрины
const POP_MAX := 500.0
const ZOOM_MIN := 0.5  # масштаб камеры на ползунке витрины
const ZOOM_MAX := 8.0

var ambience: NatureAmbience
var settlement: SettlementAmbience
var ui_sounds: UiSounds
var hour := 13.0
var page := "nature"  # "nature" или "settlements"
var era := "clan"
var population := 25.0
var zoom := 6.0
var jobs := "era"
var height := 40.0  # высота камеры над землёй, м (страница «Наборы и 3D»)
var music: MusicDirector
var _background: ColorRect
var _pages := {}  # страница -> PanelContainer
var _statuses := {}  # страница -> Label
var _hour_sliders: Array = []
var _live_player: AudioStreamPlayer  # страница «Живые записи»: один звук за раз
var _live_now := ""  # что играет сейчас (подпись)
var _live_index := {}  # путь звука -> номер следующего варианта набора


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shot_path := ""
	var start_biome := "forest"
	var start_weather := "clear"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--biome="):
			start_biome = arg.get_slice("=", 1)
		elif arg.begins_with("--hour="):
			hour = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--weather="):
			start_weather = arg.get_slice("=", 1)
		elif arg.begins_with("--view="):
			page = arg.get_slice("=", 1) if arg.get_slice("=", 1) in PAGES else "nature"
		elif arg.begins_with("--era="):
			era = arg.get_slice("=", 1) if ERA_NAMES.has(arg.get_slice("=", 1)) else era
		elif arg.begins_with("--pop="):
			population = clampf(arg.get_slice("=", 1).to_float(), POP_MIN, POP_MAX)
		elif arg.begins_with("--zoom="):
			zoom = clampf(arg.get_slice("=", 1).to_float(), ZOOM_MIN, ZOOM_MAX)
		elif arg.begins_with("--jobs="):
			jobs = arg.get_slice("=", 1) if JOB_PRESETS.has(arg.get_slice("=", 1)) else jobs
		elif arg.begins_with("--height="):
			height = clampf(arg.get_slice("=", 1).to_float(), 0.0, HEIGHT_MAX)

	ambience = NatureAmbience.new()
	add_child(ambience)
	ambience.set_biome(start_biome)
	ambience.set_hour(hour)
	ambience.set_weather(start_weather)
	settlement = SettlementAmbience.new()
	add_child(settlement)
	settlement.set_hour(hour)
	ui_sounds = UiSounds.new()
	add_child(ui_sounds)

	_background = ColorRect.new()
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)
	_build_nature_page()
	_build_settlement_page()
	_build_sets_page()
	_live_player = AudioStreamPlayer.new()
	add_child(_live_player)
	_build_live_page()
	music = MusicDirector.new()
	add_child(music)
	music.set_era(era)
	music.set_hour(hour)
	_build_music_page()
	_show_page(page)

	if shot_path != "":
		_take_screenshot(shot_path)


func _process(_delta: float) -> void:
	var status: Label = _statuses[page]
	match page:
		"nature":
			status.text = _nature_status()
		"settlements":
			status.text = _settlement_status()
		"live":
			status.text = _live_status()
		"music":
			status.text = _music_status()
		_:
			status.text = _sets_status()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_TAB:
		_on_page(PAGES[(PAGES.find(page) + 1) % PAGES.size()])
		return
	var idx: int = event.keycode - KEY_1
	if idx >= 0 and idx < NatureAmbience.BIOMES.size():
		_on_biome(NatureAmbience.BIOMES[idx])
	elif event.keycode == KEY_B:
		var biomes := NatureAmbience.BIOMES
		_on_biome(biomes[(biomes.find(ambience.biome) + 1) % biomes.size()])
	elif event.keycode == KEY_T:
		var phases := NatureAmbience.PHASES
		_on_phase(phases[(phases.find(ambience.phase) + 1) % phases.size()])
	elif event.keycode == KEY_W:
		var weathers := NatureAmbience.WEATHERS
		_on_weather(weathers[(weathers.find(ambience.weather) + 1) % weathers.size()])


# ---------- Страница «Природа» ----------


func _build_nature_page() -> void:
	var box := _page("nature")
	box.add_child(_label("Звуковая лаборатория — природа", 24))
	var hint := "1–9, B — биом, T — время суток, W — погода, Tab — поселения. Переходы плавные (%d с)."
	box.add_child(_label(hint % NatureAmbience.FADE_SECONDS, 14))

	box.add_child(_label("Биом", 16))
	box.add_child(_biome_row())

	box.add_child(_label("Время суток", 16))
	var phase_row := HBoxContainer.new()
	box.add_child(phase_row)
	for p in NatureAmbience.PHASES:
		phase_row.add_child(_button(PHASE_NAMES[p], _on_phase.bind(p)))
	phase_row.add_child(_label("   час:", 14))
	phase_row.add_child(_hour_slider())

	box.add_child(_label("Погода", 16))
	var weather_row := HBoxContainer.new()
	box.add_child(weather_row)
	for w in NatureAmbience.WEATHERS:
		weather_row.add_child(_button(WEATHER_NAMES[w], _on_weather.bind(w)))

	box.add_child(_label("Шины (громкость)", 16))
	var bus_grid := GridContainer.new()
	bus_grid.columns = 2
	box.add_child(bus_grid)
	for bus in BUS_NAMES:
		bus_grid.add_child(_label(BUS_NAMES[bus], 14))
		bus_grid.add_child(_slider(0.0, 1.0, 0.01, AudioBuses.get_volume(bus), _on_bus.bind(bus)))

	box.add_child(_status_label("nature", 15))


# ---------- Страница «Поселения и интерфейс» ----------


func _build_settlement_page() -> void:
	var box := _page("settlements")
	box.add_child(_label("Звуковая лаборатория — поселения и интерфейс", 24))
	var hint := "Эпоха и занятия — какие звуки слышны; люди и масштаб камеры — громкость. Tab — природа."
	box.add_child(_label(hint, 14))

	box.add_child(_label("Эпоха", 16))
	var era_row := HBoxContainer.new()
	box.add_child(era_row)
	for e in SettlementAmbience.ERAS:
		era_row.add_child(_button(ERA_NAMES[e], _on_era.bind(e)))

	box.add_child(_label("Занятия общины", 16))
	var jobs_row := HBoxContainer.new()
	box.add_child(jobs_row)
	for j in JOB_PRESETS:
		jobs_row.add_child(_button(JOB_NAMES[j], _on_jobs.bind(j)))

	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	grid.add_child(_label("Люди (%d–%d)" % [POP_MIN, POP_MAX], 14))
	grid.add_child(_slider(POP_MIN, POP_MAX, 1.0, population, _on_population))
	grid.add_child(_label("Час", 14))
	grid.add_child(_hour_slider())
	grid.add_child(_label("Масштаб камеры", 14))
	grid.add_child(_slider(ZOOM_MIN, ZOOM_MAX, 0.1, zoom, _on_zoom))

	box.add_child(_label("Интерфейс (шина UI)", 16))
	var ui_row := HFlowContainer.new()
	box.add_child(ui_row)
	for e in UiSounds.EVENTS:
		ui_row.add_child(_button(UI_NAMES[e], _on_ui.bind(e), false))

	box.add_child(_status_label("settlements", 13))


# ---------- Страница «Наборы и 3D» (#222) ----------


func _build_sets_page() -> void:
	var box := _page("sets")
	box.add_child(_label("Звуковая лаборатория — наборы звуков и 3D", 24))
	var hint := "Фон биома + случайные события; у каждого звука 4–8 вариантов. Кнопка набора — следующий вариант."
	box.add_child(_label(hint, 14))
	box.add_child(_biome_row())
	var row := HBoxContainer.new()
	box.add_child(row)
	row.add_child(_label("Высота камеры, м (0–%d):" % HEIGHT_MAX, 14))
	row.add_child(_slider(0.0, HEIGHT_MAX, 5.0, height, _on_height))
	row.add_child(_label("   час:", 14))
	row.add_child(_hour_slider())
	box.add_child(_label("Наборы событий (кнопка — следующий вариант)", 16))
	var sets_row := HFlowContainer.new()
	box.add_child(sets_row)
	for set_name in SoundBank.SETS:
		var text := "%s ×%d" % [SET_NAMES.get(set_name, set_name), SoundBank.count_of(set_name)]
		sets_row.add_child(_button(text, _on_set.bind(set_name), false))
	box.add_child(_status_label("sets", 13))


# ---------- Страница «Живые записи» (#231) ----------


func _build_live_page() -> void:
	var box := _page("live")
	box.add_child(_label("Звуковая лаборатория — живые записи вместо синтетики", 24))
	var hint := "«Было» — прежний синтезированный звук, «стало» — запись CC0 с freesound.org."
	hint += " У набора каждое нажатие — следующий вариант."
	box.add_child(_label(hint, 14))
	var grid := GridContainer.new()
	grid.columns = 8  # две колонки звуков: всё помещается в кадр 1280×720 вместе со статусом
	grid.add_theme_constant_override("v_separation", 2)
	box.add_child(grid)
	for entry in LiveSounds.REPLACED:
		grid.add_child(_label(entry["name"], 14))
		grid.add_child(_button("было", _on_live.bind(entry, false), false))
		grid.add_child(_button("стало", _on_live.bind(entry, true), false))
		grid.add_child(_label(" " + entry["source"] + "   ", 11))
	var stop_row := HBoxContainer.new()
	box.add_child(stop_row)
	stop_row.add_child(_button("Тишина", _on_live_stop, false))
	box.add_child(_status_label("live", 13))


func _live_status() -> String:
	var lines := ["Играет: " + (_live_now if _live_player.playing else "—")]
	lines.append("Заменено записями: %d звуков; авторы — assets/CREDITS.md." % LiveSounds.REPLACED.size())
	return "\n".join(lines)


# ---------- Страница «Музыка» (#234) ----------


func _build_music_page() -> void:
	var box := _page("music")
	box.add_child(_label("Звуковая лаборатория — музыка", 24))
	var hint := "Тихий фон эпохи, между треками — тишина (слышна природа); смена эпохи — плавный переход."
	box.add_child(_label(hint + " Акцент события приглушает фон.", 14))
	box.add_child(_label("Эпоха", 16))
	var era_row := HBoxContainer.new()
	box.add_child(era_row)
	for e in SettlementAmbience.ERAS:
		era_row.add_child(_button(ERA_NAMES[e], _on_music_era.bind(e)))
	era_row.add_child(_button("Следующий трек сейчас", _on_music_skip))
	box.add_child(_label("Акценты событий", 16))
	var accent_row := HFlowContainer.new()
	box.add_child(accent_row)
	for a in MusicPlan.ACCENTS:
		accent_row.add_child(_button(ACCENT_NAMES[a], _on_music_accent.bind(a), false))
	var grid := GridContainer.new()
	grid.columns = 2
	box.add_child(grid)
	grid.add_child(_label("Час (ночью тише)", 14))
	grid.add_child(_hour_slider())
	grid.add_child(_label("Шина «Музыка»", 14))
	grid.add_child(_slider(0.0, 1.0, 0.01, AudioBuses.get_volume(AudioBuses.MUSIC), _on_bus.bind(AudioBuses.MUSIC)))
	box.add_child(_status_label("music", 14))


func _music_status() -> String:
	var plan := music.plan
	var lines := ["Эпоха: %s → папка %s" % [ERA_NAMES[era], plan.folder]]
	if plan.track != "":
		lines.append("Играет: %s (осталось %d с) %s" % [plan.track.get_file(), plan.track_left, _bar(plan.level)])
	else:
		lines.append("Тишина: следующий трек через %d с" % ceili(plan.gap_left))
	if plan.old_track != "":
		lines.append("Затихает: %s %s" % [plan.old_track.get_file(), _bar(plan.old_level)])
	lines.append(
		(
			"Громкость фона: %s (акцент %s, ночь %s)"
			% [_bar(plan.music_gain()), _bar(plan.duck), _bar(MusicPlan.night_gain(hour))]
		)
	)
	lines.append("")
	lines.append("Треки эпох:")
	for f in MusicPlan.TRACKS:
		lines.append("  %-10s %s" % [f, ", ".join(MusicPlan.TRACKS[f])])
	lines.append(
		(
			"Пауза между треками: %d–%d с · переход эпох: %d с"
			% [MusicPlan.GAP_MIN, MusicPlan.GAP_MAX, MusicPlan.CROSSFADE_SEC]
		)
	)
	return "\n".join(lines)


func _biome_row() -> HFlowContainer:
	var biome_row := HFlowContainer.new()
	for i in NatureAmbience.BIOMES.size():
		var b: String = NatureAmbience.BIOMES[i]
		var key := str(i + 1) + ". " if i < 9 else ""
		biome_row.add_child(_button(key + BIOME_NAMES[b], _on_biome.bind(b)))
	return biome_row


func _sets_status() -> String:
	var events := ambience.events
	var mix := HeightMix.mix(height)
	var scape := events.soundscape
	var now := [BIOME_NAMES[ambience.biome], PHASE_NAMES[ambience.phase], _clock(), WEATHER_NAMES[ambience.weather]]
	var lines := ["Сейчас: %s · %s (%s) · %s" % now]
	var echo := BiomeSoundscape.echo_kind(ambience.biome)
	var echo_name: String = {"forest": "лесное эхо", "mountain": "горное эхо", "": "без эха"}[echo]
	lines.append("События идут на шину %s (%s)" % [events.bus_for(ambience.biome), echo_name])
	var mix_args := [height, mix["bed"] * 100, mix["details"] * 100, mix["air"] * 100]
	lines.append("Высота %4d м: фон %3d%% · детали %3d%% · ветер высоты %3d%%" % mix_args)
	lines.append("")
	lines.append("События биома (в минуту сейчас):")
	var parts: Array = []
	for set_name in scape.active_sets():
		var rate := scape.rate_of(set_name)
		if rate > 0.0:
			parts.append("%s %.1f" % [SET_NAMES.get(set_name, set_name), rate])
	lines.append("  " + (" · ".join(parts) if not parts.is_empty() else "сейчас тихо"))
	var last := ", ".join(events.last_events) if not events.last_events.is_empty() else "—"
	lines.append("Прозвучало: %d · последние: %s" % [events.played, last])
	lines.append("")
	lines.append("Фон: %s %s" % [ambience.biome, _bar(ambience.level_of(ambience.biome))])
	lines.append("")
	lines.append("Источники в 3D (единица = 1 м): полная громкость до / тишина дальше · шина")
	for kind in SpatialSound.PRESETS:
		var p: Dictionary = SpatialSound.PRESETS[kind]
		lines.append("  %-10s %4d м / %4d м · %s" % [kind, p["unit_size"], p["max_distance"], p["bus"]])
	return "\n".join(lines)


# ---------- Общие части ----------


func _page(page_name: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(1240, 0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10 if page_name == "nature" else 7)
	panel.add_child(box)
	_pages[page_name] = panel
	return box


func _status_label(page_name: String, font_size: int) -> Label:
	var status := _label("", font_size)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "monospace"])
	status.add_theme_font_override("font", mono)
	_statuses[page_name] = status
	return status


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	return label


## Кнопка лаборатории; click — щёлкнуть звуком интерфейса при нажатии.
func _button(text: String, callback: Callable, click := true) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	if click:
		button.pressed.connect(_on_ui.bind("click"))
	button.pressed.connect(callback)
	return button


func _slider(lo: float, hi: float, step: float, value: float, callback: Callable) -> HSlider:
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(300, 0)
	slider.focus_mode = Control.FOCUS_NONE  # Tab листает страницы, а не ползунки
	slider.value_changed.connect(callback)
	return slider


## Ползунок часа: на обеих страницах, двигаются вместе.
func _hour_slider() -> HSlider:
	var slider := _slider(0.0, 24.0, 0.25, hour, _on_hour)
	_hour_sliders.append(slider)
	return slider


func _bar(level: float) -> String:
	var filled := int(round(level * LEVEL_BAR_WIDTH))
	return "#".repeat(filled) + ".".repeat(LEVEL_BAR_WIDTH - filled)


func _clock() -> String:
	return "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]


func _nature_status() -> String:
	var now := [BIOME_NAMES[ambience.biome], PHASE_NAMES[ambience.phase], _clock(), WEATHER_NAMES[ambience.weather]]
	var lines := ["Сейчас: %s · %s (%s) · %s" % now, ""]
	for sound in NatureAmbience.BIOMES + NatureAmbience.PHASES + NatureAmbience.WEATHERS.slice(1):
		var level := ambience.level_of(sound)
		if level > 0.0:
			lines.append("%-12s %s %3d%%" % [sound, _bar(level), level * 100])
	return "\n".join(lines)


func _settlement_status() -> String:
	var now := [ERA_NAMES[era], population, PHASE_NAMES[settlement.phase], _clock(), JOB_NAMES[jobs]]
	var lines := ["Сейчас: %s · %d чел. · %s (%s) · занятия: %s" % now]
	var duck_db := linear_to_db(SettlementAmbience.nature_duck(settlement.gain_now))
	var gains := [zoom, SettlementAmbience.zoom_gain(zoom) * 100, SettlementAmbience.size_gain(population) * 100]
	lines.append("Масштаб %.1f: слышно %3d%% · размер %3d%%" % gains)
	lines.append("Поселение звучит на %3d%%, природа под ним тише на %.1f дБ" % [settlement.gain_now * 100, -duck_db])
	lines.append("")
	for layer in SettlementAmbience.LAYERS:
		var level := settlement.level_of(layer)
		if level > 0.0:
			lines.append("%-11s %s %3d%%" % [LAYER_NAMES[layer], _bar(level), level * 100])
	return "\n".join(lines)


func _show_page(value: String) -> void:
	page = value
	for p in _pages:
		_pages[p].visible = p == page
	_update_mix()
	_update_background()


## Сведение: на странице поселений поселение звучит по масштабу и размеру, природа под ним притихает;
## на странице природы поселения не слышно.
func _update_mix() -> void:
	if music != null:
		music.set_active(page == "music")
	settlement.set_place(era, population, JOB_PRESETS[jobs])
	var g := 0.0
	if page == "settlements":
		g = SettlementAmbience.audible_gain(zoom, 0.0, population)
	settlement.set_gain(g)
	ambience.set_gain(SettlementAmbience.nature_duck(g))
	if page == "live":
		ambience.set_gain(0.0)  # «было/стало» слушаем без фона
	elif _live_player != null:
		_live_player.stop()
	# Страница наборов: слои по высоте камеры (HeightMix); на других — фон и события в полную силу.
	var mix := HeightMix.mix(height if page == "sets" else 0.0)
	ambience.set_air(mix["air"])
	ambience.set_detail(mix["details"])
	if page == "sets":
		ambience.set_gain(mix["bed"])


func _update_background() -> void:
	var base: Color = BIOME_COLORS.get(ambience.biome, Color(0.3, 0.4, 0.3))
	if page == "settlements":
		base = ERA_COLORS[era]
	_background.color = base * PHASE_TINT[ambience.phase]
	if ambience.weather == "rain":
		_background.color = _background.color.darkened(0.25)


# ---------- Обработчики ----------


func _on_page(value: String) -> void:
	ui_sounds.play("map_mode")
	_show_page(value)


func _on_biome(value: String) -> void:
	ambience.set_biome(value)
	_update_background()


func _on_phase(value: String) -> void:
	_on_hour(PHASE_HOURS[value])


func _on_hour(value: float) -> void:
	hour = value
	ambience.set_hour(value)
	settlement.set_hour(value)
	if music != null:
		music.set_hour(value)
	for slider in _hour_sliders:
		slider.set_value_no_signal(value)
	_update_background()


func _on_weather(value: String) -> void:
	ambience.set_weather(value)
	_update_background()


func _on_bus(value: float, bus: String) -> void:
	AudioBuses.set_volume(bus, value)


func _on_era(value: String) -> void:
	era = value
	_update_mix()
	_update_background()


func _on_jobs(value: String) -> void:
	jobs = value
	_update_mix()


func _on_population(value: float) -> void:
	population = value
	_update_mix()


func _on_zoom(value: float) -> void:
	zoom = value
	_update_mix()


func _on_height(value: float) -> void:
	height = value
	_update_mix()


## Сыграть следующий вариант набора: со случайной стороны, неподалёку.
func _on_set(set_name: String) -> void:
	var pan := randf_range(-0.8, 0.8)
	ambience.events.play_event({"set": set_name, "pan": pan, "volume_db": BiomeSoundscape.distance_db(0.3)})


## «Было» или «стало»: прежний синтетический звук или живая запись; у набора — варианты по очереди.
func _on_live(entry: Dictionary, live: bool) -> void:
	var files: Array = LiveSounds.files_of(entry, live)
	if files.is_empty():
		return
	var key := "%s/%s" % [entry["path"], live]
	var i: int = _live_index.get(key, 0) % files.size()
	_live_index[key] = i + 1
	_live_player.stop()
	_live_player.stream = load(files[i])
	_live_player.bus = LiveSounds.bus_of(entry)
	_live_player.play()
	var variant := " (вариант %d из %d)" % [i + 1, files.size()] if files.size() > 1 else ""
	_live_now = "%s — %s%s" % [entry["name"], "стало (запись)" if live else "было (синтез)", variant]


func _on_live_stop() -> void:
	_live_player.stop()


func _on_music_era(value: String) -> void:
	era = value
	music.set_era(value)
	_update_mix()


func _on_music_skip() -> void:
	music.skip_gap()


func _on_music_accent(value: String) -> void:
	music.play_accent(value)


func _on_ui(event: String) -> void:
	ui_sounds.play(event)


func _take_screenshot(path: String) -> void:
	# Ждём, чтобы переход успел пройти и полоски уровней заполнились.
	var wait := maxf(NatureAmbience.FADE_SECONDS, SettlementAmbience.FADE_SECONDS) + 0.5
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()

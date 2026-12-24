extends Control
## Звуковая лаборатория (этап K): две страницы.
##   «Природа» — фоны биомов, время суток, погода и шины звука (#31).
##   «Поселения и интерфейс» — звуки стоянок и поселений по эпохе, занятиям, размеру, часу
##   и масштабу камеры, сведение с природой, звуки интерфейса (#159).
## Запуск:   godot --path . -- --sound-lab
## Скриншот: godot --path . -- --sound-lab --screenshot=res://shots/sound_lab.png
##           [--biome=swamp] [--hour=22] [--weather=rain]
##           [--view=settlements] [--era=farmers] [--pop=150] [--zoom=6] [--jobs=herders]
## Клавиши: Tab — другая страница; 1–9 — биом, T — следующее время суток, W — погода.
## Звуки лежат в assets/audio/, генераторы — tools/audio/.

const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const SettlementAmbience = preload("res://scripts/view/audio/settlement_ambience.gd")
const UiSounds = preload("res://scripts/view/audio/ui_sounds.gd")
const AudioBuses = preload("res://scripts/view/audio/audio_buses.gd")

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
var _background: ColorRect
var _pages := {}  # страница -> PanelContainer
var _statuses := {}  # страница -> Label
var _hour_sliders: Array = []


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
			page = "settlements" if arg.get_slice("=", 1) == "settlements" else "nature"
		elif arg.begins_with("--era="):
			era = arg.get_slice("=", 1) if ERA_NAMES.has(arg.get_slice("=", 1)) else era
		elif arg.begins_with("--pop="):
			population = clampf(arg.get_slice("=", 1).to_float(), POP_MIN, POP_MAX)
		elif arg.begins_with("--zoom="):
			zoom = clampf(arg.get_slice("=", 1).to_float(), ZOOM_MIN, ZOOM_MAX)
		elif arg.begins_with("--jobs="):
			jobs = arg.get_slice("=", 1) if JOB_PRESETS.has(arg.get_slice("=", 1)) else jobs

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
	_show_page(page)

	if shot_path != "":
		_take_screenshot(shot_path)


func _process(_delta: float) -> void:
	var status: Label = _statuses[page]
	status.text = _nature_status() if page == "nature" else _settlement_status()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.keycode == KEY_TAB:
		_on_page("settlements" if page == "nature" else "nature")
		return
	var idx: int = event.keycode - KEY_1
	if idx >= 0 and idx < NatureAmbience.BIOMES.size():
		_on_biome(NatureAmbience.BIOMES[idx])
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
	var hint := "1–9 — биом, T — время суток, W — погода, Tab — поселения. Переходы плавные (%d с)."
	box.add_child(_label(hint % NatureAmbience.FADE_SECONDS, 14))

	box.add_child(_label("Биом", 16))
	var biome_row := HBoxContainer.new()
	box.add_child(biome_row)
	for i in NatureAmbience.BIOMES.size():
		var b: String = NatureAmbience.BIOMES[i]
		biome_row.add_child(_button("%d. %s" % [i + 1, BIOME_NAMES[b]], _on_biome.bind(b)))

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


# ---------- Общие части ----------


func _page(page_name: String) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(1240, 0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10 if page_name == "nature" else 8)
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
	settlement.set_place(era, population, JOB_PRESETS[jobs])
	var g := 0.0
	if page == "settlements":
		g = SettlementAmbience.audible_gain(zoom, 0.0, population)
	settlement.set_gain(g)
	ambience.set_gain(SettlementAmbience.nature_duck(g))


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

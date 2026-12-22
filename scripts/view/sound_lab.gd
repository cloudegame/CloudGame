extends Control
## Звуковая лаборатория (этап K): фоны биомов, время суток, погода и шины звука.
## Запуск:   godot --path . -- --sound-lab
## Скриншот: godot --path . -- --sound-lab --screenshot=res://shots/sound_lab.png
##           [--biome=swamp] [--hour=22] [--weather=rain]
## Клавиши: 1–8 — биом, T — следующее время суток, W — погода.
## Звуки лежат в assets/audio/nature/, генераторы — tools/audio/.

const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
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
}
const PHASE_TINT := {
	"morning": Color(1.0, 0.9, 0.8),
	"day": Color(1.0, 1.0, 1.0),
	"evening": Color(0.85, 0.65, 0.55),
	"night": Color(0.3, 0.33, 0.5),
}
const LEVEL_BAR_WIDTH := 24  # символов в полоске уровня

var ambience: NatureAmbience
var hour := 13.0
var _status: Label
var _background: ColorRect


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

	ambience = NatureAmbience.new()
	add_child(ambience)
	ambience.set_biome(start_biome)
	ambience.set_hour(hour)
	ambience.set_weather(start_weather)
	_build_ui()
	_update_background()

	if shot_path != "":
		_take_screenshot(shot_path)


func _process(_delta: float) -> void:
	_status.text = _status_text()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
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


# ---------- Интерфейс ----------


func _build_ui() -> void:
	_background = ColorRect.new()
	_background.set_anchors_preset(Control.PRESET_FULL_RECT)
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_background)

	var panel := PanelContainer.new()
	panel.position = Vector2(20, 20)
	panel.custom_minimum_size = Vector2(1240, 0)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	box.add_child(_label("Звуковая лаборатория — природа", 24))
	var hint := "1–9 — биом, T — время суток, W — погода. Переходы плавные (%d с)." % NatureAmbience.FADE_SECONDS
	box.add_child(_label(hint, 14))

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
	var hour_slider := HSlider.new()
	hour_slider.min_value = 0.0
	hour_slider.max_value = 24.0
	hour_slider.step = 0.25
	hour_slider.value = hour
	hour_slider.custom_minimum_size = Vector2(300, 0)
	hour_slider.value_changed.connect(_on_hour)
	phase_row.add_child(_label("   час:", 14))
	phase_row.add_child(hour_slider)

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
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = AudioBuses.get_volume(bus)
		slider.custom_minimum_size = Vector2(300, 0)
		slider.value_changed.connect(_on_bus.bind(bus))
		bus_grid.add_child(slider)

	_status = _label("", 15)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["DejaVu Sans Mono", "Consolas", "monospace"])
	_status.add_theme_font_override("font", mono)
	box.add_child(_status)


func _label(text: String, size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _status_text() -> String:
	var clock := "%02d:%02d" % [int(hour), int(fmod(hour, 1.0) * 60.0)]
	var now := [BIOME_NAMES[ambience.biome], PHASE_NAMES[ambience.phase], clock, WEATHER_NAMES[ambience.weather]]
	var lines := ["Сейчас: %s · %s (%s) · %s" % now, ""]
	for sound in NatureAmbience.BIOMES + NatureAmbience.PHASES + NatureAmbience.WEATHERS.slice(1):
		var level := ambience.level_of(sound)
		if level <= 0.0:
			continue
		var filled := int(round(level * LEVEL_BAR_WIDTH))
		var bar := "#".repeat(filled) + ".".repeat(LEVEL_BAR_WIDTH - filled)
		lines.append("%-12s %s %3d%%" % [sound, bar, level * 100])
	return "\n".join(lines)


func _update_background() -> void:
	var base: Color = BIOME_COLORS[ambience.biome]
	_background.color = base * PHASE_TINT[ambience.phase]
	if ambience.weather == "rain":
		_background.color = _background.color.darkened(0.25)


# ---------- Обработчики ----------


func _on_biome(value: String) -> void:
	ambience.set_biome(value)
	_update_background()


func _on_phase(value: String) -> void:
	hour = PHASE_HOURS[value]
	ambience.set_phase(value)
	_update_background()


func _on_hour(value: float) -> void:
	hour = value
	ambience.set_hour(value)
	_update_background()


func _on_weather(value: String) -> void:
	ambience.set_weather(value)
	_update_background()


func _on_bus(value: float, bus: String) -> void:
	AudioBuses.set_volume(bus, value)


func _take_screenshot(path: String) -> void:
	# Ждём, чтобы переход успел пройти и полоски уровней заполнились.
	await get_tree().create_timer(NatureAmbience.FADE_SECONDS + 0.5).timeout
	await RenderingServer.frame_post_draw
	var abs_path := ProjectSettings.globalize_path(path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(abs_path)
	print("Скриншот: %s (%s)" % [abs_path, error_string(err)])
	get_tree().quit()

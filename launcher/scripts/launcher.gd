extends Control
## Окно лаунчера Thousand Ages (#194): проверяет релизы на GitHub, скачивает новую игру выбранного канала
## («Стабильная» — последний релиз v*, «Тестовая» — nightly), показывает «что нового», запускает игру.
## Логика выбора версии — release_logic.gd, файлы — install_store.gd; здесь окно и сеть.
## Кадр без сети (для CI):  godot --path launcher -- --screenshot=/abs/path.png [--channel=test] [--offline]

const RL = preload("res://scripts/release_logic.gd")
const Store = preload("res://scripts/install_store.gd")
const FONT := preload("res://assets/fonts/Lora-Variable.ttf")
const GAME_TITLE := "Thousand Ages"  # название игры (#232; было Observer Game)
const FIXTURE := "res://tests/releases.json"  # пример ответа GitHub для кадра и тестов

const API_TIMEOUT := 20.0  # секунд на ответ GitHub API
const CHANNEL_NAMES := ["Стабильная", "Тестовая (nightly)"]
const COLOR_BG := Color("0b1d33")
const COLOR_WOOD := Color("4a2f1c")
const COLOR_WOOD_LIGHT := Color("6b4528")
const COLOR_WOOD_EDGE := Color("2a1a0e")
const COLOR_PAPER := Color("eadab2")
const COLOR_INK := Color("3b2a1a")
const COLOR_INK_SOFT := Color("6b5236")
const COLOR_LIGHT := Color("f4e8c8")
const COLOR_ACCENT := Color("ffd98a")
const COLOR_WARN := Color("ffb08a")
const COLOR_BAR := Color("a8792a")

var store: Store
var releases: Array = []
var release := {}  # выбранный релиз канала
var online := false
var downloading := false
var shot_path := ""

var title_label: Label
var status_label: Label
var installed_label: Label
var channel_option: OptionButton
var notes_label: Label
var progress: ProgressBar
var play_button: Button
var folder_button: Button
var launcher_link: LinkButton
var http_api: HTTPRequest
var http_commits: HTTPRequest
var http_lver: HTTPRequest
var http_game: HTTPRequest


func _ready() -> void:
	var channel_arg := ""
	var offline := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshot="):
			shot_path = arg.get_slice("=", 1)
		elif arg.begins_with("--channel="):
			channel_arg = arg.get_slice("=", 1)
		elif arg == "--offline":
			offline = true
	var base := "" if OS.has_feature("editor") else OS.get_executable_path().get_base_dir()
	if shot_path != "":
		base = ProjectSettings.globalize_path("user://shot")
		DirAccess.make_dir_recursive_absolute(base)
	store = Store.new(Store.choose_dir(base))
	if channel_arg in RL.CHANNELS:
		store.channel = channel_arg
	_build_ui()
	_make_requests()
	if shot_path != "":
		_screenshot(offline, channel_arg)
		return
	_check_releases()


func _process(_delta: float) -> void:
	if downloading:
		var total := http_game.get_body_size()
		var got := http_game.get_downloaded_bytes()
		if total > 0:
			progress.value = 100.0 * got / total
			status_label.text = "Скачиваем игру: %.1f из %.1f МБ" % [got / 1048576.0, total / 1048576.0]


# --- Сеть ---


func _make_requests() -> void:
	http_api = _request_node(API_TIMEOUT)
	http_api.request_completed.connect(_on_releases)
	http_commits = _request_node(API_TIMEOUT)
	http_commits.request_completed.connect(_on_commits)
	http_lver = _request_node(API_TIMEOUT)
	http_lver.request_completed.connect(_on_launcher_version)
	http_game = _request_node(0.0)
	http_game.use_threads = true  # большой файл качается в фоне, окно не замирает
	http_game.request_completed.connect(_on_game_downloaded)


func _request_node(timeout: float) -> HTTPRequest:
	var r := HTTPRequest.new()
	r.timeout = timeout
	add_child(r)
	return r


func _headers() -> PackedStringArray:
	return PackedStringArray(["User-Agent: ThousandAgesLauncher/%d" % RL.LAUNCHER_VERSION, "Accept: application/json"])


## Один запрос к GitHub API при запуске (без токена — 60 запросов в час).
func _check_releases() -> void:
	status_label.text = "Проверяем обновления…"
	if http_api.request(RL.RELEASES_URL, _headers()) != OK:
		_go_offline()


func _on_releases(result: int, code: int, _headers_in: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_go_offline()
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if not data is Array:
		_go_offline()
		return
	online = true
	releases = data
	_apply_channel()


func _go_offline() -> void:
	online = false
	title_label.text = GAME_TITLE + " — нет связи"
	if store.game_exists():
		status_label.text = "Нет связи с GitHub. Можно играть в установленную версию."
	else:
		status_label.text = "Нет связи с GitHub, а игра ещё не скачана. Проверьте интернет и запустите лаунчер снова."
	status_label.add_theme_color_override("font_color", COLOR_WARN)
	notes_label.text = "Что нового — появится, когда будет связь."
	_refresh_buttons()


## Выбран канал: найти его релиз, показать «что нового», при необходимости скачать игру.
func _apply_channel() -> void:
	release = RL.pick_release(releases, store.channel)
	launcher_link.visible = false
	if release.is_empty():
		status_label.text = "Для канала «%s» сборки на GitHub нет." % CHANNEL_NAMES[RL.CHANNELS.find(store.channel)]
		notes_label.text = ""
		_refresh_buttons()
		return
	notes_label.text = RL.release_notes(release)
	if store.channel == RL.CHANNEL_TEST:
		var url := RL.commits_url(release)
		if not url.is_empty():
			http_commits.cancel_request()
			http_commits.request(url, _headers())
	var lver := RL.asset(release, RL.LAUNCHER_VERSION_ASSET)
	if not lver.is_empty():
		http_lver.cancel_request()
		http_lver.request(lver["url"], PackedStringArray(["User-Agent: ThousandAgesLauncher"]))
	if RL.needs_update(release, store.installed_id, store.game_exists()):
		_start_download()
	else:
		status_label.text = "Установлена последняя версия: %s" % RL.version_title(release)
	_refresh_buttons()


func _on_commits(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var data = JSON.parse_string(body.get_string_from_utf8())
	if data is Array:
		var text := RL.commits_notes(data)
		if not text.is_empty():
			notes_label.text = "Последние изменения:\n" + text


func _on_launcher_version(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	if RL.launcher_outdated(RL.parse_launcher_version(body.get_string_from_utf8())):
		var a := RL.launcher_asset(release)
		launcher_link.uri = a.get("url", String(release.get("html_url", "")))
		launcher_link.visible = true


func _start_download() -> void:
	var a := RL.game_asset(release)
	store.discard_part()
	http_game.download_file = store.part_path()
	progress.value = 0.0
	progress.visible = true
	downloading = true
	status_label.text = "Скачиваем %s…" % RL.version_title(release)
	if http_game.request(a["url"], PackedStringArray(["User-Agent: ThousandAgesLauncher"])) != OK:
		_download_failed("запрос не отправлен")
	_refresh_buttons()


func _on_game_downloaded(result: int, code: int, _h: PackedStringArray, _body: PackedByteArray) -> void:
	downloading = false
	progress.visible = false
	var expected := int(RL.game_asset(release).get("size", 0))
	var size := 0
	var f := FileAccess.open(store.part_path(), FileAccess.READ)
	if f:
		size = f.get_length()
		f.close()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not RL.download_complete(size, expected):
		_download_failed("ошибка %d / код %d, скачано %d из %d байт" % [result, code, size, expected])
		return
	var err := store.install_downloaded(release)
	if err != OK:
		store.discard_part()
		_download_failed("не удалось заменить файл игры (игра запущена?) — %s" % error_string(err))
		return
	status_label.text = "Готово: установлена %s" % store.installed_title
	_refresh_buttons()


func _download_failed(why: String) -> void:
	downloading = false
	progress.visible = false
	store.discard_part()
	var keep := " Можно играть в установленную версию." if store.game_exists() else ""
	status_label.text = "Не удалось скачать игру (%s).%s" % [why, keep]
	status_label.add_theme_color_override("font_color", COLOR_WARN)
	_refresh_buttons()


# --- Кнопки ---


func _refresh_buttons() -> void:
	play_button.disabled = downloading or not store.game_exists()
	channel_option.disabled = downloading
	var inst := store.installed_title if not store.installed_title.is_empty() else "—"
	if not store.game_exists():
		inst = "игра не скачана"
	installed_label.text = "Установлено: %s" % inst


func _on_channel_selected(index: int) -> void:
	store.channel = RL.CHANNELS[index]
	store.save_config()
	status_label.remove_theme_color_override("font_color")
	if online:
		_apply_channel()


func _on_play() -> void:
	if not store.game_exists():
		return
	var pid := OS.create_process(store.game_path(), [])
	if pid <= 0:
		status_label.text = "Не удалось запустить игру."
		return
	get_tree().quit()


func _on_open_folder() -> void:
	OS.shell_open(store.dir)


# --- Окно ---


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 16
	t.set_color("font_color", "Label", COLOR_LIGHT)
	t.set_stylebox("normal", "Button", _box(COLOR_WOOD_LIGHT, COLOR_WOOD_EDGE, 2, 6))
	t.set_stylebox("hover", "Button", _box(COLOR_WOOD_LIGHT.lightened(0.12), COLOR_WOOD_EDGE, 2, 6))
	t.set_stylebox("pressed", "Button", _box(COLOR_WOOD_EDGE, COLOR_WOOD_EDGE, 2, 6))
	t.set_stylebox("disabled", "Button", _box(Color(COLOR_WOOD_LIGHT, 0.45), COLOR_WOOD_EDGE, 2, 6))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), COLOR_BAR, 2, 6))
	t.set_color("font_color", "Button", COLOR_LIGHT)
	t.set_color("font_hover_color", "Button", COLOR_ACCENT)
	t.set_color("font_disabled_color", "Button", Color(COLOR_LIGHT, 0.45))
	t.set_stylebox("background", "ProgressBar", _box(COLOR_WOOD_EDGE, COLOR_WOOD_EDGE, 1, 4))
	t.set_stylebox("fill", "ProgressBar", _box(COLOR_BAR, COLOR_BAR, 0, 4))
	t.set_color("font_color", "ProgressBar", COLOR_LIGHT)
	t.set_stylebox("panel", "PopupMenu", _box(COLOR_PAPER, COLOR_INK_SOFT, 1, 6))
	t.set_color("font_color", "PopupMenu", COLOR_INK)
	t.set_color("font_hover_color", "PopupMenu", COLOR_INK)
	t.set_stylebox("hover", "PopupMenu", _box(Color(COLOR_BAR, 0.35), Color(0, 0, 0, 0), 0, 4))
	theme = t

	var bg := ColorRect.new()
	bg.color = COLOR_BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	title_label = Label.new()
	title_label.text = GAME_TITLE
	title_label.add_theme_font_size_override("font_size", 34)
	col.add_child(title_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var ch_label := Label.new()
	ch_label.text = "Канал:"
	row.add_child(ch_label)
	channel_option = OptionButton.new()
	for n in CHANNEL_NAMES:
		channel_option.add_item(n)
	channel_option.selected = RL.CHANNELS.find(store.channel)
	channel_option.tooltip_text = "Стабильная — выпущенные версии. Тестовая — свежая сборка для плейтестов."
	channel_option.item_selected.connect(_on_channel_selected)
	row.add_child(channel_option)
	installed_label = Label.new()
	installed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	installed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	installed_label.add_theme_color_override("font_color", Color(COLOR_LIGHT, 0.75))
	row.add_child(installed_label)

	var notes_panel := PanelContainer.new()
	notes_panel.add_theme_stylebox_override("panel", _box(COLOR_PAPER, COLOR_WOOD_EDGE, 2, 14))
	notes_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(notes_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	notes_panel.add_child(scroll)
	var notes_box := VBoxContainer.new()
	notes_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(notes_box)
	var notes_title := Label.new()
	notes_title.text = "Что нового"
	notes_title.add_theme_color_override("font_color", Color("7a4a1c"))
	notes_title.add_theme_font_size_override("font_size", 18)
	notes_box.add_child(notes_title)
	notes_label = Label.new()
	notes_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes_label.add_theme_color_override("font_color", COLOR_INK)
	notes_label.add_theme_font_size_override("font_size", 15)
	notes_box.add_child(notes_label)

	progress = ProgressBar.new()
	progress.custom_minimum_size = Vector2(0, 22)
	progress.visible = false
	col.add_child(progress)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status_label)
	launcher_link = LinkButton.new()
	launcher_link.text = "Есть новый лаунчер — скачать " + RL.LAUNCHER_ASSET
	launcher_link.add_theme_color_override("font_color", COLOR_ACCENT)
	launcher_link.visible = false
	col.add_child(launcher_link)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	col.add_child(buttons)
	folder_button = Button.new()
	folder_button.text = "Открыть папку игры"
	folder_button.tooltip_text = "Здесь лежит игра; отсюда можно прислать файл с ошибкой"
	folder_button.pressed.connect(_on_open_folder)
	buttons.add_child(folder_button)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buttons.add_child(spacer)
	play_button = Button.new()
	play_button.text = "Играть"
	play_button.custom_minimum_size = Vector2(180, 48)
	play_button.add_theme_font_size_override("font_size", 22)
	play_button.pressed.connect(_on_play)
	buttons.add_child(play_button)
	_refresh_buttons()


func _box(bg: Color, border: Color, border_w: int, pad: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(5)
	sb.set_content_margin_all(pad)
	return sb


## Кадр для CI без сети: ответ GitHub из примера, установлена прошлая версия, идёт скачивание
## (или «нет связи» с --offline). Сохраняет PNG и закрывает лаунчер.
func _screenshot(offline: bool, channel_arg: String) -> void:
	set_process(false)
	if offline:
		_go_offline()
	else:
		var f := FileAccess.open(FIXTURE, FileAccess.READ)
		releases = JSON.parse_string(f.get_as_text())
		online = true
		store.installed_title = "v0.1" if channel_arg != RL.CHANNEL_TEST else "nightly · 8d9f8f0 · 23.12.2026"
		release = RL.pick_release(releases, store.channel)
		notes_label.text = RL.release_notes(release)
		if store.channel == RL.CHANNEL_TEST:
			notes_label.text = "Последние изменения:\n• Главное меню и создание мира (#187)\n• Лаунчер (#194)"
		progress.visible = true
		progress.value = 42.0
		status_label.text = "Скачиваем %s: 43.6 из 103.4 МБ" % RL.version_title(release)
		installed_label.text = "Установлено: %s" % store.installed_title
		play_button.disabled = true
		launcher_link.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(shot_path.get_base_dir())
	var err := get_viewport().get_texture().get_image().save_png(shot_path)
	print("Скриншот лаунчера: %s (%s)" % [shot_path, error_string(err)])
	get_tree().quit()

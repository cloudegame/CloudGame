extends Node3D
## 3D-карта мира (#217): рельеф из GameWorld.map кусками с уровнями детализации, море, реки, озёра, лес,
## фотоматериалы биомов; вдали — бумажная карта, при приближении рельеф поднимается из неё (как в пробе 3D).
##
## Слой отображения карты мира (world_view.gd): симуляция, время, панели, лента событий и сохранения остаются
## у world_view. Положение и масштаб — общие с 2D-камерой (CameraController): точка взгляда = центр 2D-камеры,
## расстояние камеры — по её масштабу, поэтому переключение 2D ↔ 3D не теряет место, а перелёт к событию
## ленты и «Показать на карте» работают и здесь. Поворот (yaw) — только у 3D.
##
## Куски (CHUNK_CELLS × CHUNK_CELLS клеток) строятся в потоках (chunk_job.gd) около камеры: ближние — подробно
## (шаг 1 единица, русла, деревья), дальние — грубее (LOD_DIST), ушедшие из кадра — выгружаются.
## Поселения (#218, settlements3d.gd): домики-макеты, поля, дымки; плашки с названиями (plates3d.gd);
## политический режим (клавиша M, как в 2D) — заливка государств и светящиеся границы в шейдере рельефа;
## клик левой кнопкой — луч от камеры до рельефа: плашка → поселение у точки → государство клетки
## (в политическом режиме) — сигнал picked, карточку открывает world_view.gd (те же, что в 2D).
## Поселение вблизи (#219, settlement_close.gd): колесо к себе на самом крупном масштабе над поселением —
## облака закрывают экран (veil.gdshader, как в пробе 3D), за ними — поселение вблизи, построенное из данных
## общины, в метрах (масштабы карты и поселения различаются в тысячи раз — поэтому облака, а не полёт);
## колесо от себя на самом дальнем виде поселения (или Esc) — обратно через облака к карте. Вблизи: колесо —
## ближе/дальше, правая кнопка или стрелки — сдвиг, средняя кнопка или Q/R — поворот. Свет — по часу (set_darkness).
## Звук: слои по высоте камеры над землёй (audio_height_m, HeightMix в world_view.gd).
## Только отображение: мир (scripts/sim) только читается.

signal picked(community, state)  # клик по карте: община, иначе государство (политический режим), иначе оба null

const Relief = preload("res://scripts/view/world3d/relief.gd")
const ChunkJob = preload("res://scripts/view/world3d/chunk_job.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")
const Photo = preload("res://scripts/view/world3d/photo.gd")
const Tex3D = preload("res://scripts/view/world3d/tex3d.gd")
const Lighting3D = preload("res://scripts/view/world3d/lighting3d.gd")
const PaperMap = preload("res://scripts/view/world3d/paper_map.gd")
const Settlements3D = preload("res://scripts/view/world3d/settlements3d.gd")
const Plates3D = preload("res://scripts/view/world3d/plates3d.gd")
const SettlementClose = preload("res://scripts/view/world3d/settlement_close.gd")
const StateLayer = preload("res://scripts/view/state_layer.gd")
const MapMarks = preload("res://scripts/view/ui/map_marks.gd")
const SHADER_TERRAIN := preload("res://assets/shaders/world3d/terrain.gdshader")
const SHADER_SEA := preload("res://assets/shaders/world3d/sea.gdshader")
const SHADER_RIVER := preload("res://assets/shaders/world3d/river.gdshader")
const SHADER_LAKE := preload("res://assets/shaders/world3d/lake.gdshader")
const SHADER_VEIL := preload("res://assets/shaders/world3d/veil.gdshader")

const FOV := 40.0
## Наклон камеры (градусы от горизонта): вблизи — под углом, как в пробе; вдали — почти сверху (карта).
const PITCH_NEAR := 43.0
const PITCH_FAR := 88.0
const PITCH_FROM := 300.0  # расстояние камеры (единицы), до которого наклон — PITCH_NEAR
const PITCH_TO := 2200.0  # и с которого — PITCH_FAR
## Бумажная карта: с PAPER_FROM проступает, с PAPER_FULL закрывает рельеф целиком;
## рельеф сплющивается от RELIEF_FROM до PAPER_FULL (поднимается из карты при приближении).
const PAPER_FROM := 1300.0
const PAPER_FULL := 2200.0
const RELIEF_FROM := 1100.0
const RELIEF_MIN := 0.02
## Детализация куска по расстоянию от камеры до его середины (единицы × дальность из настроек графики):
## ближе LOD_DIST[0] — шаг 1, ближе LOD_DIST[1] — шаг 2 и т. д. (Relief.LOD_STEPS).
const LOD_DIST := [240.0, 480.0, 960.0, 1900.0]
const TREE_HI_DIST := 130.0  # деревья ближе — подробные (много карточек) и с тенью, дальше — упрощённые без тени
const TREE_FAR := 360.0  # дальше деревьев нет: лес рисует шейдер рельефа кроной (плавно с CANOPY_FADE)
const CANOPY_FADE := 70.0
const COARSE_FIRST_LOD := 3  # пустой кусок сначала строится грубо (быстро), потом подробно
const UNLOAD_FRAMES := 90  # кусок вне кадра столько кадров — выгружается
const VIEW_MARGIN := 64.0  # кадр на земле шире на столько единиц (горы у края кадра видны и снаружи)
const APPLY_BUDGET_MS := 6.0  # сколько миллисекунд кадра можно тратить на сборку готовых кусков в узлы
const SEA_MARGIN := 8000.0
const SEABED_COLOR := Color(0.30, 0.33, 0.28)
const LOOK_FOLLOW := 6.0  # скорость, с которой точка взгляда догоняет высоту рельефа (1/с)
## Управление.
const ZOOM_STEP := 1.15  # во сколько раз меняется масштаб за щелчок колеса (как у 2D-камеры)
const PAN_SPEED := 600.0  # пикселей экрана в секунду при движении стрелками
const ROTATE_MOUSE := 0.006  # радиан поворота на пиксель движения мыши (средняя кнопка)
const ROTATE_KEYS := 1.4  # радиан в секунду (Q, R)
const CLICK_SLOP := 5.0  # левая кнопка: сдвиг мыши меньше этого (пиксели) — клик, больше — не клик
const PICK_PX := 14.0  # допуск клика по поселению, пиксели экрана
const PICK_MIN := 1.5  # и не меньше стольких единиц рельефа
const HIT_STEPS := 400  # шагов луча до рельефа (клик)
const PLATES_CAPITALS_ONLY := 0.5  # бумага непрозрачнее этого — плашки только у столиц (названия — на бумаге)
const PLATE_MARGIN := 40.0  # плашки, чья точка за краем экрана дальше этого (пиксели), не считаются
## Поселение вблизи (#219): к нему спускаются колесом на самом крупном масштабе, если середина экрана или курсор —
## не дальше ENTER_TOL единиц от места поселения (сверх его радиуса). Облака закрывают за VEIL_TIME секунд,
## расходятся за столько же; пока закрываются над картой, камера опускается до DIVE_K расстояния.
const ENTER_TOL := 6.0
const VEIL_TIME := 0.75
const DIVE_K := 0.45
## Камера вблизи (метры): расстояние до точки взгляда — от и до, начальное; наклон (градусы) — у ближнего и
## дальнего; точка взгляда — не дальше CLOSE_PAN от костра.
const CLOSE_DIST := Vector2(9.0, 85.0)
const CLOSE_START := 30.0
const CLOSE_PITCH := Vector2(16.0, 42.0)
const CLOSE_PAN := 80.0
const CLOSE_PAN_SPEED := 0.9  # доля расстояния камеры в секунду (стрелки)
const CLOSE_FOV := 50.0
## Звук над картой: метров на единицу высоты камеры (клетка карты — десятки километров; HeightMix — до 3 км).
const AUDIO_M_PER_UNIT := 30.0

var world
var relief := Relief.new()
var cam2d  # CameraController карты мира: точка взгляда и масштаб
var cell_px := 8.0  # пикселей 2D-карты на клетку
var camera := Camera3D.new()
var lighting := Lighting3D.new()
var relief_root := Node3D.new()  # всё на рельефе: при переходе к бумаге сплющивается по высоте
var paper: PaperMap
var settlements: Settlements3D
var plates: Plates3D
var plates_layer: CanvasLayer
var political := false  # политический режим (заливка государств, светящиеся границы)
var selected = null  # выбранная община (плашка выделена)
var avoid_rects: Array = []  # места панелей интерфейса и карточки на экране: плашки их обходят
var state_layer  # StateLayer (заливка государств) или null
var noise_tex: Texture2D
var sea: MeshInstance3D
var seabed: MeshInstance3D
var terrain_mat: ShaderMaterial
var river_mat: ShaderMaterial
var lake_mat: ShaderMaterial
var chunks := {}  # Vector2i → {"lod", "node", "seen" (кадр, когда был нужен), "trees", "settle" (версия расчистки)}
var jobs := {}  # Vector2i → {"task": id, "job": Dictionary}
var settle_version := 0  # растёт при каждой смене расчистки (поля, дворы) — от неё зависят деревья кусков
var yaw := 0.0
var controls := true  # false — клавиши камеры не работают (фон главного меню, #226: стрелки — выбор пунктов)
var pitch_override := 0.0  # наклон камеры в градусах (кадр с горизонтом, --pitch=); 0 — по расстоянию
var distance := 1000.0
var relief_k := 1.0
var paper_alpha := 0.0
var look := Vector3.ZERO
var view_mul := 1.0  # дальность из настроек графики
var paper_full := PAPER_FULL  # с этого расстояния — только бумага (у малого мира — раньше: вся карта на экране)
var max_jobs := 2
var stats := {"built": 0, "build_ms": 0.0, "build_max_ms": 0.0, "trees": 0}
var coarse_first := true  # пустой кусок сначала строится грубо (в игре: быстрее закрыть дыру)
var apply_budget_ms := APPLY_BUDGET_MS
var close: SettlementClose  # поселение вблизи (#219) или null — показана карта
var close_dist := CLOSE_START
var close_look := Vector3.ZERO
var darkness := 0.0  # темнота по часу (0 — день, 1 — ночь): свет поселения вблизи
var veil: ColorRect  # облака перехода
var veil_mat: ShaderMaterial
var veil_amount := 0.0
var _frame := 0
var _settle_dirty := {}  # кусок → settle_version, при которой в нём сменилась расчистка
var _fit_map_px := Vector2.ZERO  # размер 2D-карты для paper_full (set_fit)
var _fit_margin := 1.0
var _drag := 0  # кнопка мыши, которой тянем (0 — не тянем)
var _wanted := {}  # Vector2i → нужная детализация (последний кадр)
var _wanted_view := []  # камера, для которой посчитан _wanted (камера стоит — кадр не пересчитываем)
var _press := Vector2(-1, -1)  # где нажата левая кнопка (клик — если отпущена рядом)
var _plates_key := []  # для чего разложены плашки
var _veil_dir := 0  # 1 — облака закрываются, -1 — расходятся, 0 — их нет
var _enter_target = null  # к какой общине спускаемся (null — поднимаемся к карте)
var _dive := 1.0  # множитель расстояния камеры карты (спуск в облака)


## world — GameWorld, data — MapData карты мира, state_layer — слой государств (для бумажной карты),
## camera2d — CameraController карты мира, world_cell_px — пикселей 2D-карты на клетку, view_distance — из настроек.
func setup(w, data, p_state_layer, camera2d, world_cell_px: float, view_distance := 1.0) -> void:
	var t0 := Time.get_ticks_msec()
	world = w
	cam2d = camera2d
	cell_px = world_cell_px
	view_mul = view_distance
	max_jobs = clampi(OS.get_processor_count() - 1, 1, 6)
	relief.setup(w.map, w.params.sea_level, w.params.seed_value, data.rivers, data.river_widths)
	relief_root.name = "Relief"
	add_child(relief_root)
	state_layer = p_state_layer
	_build_materials(data.map_shader_params()["lake_map"])
	settlements = Settlements3D.new()
	settlements.setup(w, relief, noise_tex, view_distance)
	relief_root.add_child(settlements)
	settlements.refresh(true)
	terrain_mat.set_shader_parameter("settle_tex", settlements.settle_tex)
	plates_layer = CanvasLayer.new()
	plates_layer.layer = 0  # под панелями интерфейса (слой 1) и карточкой (слой 2)
	plates = Plates3D.new()
	plates_layer.add_child(plates)
	add_child(plates_layer)
	var veil_layer := CanvasLayer.new()
	veil_layer.name = "Veil"
	veil_layer.layer = 3  # облака перехода закрывают и панели
	veil = ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil_mat = ShaderMaterial.new()
	veil_mat.shader = SHADER_VEIL
	veil_mat.set_shader_parameter("noise_tex", noise_tex)
	veil.material = veil_mat
	veil.visible = false
	veil_layer.add_child(veil)
	add_child(veil_layer)
	_build_sea()
	paper = PaperMap.new()
	paper.setup(w, data, relief, p_state_layer)
	add_child(paper)
	lighting.river_mat = river_mat
	lighting.setup(self)
	camera.fov = FOV
	add_child(camera)
	stats["setup_ms"] = Time.get_ticks_msec() - t0
	stats["relief_ms"] = relief.setup_ms
	stats["photo_ms"] = Photo.load_ms


func _ready() -> void:
	camera.make_current()
	_refit()  # вне дерева окно было 1280×720 — теперь настоящее
	get_viewport().size_changed.connect(_refit)
	_apply_camera(0.0)


func _exit_tree() -> void:
	finish_jobs()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		finish_jobs()


## Дождаться заданий в потоках (перед уходом со сцены и удалением): иначе пул потоков держит недоделанные задания.
func finish_jobs() -> void:
	for key in jobs:
		if not jobs[key].get("done", false):
			WorkerThreadPool.wait_for_task_completion(jobs[key].task)
	jobs.clear()


func _build_materials(lake_map: Texture2D) -> void:
	var noise := Tex3D.noise(relief.seed_value, 512, 0.012, 5)
	noise_tex = noise
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = SHADER_TERRAIN
	terrain_mat.set_shader_parameter("cell_tex", ImageTexture.create_from_image(relief.cell_image()))
	terrain_mat.set_shader_parameter("map_cells", Vector2(relief.width, relief.height))
	terrain_mat.set_shader_parameter("cell_units", Relief.CELL)
	var fimg: Image = relief.forest_noise_image.duplicate()
	fimg.generate_mipmaps()
	terrain_mat.set_shader_parameter("forest_noise", ImageTexture.create_from_image(fimg))
	terrain_mat.set_shader_parameter("forest_noise_units", Relief.FOREST_NOISE_UNITS)
	terrain_mat.set_shader_parameter("forest_edge", Relief.FOREST_EDGE)
	terrain_mat.set_shader_parameter("forest_shift", Relief.FOREST_SHIFT)
	terrain_mat.set_shader_parameter("noise_tex", noise)
	terrain_mat.set_shader_parameter("treeline", Vector2(Relief.TREELINE_WARM, Relief.TREELINE_COLD))
	terrain_mat.set_shader_parameter("treeline_spread", Relief.TREELINE_SPREAD)
	terrain_mat.set_shader_parameter("snow_line", Vector2(Relief.SNOW_WARM, Relief.SNOW_COLD))
	terrain_mat.set_shader_parameter("canopy_range", Vector2(TREE_FAR - CANOPY_FADE, TREE_FAR) * view_mul)
	Photo.apply(terrain_mat)
	if state_layer != null:
		var lm: ShaderMaterial = state_layer.rect.material
		terrain_mat.set_shader_parameter("region_map", lm.get_shader_parameter("region_map"))
		terrain_mat.set_shader_parameter("palette", lm.get_shader_parameter("palette"))
	var wave := Tex3D.noise_normal(relief.seed_value + 101, 256, 0.03, 3, 3.0)
	river_mat = ShaderMaterial.new()
	river_mat.shader = SHADER_RIVER
	river_mat.set_shader_parameter("wave_normal", wave)
	river_mat.set_shader_parameter("foam_noise", noise)
	lake_mat = ShaderMaterial.new()
	lake_mat.shader = SHADER_LAKE
	lake_mat.set_shader_parameter("lake_map", lake_map)
	lake_mat.set_shader_parameter("map_cells", Vector2(relief.width, relief.height))
	lake_mat.set_shader_parameter("cell_units", Relief.CELL)
	lake_mat.set_shader_parameter("wave_normal", wave)
	lake_mat.set_shader_parameter("foam_noise", noise)
	lake_mat.set_shader_parameter("shallow_color", Color(0.20, 0.45, 0.42))
	lake_mat.set_shader_parameter("deep_color", Color(0.06, 0.22, 0.27))
	lake_mat.set_shader_parameter("depth_scale", 0.6)
	lake_mat.set_shader_parameter("foam_width", 0.25)


func _build_sea() -> void:
	var size := relief.size_units + Vector2(SEA_MARGIN, SEA_MARGIN) * 2.0
	var center := Vector3(relief.size_units.x * 0.5, 0.0, relief.size_units.y * 0.5)
	sea = MeshInstance3D.new()
	sea.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = size
	sea.mesh = pm
	sea.position = center
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_SEA
	mat.set_shader_parameter("wave_normal", lake_mat.get_shader_parameter("wave_normal"))
	mat.set_shader_parameter("foam_noise", lake_mat.get_shader_parameter("foam_noise"))
	sea.material_override = mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	# дно за краем мира и под непостроенными кусками — на глубине моря, цвет моря не меняется
	seabed = MeshInstance3D.new()
	seabed.name = "Seabed"
	var bm := PlaneMesh.new()
	bm.size = size
	seabed.mesh = bm
	seabed.position = center
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = SEABED_COLOR
	seabed.material_override = bmat
	add_child(seabed)


## Расстояние камеры (единицы) для масштаба 2D-камеры z: клетка на экране того же размера, что на 2D-карте.
func distance_for_zoom(z: float) -> float:
	var screen_h := screen_size().y
	return screen_h * 0.5 / tan(deg_to_rad(FOV * 0.5)) / maxf(z, 0.0001) * (Relief.CELL / cell_px)


## Масштаб 2D-камеры для расстояния d (обратное distance_for_zoom).
func zoom_for_distance(d: float) -> float:
	return distance_for_zoom(1.0) / maxf(d, 0.001)


## Карта целиком (масштаб 2D «карта целиком»): map_px — размер 2D-карты в пикселях, margin — доля экрана под неё.
## Малый мир целиком — тоже бумага. Пересчитывается по реальному окну: при входе в дерево и смене размера окна.
func set_fit(map_px: Vector2, margin: float) -> void:
	_fit_map_px = map_px
	_fit_margin = margin
	_refit()


func _refit() -> void:
	if _fit_map_px.x <= 0.0 or _fit_map_px.y <= 0.0:
		return
	var screen := screen_size()
	var z := minf(screen.x / _fit_map_px.x, screen.y / _fit_map_px.y) * _fit_margin
	paper_full = minf(PAPER_FULL, distance_for_zoom(z) * 0.98)


## Наклон камеры (градусы от горизонта) на расстоянии d; full — расстояние «только бумага».
static func pitch_for(d: float, full := PAPER_FULL) -> float:
	var top := PITCH_TO * full / PAPER_FULL
	var k := clampf((log(d) - log(PITCH_FROM)) / (log(top) - log(PITCH_FROM)), 0.0, 1.0)
	return lerpf(PITCH_NEAR, PITCH_FAR, smoothstep(0.0, 1.0, k))


## Непрозрачность бумажной карты на расстоянии d (0 — только рельеф, 1 — только бумага).
static func paper_alpha_for(d: float, full := PAPER_FULL) -> float:
	return smoothstep(PAPER_FROM * full / PAPER_FULL, full, d)


## Высота рельефа на расстоянии d (1 — настоящая, к RELIEF_MIN — сплющен в бумагу).
static func relief_for(d: float, full := PAPER_FULL) -> float:
	return maxf(1.0 - smoothstep(RELIEF_FROM * full / PAPER_FULL, full, d), RELIEF_MIN)


## Детализация куска на расстоянии dist от камеры (номер в Relief.LOD_STEPS).
static func lod_for(dist: float, mul := 1.0) -> int:
	for i in LOD_DIST.size():
		if dist < LOD_DIST[i] * mul:
			return i
	return LOD_DIST.size()


## Кадр: управление с клавиатуры, перелёт, камера, куски.
func update(delta: float) -> void:
	_frame += 1
	if _veil_dir != 0:
		_step_veil(delta)
	if close != null:
		_keys_close(delta)
		_apply_close_camera()
		close.set_darkness(darkness)
		close.update(delta)
		return
	if controls:
		_keys(delta)
	if cam2d.fly_target != null:
		cam2d.fly_step(delta)
	_apply_camera(delta)
	refresh_settlements()
	settlements.update_kits(camera.transform.origin)
	_update_chunks()
	update_plates()


func _keys(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if dir != Vector2.ZERO:
		cam2d.fly_target = null
		# в осях экрана: «вверх» — от камеры вперёд по земле
		var move: Vector2 = dir.normalized().rotated(-yaw) * PAN_SPEED * delta / cam2d.zoom.x
		cam2d.position += move
		cam2d.call("_clamp_position")
	if Input.is_key_pressed(KEY_Q):
		yaw += ROTATE_KEYS * delta
	if Input.is_key_pressed(KEY_R):
		yaw -= ROTATE_KEYS * delta


## Мышь: колесо — масштаб к точке под курсором, правая кнопка — двигать, средняя — поворот.
## true — событие обработано.
func handle_input(event: InputEvent) -> bool:
	if close != null or _veil_dir != 0:
		return _close_input(event)
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					var f := ZOOM_STEP if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / ZOOM_STEP
					zoom_at(event.position, f)
				return true
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_drag = event.button_index if event.pressed else 0
				cam2d.fly_target = null
				return true
			MOUSE_BUTTON_LEFT:
				# клик — нажать и отпустить на месте; сдвинули мышь — не клик (перетаскивание не выбирает)
				if event.pressed:
					_press = event.position
				elif _press.x >= 0.0:
					if _press.distance_to(event.position) <= CLICK_SLOP:
						var hit := pick_at(event.position)
						picked.emit(hit[0], hit[1])
					_press = Vector2(-1, -1)
				return true
	elif event is InputEventMouseMotion and _drag != 0:
		if _drag == MOUSE_BUTTON_MIDDLE:
			yaw -= event.relative.x * ROTATE_MOUSE
		else:
			var before = ground_hit(event.position - event.relative)
			var after = ground_hit(event.position)
			if before != null and after != null:
				_shift_look(before - after)
		return true
	return false


## Что под точкой экрана: [община или null, государство или null]. Плашка → поселение у точки рельефа (луч от
## камеры, допуск PICK_PX пикселей) → в политическом режиме государство клетки (как клик на 2D-карте).
func pick_at(screen_pos: Vector2) -> Array:
	var c = plates.hit(screen_pos) if plates != null and plates.visible else null
	if c != null:
		return [c, null]
	var p = terrain_hit(screen_pos)
	if p == null:
		return [null, null]
	var px := camera.transform.origin.distance_to(p) * 2.0 * tan(deg_to_rad(FOV * 0.5)) / screen_size().y
	c = settlements.community_near(Vector2(p.x, p.z), maxf(PICK_PX * px, PICK_MIN))
	if c != null:
		return [c, null]
	if political:
		var cell := relief.cell_at(p.x, p.z)
		if cell.x >= 0:
			return [null, world.states.state_at(cell.x, cell.y)]
	return [null, null]


## Точка рельефа под точкой экрана (луч от камеры до первой встречи с землёй или морем) или null.
## Под сплошной бумагой — точка на листе.
func terrain_hit(screen_pos: Vector2):
	var o := camera.transform.origin
	var n := ray_dir(screen_pos)
	if paper_alpha >= 0.999:
		if n.y > -0.001:
			return null
		return o + n * ((PaperMap.LIFT - o.y) / n.y)
	var t := camera.near
	var far := camera.far
	var prev := t
	var min_step := distance * 0.002
	for i in HIT_STEPS:
		var p := o + n * t
		var h := maxf(relief.base_height(p.x, p.z), 0.0) * relief_k
		if p.y <= h:
			# уточнить делением пополам между прошлым шагом и этим
			var a := prev
			var b := t
			for k in 12:
				var m := (a + b) * 0.5
				var q := o + n * m
				if q.y <= maxf(relief.base_height(q.x, q.z), 0.0) * relief_k:
					b = m
				else:
					a = m
			return o + n * b
		prev = t
		t += maxf((p.y - h) * 0.6, min_step)
		if t > far:
			break
	return null


## Политический режим: заливка государств и светящиеся границы на рельефе, значки вместо плашек.
func set_political(v: bool) -> void:
	political = v
	terrain_mat.set_shader_parameter("political", 1.0 if v else 0.0)
	_plates_key = []


## Поселения — по свежим данным мира (раз в месяц мира); куски, где сменилась расчистка, — перестроить (деревья).
func refresh_settlements(force := false) -> void:
	# Куски с новой расчисткой помечаются номером версии: кусок (уже готовый, ещё строящийся по старой
	# картинке поселений или ещё не загруженный), собранный с меньшей версией, будет перестроен (_update_chunks).
	var dirty := settlements.refresh(force)
	if not dirty.is_empty():
		settle_version += 1
		for key in dirty:
			_settle_dirty[key] = settle_version
	if force:
		_plates_key = []


## Плашки поселений: точка над поселением → экран; раскладка в обход панелей (avoid_rects).
func update_plates() -> void:
	if not is_inside_tree():
		return
	var key := [camera.transform, relief_k, paper_alpha, settlements._months, avoid_rects, political, selected]
	if key == _plates_key:
		return
	_plates_key = key
	var screen := Rect2(Vector2.ZERO, screen_size()).grow(PLATE_MARGIN)
	var only_capitals := paper_alpha > PLATES_CAPITALS_ONLY
	var entries: Array = []
	for id in settlements.records:
		var rec: Dictionary = settlements.records[id]
		var c = rec.community
		var cap = rec.capital
		var settled: bool = c.settlement != null
		if cap == null and (only_capitals or (not settled and not political)):
			continue
		var top: Vector3 = settlements.plate_point(rec, relief_k)
		var ground := Vector3(rec.center.x, maxf(rec.center.y, 0.0) * relief_k, rec.center.z)
		if camera.is_position_behind(top) or camera.is_position_behind(ground):
			continue
		var g := camera.unproject_position(ground)
		if not screen.has_point(g):
			continue
		var cap_kind := 0
		if cap != null:
			cap_kind = 2 if cap.kind == "early_state" else 1
		var title := ""
		if settled:
			title = c.settlement.name
		elif cap != null:
			title = c.name
		var n: int = c.headcount()
		(
			entries
			. append(
				{
					"community": c,
					"name": title,
					"color": StateLayer.color_of(rec.state) if rec.state != null else Settlements3D.NO_STATE_COLOR,
					"capital": cap_kind,
					"tier": MapMarks.settlement_tier(n),
					"rank": n + (1000000 if c == selected else 0) + (100000 if cap != null else 0),
					"ground": g,
					"top": camera.unproject_position(top),
				}
			)
		)
	plates.selected = selected
	plates.layout(entries, avoid_rects, political)


## Масштаб в factor раз к точке экрана screen_pos (точка земли под курсором остаётся под курсором).
func zoom_at(screen_pos: Vector2, factor: float) -> void:
	cam2d.fly_target = null
	if factor > 1.0 and cam2d.zoom.x >= cam2d.zoom_max * 0.999:
		var c = enter_candidate(screen_pos)
		if c != null:
			begin_enter(c)
			return
	var before = ground_hit(screen_pos)
	var z := clampf(cam2d.zoom.x * factor, cam2d.zoom_min, cam2d.zoom_max)
	cam2d.zoom = Vector2(z, z)
	_apply_camera(0.0)
	var after = ground_hit(screen_pos)
	if before != null and after != null:
		_shift_look(before - after)
	_apply_camera(0.0)


func _shift_look(d: Vector3) -> void:
	cam2d.position += Vector2(d.x, d.z) / Relief.CELL * cell_px
	cam2d.call("_clamp_position")


## Размер экрана (вне дерева сцены — 1280×720, для тестов).
func screen_size() -> Vector2:
	return get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)


## Направление луча камеры через точку экрана (как Camera3D.project_ray_normal, но без дерева сцены).
func ray_dir(screen_pos: Vector2) -> Vector3:
	var screen := screen_size()
	var t := tan(deg_to_rad(FOV * 0.5))
	var x := (screen_pos.x / screen.x * 2.0 - 1.0) * t * screen.x / screen.y
	var y := (1.0 - screen_pos.y / screen.y * 2.0) * t
	return (camera.transform.basis * Vector3(x, y, -1.0)).normalized()


## Точка земли (на высоте точки взгляда) под точкой экрана или null (луч не попадает в землю).
func ground_hit(screen_pos: Vector2):
	var o := camera.transform.origin
	var n := ray_dir(screen_pos)
	if n.y > -0.01:
		return null
	var t := (look.y - o.y) / n.y
	return o + n * t


## Клетка мира под точкой экрана (для панели сведений) или (-1, -1).
func cell_at_screen(screen_pos: Vector2) -> Vector2i:
	if close != null:
		return close.community.cell
	var p = ground_hit(screen_pos)
	if p == null:
		return Vector2i(-1, -1)
	return relief.cell_at(p.x, p.z)


## Камера по 2D-камере: точка взгляда, расстояние, наклон и поворот; бумага и высота рельефа.
func _apply_camera(delta: float) -> void:
	distance = distance_for_zoom(cam2d.zoom.x) * _dive
	relief_k = relief_for(distance, paper_full)
	paper_alpha = paper_alpha_for(distance, paper_full)
	var p: Vector2 = cam2d.position / cell_px * Relief.CELL
	var ground := maxf(relief.base_height(p.x, p.y), 0.0) * relief_k
	var gy := ground if delta <= 0.0 else lerpf(look.y, ground, 1.0 - exp(-LOOK_FOLLOW * delta))
	if delta > 0.0 and absf(look.x - p.x) + absf(look.z - p.y) > distance:
		gy = ground  # дальний перелёт — сразу на высоту рельефа
	look = Vector3(p.x, gy, p.y)
	var pitch := deg_to_rad(pitch_override if pitch_override > 0.0 else pitch_for(distance, paper_full))
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * distance
	camera.transform = Transform3D.IDENTITY.looking_at(look - (look + offset), Vector3.UP).translated(look + offset)
	camera.near = clampf(distance * 0.01, 0.2, 20.0)
	camera.far = distance * 6.0 + 1000.0
	relief_root.scale = Vector3(1.0, relief_k, 1.0)
	terrain_mat.set_shader_parameter("relief", relief_k)
	seabed.position.y = (-Relief.SEA_DEPTH - 0.6) * relief_k
	paper.set_alpha(paper_alpha)
	paper.refresh()
	# под сплошной бумагой рельеф, море и дно не рисуем (кадр карты дешевле)
	var under := paper_alpha < 0.999
	relief_root.visible = under
	sea.visible = under
	seabed.visible = under
	lighting.relief_k = relief_k
	lighting.set_ground(look.y / maxf(relief_k, 0.001))
	lighting.set_distance(distance, view_mul)


## Какие куски нужны (в кадре камеры) и какой детализации; задания потокам; готовые — в узлы; лишние — вон.
func _update_chunks() -> void:
	_collect_jobs()
	var view_key := [camera.transform, relief_k, paper_alpha >= 0.999]
	if view_key != _wanted_view:
		_wanted_view = view_key
		_wanted = {} if paper_alpha >= 0.999 else wanted_chunks()
	var requests: Array = []
	for key in _wanted:
		var want: int = _wanted[key]
		var c = chunks.get(key)
		if c != null:
			c.seen = _frame
			if c.lod == want and not is_stale(key):
				continue
		if jobs.has(key):
			continue
		var lod := want if c != null or want >= COARSE_FIRST_LOD or not coarse_first else COARSE_FIRST_LOD
		requests.append([_chunk_dist(key), key, lod])
	requests.sort_custom(func(a, b): return a[0] < b[0])
	for r in requests:
		if jobs.size() >= max_jobs:
			break
		_start_job(r[1], r[2])
	for key in chunks.keys():
		if not _wanted.has(key) and _frame - int(chunks[key].seen) > UNLOAD_FRAMES:
			stats.trees -= int(chunks[key].trees)
			_drop(chunks[key].node)
			chunks.erase(key)


## Куски в кадре камеры и их детализация: {Vector2i: lod}. Кадр на земле — четырёхугольник лучей углов экрана
## (с запасом на горы), кусок нужен, если пересекает его.
func wanted_chunks() -> Dictionary:
	var out := {}
	var screen := screen_size()
	var o := camera.transform.origin
	var far := camera.far
	var poly := PackedVector2Array()
	for s in [Vector2.ZERO, Vector2(screen.x, 0), screen, Vector2(0, screen.y)]:
		var n := ray_dir(s)
		var p: Vector3
		if n.y < -0.01:
			p = o + n * minf((look.y - o.y) / n.y, far)
		else:
			p = o + n * far
		poly.append(Vector2(p.x, p.z))
	var grown := Geometry2D.offset_polygon(poly, VIEW_MARGIN)
	if not grown.is_empty():
		poly = grown[0]
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in poly:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var k0 := Vector2i(maxi(0, floori(lo.x / Relief.CHUNK)), maxi(0, floori(lo.y / Relief.CHUNK)))
	var k1 := Vector2i(
		mini(relief.chunks.x - 1, floori(hi.x / Relief.CHUNK)), mini(relief.chunks.y - 1, floori(hi.y / Relief.CHUNK))
	)
	for cz in range(k0.y, k1.y + 1):
		for cx in range(k0.x, k1.x + 1):
			var x0 := cx * Relief.CHUNK
			var z0 := cz * Relief.CHUNK
			var rect := PackedVector2Array(
				[
					Vector2(x0, z0),
					Vector2(x0 + Relief.CHUNK, z0),
					Vector2(x0 + Relief.CHUNK, z0 + Relief.CHUNK),
					Vector2(x0, z0 + Relief.CHUNK)
				]
			)
			if Geometry2D.intersect_polygons(rect, poly).is_empty():
				continue
			var key := Vector2i(cx, cz)
			out[key] = lod_for(_chunk_dist(key), view_mul)
	return out


func _chunk_dist(key: Vector2i) -> float:
	var c := Vector3((key.x + 0.5) * Relief.CHUNK, look.y, (key.y + 0.5) * Relief.CHUNK)
	return camera.transform.origin.distance_to(c)


func _start_job(key: Vector2i, lod: int) -> void:
	var job := {
		"relief": relief, "key": key, "lod": lod, "settle": settlements.settle_bytes, "settle_version": settle_version
	}
	var task := WorkerThreadPool.add_task(ChunkJob.run.bind(job), false, "world3d chunk")
	jobs[key] = {"task": task, "job": job}


## Готовые задания → узлы кусков (не дольше APPLY_BUDGET_MS за кадр).
func _collect_jobs() -> void:
	var t0 := Time.get_ticks_usec()
	for key in jobs.keys():
		var j: Dictionary = jobs[key]
		if not j.get("done", false):
			if not WorkerThreadPool.is_task_completed(j.task):
				continue
			WorkerThreadPool.wait_for_task_completion(j.task)
		jobs.erase(key)
		_apply_job(j.job)
		if (Time.get_ticks_usec() - t0) / 1000.0 > apply_budget_ms:
			break


func _apply_job(job: Dictionary) -> void:
	var key: Vector2i = job.key
	stats.built += 1
	stats.build_ms += float(job.ms)
	stats.build_max_ms = maxf(stats.build_max_ms, float(job.ms))
	var node := Node3D.new()
	node.name = "Chunk_%d_%d_lod%d" % [key.x, key.y, job.lod]
	node.position = Vector3(key.x * Relief.CHUNK, 0.0, key.y * Relief.CHUNK)
	var terrain := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job.terrain)
	terrain.mesh = mesh
	terrain.material_override = terrain_mat
	var trees: Dictionary = job.trees
	terrain.set_instance_shader_parameter("canopy", 0.0 if not trees.is_empty() else 1.0)
	node.add_child(terrain)
	if not job.rivers.is_empty():
		node.add_child(_water_node(job.rivers, river_mat))
	if not job.lakes.is_empty():
		node.add_child(_water_node(job.lakes, lake_mat))
	var count := 0
	if not trees.is_empty():
		count = trees.count
		for sq in trees.squares:
			for kind in ["conifer", "broadleaf"]:
				var buf: PackedFloat32Array = sq[kind]
				if buf.is_empty():
					continue
				for hi in [true, false]:
					node.add_child(_tree_node(kind, hi, buf, sq.center))
	var old = chunks.get(key)
	if old != null:
		stats.trees -= int(old.trees)
		_drop(old.node)
	stats.trees += count
	relief_root.add_child(node)
	chunks[key] = {"lod": job.lod, "node": node, "seen": _frame, "trees": count, "settle": job.settle_version}


## Кусок собран по старой расчистке (после его сборки в нём сменились поля или дворы) — деревья перестроить.
func is_stale(key: Vector2i) -> bool:
	var c = chunks.get(key)
	return c != null and int(c.settle) < int(_settle_dirty.get(key, 0))


## Убрать узел куска: в дереве — в конце кадра, вне дерева (тесты) — сразу.
static func _drop(node: Node) -> void:
	if node.is_inside_tree():
		node.queue_free()
	else:
		node.free()


func _water_node(arrays: Array, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _tree_node(kind: String, hi: bool, buf: PackedFloat32Array, center: Vector3) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = Forest3D.mesh(kind, hi)
	mm.instance_count = buf.size() / Forest3D.FLOATS
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.position = center
	# переключение по расстоянию до середины квадрата леса (без полосы гистерезиса — см. пробу trees.gd)
	if hi:
		mmi.visibility_range_end = TREE_HI_DIST * view_mul
	else:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF  # издалека тень дерева меньше точки
		mmi.visibility_range_begin = TREE_HI_DIST * view_mul
		mmi.visibility_range_end = TREE_FAR * view_mul
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return mmi


## Построить все куски кадра сразу, без отрисовки промежуточных кадров (для снимка): задания потокам,
## ожидание, сборка — пока кадр не готов. Не дольше max_rounds кругов.
func build_now(max_rounds := 50) -> void:
	coarse_first = false
	var budget := apply_budget_ms
	var limit := max_jobs
	apply_budget_ms = INF
	max_jobs = 1 << 20  # все задания кадра — сразу (потоков столько, сколько ядер)
	settlements.update_kits(camera.transform.origin, INF)
	for r in max_rounds:
		_update_chunks()
		if not pending():
			break
		for key in jobs:
			if not jobs[key].get("done", false):
				WorkerThreadPool.wait_for_task_completion(jobs[key].task)
				jobs[key]["done"] = true
	apply_budget_ms = budget
	max_jobs = limit


## Ещё строятся куски кадра (для снимка: ждать, пока false).
func pending() -> bool:
	if not jobs.is_empty() or settlements.kits_pending(camera.transform.origin):
		return true
	for key in _wanted:
		var c = chunks.get(key)
		if c == null or c.lod != _wanted[key] or is_stale(key):
			return true
	return false


## Час цикла дня и ночи карты (day_cycle.gd): свет, небо и дымка сменяются плавно (#230).
func set_hour(h: float) -> void:
	lighting.set_hour(h)


## Сводка для замера: куски по детализации, деревья, время построения.
func summary() -> String:
	var by_lod := PackedInt32Array()
	by_lod.resize(Relief.LOD_STEPS.size())
	for key in chunks:
		by_lod[chunks[key].lod] += 1
	return (
		(
			(
				"кусков %d (по детализации %s), деревьев %d, построено %d за %.0f мс (самый долгий %.0f мс), "
				+ "подготовка %d мс, плиток эрозии %d за %.0f мс; поселений %d (треугольников построек %d, дымков %d), плашек %d; "
				+ "модульные дома (#246): поселений %d, частей %d, треугольников %d, собрано %d за %.0f мс (самое долгое %.0f мс)"
			)
			% [
				chunks.size(),
				str(Array(by_lod)),
				stats.trees,
				stats.built,
				stats.build_ms,
				stats.build_max_ms,
				int(stats.get("setup_ms", 0)),
				relief.erosion.tiles_built,
				relief.erosion.build_ms,
				settlements.records.size(),
				settlements.totals()[0],
				settlements.totals()[1],
				plates.shown.size(),
				settlements.kit_totals()[0],
				settlements.kit_totals()[1],
				settlements.kit_totals()[2],
				settlements.kit_stats.built,
				settlements.kit_stats.ms,
				settlements.kit_stats.max_ms,
			]
		)
		+ ("" if close == null else "; вблизи: " + close_summary())
	)


# --- поселение вблизи (#219) -----------------------------------------------


## К какому поселению спуститься колесом из точки экрана: под курсором (плашка или место), иначе у середины
## экрана; null — ни одного рядом.
func enter_candidate(screen_pos: Vector2):
	var hit := pick_at(screen_pos)
	if hit[0] != null:
		return hit[0]
	var points: Array = []
	var radii: Array = []
	var list: Array = []
	for id in settlements.records:
		var rec: Dictionary = settlements.records[id]
		points.append(Vector2(rec.center.x, rec.center.z))
		radii.append(rec.radius)
		list.append(rec.community)
	for p in [terrain_hit(screen_pos), Vector3(look.x, 0, look.z)]:
		if p == null:
			continue
		var k := Settlements3D.pick_index(points, radii, Vector2(p.x, p.z), ENTER_TOL)
		if k >= 0:
			return list[k]
	return null


## Спуститься к общине c через облака.
func begin_enter(c) -> void:
	_enter_target = c
	_veil_dir = 1
	veil.visible = true


## Подняться к карте через облака.
func begin_leave() -> void:
	if close == null:
		return
	_enter_target = null
	_veil_dir = 1
	veil.visible = true


## Облака: закрываются → смена сцены → расходятся.
func _step_veil(delta: float) -> void:
	veil_amount = clampf(veil_amount + _veil_dir * delta / VEIL_TIME, 0.0, 1.0)
	if _veil_dir > 0 and close == null:
		_dive = lerpf(1.0, DIVE_K, smoothstep(0.0, 1.0, veil_amount))
	elif _veil_dir > 0:
		close_dist = minf(close_dist * (1.0 + delta * 1.5), CLOSE_DIST.y * 1.6)
	if veil_amount >= 1.0 and _veil_dir > 0:
		if _enter_target != null:
			enter_now(_enter_target)
		else:
			leave_now()
		_veil_dir = -1
	elif veil_amount <= 0.0 and _veil_dir < 0:
		_veil_dir = 0
	veil_mat.set_shader_parameter("amount", veil_amount)
	veil.visible = veil_amount > 0.0


## Сразу (без облаков) показать поселение вблизи общины c.
func enter_now(c) -> void:
	if close != null:
		_drop(close)
	var t0 := Time.get_ticks_msec()
	close = SettlementClose.new()
	close.darkness = darkness
	close.build(world, relief, c, noise_tex, view_mul)
	add_child(close)
	stats["close_ms"] = Time.get_ticks_msec() - t0
	_dive = 1.0
	close_dist = CLOSE_START
	close_look = close.hearth
	_show_map(false)
	camera.environment = close.env
	camera.fov = CLOSE_FOV
	_apply_close_camera()


## Сразу вернуться к карте (камера карты — там же, над поселением).
func leave_now() -> void:
	if close != null:
		_drop(close)
	close = null
	camera.environment = null
	camera.fov = FOV
	_dive = 1.0
	_show_map(true)
	_wanted_view = []
	_plates_key = []
	_apply_camera(0.0)


func _show_map(on: bool) -> void:
	lighting.sun.visible = on
	plates_layer.visible = on
	paper.visible = on
	if not on:
		relief_root.visible = false
		sea.visible = false
		seabed.visible = false


func _close_input(event: InputEvent) -> bool:
	if close == null:
		return event is InputEventMouseButton or event is InputEventMouseMotion
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE, KEY_BACKSPACE]:
			begin_leave()
			return true
		return false
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed and _veil_dir == 0:
					if event.button_index == MOUSE_BUTTON_WHEEL_UP:
						close_dist = maxf(close_dist / ZOOM_STEP, CLOSE_DIST.x)
					elif close_dist >= CLOSE_DIST.y * 0.999:
						begin_leave()
					else:
						close_dist = minf(close_dist * ZOOM_STEP, CLOSE_DIST.y)
				return true
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_drag = event.button_index if event.pressed else 0
				return true
			MOUSE_BUTTON_LEFT:
				return true
	elif event is InputEventMouseMotion and _drag != 0:
		if _drag == MOUSE_BUTTON_MIDDLE:
			yaw -= event.relative.x * ROTATE_MOUSE
		else:
			var k := close_dist / screen_size().y * 1.6
			_pan_close(Vector2(-event.relative.x, -event.relative.y) * k)
		return true
	return false


## Сдвиг точки взгляда вблизи в осях экрана (x — вправо, y — вниз), метры.
func _pan_close(d: Vector2) -> void:
	var move := d.rotated(-yaw)
	var p := Vector2(close_look.x + move.x, close_look.z + move.y).limit_length(CLOSE_PAN)
	close_look = Vector3(p.x, close.ground_h(p.x, p.y), p.y)


func _keys_close(delta: float) -> void:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_UP):
		dir.y -= 1
	if Input.is_key_pressed(KEY_DOWN):
		dir.y += 1
	if Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1
	if dir != Vector2.ZERO:
		_pan_close(dir.normalized() * close_dist * CLOSE_PAN_SPEED * delta)
	if Input.is_key_pressed(KEY_Q):
		yaw += ROTATE_KEYS * delta
	if Input.is_key_pressed(KEY_R):
		yaw -= ROTATE_KEYS * delta


## Наклон камеры вблизи (градусы) на расстоянии d: ближе — положе (взгляд человека), дальше — круче.
static func close_pitch(d: float) -> float:
	var k := clampf((d - CLOSE_DIST.x) / (CLOSE_DIST.y - CLOSE_DIST.x), 0.0, 1.0)
	return lerpf(CLOSE_PITCH.x, CLOSE_PITCH.y, sqrt(k))


func _apply_close_camera() -> void:
	var pitch := deg_to_rad(close_pitch(close_dist))
	var target := close_look + Vector3(0, 1.2, 0)
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * close_dist
	var pos := target + offset
	pos.y = maxf(pos.y, close.ground_h(pos.x, pos.z) + 1.5)  # камера не под землёй
	camera.transform = Transform3D.IDENTITY.looking_at(target - pos, Vector3.UP).translated(pos)
	camera.near = 0.1
	camera.far = 3000.0


## Высота камеры над землёй в метрах — для слоёв звука по высоте (HeightMix): вблизи — настоящая, над картой —
## по высоте над точкой взгляда (AUDIO_M_PER_UNIT).
func audio_height_m() -> float:
	if close != null:
		return close.height_above(camera.position)
	return maxf(camera.position.y - look.y, 0.0) * AUDIO_M_PER_UNIT / maxf(relief_k, 0.05)


## Сводка поселения вблизи (замер, лог кадра).
func close_summary() -> String:
	if close == null:
		return ""
	var st: Dictionary = close.stats
	return (
		(
			"%s (%d чел., %s), жилищ %d, фигур людей %d, оленей %d, волков %d, деревьев %d, треугольников построек %d, "
			+ "звуки %s, река %d отрезков, вода %s, постройка %d мс (планировка %d, лес %d)"
		)
		% [
			close.community.name,
			close.community.headcount(),
			close.community.era,
			int(st.get("houses", 0)),
			int(st.get("figures", 0)),
			int(st.get("deer", 0)),
			int(st.get("wolves", 0)),
			int(st.get("trees", 0)),
			int(st.get("triangles", 0)),
			str(close.sounds.keys()),
			int(st.get("river_segments", 0)),
			"да" if st.get("water", false) else "нет",
			int(st.get("build_ms", 0)),
			int(st.get("layout_ms", 0)),
			int(st.get("trees_ms", 0)),
		]
	)

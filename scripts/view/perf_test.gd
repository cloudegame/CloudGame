extends RefCounted
## Встроенный тест производительности (#233): 60 секунд пролёта по 3D-карте мира — дальний, средний и ближний
## масштаб, поселение. Считает кадры (средний, худший и «1 % худших» FPS), треугольники, вызовы отрисовки,
## память и видеопамять; пишет отчёт в user://perf/ (владелец присылает его директору).
## Здесь только маршрут камеры и подсчёт — камеру по позам двигает карта мира (world_view.gd, start_perf_test).
## Кнопка — «Проверить производительность» в настройках (scripts/view/ui/settings_panel.gd).

## Мир для теста из главного меню: тот же seed и та же история, что у кадров поселений в CI (поселения есть).
const SEED := 1
const WORLD_DAYS := 72000
const SECONDS := 60.0  # длина всего пролёта
## Участки пролёта: key, название, расстояние камеры до земли (единицы рельефа, клетка = 8), доля времени,
## поворот камеры за участок (радианы). Расстояния — как у кадров 3D в CI (world_view.gd, SHOT_3D_DISTANCE).
const SEGMENTS := [
	{"key": "far", "name": "Дальний масштаб", "distance": 1000.0, "share": 0.25, "turn": 0.5},
	{"key": "region", "name": "Средний масштаб", "distance": 190.0, "share": 0.25, "turn": 0.6},
	{"key": "close", "name": "Ближний масштаб", "distance": 60.0, "share": 0.25, "turn": 0.8},
	{"key": "settlement", "name": "Поселение", "distance": 40.0, "share": 0.25, "turn": PI},
]
## Первые секунды каждого участка (перелёт, подгрузка кусков) в средний и худший FPS не входят —
## их самый долгий кадр идёт в отчёт отдельно («рывок при перелёте»).
const WARMUP_S := 1.5
const WARMUP_FRAMES := 1  # то же в режиме по числу кадров (кадр CI)
const TARGET_FPS := 30.0  # бюджет на «Низком» на Iris Xe в 1080p
const LOW_SHARE := 0.01  # «1 % худших кадров»
const DIR := "user://perf"

var segments: Array = []  # участки SEGMENTS с точками: "from", "to" (клетки, Vector2), "seconds"
var frame_limit := 0  # > 0 — участок длится столько кадров, а не секунд (кадр CI на медленной отрисовке)
var index := 0  # текущий участок
var seg_time := 0.0
var seg_frames := 0
var samples := {}  # key участка → {"ms": Array (мс кадров), "prims": int, "draws": int, "warmup_max": float}
var mem_peak := 0
var vmem_peak := 0
var started_at := ""


## points: key участка → [откуда, куда] (клетки мира, Vector2). Нет участка в points — точка (0, 0).
func setup(points: Dictionary, seconds := SECONDS) -> void:
	segments = []
	samples = {}
	for s in SEGMENTS:
		var seg: Dictionary = s.duplicate()
		var p: Array = points.get(s["key"], [Vector2.ZERO, Vector2.ZERO])
		seg["from"] = p[0]
		seg["to"] = p[1]
		seg["seconds"] = seconds * float(s["share"])
		segments.append(seg)
		samples[s["key"]] = {"ms": [], "prims": 0, "draws": 0, "warmup_max": 0.0}
	index = 0
	seg_time = 0.0
	seg_frames = 0
	started_at = Time.get_datetime_string_from_system(false, true)


func running() -> bool:
	return index < segments.size()


## Доля пройденного участка 0..1.
func progress() -> float:
	if not running():
		return 1.0
	if frame_limit > 0:
		return clampf(float(seg_frames) / frame_limit, 0.0, 1.0)
	return clampf(seg_time / maxf(float(segments[index]["seconds"]), 0.001), 0.0, 1.0)


## Сколько секунд пролёта прошло (для надписи «23 с из 60»).
func elapsed() -> float:
	var t := 0.0
	for i in mini(index, segments.size()):
		t += float(segments[i]["seconds"])
	if running():
		t += progress() * float(segments[index]["seconds"])
	return t


func total_seconds() -> float:
	var t := 0.0
	for s in segments:
		t += float(s["seconds"])
	return t


## Где камера сейчас: {"key", "name", "cell" (Vector2), "distance", "yaw"}. Движение плавное (smoothstep).
func pose() -> Dictionary:
	var i := mini(index, segments.size() - 1)
	var s: Dictionary = segments[i]
	var t := smoothstep(0.0, 1.0, progress())
	return {
		"key": s["key"],
		"name": s["name"],
		"cell": (s["from"] as Vector2).lerp(s["to"], t),
		"distance": float(s["distance"]),
		"yaw": float(s["turn"]) * t,
	}


## Записать прошедший кадр (его длительность, мс) и сдвинуться по маршруту. prims, draws — треугольники и вызовы
## отрисовки этого кадра, mem и vmem — память процесса и видеопамять, байты.
func record(frame_ms: float, prims := 0, draws := 0, mem := 0, vmem := 0) -> void:
	if not running():
		return
	var s: Dictionary = samples[segments[index]["key"]]
	var warm := seg_frames < WARMUP_FRAMES if frame_limit > 0 else seg_time < WARMUP_S
	if warm:
		s["warmup_max"] = maxf(float(s["warmup_max"]), frame_ms)
	else:
		(s["ms"] as Array).append(frame_ms)  # Array, а не Packed: Packed из словаря — копия
		s["prims"] = maxi(int(s["prims"]), prims)
		s["draws"] = maxi(int(s["draws"]), draws)
	mem_peak = maxi(mem_peak, mem)
	vmem_peak = maxi(vmem_peak, vmem)
	seg_time += frame_ms / 1000.0
	seg_frames += 1
	var done := seg_frames >= frame_limit if frame_limit > 0 else seg_time >= float(segments[index]["seconds"])
	if done:
		index += 1
		seg_time = 0.0
		seg_frames = 0


## Средний, худший и «1 % худших» FPS по длительностям кадров (мс). Нет кадров — нули.
static func fps_stats(ms: PackedFloat32Array) -> Dictionary:
	if ms.is_empty():
		return {"frames": 0, "avg_fps": 0.0, "worst_fps": 0.0, "low_fps": 0.0, "worst_ms": 0.0}
	var sorted := ms.duplicate()
	sorted.sort()
	var total := 0.0
	for v in ms:
		total += v
	var n := maxi(1, ceili(ms.size() * LOW_SHARE))
	var low := 0.0
	for i in n:
		low += sorted[sorted.size() - 1 - i]
	low /= n
	var worst: float = sorted[sorted.size() - 1]
	return {
		"frames": ms.size(),
		"avg_fps": 1000.0 * ms.size() / maxf(total, 0.001),
		"worst_fps": 1000.0 / maxf(worst, 0.001),
		"low_fps": 1000.0 / maxf(low, 0.001),
		"worst_ms": worst,
	}


## Итог: "all" — по всем участкам, "segments" — по каждому (с названием, треугольниками, вызовами и рывком),
## "mem_mb", "vmem_mb" — пик памяти, "ok" — средний FPS не ниже TARGET_FPS.
func result() -> Dictionary:
	var all := PackedFloat32Array()
	var segs: Array = []
	for s in segments:
		var d: Dictionary = samples[s["key"]]
		var ms := PackedFloat32Array(d["ms"])
		all.append_array(ms)
		var st := fps_stats(ms)
		st["key"] = s["key"]
		st["name"] = s["name"]
		st["prims"] = d["prims"]
		st["draws"] = d["draws"]
		st["warmup_ms"] = d["warmup_max"]
		segs.append(st)
	var total := fps_stats(all)
	return {
		"all": total,
		"segments": segs,
		"mem_mb": mem_peak / 1048576.0,
		"vmem_mb": vmem_peak / 1048576.0,
		"ok": total["avg_fps"] >= TARGET_FPS,
	}


## FPS словами: меньше 10 — с десятой долей (на медленной машине 0 к/с ничего не говорит).
static func fps_text(fps: float) -> String:
	return ("%.1f к/с" % fps) if fps < 10.0 else ("%.0f к/с" % fps)


## Текст отчёта: сведения о машине (info: строки «ключ — значение» по порядку) и итог.
func report_text(res: Dictionary, info: Array) -> String:
	var lines := PackedStringArray()
	lines.append("Thousand Ages — проверка производительности")
	lines.append("Дата: %s" % started_at)
	for pair in info:
		lines.append("%s: %s" % [pair[0], pair[1]])
	lines.append("")
	var all: Dictionary = res["all"]
	lines.append(
		(
			"Итог: средний %s, худший %s, 1 %% худших кадров %s (кадров %d)"
			% [fps_text(all["avg_fps"]), fps_text(all["worst_fps"]), fps_text(all["low_fps"]), all["frames"]]
		)
	)
	lines.append("Цель %d к/с: %s" % [int(TARGET_FPS), "достигнута" if res["ok"] else "НЕ достигнута — пришлите отчёт"])
	lines.append("Память: %.0f МБ, видеопамять: %.0f МБ" % [res["mem_mb"], res["vmem_mb"]])
	lines.append("")
	for s in res["segments"]:
		var fps := (
			"%s: средний %s, худший %s, 1 %% худших %s"
			% [s["name"], fps_text(s["avg_fps"]), fps_text(s["worst_fps"]), fps_text(s["low_fps"])]
		)
		var load := (
			"треугольников до %d, вызовов отрисовки до %d; рывок при перелёте %.0f мс"
			% [s["prims"], s["draws"], s["warmup_ms"]]
		)
		lines.append(fps + "; " + load)
	return "\n".join(lines) + "\n"


## Сохранить отчёт в dir (имя по дате и времени). Возвращает путь (user://…) или "" при ошибке.
func save(text: String, dir := DIR) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var stamp := started_at.replace(":", "-").replace(" ", "_")
	var path := dir.path_join("perf_%s.txt" % stamp)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(text)
	f.close()
	return path

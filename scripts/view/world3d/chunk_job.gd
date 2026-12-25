extends RefCounted
## Построение куска 3D-карты в потоке (WorkerThreadPool): сетка высот → массивы рельефа, рек, озёр и деревья.
## Только читает рельеф (relief.gd) и пишет результат в словарь задания; сцену не трогает —
## узлы из результата собирает world3d_view.gd в главном потоке.

const Relief = preload("res://scripts/view/world3d/relief.gd")
const ChunkMesh = preload("res://scripts/view/world3d/chunk_mesh.gd")
const Forest3D = preload("res://scripts/view/world3d/forest3d.gd")

const TREE_MAX_LOD := 1  # деревья — у кусков до этой детализации; дальше лес рисует шейдер рельефа (крона)


## Задание: {"relief", "key": Vector2i, "lod": int, "settle": картинка поселений (без неё — без расчисток)};
## результат — в нём же: "terrain", "rivers", "lakes",
## "trees" (или пусто), "ms" — время построения.
static func run(job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var relief: Relief = job.relief
	var key: Vector2i = job.key
	var lod: int = job.lod
	var grid := relief.build_grid(key.x, key.y, lod)
	job["terrain"] = ChunkMesh.terrain_arrays(grid)
	job["rivers"] = ChunkMesh.river_arrays(relief, key.x, key.y, lod)
	job["lakes"] = ChunkMesh.lake_arrays(relief, key.x, key.y)
	var settle: PackedByteArray = job.get("settle", PackedByteArray())
	job["trees"] = Forest3D.place(relief, grid, key.x, key.y, settle) if lod <= TREE_MAX_LOD else {}
	var lo := INF
	var hi := -INF
	for h in grid.heights:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	job["height_range"] = Vector2(lo, hi)
	job["ms"] = (Time.get_ticks_usec() - t0) / 1000.0

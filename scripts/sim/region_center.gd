extends RefCounted
## Точка подписи области (континента, озера): клетка внутри области, дальше всего от её края.
## У изогнутых областей (подкова, полумесяц) центр тяжести лежит снаружи, а эта точка — всегда внутри.


## Клетка области `cells` (индексы y * w + x), дальше всего от края; из равных — ближайшая к центру тяжести.
## Возвращает координаты середины клетки (как у остальных подписей).
static func deepest_cell(cells: PackedInt32Array, w: int) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	# Рамка области: считаем расстояния только внутри неё.
	var min_x := w
	var min_y := 1 << 30
	var max_x := -1
	var max_y := -1
	var sum := Vector2.ZERO
	for c in cells:
		var x := c % w
		var y := c / w
		min_x = mini(min_x, x)
		max_x = maxi(max_x, x)
		min_y = mini(min_y, y)
		max_y = maxi(max_y, y)
		sum += Vector2(x, y)
	var mid := sum / float(cells.size())
	var bw := max_x - min_x + 1
	var bh := max_y - min_y + 1
	# -2 — не область, -1 — область без расстояния, 0+ — шагов до края
	var dist := PackedInt32Array()
	dist.resize(bw * bh)
	dist.fill(-2)
	for c in cells:
		dist[(c / w - min_y) * bw + (c % w - min_x)] = -1
	# Край: клетки области, у которых хоть один сосед (из 8) вне области или вне рамки.
	var queue := PackedInt32Array()
	queue.resize(cells.size())
	var tail := 0
	for j in bw * bh:
		if dist[j] != -1:
			continue
		var x := j % bw
		var y := j / bw
		var edge := false
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= bw or ny >= bh or dist[ny * bw + nx] == -2:
					edge = true
		if edge:
			dist[j] = 0
			queue[tail] = j
			tail += 1
	# Волна от края внутрь.
	var head := 0
	while head < tail:
		var j := queue[head]
		head += 1
		var x := j % bw
		var y := j / bw
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				var nx := x + dx
				var ny := y + dy
				if nx < 0 or ny < 0 or nx >= bw or ny >= bh:
					continue
				var nj := ny * bw + nx
				if dist[nj] == -1:
					dist[nj] = dist[j] + 1
					queue[tail] = nj
					tail += 1
	# Самая глубокая клетка; из равных — ближе к центру тяжести.
	var best := Vector2(cells[0] % w, cells[0] / w)
	var best_depth := -1
	var best_d := INF
	for j in bw * bh:
		var depth := dist[j]
		if depth < best_depth:
			continue
		var p := Vector2(min_x + j % bw, min_y + j / bw)
		var d := p.distance_squared_to(mid)
		if depth > best_depth or d < best_d:
			best_depth = depth
			best_d = d
			best = p
	return best + Vector2(0.5, 0.5)

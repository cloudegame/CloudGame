extends RefCounted
## Чьи звуки поселения слышны на карте мира (этап K2, #175): поселение или стоянка, ближайшая к центру экрана.
## Только математика без узлов: легко проверить тестами. Громкость считает SettlementAmbience.audible_gain.


## Расстояние от центра экрана до точки p (экран) в долях половины меньшей стороны экрана screen.
static func dist_frac(p: Vector2, screen: Vector2) -> float:
	var half := minf(screen.x, screen.y) * 0.5
	return p.distance_to(screen * 0.5) / maxf(half, 1.0)


## Ближайшая к центру экрана точка из points (экран): [номер, dist_frac] или [-1, INF], если точек нет.
## Дальше max_frac точки не берутся (их всё равно не слышно).
static func nearest(points: Array, screen: Vector2, max_frac := INF) -> Array:
	var best := -1
	var best_d := INF
	for i in points.size():
		var d := dist_frac(points[i], screen)
		if d < best_d and d <= max_frac:
			best = i
			best_d = d
	return [best, best_d]

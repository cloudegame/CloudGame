extends RefCounted
## Раскладка подписей карты мира (#59): какие подписи показать на этом масштабе и где они не мешают друг другу.
## Только математика на прямоугольниках экрана, без узлов: легко проверить тестами.
## 1. Подпись нужна, если объект на экране достаточно крупный для своего названия (wanted):
##    при отдалении остаются континенты, океаны, крупные моря, главные хребты и самые длинные реки,
##    при приближении появляются остальные.
## 2. Подписи ставятся по важности (вид объекта, затем размер). Подпись, которая пересекает уже
##    поставленную или вылезает за край экрана, скрывается (place).
## 3. Подпись моря не ложится на сушу (острова, берег): такое место отвергает проверка blocked,
##    и подпись ищет место рядом — выше, ниже, левее, правее (#71).

## Порядок важности видов: меньше — важнее.
## Хребты ставятся раньше континентов: подпись хребта должна лежать на хребте, а название континента
## может сдвинуться (ALT_SHIFTS), если в середине континента горы.
const RANK := {
	"ocean": 0,
	"range": 1,
	"continent": 2,
	"sea": 3,
	"river": 4,
	"lake": 5,
	"island": 6,
	"desert": 7,
	"forest": 7,
	"bay": 8,
	"peak": 9,
}
## Во сколько раз объект на экране должен быть длиннее своей подписи, чтобы её показать.
## Нет в списке — подпись нужна всегда (континенты, океаны).
const FIT_RATIO := {
	"sea": 1.0,
	"bay": 1.3,
	"range": 1.0,
	"river": 1.4,
	"lake": 1.6,
	"island": 2.0,
	"desert": 1.4,
	"forest": 1.4,
}
## Подписи областей (континент, море, озеро…) можно сдвинуть, если их место занято:
## сдвиги по вертикали в высотах строки, по очереди. Реки и хребты не сдвигаются — подпись лежит на линии.
const ALT_SHIFTS := [-1.6, 1.6, -3.2, 3.2]
const NO_SHIFT := ["river", "range", "peak"]
## Подписи, которые ещё и сдвигаются вбок (в ширинах подписи), если их место отвергла проверка blocked
## и ни одно место по вертикали не подошло: подпись моря уходит с острова в сторону открытой воды.
const SIDE_SHIFTS := [-0.5, 0.5]
const SIDE_SHIFT_KINDS := ["sea"]
const PEAK_MIN_CELL_PX := 9.0  # вершины подписываются, когда клетка карты не меньше стольких пикселей экрана


## Нужна ли подпись: extent_cells — размер объекта в клетках (поперечник или длина), cell_px — сколько
## пикселей экрана в клетке, text_w — ширина подписи в пикселях экрана.
static func wanted(kind: String, extent_cells: float, cell_px: float, text_w: float) -> bool:
	if kind == "peak":
		return cell_px >= PEAK_MIN_CELL_PX
	if not FIT_RATIO.has(kind):
		return true
	return extent_cells * cell_px >= text_w * FIT_RATIO[kind]


## Расставить подписи. Каждая подпись — словарь:
##   "center" — середина подписи на экране, "angle" — угол, "size" — ширина и высота текста (пиксели экрана),
##   "kind" — вид объекта, "weight" — размер объекта (среди одного вида важнее больший).
## screen — прямоугольник экрана, reserved — занятые места на экране (Rect2, например панель подсказки),
## gap — зазор между подписями в пикселях. Возвращает номера показанных подписей; у показанной подписи
## в словаре появляется "placed" — середина, куда она встала (может быть сдвинута, см. ALT_SHIFTS).
## blocked(подпись, середина) -> bool — необязательная проверка места (например, «подпись моря на суше»):
## true — место не годится, пробуется следующее.
static func place(
	labels: Array, screen: Rect2, reserved: Array = [], gap := 6.0, blocked: Callable = Callable()
) -> Array:
	var order := range(labels.size())
	order.sort_custom(
		func(a, b):
			var ra: int = RANK.get(labels[a]["kind"], 99)
			var rb: int = RANK.get(labels[b]["kind"], 99)
			if ra != rb:
				return ra < rb
			if labels[a]["weight"] != labels[b]["weight"]:
				return labels[a]["weight"] > labels[b]["weight"]
			return a < b
	)
	var placed: Array = []  # углы поставленных подписей (PackedVector2Array)
	for r in reserved:
		placed.append(_corners(r.get_center(), 0.0, r.size))
	var out: Array = []
	for k in order:
		var l: Dictionary = labels[k]
		var size: Vector2 = l["size"]
		var centers: Array = [l["center"]]
		if not NO_SHIFT.has(l["kind"]):
			for shift in ALT_SHIFTS:
				centers.append(l["center"] + Vector2(0, shift * size.y))
		if SIDE_SHIFT_KINDS.has(l["kind"]) and blocked.is_valid() and blocked.call(l, l["center"]):
			for side in SIDE_SHIFTS:
				for shift in [0.0] + ALT_SHIFTS:
					centers.append(l["center"] + Vector2(side * size.x, shift * size.y))
		for c in centers:
			if not _inside(_corners(c, l["angle"], size), screen):
				continue
			if blocked.is_valid() and blocked.call(l, c):
				continue
			var padded := _corners(c, l["angle"], size + Vector2(gap, gap))
			var free := true
			for p in placed:
				if _overlap(padded, p):
					free = false
					break
			if free:
				placed.append(padded)
				out.append(k)
				l["placed"] = c
				break
	return out


## Углы повёрнутого прямоугольника с серединой c.
static func _corners(c: Vector2, angle: float, size: Vector2) -> PackedVector2Array:
	var ax := Vector2(cos(angle), sin(angle)) * size.x * 0.5
	var ay := Vector2(-sin(angle), cos(angle)) * size.y * 0.5
	return PackedVector2Array([c - ax - ay, c + ax - ay, c + ax + ay, c - ax + ay])


static func _inside(corners: PackedVector2Array, screen: Rect2) -> bool:
	for p in corners:
		if p.x < screen.position.x or p.y < screen.position.y or p.x > screen.end.x or p.y > screen.end.y:
			return false
	return true


## Пересекаются ли два выпуклых четырёхугольника (теорема о разделяющей оси).
static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly in [a, b]:
		for i in 2:
			var edge: Vector2 = poly[i + 1] - poly[i]
			var axis := Vector2(-edge.y, edge.x)
			var a_min := INF
			var a_max := -INF
			for p in a:
				var d := axis.dot(p)
				a_min = minf(a_min, d)
				a_max = maxf(a_max, d)
			var b_min := INF
			var b_max := -INF
			for p in b:
				var d := axis.dot(p)
				b_min = minf(b_min, d)
				b_max = maxf(b_max, d)
			if a_max <= b_min or b_max <= a_min:
				return false
	return true

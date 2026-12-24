extends RefCounted
## Раскладка значков общин и их подписей на карте мира (#172): значки близких общин не лежат стопкой,
## подписи (число людей, имя поселения) не налезают на значки, друг на друга, на названия государств
## и подписи катаклизмов. Только математика на прямоугольниках экрана, без узлов: легко проверить тестами.
## Порядок важности задаёт тот, кто зовёт (people_layer.gd): выбранная община, столицы, поселения, крупнее — раньше.
## 1. Значки (place_icons): значок, который лёг бы на уже показанный, на этом масштабе скрыт —
##    при приближении общины расходятся на экране и значок появляется.
## 2. Подписи (pick): у подписи несколько мест вокруг значка (под ним, над ним, справа, слева);
##    берётся первое свободное, а если свободных нет — подпись скрыта на этом масштабе.

## Значки могут касаться краями: прямоугольник значка шире самого рисунка (тень, обод).
const ICON_SLACK_PX := 3.0
## Зазор между подписью и чужим значком или подписью (пиксели экрана).
const LABEL_GAP_PX := 2.0


## Пересекает ли r хоть один прямоугольник из rects, если оба уменьшить на slack пикселей с каждой стороны
## (slack < 0 — наоборот, нужен зазор).
static func hits(r: Rect2, rects: Array, slack := 0.0) -> bool:
	var a := r.grow(-slack)
	for o in rects:
		if a.intersects((o as Rect2).grow(-slack)):
			return true
	return false


## Какие значки показать. icons — прямоугольники значков на экране в порядке важности;
## forced — номер значка, который виден всегда (выбранная община), -1 — нет такого; slack — на сколько пикселей
## значки могут заходить друг на друга краями. Возвращает массив bool той же длины: виден ли значок.
static func place_icons(icons: Array, forced := -1, slack := ICON_SLACK_PX) -> Array:
	var shown: Array = []
	shown.resize(icons.size())
	shown.fill(false)
	var taken: Array = []
	if forced >= 0 and forced < icons.size():
		shown[forced] = true
		taken.append(icons[forced])
	for i in icons.size():
		if i == forced:
			continue
		if not hits(icons[i], taken, slack):
			shown[i] = true
			taken.append(icons[i])
	return shown


## Первое свободное место подписи: candidates — прямоугольники на экране по порядку предпочтения,
## taken — занятые места; own — место своего значка: подпись может его касаться. Номер места или -1, если все заняты.
static func pick(candidates: Array, taken: Array, own := Rect2()) -> int:
	for i in candidates.size():
		var r: Rect2 = candidates[i]
		if r.intersects(own) or hits(r, taken.filter(func(o): return o != own), -LABEL_GAP_PX):
			continue
		return i
	return -1


## Места подписи размером size вокруг значка с серединой p на экране по порядку предпочтения:
## first — главное место (середина подписи), дальше — с другой стороны по вертикали, справа, слева от значка
## полуширины half.
static func candidates(p: Vector2, first: Vector2, size: Vector2, half: float) -> Array:
	var out: Array = []
	var centers := [
		first,
		Vector2(first.x, -first.y),
		Vector2(half + 2.0 + size.x * 0.5, 0.0),
		Vector2(-half - 2.0 - size.x * 0.5, 0.0),
	]
	for c in centers:
		out.append(Rect2(p + c - size * 0.5, size))
	return out

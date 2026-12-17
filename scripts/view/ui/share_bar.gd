extends Control
## Полоса долей (задача #33, художник): культуры или веры государства/поселения — одной полосой с подписью.
## Только отображение. vision.md: у государства и поселения не одно значение, а доли.
##   var bar := ShareBar.new()
##   bar.set_shares([["Заречане", 0.72, Color("a8322a")], ["Ковыльники", 0.21, Color("d9a948")]])
## Остаток до 1 рисуется серым «прочие». Под полосой — подпись: цветной кружок, имя, процент.

const BAR_HEIGHT := 12.0
const LEGEND_GAP := 5.0
const LEGEND_ROW := 18.0
const SWATCH_R := 4.5
const ITEM_GAP := 12.0
const OUTLINE := Color("3b2a1a")
const OTHER_COLOR := Color("b7a684")
const OTHER_NAME := "прочие"
const TEXT_COLOR := Color("3b2a1a")
const TEXT_SOFT := Color("6b5236")
const FONT_SIZE := 13

var shares: Array = []  # [[имя, доля 0..1, цвет], ...]


func set_shares(list: Array) -> void:
	shares = list.duplicate()
	var total := 0.0
	for s in shares:
		total += float(s[1])
	if total < 0.995:
		shares.append([OTHER_NAME, 1.0 - total, OTHER_COLOR])
	update_minimum_size()
	queue_redraw()


func _get_minimum_size() -> Vector2:
	return Vector2(120, BAR_HEIGHT + LEGEND_GAP + LEGEND_ROW * _legend_rows(maxf(size.x, 120.0)))


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		update_minimum_size()


func _legend_items() -> Array:
	var font := get_theme_default_font()
	var items := []
	for s in shares:
		var text := "%s %d%%" % [s[0], roundi(float(s[1]) * 100.0)]
		items.append([text, SWATCH_R * 2 + 4 + font.get_string_size(text, 0, -1, FONT_SIZE).x])
	return items


func _legend_rows(width: float) -> int:
	var rows := 1
	var x := 0.0
	for it in _legend_items():
		if x > 0.0 and x + it[1] > width:
			rows += 1
			x = 0.0
		x += it[1] + ITEM_GAP
	return rows


func _draw() -> void:
	if shares.is_empty():
		return
	var rect := Rect2(1, 1, size.x - 2, BAR_HEIGHT)
	var x := rect.position.x
	for s in shares:
		var w := rect.size.x * float(s[1])
		draw_rect(Rect2(x, rect.position.y, w, rect.size.y), s[2])
		# Светлая кромка сверху: полоса выглядит выпуклой, как остальной интерфейс.
		draw_rect(Rect2(x, rect.position.y, w, 3), Color(1, 1, 1, 0.22))
		if x > rect.position.x:
			draw_line(Vector2(x, rect.position.y), Vector2(x, rect.end.y), Color(OUTLINE, 0.6), 1.0)
		x += w
	draw_rect(rect, OUTLINE, false, 1.2)
	var font := get_theme_default_font()
	var pos := Vector2(0, BAR_HEIGHT + LEGEND_GAP)
	var items := _legend_items()
	for i in items.size():
		var it: Array = items[i]
		if pos.x > 0.0 and pos.x + it[1] > size.x:
			pos = Vector2(0, pos.y + LEGEND_ROW)
		var mid := pos.y + LEGEND_ROW * 0.5
		draw_circle(Vector2(pos.x + SWATCH_R, mid), SWATCH_R, shares[i][2])
		draw_arc(Vector2(pos.x + SWATCH_R, mid), SWATCH_R, 0, TAU, 16, OUTLINE, 1.0, true)
		var baseline := mid + FONT_SIZE * 0.36
		var name_text: String = shares[i][0]
		var tx := pos.x + SWATCH_R * 2 + 4
		draw_string(font, Vector2(tx, baseline), name_text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_COLOR)
		var nw := font.get_string_size(name_text + " ", 0, -1, FONT_SIZE).x
		var pct := "%d%%" % roundi(float(shares[i][1]) * 100.0)
		draw_string(font, Vector2(tx + nw, baseline), pct, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, TEXT_SOFT)
		pos.x += it[1] + ITEM_GAP

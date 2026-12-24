extends RefCounted
## Какие звуки интерфейса играть (этап K2, #175): сравнивает состояние интерфейса с прошлым кадром.
## Состояние — словарь (собирает world_view.gd каждый кадр):
##   paused (bool), speed (int, номер скорости), political (bool), legend (bool),
##   card (String: "" — карточки нет, "c<id>" — община, "s<id>" — государство),
##   chronicle (int: сколько записей в летописи открытой карточки).
## Изменение состояния ловится одинаково, откуда бы оно ни пришло: кнопка, клавиша, щелчок по карте.
## Только логика без узлов и звука: легко проверить тестами. Звук играет UiSounds.

var _last := {}  # состояние прошлого кадра


## События этого кадра по новому состоянию now. clicked — в этом кадре нажата кнопка панели:
## если нажатие ничего не поменяло (уже нажатая кнопка), звучит простой щелчок click.
func events(now: Dictionary, clicked := false) -> Array:
	var out: Array = []
	if not _last.is_empty():
		out = diff(_last, now)
	_last = now.duplicate()
	if out.is_empty() and clicked:
		out.append("click")
	return out


## События между состояниями before и after (без щелчка).
static func diff(before: Dictionary, after: Dictionary) -> Array:
	var out: Array = []
	# Пауза снята кнопкой другой скорости — звучит одно «продолжить», без смены скорости.
	if before.get("paused") != after.get("paused"):
		out.append("pause" if after.get("paused") else "resume")
	elif int(before.get("speed", 0)) != int(after.get("speed", 0)):
		out.append("speed_up" if int(after.get("speed", 0)) > int(before.get("speed", 0)) else "speed_down")
	if before.get("political") != after.get("political") or before.get("legend") != after.get("legend"):
		out.append("map_mode")
	var card_before := str(before.get("card", ""))
	var card_after := str(after.get("card", ""))
	if card_before != card_after:
		out.append("card_close" if card_after == "" else "card_open")
	elif card_after != "" and int(after.get("chronicle", 0)) > int(before.get("chronicle", 0)):
		out.append("chronicle")  # новая запись летописи у открытой карточки
	return out

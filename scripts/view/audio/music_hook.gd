extends RefCounted
## Связка мира и музыки (#249): по летописи решает, какая сейчас эпоха мира и какой акцент сыграть.
## Только чтение мира: свой курсор по летописи (Chronicle.count / since), как у ленты событий.
## Логика без узлов — её проверяют тесты; играет музыку music_director.gd (узел карты мира).
##
## Эпоха мира — эпоха последнего события «первым в мире вступил в эпоху» (era_first), до него — DEFAULT_ERA.
## Акцент — не больше одного за проверку: из новых событий берётся самое свежее, у которого есть акцент
## (MusicPlan.CHRONICLE_ACCENT). Засухи, холодные зимы и голод случаются часто — акцент только у крупных.
## Перемотка и загрузка мира не копят акценты: skip() переносит курсор без музыки.

const Chronicle = preload("res://scripts/sim/chronicle.gd")
const MusicPlan = preload("res://scripts/view/audio/music_plan.gd")

const DEFAULT_ERA := "clan"
## Засуха и холодная зима дают акцент, только если задели хотя бы столько родов (как в ленте событий).
const DISASTER_MIN_CLANS := 2
## Голод даёт акцент, только если умерло хотя бы столько людей (мелкий голод у одного рода — без музыки).
const FAMINE_MIN_DEATHS := 10

var era := DEFAULT_ERA  # эпоха мира сейчас
var _cursor := 0  # Chronicle.count() при прошлой проверке


## Эпоха мира: самая поздняя из уже достигнутых (people.eras_reached); у мира без них — по летописи
## (последнее событие era_first).
static func era_of(w) -> String:
	var reached: Dictionary = w.people.eras_reached if w.people != null else {}
	if not reached.is_empty():
		var best := ""
		for id in reached:
			if best == "" or w.states.era_rank(id) > w.states.era_rank(best):
				best = id
		return best
	var events: Array = w.chronicle.events
	for k in range(events.size() - 1, -1, -1):
		if events[k].get("kind", "") == Chronicle.ERA_FIRST:
			return str(events[k].get("era", DEFAULT_ERA))
	return DEFAULT_ERA


## Акцент события (пусто — без музыки).
static func accent_of(e: Dictionary) -> String:
	var kind: String = e.get("kind", "")
	if kind == Chronicle.DROUGHT or kind == Chronicle.COLD_WINTER:
		if e.get("names", []).size() < DISASTER_MIN_CLANS:
			return ""
	elif kind == Chronicle.FAMINE:
		if int(e.get("deaths", 0)) < FAMINE_MIN_DEATHS:
			return ""
	return MusicPlan.accent_for(kind)


## Начать заново по миру w (открытие мира, конец перемотки): эпоха по летописи, акцентов за прошлое нет.
func skip(w) -> void:
	_cursor = w.chronicle.count()
	era = era_of(w)


## Новые события с прошлой проверки: эпоха (обновляется в era) и акцент — самый свежий из новых или пусто.
func poll(w) -> String:
	var ch = w.chronicle
	if ch.count() == _cursor:
		return ""
	var accent := ""
	for e in ch.since(_cursor):
		if e.get("kind", "") == Chronicle.ERA_FIRST:
			era = str(e.get("era", era))
		var a := accent_of(e)
		if a != "":
			accent = a
	_cursor = ch.count()
	return accent

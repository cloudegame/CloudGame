extends RefCounted
## Шины звука игры. Основная раскладка — res://default_bus_layout.tres (Godot грузит её сам);
## ensure() досоздаёт недостающие шины, если раскладку не загрузили (тесты, старые проекты).
##   Nature      — природа: фоны биомов, время суток, погода
##   Settlements — поселения: работа, голоса, скот
##   UI          — щелчки интерфейса
##   Music       — музыка и эмбиент

const NATURE := "Nature"
const SETTLEMENTS := "Settlements"
const UI := "UI"
const MUSIC := "Music"
const ALL := [NATURE, SETTLEMENTS, UI, MUSIC]


## Создать недостающие шины (все отправляют звук в Master). Повторный вызов ничего не меняет.
static func ensure() -> void:
	for bus_name in ALL:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		AudioServer.add_bus()
		var idx := AudioServer.bus_count - 1
		AudioServer.set_bus_name(idx, bus_name)
		AudioServer.set_bus_send(idx, "Master")


## Громкость шины в долях (0..1) — для ползунков; 0 = тишина.
static func set_volume(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
	AudioServer.set_bus_mute(idx, linear <= 0.0001)


static func get_volume(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1 or AudioServer.is_bus_mute(idx):
		return 0.0
	return db_to_linear(AudioServer.get_bus_volume_db(idx))

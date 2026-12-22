extends RefCounted
## Тесты декоративного цикла дня и ночи на карте мира и звука открытого моря (#105).
## Подключены в run_tests.gd (test_day_cycle). Без окна.

const DayCycle = preload("res://scripts/view/day_cycle.gd")
const NatureAmbience = preload("res://scripts/view/audio/nature_ambience.gd")
const WorldAmbience = preload("res://scripts/view/audio/world_ambience.gd")
const WorldView = preload("res://scripts/view/world_view.gd")
const WorldMap = preload("res://scripts/sim/world_map.gd")

const FRAME := 1.0 / 60.0

var runner


func _init(p_runner) -> void:
	runner = p_runner


func run_all() -> void:
	test_darkness_by_hour()
	test_full_cycle_smooth()
	test_toggle()
	test_night_glow()
	test_ocean_sound()
	test_ocean_mix()


## Днём светло, ночью темно, сумерки между ними.
func test_darkness_by_hour() -> void:
	runner._check(DayCycle.darkness_at(12.0) == 0.0, "в полдень темноты нет")
	runner._check(DayCycle.darkness_at(DayCycle.START_HOUR) == 0.0, "игра начинается светлым утром")
	runner._check(DayCycle.darkness_at(0.0) == 1.0 and DayCycle.darkness_at(23.0) == 1.0, "ночью темно")
	var dusk := DayCycle.darkness_at(20.0)
	runner._check(dusk > 0.0 and dusk < 1.0, "в сумерках полутьма (%.2f)" % dusk)
	var dawn := DayCycle.darkness_at(6.0)
	runner._check(dawn > 0.0 and dawn < 1.0, "на рассвете светлеет (%.2f)" % dawn)
	runner._check(DayCycle.darkness_at(24.0) == DayCycle.darkness_at(0.0), "час по кругу 0..24")
	runner._check(NatureAmbience.phase_for_hour(DayCycle.DUSK_TO + 1.0) == "night", "глубокой ночью звучит ночь")
	runner._check(NatureAmbience.phase_for_hour(12.0) == "day", "днём звучит день")


## Полный круг кадр за кадром: длина ~CYCLE_SECONDS, темнота меняется плавно,
## звук времени суток сменяется ровно 4 раза (утро, день, вечер, ночь), ночь на стоянках — 1 раз начинается
## и 1 раз кончается: никакого дребезга.
func test_full_cycle_smooth() -> void:
	var c := DayCycle.new()
	var frames := int(round(DayCycle.CYCLE_SECONDS / FRAME))
	var phase := NatureAmbience.phase_for_hour(c.hour)
	var night := c.is_night()
	var dark := c.darkness()
	var phase_changes := 0
	var night_changes := 0
	var max_step := 0.0
	var seen := {}
	for i in frames:
		c.advance(FRAME)
		var p := NatureAmbience.phase_for_hour(c.hour)
		if p != phase:
			phase_changes += 1
			phase = p
			seen[p] = true
		if c.is_night() != night:
			night_changes += 1
			night = c.is_night()
		max_step = maxf(max_step, absf(c.darkness() - dark))
		dark = c.darkness()
	runner._check(phase_changes == 4, "за круг время суток звучит сменяется 4 раза (%d)" % phase_changes)
	runner._check(seen.size() == 4, "за круг слышны утро, день, вечер и ночь (%d)" % seen.size())
	runner._check(night_changes == 2, "ночь на стоянках начинается и кончается по разу за круг (%d)" % night_changes)
	runner._check(max_step < 0.01, "темнота меняется плавно: за кадр не больше 1%% (%.4f)" % max_step)
	runner._check(absf(c.hour - DayCycle.START_HOUR) < 0.01, "через CYCLE_SECONDS круг замыкается (%.3f)" % c.hour)
	runner._check(DayCycle.CYCLE_SECONDS >= 300.0, "круг медленный — минуты, а не секунды игровых суток")


## Клавиша N: днём — сразу ночь, ночью — сразу день.
func test_toggle() -> void:
	var c := DayCycle.new()
	c.hour = 10.0
	c.toggle()
	runner._check(c.is_night() and c.darkness() == 1.0, "N днём — ночь")
	c.toggle()
	runner._check(not c.is_night() and c.darkness() == 0.0, "N ночью — день")


## Костры разгораются, пока темнеет после наступления ночи стоянок.
func test_night_glow() -> void:
	runner._check(WorldView.night_glow(0.0) == 0.0, "днём костры не светятся")
	runner._check(WorldView.night_glow(DayCycle.NIGHT_AT) == 0.0, "в начале ночи свет с нуля — без скачка")
	runner._check(WorldView.night_glow(1.0) == 1.0, "глубокой ночью костры в полную силу")
	var mid := WorldView.night_glow(0.75)
	runner._check(mid > 0.0 and mid < 1.0, "в сумерках свет слабее (%.2f)" % mid)


## Карта 40×30: всё море, суша — полоса слева (x < 4). Вдали от суши — открытое море, у суши — прибой.
func test_ocean_sound() -> void:
	var m := WorldMap.new(40, 30, 10)
	for y in 30:
		for x in 40:
			var land := x < 4
			m.water[m.index(x, y)] = 0 if land else WorldMap.WATER_SEA
			m.biome[m.index(x, y)] = WorldMap.BIOME_STEPPE if land else WorldMap.BIOME_NONE
	runner._check(WorldAmbience.sound_at(m, Vector2i(25, 15)) == "ocean", "вдали от берега — открытое море")
	runner._check(WorldAmbience.sound_at(m, Vector2i(38, 28)) == "ocean", "у края карты — открытое море")
	var near := 4 + WorldAmbience.OPEN_SEA_CELLS - 1
	runner._check(WorldAmbience.sound_at(m, Vector2i(near, 15)) == "coast", "суша в нескольких клетках — прибой")
	runner._check(WorldAmbience.sound_at(m, Vector2i(5, 15)) == "coast", "у самого берега — прибой")
	runner._check(WorldAmbience.sound_at(m, Vector2i(2, 15)) == "coast", "на берегу — прибой")


## Открытое море в микшере: глухие волны и ветер, без прибоя и без птиц; файл есть.
func test_ocean_mix() -> void:
	runner._check("ocean" in NatureAmbience.BIOMES, "открытое море — звук микшера")
	var t := NatureAmbience.targets_for("ocean", "day", "clear")
	runner._check(t["ocean"] == 1.0, "над морем звучит море")
	runner._check(t["coast"] == 0.0, "над открытым морем прибоя нет")
	runner._check(t["wind_strong"] == NatureAmbience.OCEAN_WIND, "над морем дует ветер")
	runner._check(t["day"] == 0.0 and t["night"] == 0.0, "в открытом море нет птиц и сверчков")
	var storm := NatureAmbience.targets_for("ocean", "day", "wind_strong")
	runner._check(storm["wind_strong"] == 1.0, "в бурю ветер в полную силу")
	runner._check(ResourceLoader.exists(NatureAmbience.file_of("ocean")), "файл звука открытого моря есть")
	runner._check(NatureAmbience.file_of("forest").ends_with("forest.ogg"), "у обычных звуков свой файл")
	var near := NatureAmbience.targets_for("coast", "day", "clear")
	runner._check(near["ocean"] == 0.0 and near["coast"] == 1.0, "у берега — прибой, а не открытое море")

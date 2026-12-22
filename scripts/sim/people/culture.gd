extends RefCounted
## Культура (этап G4, #103): сущность с чертами — обычаями. В 0.1 у каждого народа одна культура,
## у общин — доли культур (Community.culture: id → доля), при разделении общины доли наследуются.
## Смешение и изменение культур — в 0.2 (docs/roadmap.md): поэтому доли, а не одно значение.
## Только данные (RefCounted).

var id := 0
var name := ""  # «культура Арвата» — по имени народа
var people_id := 0  # народ, у которого культура появилась
var language_id := ""  # язык культуры (генератор названий, docs/vision.md)
var traits: Array = []  # id черт из data/people/society.json (culture.traits)
var founded_year := 1


func snapshot() -> Dictionary:
	return {"id": id, "name": name, "people": people_id, "traits": traits.duplicate()}

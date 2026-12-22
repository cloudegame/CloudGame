extends RefCounted
## Вера (этап G4, #103): сущность с чертами — главный дух (кого почитают) и обряды. В 0.1 у каждого народа
## одна вера, у общин — доли вер (Community.faith: id → доля), при разделении общины доли наследуются.
## Мутации, расколы и слияние вер — в 0.2 (docs/vision.md, раздел о религиях).
## Только данные (RefCounted).

var id := 0
var name := ""  # «вера в Ораму» — по имени главного духа на языке народа
var spirit_name := ""  # имя главного духа на языке народа
var people_id := 0
var spirit := ""  # id главного духа (faith.spirits)
var rites: Array = []  # id обрядов (faith.rites)
var founded_year := 1


func snapshot() -> Dictionary:
	return {"id": id, "name": name, "people": people_id, "spirit": spirit, "rites": rites.duplicate()}

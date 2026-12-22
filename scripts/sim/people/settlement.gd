extends RefCounted
## Поселение (этап G3, #102): постоянное место общины, которая освоила земледелие и осела.
## Только данные: имя на языке народа, место, поля. Урожай и истощение полей считает People.

var id := 0
var name := ""  # название на языке народа
var community_id := 0  # община, которая здесь живёт
var cell := Vector2i.ZERO
var founded_year := 1
var fertility := 0.5  # среднее плодородие земли вокруг (0…1), как было при основании
var arable := 0  # клеток земли под поля вокруг (не горы, не снег, не пустыня)
var soil := 1.0  # состояние полей 0…1: падает каждый год земледелия без нужной технологии
var alive := true  # false — поселение покинуто (община угасла или ушла, этап G4)
var abandoned_year := 0  # год, когда поселение опустело (0 — живое)
var parent_id := 0  # поселение, из которого пришли основатели (разделение, G4); 0 — основано на месте стоянки


func snapshot() -> Dictionary:
	return {
		"id": id,
		"name": name,
		"community": community_id,
		"x": cell.x,
		"y": cell.y,
		"founded": founded_year,
		"soil": snappedf(soil, 0.01),
		"parent": parent_id,
	}

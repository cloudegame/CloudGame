extends Node
## Точка входа игры. По умолчанию открывается карта мира (версия 0.1).
## Прототип деревни (рынок, сон, вселение) скрыт и запускается только аргументом --prototype:
##   godot --path . -- --prototype
## Лаборатория природы художника (scenes/art_lab.tscn):
##   godot --path . -- --art-lab
## Звуковая лаборатория (scenes/sound_lab.tscn): фоны природы, время суток, погода, шины;
## вторая страница (Tab) — звуки поселений по эпохе и размеру, звуки интерфейса:
##   godot --path . -- --sound-lab [--view=settlements]
## Витрина деталей поселения (scenes/settlement_showcase.tscn):
##   godot --path . -- --showcase
## Витрина графики первых эпох (scenes/early_showcase.tscn): стоянки племени, люди в шкурах, первые земледельцы:
##   godot --path . -- --early [--view=overview|forest|river|steppe|farmers|people|details|fire] [--night]
## Витрина государства вблизи (scenes/state_showcase.tscn): столица за частоколом, дом правителя, капище, знамя, тотем:
##   godot --path . -- --state-showcase [--view=overview|capital|chiefdom|close|shrine|catalog] [--night]
## Лаборатория карты мира художника (scenes/map_lab.tscn): природная и политическая карта, переход к местности:
##   godot --path . -- --map-lab
## Лаборатория интерфейса художника (scenes/ui_lab.tscn): карточки, панели, иконки, гербы на фиктивных данных:
##   godot --path . -- --ui-lab [--view=overview|state|settlement|nature|icons|arms]
##
## Режим скриншотов (см. CLAUDE.md), аргументы после «--»:
##   карта мира:  --screenshot=res://shots/world.png --seed=1 [--continents=4] [--days=40] [--zoom=4] [--center=X,Y]
##                (--center — клетка карты; без него при --zoom камера встаёт на берег возле центра)
##   прототип:    --prototype --screenshot=res://shots/day.png --ticks=60 --seed=1 [--possess]
##   лаборатория: --art-lab --screenshot=res://shots/art_lab.png [--view=water] [--zoom=3] [--center=X,Y]
##   карта (лаб.): --map-lab --screenshot=res://shots/map_world.png [--seed=1] [--zoom=0.2] [--center=X,Y]
##                 [--view=world|mid|political|political_mid|transition|close]
##   звук:        --sound-lab --screenshot=res://shots/sound_lab.png [--biome=swamp] [--hour=22] [--weather=rain]
##                [--view=settlements] [--era=clan|tribe|farmers|copper] [--pop=150] [--zoom=6] [--jobs=herders]
##   первые эпохи: --early --screenshot=res://shots/early.png [--view=forest] [--night] [--zoom=3] [--center=X,Y]
##   государство: --state-showcase --screenshot=res://shots/state.png [--view=capital] [--night] [--zoom=3]
##   витрина:     --showcase --screenshot=res://shots/showcase.png [--view=yard] [--night] [--zoom=3] [--center=X,Y]

const WorldView = preload("res://scripts/view/world_view.gd")
const PROTOTYPE_SCENE := "res://scenes/prototype.tscn"
const ART_LAB_SCENE := "res://scenes/art_lab.tscn"
const SHOWCASE_SCENE := "res://scenes/settlement_showcase.tscn"
const EARLY_SCENE := "res://scenes/early_showcase.tscn"
const STATE_SCENE := "res://scenes/state_showcase.tscn"
const MAP_LAB_SCENE := "res://scenes/map_lab.tscn"
const UI_LAB_SCENE := "res://scenes/ui_lab.tscn"
const SOUND_LAB_SCENE := "res://scenes/sound_lab.tscn"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	# Лаборатория природы художника: отдельная сцена, переходим в неё целиком.
	if "--art-lab" in args:
		get_tree().change_scene_to_file.call_deferred(ART_LAB_SCENE)
		return
	# Витрина деталей поселения художника: тоже отдельная сцена.
	if "--showcase" in args:
		get_tree().change_scene_to_file.call_deferred(SHOWCASE_SCENE)
		return
	# Витрина первых эпох художника.
	if "--early" in args:
		get_tree().change_scene_to_file.call_deferred(EARLY_SCENE)
		return
	# Витрина государства вблизи (этап H).
	if "--state-showcase" in args:
		get_tree().change_scene_to_file.call_deferred(STATE_SCENE)
		return
	# Лаборатория карты мира художника.
	if "--map-lab" in args:
		get_tree().change_scene_to_file.call_deferred(MAP_LAB_SCENE)
		return
	# Лаборатория интерфейса художника.
	if "--ui-lab" in args:
		get_tree().change_scene_to_file.call_deferred(UI_LAB_SCENE)
		return
	# Звуковая лаборатория звукорежиссёра: отдельная сцена.
	if "--sound-lab" in args:
		get_tree().change_scene_to_file.call_deferred(SOUND_LAB_SCENE)
		return
	if "--prototype" in args:
		add_child(load(PROTOTYPE_SCENE).instantiate())
	else:
		add_child(WorldView.new())

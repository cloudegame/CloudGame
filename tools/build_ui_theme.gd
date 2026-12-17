extends SceneTree
## Сохраняет тему интерфейса (scripts/view/ui/ui_theme.gd) в assets/ui/observer_theme.tres.
## Запуск из корня проекта:  godot --headless -s res://tools/build_ui_theme.gd
## Запускать после любой правки ui_theme.gd или текстур интерфейса, файл темы — в коммит.

const UiTheme = preload("res://scripts/view/ui/ui_theme.gd")
const OUT := "res://assets/ui/observer_theme.tres"


func _initialize() -> void:
	var err := ResourceSaver.save(UiTheme.build(), OUT)
	print("тема: %s (%s)" % [OUT, error_string(err)])
	quit(0 if err == OK else 1)

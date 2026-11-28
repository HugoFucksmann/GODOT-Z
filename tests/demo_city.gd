extends SceneTree
## Captura de una ciudad con todo revelado (no es un test):
##   godot --path . -s tests/demo_city.gd --write-movie out/f.png --fixed-fps 30 --quit-after 40

var _game: Node
var _frame := 0

func _initialize() -> void:
	_game = load("res://scenes/game.tscn").instantiate()
	root.add_child(_game)

func _process(_delta: float) -> bool:
	_frame += 1
	var w: World = _game.world
	if _frame == 3:
		_game.paused = true
		w.visible.fill(1)
		w.explored.fill(1)
		w.fog_version += 1
		_game.view.center_on(Vector2(100, 55))
		_game.view._cam.zoom = Vector2(0.75, 0.75)
	if _frame == 4:
		w.visible.fill(1)
	return false

extends SceneTree
## Partida guiada para capturar imágenes (no es un test):
##   godot --path . -s tests/demo_shot.gd --write-movie out/f.png --fixed-fps 30 --quit-after 600

var _game: Node
var _frame := 0

func _initialize() -> void:
	_game = load("res://scenes/game.tscn").instantiate()
	root.add_child(_game)

func _process(_delta: float) -> bool:
	_frame += 1
	var w: World = _game.world
	var v: WorldView = _game.view
	var c := w.grid.central
	if _frame == 5:
		_game.speed = 4.0
		w.reserve["madera"] = 200
		w.reserve["piedra"] = 100
		w.reserve["metal"] = 100
		for a in range(-5, 6):
			for pt in [Vector2i(c.x + a, c.y - 5), Vector2i(c.x + a, c.y + 5), Vector2i(c.x - 5, c.y + a), Vector2i(c.x + 5, c.y + a)]:
				w.cmd_build([], pt, "muro_madera")
		w.cmd_build([0], Vector2i(c.x + 3, c.y + 3), "torre_vigia")
		w.cmd_build([], Vector2i(c.x - 3, c.y - 3), "trampa_pinchos")
	if _frame == 40:
		w.cmd_operate(0, Vector2i(c.x + 3, c.y + 3))
		w.next_wave_t = w.game_time + 0.1
		v.selected = [0, 1]
	return false

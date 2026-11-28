extends SceneTree
## Captura de la fundación de un puesto (no es un test).

var _game: Node
var _frame := 0

func _initialize() -> void:
	_game = load("res://scenes/game.tscn").instantiate()
	root.add_child(_game)

func _process(_delta: float) -> bool:
	_frame += 1
	var w: World = _game.world
	var v: WorldView = _game.view
	if _frame == 3:
		_game.speed = 4.0
		w.swarm.clear()
		w.reserve["madera"] = 100
		w.reserve["piedra"] = 100
		w.reserve["metal"] = 100
		w.cmd_found([0], 0)
		w.cmd_move([1], w.sites[0]["pos"] + Vector2(-3, 2))
		w.explored.fill(1)
	if _frame == 10:
		v.center_on(w.sites[0]["pos"])
		v.selected = [0, 1]
	if _frame == 160 and w.sites[0]["founded"]:
		w.cmd_build([], w.world_cell(w.sites[0]["pos"]) + Vector2i(2, 0), "muro_madera")
		w.cmd_build([], w.world_cell(w.sites[0]["pos"]) + Vector2i(2, 1), "muro_madera")
		w.cmd_build([], w.world_cell(w.sites[0]["pos"]) + Vector2i(-2, 1), "barricada")
	return false

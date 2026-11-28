extends Control
## Menú principal.

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.06)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	vb.grow_horizontal = Control.GROW_DIRECTION_BOTH
	vb.grow_vertical = Control.GROW_DIRECTION_BOTH
	vb.custom_minimum_size = Vector2(380, 0)
	vb.add_theme_constant_override("separation", 14)
	add_child(vb)
	var t := Label.new()
	t.text = "TD-Z"
	t.add_theme_font_size_override("font_size", 72)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(t)
	var s := Label.new()
	s.text = "Defendé tu base. Explorá. Sobreviví."
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.modulate = Color(1, 1, 1, 0.7)
	vb.add_child(s)
	var cont := Button.new()
	cont.text = "Continuar partida"
	cont.custom_minimum_size = Vector2(0, 48)
	cont.disabled = not SaveGame.exists()
	cont.pressed.connect(func():
		SaveGame.load_requested = true
		get_tree().change_scene_to_file("res://scenes/game.tscn"))
	vb.add_child(cont)
	var play := Button.new()
	play.text = "Nueva partida"
	play.custom_minimum_size = Vector2(0, 48)
	play.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/game.tscn"))
	vb.add_child(play)
	var quit := Button.new()
	quit.text = "Salir"
	quit.custom_minimum_size = Vector2(0, 48)
	quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit)
	var tip := Label.new()
	tip.text = "Dentro de la partida apretá H para ver cómo se juega."
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.modulate = Color(1, 1, 1, 0.6)
	vb.add_child(tip)
	(cont if SaveGame.exists() else play).grab_focus()

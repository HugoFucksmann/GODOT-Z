extends SceneTree
## Simulación larga sin jugador: sirve para ver estabilidad y rendimiento del core.
##   godot --headless --path . -s tests/soak.gd

func _init() -> void:
	var data := DataLoader.load_all()
	for seed_value in [1, 2]:
		var w := World.new(data, seed_value)
		var c := w.grid.central
		# Un jugador mínimo: tapa los huecos del anillo y sale a nada.
		for a in range(-5, 6):
			for pt in [Vector2i(c.x + a, c.y - 5), Vector2i(c.x + a, c.y + 5), Vector2i(c.x - 5, c.y + a), Vector2i(c.x + 5, c.y + a)]:
				w.cmd_build([], pt, "barricada")
		var total := 0.0
		var worst := 0.0
		var ticks := 0
		var max_zombies := 0
		while not w.is_over and w.game_time < 20.0 * 60.0:
			var t0 := Time.get_ticks_usec()
			w.tick()
			var ms := (Time.get_ticks_usec() - t0) / 1000.0
			total += ms
			worst = maxf(worst, ms)
			ticks += 1
			max_zombies = maxi(max_zombies, w.swarm.count)
		print("semilla %d: terminó=%s (%s) a los %.0f s, oleadas=%d, abatidos=%d (trampas=%d), expl=%.1f%%, pts=%.0f, tick medio %.2f ms, peor %.2f ms, máx zombies %d" % [
			seed_value, w.is_over, w.over_reason, w.game_time, w.wave_n, w.swarm.kills, w.swarm.trap_kills, w.explored_percent(), w.progress(), total / ticks, worst, max_zombies])
	quit()

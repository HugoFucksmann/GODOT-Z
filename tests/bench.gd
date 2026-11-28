extends SceneTree
## Benchmark del core sin UI: CostField.recompute + 1000 zombies durante 300 ticks.
##   godot --headless --path . -s tests/bench.gd

func _init() -> void:
	var data := DataLoader.load_all()
	var w := World.new(data, 123, false, false)
	var c := w.grid.central
	for x in range(c.x - 10, c.x + 11):
		if x != c.x:
			w.grid.place(Vector2i(x, c.y - 8), "muro_madera")
			w.grid.place(Vector2i(x, c.y + 8), "muro_madera")
	var t0 := Time.get_ticks_usec()
	for _k in 20:
		w.field.recompute(w.grid, 10.0, 1.0)
	var field_ms := float(Time.get_ticks_usec() - t0) / 20000.0

	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for k in 1000:
		var ang := rng.randf() * TAU
		var rad := rng.randf_range(28.0, 55.0)
		var p := Vector2(c) + Vector2(cos(ang), sin(ang)) * rad
		w.swarm.add("corredor" if k % 4 == 0 else "caminante", p, ZombieSwarm.Mode.WAVE)

	var s0 := Time.get_ticks_usec()
	for _t in 300:
		w.tick()
	var step_ms := float(Time.get_ticks_usec() - s0) / 300000.0

	var q0 := Time.get_ticks_usec()
	var q_hits := 0
	for k in 500:
		var q_pos := Vector2(c) + Vector2(float(k % 20) - 10.0, float((k / 20) % 20) - 10.0)
		if w.swarm.nearest_uid(q_pos, 14.0) >= 0:
			q_hits += 1
		if WorldCombat.nearest_visible_zombie(w, q_pos, 14.0) >= 0:
			q_hits += 1
	var query_us := float(Time.get_ticks_usec() - q0) / 1000.0

	var f0 := Time.get_ticks_usec()
	var ch := w.chars[0]
	for k in 200:
		ch.pos = Vector2(c.x + (k % 12) - 6, c.y + ((k / 12) % 8) - 4)
		w._update_fog()
	var fog_ms := float(Time.get_ticks_usec() - f0) / 200000.0

	print("CostField.recompute promedio: %.2f ms" % field_ms)
	print("World.tick (1000 zombies) promedio: %.2f ms (presupuesto 33.3 ms)" % step_ms)
	print("Consultas espaciales x1000 promedio: %.3f us (hits=%d)" % [query_us, q_hits])
	print("World._update_fog incremental promedio: %.3f ms" % fog_ms)
	quit(0)

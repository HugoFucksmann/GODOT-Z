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
	print("CostField.recompute promedio: %.2f ms" % field_ms)
	print("World.tick (1000 zombies) promedio: %.2f ms (presupuesto 33.3 ms)" % step_ms)
	quit(0)

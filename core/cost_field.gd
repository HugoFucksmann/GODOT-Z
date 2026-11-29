class_name CostField
extends RefCounted
## Mapa de costos compartido hacia los personajes del jugador (decisiones 40 y 42), limitado a una
## ventana alrededor de la central: fuera de ella no se construye, así que el terreno es abierto.
## Tile libre = 1. Pieza que bloquea = 1 + vida / danio_referencia * factor_romper.
## Terreno bloqueado (agua o paredes de edificio) es infranqueable.

const SQRT2 := 1.4142135
const DX := [1, -1, 0, 0, 1, 1, -1, -1]
const DY := [0, 0, 1, -1, 1, -1, 1, -1]

var ox := 0               # esquina de la ventana (coordenadas del mundo)
var oy := 0
var size_w := 0
var size_h := 0
var dist := PackedFloat32Array()   # indexado en la ventana
var next_cell := PackedInt32Array() # índice global del mejor vecino por celda
var version := -1
var last_ms := 0.0
var _heap := MinHeap.new()
var _tile_cost := PackedFloat32Array()

func setup(grid: Grid, margin: int) -> void:
	setup_at(grid, grid.central, int(ceil(grid.build_radius)) + margin)

func setup_at(grid: Grid, center: Vector2i, half: int) -> void:
	ox = maxi(center.x - half, 0)
	oy = maxi(center.y - half, 0)
	size_w = mini(center.x + half, grid.width - 1) - ox + 1
	size_h = mini(center.y + half, grid.height - 1) - oy + 1
	dist.resize(size_w * size_h)
	next_cell.resize(size_w * size_h)
	next_cell.fill(-1)
	_tile_cost.resize(size_w * size_h)

func in_window(x: int, y: int) -> bool:
	return x >= ox and y >= oy and x < ox + size_w and y < oy + size_h

func distance_at(x: int, y: int) -> float:
	if not in_window(x, y):
		return INF
	return dist[(y - oy) * size_w + (x - ox)]

## `goal_cells`: índices GLOBALES de las celdas objetivo (p. ej. donde están los personajes).
## Si `use_central` es true, la central también es objetivo (modo clásico, usado por tests).
## Sin ningún objetivo dentro de la ventana el campo queda en INF y la horda usa persecución directa.
func recompute(grid: Grid, break_damage_ref: float, factor_romper: float, goal_cells: PackedInt32Array = PackedInt32Array(), use_central: bool = true) -> void:
	var t0 := Time.get_ticks_usec()
	var w := size_w
	var h := size_h
	dist.fill(INF)
	var k := factor_romper / break_damage_ref
	var blocks := grid.blocks
	var terrain := grid.terrain
	var hp := grid.hp
	var gw := grid.width
	for ly in h:
		var grow := (ly + oy) * gw + ox
		var lrow := ly * w
		for lx in w:
			var gi := grow + lx
			var t := terrain[gi]
			if t == Grid.TERRAIN_WATER or t == Grid.TERRAIN_WALL:
				_tile_cost[lrow + lx] = INF
			else:
				_tile_cost[lrow + lx] = 1.0 + hp[gi] * k if blocks[gi] == 1 else 1.0
	_heap.clear()
	if use_central:
		var src := (grid.central.y - oy) * w + (grid.central.x - ox)
		dist[src] = 0.0
		_heap.push(0.0, src)
	for gc in goal_cells:
		var gx := gc % gw
		var gy := int(gc / gw)
		if not in_window(gx, gy):
			continue
		var gs := (gy - oy) * w + (gx - ox)
		if _tile_cost[gs] == INF:
			continue
		dist[gs] = 0.0
		_heap.push(0.0, gs)
	while _heap.size > 0:
		var u := _heap.pop()
		var du := _heap.last_key
		if du > dist[u]:
			continue
		var ux := u % w
		var uy := int(u / w)
		var gx0 := ux + ox
		var gy0 := uy + oy
		var ug := gy0 * gw + gx0
		for d in 8:
			var dx: int = DX[d]
			var dy: int = DY[d]
			var nx := ux + dx
			var ny := uy + dy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ng := (ny + oy) * gw + nx + ox
			var nt := terrain[ng]
			if nt == Grid.TERRAIN_WATER or nt == Grid.TERRAIN_WALL:
				continue
			var step := 1.0
			if d >= 4:
				# Diagonal: sin cortar esquinas ni entrar/salir de una pieza que bloquea o terreno bloqueado.
				var g1 := gy0 * gw + nx + ox
				var g2 := (ny + oy) * gw + gx0
				if blocks[ug] == 1 or blocks[ng] == 1 or blocks[g1] == 1 or blocks[g2] == 1:
					continue
				var t1 := terrain[g1]
				var t2 := terrain[g2]
				if t1 == Grid.TERRAIN_WATER or t1 == Grid.TERRAIN_WALL or t2 == Grid.TERRAIN_WATER or t2 == Grid.TERRAIN_WALL:
					continue
				step = SQRT2
			var v := ny * w + nx
			var nd := du + _tile_cost[v] * step
			if nd < dist[v]:
				dist[v] = nd
				_heap.push(nd, v)
	# Precomputar el mejor vecino global por celda para consultas O(1) de la horda.
	if next_cell.size() != w * h:
		next_cell.resize(w * h)
	next_cell.fill(-1)
	for ly in h:
		var gy := ly + oy
		var lrow := ly * w
		var grow := gy * gw + ox
		for lx in w:
			var here := lrow + lx
			var best_d: float = dist[here]
			if best_d == INF:
				continue
			var best := -1
			var gx := lx + ox
			var hg := grow + lx
			for d in 8:
				var nx: int = lx + DX[d]
				var ny: int = ly + DY[d]
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var nd: float = dist[ny * w + nx]
				if nd >= best_d:
					continue
				var ngx := nx + ox
				var ngy := ny + oy
				var ng := ngy * gw + ngx
				var nt := terrain[ng]
				if nt == Grid.TERRAIN_WATER or nt == Grid.TERRAIN_WALL:
					continue
				if d >= 4:
					var g1 := gy * gw + ngx
					var g2 := ngy * gw + gx
					if blocks[hg] == 1 or blocks[ng] == 1 or blocks[g1] == 1 or blocks[g2] == 1:
						continue
					var t1 := terrain[g1]
					var t2 := terrain[g2]
					if t1 == Grid.TERRAIN_WATER or t1 == Grid.TERRAIN_WALL or t2 == Grid.TERRAIN_WATER or t2 == Grid.TERRAIN_WALL:
						continue
				best_d = nd
				best = ng
			next_cell[here] = best
	version = grid.version
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0

## Índice GLOBAL del vecino de menor costo al que se puede ir desde (x, y), o -1
## (fuera de la ventana o sin vecino mejor).
func best_neighbor(grid: Grid, x: int, y: int) -> int:
	if not in_window(x, y):
		return -1
	var lx := x - ox
	var ly := y - oy
	var here := ly * size_w + lx
	if version == grid.version and next_cell.size() == size_w * size_h:
		return next_cell[here]
	var gw := grid.width
	var best := -1
	var best_d: float = dist[here]
	var blocks := grid.blocks
	var terrain := grid.terrain
	var hg := y * gw + x
	for d in 8:
		var nx: int = lx + DX[d]
		var ny: int = ly + DY[d]
		if nx < 0 or ny < 0 or nx >= size_w or ny >= size_h:
			continue
		var nd: float = dist[ny * size_w + nx]
		if nd >= best_d:
			continue
		var gx := nx + ox
		var gy := ny + oy
		var ng := gy * gw + gx
		var nt := terrain[ng]
		if nt == Grid.TERRAIN_WATER or nt == Grid.TERRAIN_WALL:
			continue
		if d >= 4:
			var g1 := y * gw + gx
			var g2 := gy * gw + x
			if blocks[hg] == 1 or blocks[ng] == 1 or blocks[g1] == 1 or blocks[g2] == 1:
				continue
			var t1 := terrain[g1]
			var t2 := terrain[g2]
			if t1 == Grid.TERRAIN_WATER or t1 == Grid.TERRAIN_WALL or t2 == Grid.TERRAIN_WATER or t2 == Grid.TERRAIN_WALL:
				continue
		best_d = nd
		best = ng
	return best

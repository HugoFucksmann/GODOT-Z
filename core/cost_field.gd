class_name CostField
extends RefCounted
## Mapa de costos compartido desde la base central (decisiones 40 y 42), limitado a una ventana
## alrededor de la central: fuera de ella no se construye, así que el terreno es abierto.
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
var version := -1
var last_ms := 0.0
var _heap := MinHeap.new()
var _tile_cost := PackedFloat32Array()

func setup(grid: Grid, margin: int) -> void:
	var half := int(ceil(grid.build_radius)) + margin
	ox = maxi(grid.central.x - half, 0)
	oy = maxi(grid.central.y - half, 0)
	size_w = mini(grid.central.x + half, grid.width - 1) - ox + 1
	size_h = mini(grid.central.y + half, grid.height - 1) - oy + 1
	dist.resize(size_w * size_h)
	_tile_cost.resize(size_w * size_h)

func in_window(x: int, y: int) -> bool:
	return x >= ox and y >= oy and x < ox + size_w and y < oy + size_h

func distance_at(x: int, y: int) -> float:
	if not in_window(x, y):
		return INF
	return dist[(y - oy) * size_w + (x - ox)]

func recompute(grid: Grid, break_damage_ref: float, factor_romper: float) -> void:
	var t0 := Time.get_ticks_usec()
	var w := size_w
	var h := size_h
	dist.fill(INF)
	var k := factor_romper / break_damage_ref
	var blocks := grid.blocks
	var hp := grid.hp
	var gw := grid.width
	for ly in h:
		var grow := (ly + oy) * gw + ox
		for lx in w:
			var gi := grow + lx
			if grid.is_terrain_blocked(gi):
				_tile_cost[ly * w + lx] = INF
			else:
				_tile_cost[ly * w + lx] = 1.0 + hp[gi] * k if blocks[gi] == 1 else 1.0
	_heap.clear()
	var src := (grid.central.y - oy) * w + (grid.central.x - ox)
	dist[src] = 0.0
	_heap.push(0.0, src)
	while _heap.size > 0:
		var u := _heap.pop()
		var du := _heap.last_key
		if du > dist[u]:
			continue
		var ux := u % w
		var uy := u / w
		var ug := (uy + oy) * gw + ux + ox
		for d in 8:
			var dx: int = DX[d]
			var dy: int = DY[d]
			var nx := ux + dx
			var ny := uy + dy
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ng := (ny + oy) * gw + nx + ox
			if grid.is_terrain_blocked(ng):
				continue
			var step := 1.0
			if d >= 4:
				# Diagonal: sin cortar esquinas ni entrar/salir de una pieza que bloquea o terreno bloqueado.
				var g1 := (uy + oy) * gw + nx + ox
				var g2 := (ny + oy) * gw + ux + ox
				if blocks[ug] == 1 or blocks[ng] == 1 or blocks[g1] == 1 or blocks[g2] == 1:
					continue
				if grid.is_terrain_blocked(g1) or grid.is_terrain_blocked(g2):
					continue
				step = SQRT2
			var v := ny * w + nx
			var nd := du + _tile_cost[v] * step
			if nd < dist[v]:
				dist[v] = nd
				_heap.push(nd, v)
	version = grid.version
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0

## Índice GLOBAL del vecino de menor costo al que se puede ir desde (x, y), o -1
## (fuera de la ventana o sin vecino mejor).
func best_neighbor(grid: Grid, x: int, y: int) -> int:
	if not in_window(x, y):
		return -1
	var gw := grid.width
	var lx := x - ox
	var ly := y - oy
	var here := ly * size_w + lx
	var best := -1
	var best_d: float = dist[here]
	var blocks := grid.blocks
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
		if grid.is_terrain_blocked(ng):
			continue
		if d >= 4:
			var g1 := y * gw + gx
			var g2 := gy * gw + x
			if blocks[hg] == 1 or blocks[ng] == 1 or blocks[g1] == 1 or blocks[g2] == 1:
				continue
			if grid.is_terrain_blocked(g1) or grid.is_terrain_blocked(g2):
				continue
		best_d = nd
		best = ng
	return best

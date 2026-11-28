class_name MinHeap
extends RefCounted
## Heap binario mínimo (clave float, valor int) para Dijkstra.

var keys := PackedFloat32Array()
var vals := PackedInt32Array()
var size := 0
var last_key := 0.0

func clear() -> void:
	size = 0

func push(k: float, v: int) -> void:
	if size == keys.size():
		var n := maxi(64, size * 2)
		keys.resize(n)
		vals.resize(n)
	var i := size
	size += 1
	while i > 0:
		var p := (i - 1) >> 1
		if keys[p] <= k:
			break
		keys[i] = keys[p]
		vals[i] = vals[p]
		i = p
	keys[i] = k
	vals[i] = v

func pop() -> int:
	var top := vals[0]
	last_key = keys[0]
	size -= 1
	if size > 0:
		var k := keys[size]
		var v := vals[size]
		var i := 0
		while true:
			var c := i * 2 + 1
			if c >= size:
				break
			if c + 1 < size and keys[c + 1] < keys[c]:
				c += 1
			if keys[c] >= k:
				break
			keys[i] = keys[c]
			vals[i] = vals[c]
			i = c
		keys[i] = k
		vals[i] = v
	return top

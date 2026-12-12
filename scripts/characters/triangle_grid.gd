class_name TriangleGrid
extends RefCounted
## Uniform-grid ray queries over a triangle soup for runtime garment clearance.

const EDGE_TOLERANCE := 1.0e-6
const MAX_CELLS_VISITED := 512
var last_normal := Vector3.ZERO
var _faces := PackedVector3Array()
var _cells: Dictionary = {}
var _cell_size := 0.012
var _inverse_cell := 1.0 / 0.012


static func create(faces: PackedVector3Array, cell_size: float = 0.012) -> TriangleGrid:
	var grid := TriangleGrid.new()
	grid._cell_size = cell_size
	grid._inverse_cell = 1.0 / cell_size
	grid._faces = faces
	for triangle in range(floori(float(faces.size()) / 3.0)):
		var a := faces[triangle * 3]
		var b := faces[triangle * 3 + 1]
		var c := faces[triangle * 3 + 2]
		var low := a.min(b).min(c)
		var high := a.max(b).max(c)
		var lo := Vector3i(floori(low.x * grid._inverse_cell), floori(low.y * grid._inverse_cell), floori(low.z * grid._inverse_cell))
		var hi := Vector3i(floori(high.x * grid._inverse_cell), floori(high.y * grid._inverse_cell), floori(high.z * grid._inverse_cell))
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				for z in range(lo.z, hi.z + 1):
					var key := Vector3i(x, y, z)
					var members: PackedInt32Array = grid._cells.get(key, PackedInt32Array())
					members.append(triangle)
					grid._cells[key] = members
	return grid


func is_empty() -> bool:
	return _faces.is_empty()


func first_hit(begin: Vector3, end: Vector3, reference: Vector3 = Vector3.ZERO, min_agreement: float = -2.0) -> float:
	var direction := end - begin
	var cell := Vector3i(floori(begin.x * _inverse_cell), floori(begin.y * _inverse_cell), floori(begin.z * _inverse_cell))
	var step := Vector3i(_sign(direction.x), _sign(direction.y), _sign(direction.z))
	var t_max := Vector3(
		_first_boundary(begin.x, direction.x, cell.x),
		_first_boundary(begin.y, direction.y, cell.y),
		_first_boundary(begin.z, direction.z, cell.z))
	var t_delta := Vector3(
		INF if direction.x == 0.0 else _cell_size / absf(direction.x),
		INF if direction.y == 0.0 else _cell_size / absf(direction.y),
		INF if direction.z == 0.0 else _cell_size / absf(direction.z))
	var best := INF
	var best_normal := Vector3.ZERO
	for _visited in range(MAX_CELLS_VISITED):
		if _cells.has(cell):
			var members: PackedInt32Array = _cells[cell]
			for triangle in members:
				var a := _faces[triangle * 3]
				var b := _faces[triangle * 3 + 1]
				var c := _faces[triangle * 3 + 2]
				var hit := _intersect(begin, direction, a, b, c)
				if hit < 0.0 or hit >= best:
					continue
				var outward := (c - a).cross(b - a)
				if min_agreement > -2.0 and outward.dot(reference) < min_agreement * outward.length():
					continue
				best = hit
				best_normal = outward.normalized()
		var leaves_at := minf(t_max.x, minf(t_max.y, t_max.z))
		if best <= leaves_at or leaves_at > 1.0:
			break
		if t_max.x <= t_max.y and t_max.x <= t_max.z:
			cell.x += step.x
			t_max.x += t_delta.x
		elif t_max.y <= t_max.z:
			cell.y += step.y
			t_max.y += t_delta.y
		else:
			cell.z += step.z
			t_max.z += t_delta.z
	last_normal = best_normal
	return best if best <= 1.0 else -1.0


func nearest_signed(point: Vector3, radius: float) -> float:
	var low := point - Vector3(radius, radius, radius)
	var high := point + Vector3(radius, radius, radius)
	var best := INF
	var best_signed := INF
	var best_normal := Vector3.ZERO
	for x in range(floori(low.x * _inverse_cell), floori(high.x * _inverse_cell) + 1):
		for y in range(floori(low.y * _inverse_cell), floori(high.y * _inverse_cell) + 1):
			for z in range(floori(low.z * _inverse_cell), floori(high.z * _inverse_cell) + 1):
				var key := Vector3i(x, y, z)
				if not _cells.has(key):
					continue
				var members: PackedInt32Array = _cells[key]
				for triangle in members:
					var a := _faces[triangle * 3]
					var b := _faces[triangle * 3 + 1]
					var c := _faces[triangle * 3 + 2]
					var closest := closest_point(point, a, b, c)
					var distance := point.distance_to(closest)
					if distance >= best or distance > radius:
						continue
					var outward := (c - a).cross(b - a)
					if outward.length_squared() < 1.0e-24:
						continue
					best = distance
					best_normal = outward.normalized()
					best_signed = distance if (point - closest).dot(best_normal) >= 0.0 else -distance
	last_normal = best_normal
	return best_signed


static func closest_point(point: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var ab := b - a
	var ac := c - a
	var ap := point - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return a
	var bp := point - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return b
	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		return a + ab * (d1 / (d1 - d3))
	var cp := point - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return c
	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		return a + ac * (d2 / (d2 - d6))
	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		return b + (c - b) * ((d4 - d3) / ((d4 - d3) + (d5 - d6)))
	var denominator := 1.0 / (va + vb + vc)
	return a + ab * (vb * denominator) + ac * (vc * denominator)


func _first_boundary(origin: float, direction: float, cell: int) -> float:
	if direction == 0.0:
		return INF
	var boundary := float(cell + (1 if direction > 0.0 else 0)) * _cell_size
	return (boundary - origin) / direction


static func _sign(value: float) -> int:
	return 1 if value > 0.0 else (-1 if value < 0.0 else 0)


static func _intersect(origin: Vector3, direction: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var edge1 := b - a
	var edge2 := c - a
	var p := direction.cross(edge2)
	var determinant := edge1.dot(p)
	if absf(determinant) < 1.0e-18:
		return -1.0
	var inverse := 1.0 / determinant
	var offset := origin - a
	var u := offset.dot(p) * inverse
	if u < -EDGE_TOLERANCE or u > 1.0 + EDGE_TOLERANCE:
		return -1.0
	var q := offset.cross(edge1)
	var v := direction.dot(q) * inverse
	if v < -EDGE_TOLERANCE or u + v > 1.0 + EDGE_TOLERANCE:
		return -1.0
	var t := edge2.dot(q) * inverse
	return t if t >= 0.0 and t <= 1.0 else -1.0

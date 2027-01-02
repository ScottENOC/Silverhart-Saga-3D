class_name AraRuntimeProjection
extends RefCounted
## Native port of the TypeScript projected-patch helpers in garments/project.ts.
## All coordinates remain in Ara XYZ decimetres until the mesh attachment adapter.

const CELL_SIZE := 0.15 # cm(1.5), in decimetres.


static func build_caster(surface: Dictionary, direction: String, keep_faces: PackedInt32Array = PackedInt32Array()) -> Dictionary:
	if not ["front", "back", "below", "above"].has(direction):
		return _failure("Unsupported garment projection direction: " + direction)
	var positions: PackedFloat32Array = surface.get("coords", surface.get("positions", PackedFloat32Array()))
	var face_sizes: PackedByteArray = surface.get("face_sizes", surface.get("faceSizes", PackedByteArray()))
	var face_verts: PackedInt32Array = surface.get("face_verts", surface.get("faceVerts", PackedInt32Array()))
	if face_sizes.is_empty() or _sum(face_sizes) != face_verts.size() or positions.size() % 3 != 0:
		return _failure("Projection caster received inconsistent body topology.")
	var axes := [0, 1, 2] if direction == "front" or direction == "back" else [0, 2, 1]
	var u_axis: int = axes[0]
	var w_axis: int = axes[1]
	var depth_axis: int = axes[2]
	var sign := 1.0 if direction == "front" or direction == "above" else -1.0
	var allowed: Dictionary = {}
	for face in keep_faces:
		allowed[int(face)] = true
	var restrict := not keep_faces.is_empty()
	var triangles: Array[Dictionary] = []
	var cells: Dictionary = {}
	var cursor := 0
	for face in range(face_sizes.size()):
		var count := int(face_sizes[face])
		if not restrict or allowed.has(face):
			var first := int(face_verts[cursor])
			for corner in range(1, count - 1):
				var a := _point(positions, first)
				var b := _point(positions, int(face_verts[cursor + corner]))
				var c := _point(positions, int(face_verts[cursor + corner + 1]))
				var id := triangles.size()
				triangles.append({"a": a, "b": b, "c": c, "face": face})
				var low_u := floori(minf(a[u_axis], minf(b[u_axis], c[u_axis])) / CELL_SIZE)
				var high_u := floori(maxf(a[u_axis], maxf(b[u_axis], c[u_axis])) / CELL_SIZE)
				var low_w := floori(minf(a[w_axis], minf(b[w_axis], c[w_axis])) / CELL_SIZE)
				var high_w := floori(maxf(a[w_axis], maxf(b[w_axis], c[w_axis])) / CELL_SIZE)
				for x in range(low_u, high_u + 1):
					for y in range(low_w, high_w + 1):
						var key := "%d,%d" % [x, y]
						if not cells.has(key):
							cells[key] = []
						cells[key].append(id)
		cursor += count
	return {"ok": true, "caster": {"direction": direction, "u_axis": u_axis, "w_axis": w_axis, "depth_axis": depth_axis, "sign": sign, "triangles": triangles, "cells": cells}}


static func hit(caster: Dictionary, a: float, b: float) -> Dictionary:
	var direction: String = caster.get("direction", "front")
	var u_axis := int(caster.u_axis)
	var w_axis := int(caster.w_axis)
	var depth_axis := int(caster.depth_axis)
	var key := "%d,%d" % [floori(a / CELL_SIZE), floori(b / CELL_SIZE)]
	var candidates: Array = caster.cells.get(key, [])
	var best: Dictionary = {}
	var best_score := -INF
	for id in candidates:
		var tri: Dictionary = caster.triangles[id]
		var pa: Vector3 = tri.a
		var pb: Vector3 = tri.b
		var pc: Vector3 = tri.c
		var ax := pa[u_axis]
		var ay := pa[w_axis]
		var bx := pb[u_axis]
		var by := pb[w_axis]
		var cx := pc[u_axis]
		var cy := pc[w_axis]
		var denominator := (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
		if absf(denominator) < 1.0e-12:
			continue
		var l1 := ((by - cy) * (a - cx) + (cx - bx) * (b - cy)) / denominator
		var l2 := ((cy - ay) * (a - cx) + (ax - cx) * (b - cy)) / denominator
		var l3 := 1.0 - l1 - l2
		if l1 < -1.0e-6 or l2 < -1.0e-6 or l3 < -1.0e-6:
			continue
		var depth := l1 * pa[depth_axis] + l2 * pb[depth_axis] + l3 * pc[depth_axis]
		var score := depth * float(caster.sign)
		if score <= best_score:
			continue
		best_score = score
		var point := Vector3.ZERO
		point[u_axis] = a
		point[w_axis] = b
		point[depth_axis] = depth
		var normal := (pb - pa).cross(pc - pa).normalized()
		var toward := normal.z if direction == "front" else -normal.z if direction == "back" else normal.y if direction == "above" else -normal.y
		if toward < 0.0:
			normal = -normal
		best = {"p": point, "n": normal, "face": int(tri.face)}
	return best


static func lift_grid(grid: Array, offset: float, outward: Variant, smooth: int = 2) -> Array:
	if grid.size() < 2 or grid[0].size() < 2:
		return []
	var rows := grid.size()
	var columns: int = grid[0].size()
	var points: Array = []
	for row in grid:
		if row.size() != columns:
			return []
		var copied: Array[Vector3] = []
		for point in row:
			copied.append(point)
		points.append(copied)
	var boundary: Array[Vector2i] = []
	for j in range(columns):
		boundary.append(Vector2i(0, j))
	for i in range(1, rows):
		boundary.append(Vector2i(i, columns - 1))
	for j in range(columns - 2, -1, -1):
		boundary.append(Vector2i(rows - 1, j))
	for i in range(rows - 2, 0, -1):
		boundary.append(Vector2i(i, 0))
	var corners := {"0,0": true, "0,%d" % (columns - 1): true, "%d,%d" % [rows - 1, columns - 1]: true, "%d,0" % (rows - 1): true}
	if smooth > 0:
		for iteration in range(6):
			var old: Array = []
			for coordinate in boundary:
				old.append(points[coordinate.x][coordinate.y])
			for k in range(boundary.size()):
				var coordinate: Vector2i = boundary[k]
				if corners.has("%d,%d" % [coordinate.x, coordinate.y]):
					continue
				var previous: Vector3 = old[(k - 1 + old.size()) % old.size()]
				var following: Vector3 = old[(k + 1) % old.size()]
				points[coordinate.x][coordinate.y] = old[k] * 0.5 + (previous + following) * 0.25
	for iteration in range(smooth):
		var next: Array = []
		for i in range(rows):
			next.append(points[i].duplicate())
		for i in range(1, rows - 1):
			for j in range(1, columns - 1):
				var q: Vector3 = points[i][j] * 0.5 + (points[i - 1][j] + points[i + 1][j] + points[i][j - 1] + points[i][j + 1]) * 0.125
				var original: Vector3 = grid[i][j]
				var out_axis := _outward_at(outward, i, j)
				var under := (original - q).dot(out_axis)
				next[i][j] = q + out_axis * under if under > 0.0 else q
		points = next
	var output: Array = []
	for i in range(rows):
		var row: Array[Vector3] = []
		for j in range(columns):
			var before_u: Vector3 = points[maxi(0, i - 1)][j]
			var after_u: Vector3 = points[mini(rows - 1, i + 1)][j]
			var before_v: Vector3 = points[i][maxi(0, j - 1)]
			var after_v: Vector3 = points[i][mini(columns - 1, j + 1)]
			var normal := (after_v - before_v).cross(after_u - before_u)
			var out_axis := _outward_at(outward, i, j)
			if normal.length() < 1.0e-9:
				normal = out_axis
			else:
				normal = normal.normalized()
				if normal.dot(out_axis) < 0.0:
					normal = -normal
			if normal.dot(out_axis) < 0.25:
				normal = (normal + out_axis).normalized()
			row.append(points[i][j] + normal * offset)
		output.append(row)
	return output


static func grid_mesh(grid: Array, tile: float, reverse_winding: bool = false) -> Dictionary:
	if grid.size() < 2 or grid[0].size() < 2 or tile <= 0.0:
		return _failure("Projected garment grid requires at least two rows and columns and a positive tile size.")
	var rows := grid.size()
	var columns: int = grid[0].size()
	for row in grid:
		if row.size() != columns:
			return _failure("Projected garment grid has inconsistent row lengths.")
	var positions := PackedFloat32Array()
	var uvs := PackedFloat32Array()
	var uv_lookup: Dictionary = {}
	var uv_indices := PackedInt32Array()
	var u_at: Array = []
	var v_at: Array = []
	for i in range(rows):
		var row: Array[float] = [0.0]
		for j in range(1, columns):
			row.append(row[j - 1] + (grid[i][j] - grid[i][j - 1]).length() * 0.1)
		u_at.append(row)
	for j in range(columns):
		var column: Array[float] = [0.0]
		for i in range(1, rows):
			column.append(column[i - 1] + (grid[i][j] - grid[i - 1][j]).length() * 0.1)
		v_at.append(column)
	for i in range(rows):
		for j in range(columns):
			var point: Vector3 = grid[i][j]
			positions.append_array(PackedFloat32Array([point.x, point.y, point.z]))
			uv_indices.append(_uv_index(uvs, uv_lookup, Vector2(u_at[i][j] / tile, v_at[j][i] / tile)))
	var sizes := PackedByteArray()
	var verts := PackedInt32Array()
	var face_uvs := PackedInt32Array()
	for i in range(rows - 1):
		for j in range(columns - 1):
			var quad := [i * columns + j, i * columns + j + 1, (i + 1) * columns + j + 1, (i + 1) * columns + j]
			if reverse_winding:
				quad = [quad[0], quad[3], quad[2], quad[1]]
			sizes.append(4)
			for index in quad:
				verts.append(index)
				face_uvs.append(uv_indices[index])
	return {"ok": true, "mesh": {"positions": positions, "face_sizes": sizes, "face_verts": verts, "face_uvs": face_uvs, "uvs": uvs}}


static func grid_outline(grid: Array) -> Array[Vector3]:
	var output: Array[Vector3] = []
	if grid.is_empty() or grid[0].is_empty():
		return output
	var rows := grid.size()
	var columns: int = grid[0].size()
	for j in range(columns):
		output.append(grid[0][j])
	for i in range(1, rows):
		output.append(grid[i][columns - 1])
	for j in range(columns - 2, -1, -1):
		output.append(grid[rows - 1][j])
	for i in range(rows - 2, 0, -1):
		output.append(grid[i][0])
	return output


static func _outward_at(outward: Variant, row: int, column: int) -> Vector3:
	if outward is Callable:
		return outward.call(row, column)
	var direction: Vector3 = outward
	return direction.normalized()


static func _uv_index(uvs: PackedFloat32Array, lookup: Dictionary, uv: Vector2) -> int:
	var key := "%d,%d" % [roundi(uv.x * 100000.0), roundi(uv.y * 100000.0)]
	if lookup.has(key):
		return int(lookup[key])
	var index := uvs.size() / 2
	uvs.append(uv.x)
	uvs.append(uv.y)
	lookup[key] = index
	return index


static func _point(positions: PackedFloat32Array, index: int) -> Vector3:
	var offset := index * 3
	return Vector3(positions[offset], positions[offset + 1], positions[offset + 2])


static func _sum(values: PackedByteArray) -> int:
	var total := 0
	for value in values:
		total += int(value)
	return total


static func _failure(message: String) -> Dictionary:
	return {"ok": false, "error": message}

extends RefCounted
## Earth moved between a raised polygon and a lowered one.
## The platform rises by one spearman (2 * half_height) and falls away outside at 45°.
## The pit is unchanged outside its polygon; the 45° slope runs inward from the edge.

const SPEARMAN_HEIGHT := 22.0

static func raise_added(poly: PackedVector2Array, point: Vector2, height: float = SPEARMAN_HEIGHT) -> float:
	if poly.size() < 3 or height <= 0.0:
		return 0.0
	var dist := boundary_distance(poly, point)
	if dist >= height and not contains(poly, point):
		return 0.0
	if contains(poly, point) or dist <= 0.001:
		return height
	return maxf(0.0, height - dist)

static func lower_removed(poly: PackedVector2Array, point: Vector2, depth: float) -> float:
	if poly.size() < 3 or depth <= 0.0:
		return 0.0
	if not contains(poly, point):
		return 0.0
	return minf(depth, boundary_distance(poly, point))

## Smallest pit depth whose removed earth covers the platform, including its outer skirt.
## ok is false when even the deepest 45° pit is short.
static func solve(raise: PackedVector2Array, lower: PackedVector2Array, cols: int, rows: int, step: float) -> Dictionary:
	var fail := {"ok": false, "depth": 0.0, "raise_volume": 0.0, "lower_volume": 0.0, "reason": "The pit is too small."}
	var has_raise := raise.size() >= 3
	var has_lower := lower.size() >= 3
	if (not has_raise and not has_lower) or cols < 2 or rows < 2 or step <= 0.0:
		return fail
	var cell := step * step
	var raise_volume := 0.0
	if has_raise:
		var raise_box := _clamp_box(_bounds(raise, SPEARMAN_HEIGHT, step), cols, rows)
		for j in range(int(raise_box.j0), int(raise_box.j1) + 1):
			var z := float(j) * step
			for i in range(int(raise_box.i0), int(raise_box.i1) + 1):
				raise_volume += raise_added(raise, Vector2(float(i) * step, z)) * cell
		if raise_volume <= 0.0:
			return fail
		if not has_lower:
			return {
				"ok": true,
				"depth": 0.0,
				"raise_volume": raise_volume,
				"lower_volume": 0.0,
				"reason": "",
			}
	var lower_box := _clamp_box(_bounds(lower, 0.0, step), cols, rows)
	var dists: PackedFloat32Array = PackedFloat32Array()
	var max_dist := 0.0
	for j in range(int(lower_box.j0), int(lower_box.j1) + 1):
		var z := float(j) * step
		for i in range(int(lower_box.i0), int(lower_box.i1) + 1):
			var p := Vector2(float(i) * step, z)
			if not contains(lower, p):
				continue
			var dist := boundary_distance(lower, p)
			dists.append(dist)
			max_dist = maxf(max_dist, dist)
	if dists.is_empty() or max_dist <= 0.001:
		fail.raise_volume = raise_volume
		return fail
	if not has_raise:
		var depth := minf(SPEARMAN_HEIGHT, max_dist)
		return {
			"ok": true,
			"depth": depth,
			"raise_volume": 0.0,
			"lower_volume": _removed_volume(dists, depth, cell),
			"reason": "",
		}
	var cap := _removed_volume(dists, max_dist, cell)
	if cap + 0.001 < raise_volume:
		return {"ok": false, "depth": max_dist, "raise_volume": raise_volume, "lower_volume": cap, "reason": "The pit is too small."}
	var lo := 0.0
	var hi := max_dist
	for _n in range(28):
		var mid := (lo + hi) * 0.5
		if _removed_volume(dists, mid, cell) >= raise_volume:
			hi = mid
		else:
			lo = mid
	var depth := hi
	return {
		"ok": true,
		"depth": depth,
		"raise_volume": raise_volume,
		"lower_volume": _removed_volume(dists, depth, cell),
		"reason": "",
	}

static func apply(heights: PackedFloat32Array, cols: int, rows: int, step: float, raise: PackedVector2Array, lower: PackedVector2Array, depth: float) -> void:
	if heights.size() < cols * rows or step <= 0.0:
		return
	if raise.size() >= 3:
		var raise_box := _clamp_box(_bounds(raise, SPEARMAN_HEIGHT, step), cols, rows)
		for j in range(int(raise_box.j0), int(raise_box.j1) + 1):
			var z := float(j) * step
			for i in range(int(raise_box.i0), int(raise_box.i1) + 1):
				var add := raise_added(raise, Vector2(float(i) * step, z))
				if add <= 0.0:
					continue
				var idx := j * cols + i
				heights[idx] = heights[idx] + add
	if depth <= 0.0 or lower.size() < 3:
		return
	var lower_box := _clamp_box(_bounds(lower, 0.0, step), cols, rows)
	for j in range(int(lower_box.j0), int(lower_box.j1) + 1):
		var z := float(j) * step
		for i in range(int(lower_box.i0), int(lower_box.i1) + 1):
			var removed := lower_removed(lower, Vector2(float(i) * step, z), depth)
			if removed <= 0.0:
				continue
			var idx := j * cols + i
			heights[idx] = heights[idx] - removed

static func contains(poly: PackedVector2Array, point: Vector2) -> bool:
	var n := poly.size()
	if n < 3:
		return false
	var inside := false
	var j := n - 1
	for i in n:
		var a: Vector2 = poly[i]
		var b: Vector2 = poly[j]
		if (a.y > point.y) != (b.y > point.y):
			var x: float = (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x
			if point.x < x:
				inside = not inside
		j = i
	return inside

static func boundary_distance(poly: PackedVector2Array, point: Vector2) -> float:
	var n := poly.size()
	if n < 2:
		return INF
	var best := INF
	for i in n:
		var d := _segment_distance(point, poly[i], poly[(i + 1) % n])
		if d < best:
			best = d
	return best

static func _removed_volume(dists: PackedFloat32Array, depth: float, cell: float) -> float:
	var sum := 0.0
	for dist in dists:
		sum += minf(depth, float(dist))
	return sum * cell

static func _clamp_box(box: Dictionary, cols: int, rows: int) -> Dictionary:
	return {
		"i0": clampi(int(box.i0), 0, cols - 1),
		"i1": clampi(int(box.i1), 0, cols - 1),
		"j0": clampi(int(box.j0), 0, rows - 1),
		"j1": clampi(int(box.j1), 0, rows - 1),
	}

static func _bounds(poly: PackedVector2Array, margin: float, step: float) -> Dictionary:
	var min_x := poly[0].x
	var max_x := poly[0].x
	var min_y := poly[0].y
	var max_y := poly[0].y
	for p in poly:
		min_x = minf(min_x, p.x)
		max_x = maxf(max_x, p.x)
		min_y = minf(min_y, p.y)
		max_y = maxf(max_y, p.y)
	return {
		"i0": int(floor((min_x - margin) / step)),
		"i1": int(ceil((max_x + margin) / step)),
		"j0": int(floor((min_y - margin) / step)),
		"j1": int(ceil((max_y + margin) / step)),
	}

static func _segment_distance(point: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq < 0.000001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
	return point.distance_to(a + ab * t)

extends RefCounted
## Camera-relative geomipmap of the height grid. The sim keeps every sample;
## only these meshes drop resolution away from the look point.

const CHUNK_CELLS := 32
const STRIDES: Array[int] = [1, 2, 4]
## Distance from the chunk centre, in chunk widths, at which a lod is chosen.
const LOD_ENTER: Array[float] = [1.35, 3.2, 1.0e9]
const LOD_EXIT: Array[float] = [1.7, 3.7, 1.0e9]
const BUILDS_PER_FRAME := 2

var streaming := false
var cols: int = 0
var rows: int = 0
var step: float = 20.0
var chunks_x: int = 0
var chunks_z: int = 0

var _heights: PackedFloat32Array = PackedFloat32Array()
var _walk = null
var _world: Node = null
var _root: Node3D = null
var _p50: float = 0.0
var _p90: float = 0.0
var _max_h: float = 0.0
var _lod := PackedInt32Array()
var _nodes: Array = []
var _queue: Array = []
var _queued: Dictionary = {}
var _want: Dictionary = {}
var props_dirty := false

func setup(
	world: Node,
	root: Node3D,
	heights: PackedFloat32Array,
	grid_cols: int,
	grid_rows: int,
	grid_step: float,
	walkability: Object,
	p50: float,
	p90: float,
	max_h: float
) -> void:
	_world = world
	_root = root
	_heights = heights
	cols = grid_cols
	rows = grid_rows
	step = grid_step
	_walk = walkability
	_p50 = p50
	_p90 = p90
	_max_h = max_h
	chunks_x = maxi(1, int(ceil(float(maxi(cols - 1, 1)) / float(CHUNK_CELLS))))
	chunks_z = maxi(1, int(ceil(float(maxi(rows - 1, 1)) / float(CHUNK_CELLS))))
	var n := chunks_x * chunks_z
	_lod = PackedInt32Array()
	_lod.resize(n)
	_lod.fill(-1)
	_nodes.clear()
	_nodes.resize(n)
	_queue.clear()
	_queued.clear()
	_want.clear()
	props_dirty = false
	if _root != null:
		for child in _root.get_children():
			if str(child.name).begins_with("Chunk_"):
				child.free()

func total_count() -> int:
	return chunks_x * chunks_z

func built_count() -> int:
	var n := 0
	for lod in _lod:
		if lod >= 0:
			n += 1
	return n

func build_all() -> void:
	streaming = false
	for idx in range(total_count()):
		_build_index(idx, 0, false)

func build_near_and_queue(look: Vector2) -> void:
	streaming = true
	var order: Array = []
	for idx in range(total_count()):
		order.append(idx)
	order.sort_custom(func(a, b):
		return _center(a).distance_squared_to(look) < _center(b).distance_squared_to(look)
	)
	for idx in order:
		var lod := _desired_lod(idx, look, -1)
		if lod == 0:
			_build_index(idx, 0, false)
		else:
			_enqueue(idx, lod)

func note_camera(look: Vector2) -> void:
	if not streaming:
		return
	for idx in range(total_count()):
		var want := _desired_lod(idx, look, _lod[idx])
		if want != _lod[idx]:
			_enqueue(idx, want)

func pump(budget: int) -> void:
	var left := budget
	while left > 0 and not _queue.is_empty():
		var idx: int = _queue.pop_front()
		_queued.erase(idx)
		var lod := int(_want.get(idx, _lod[idx]))
		_want.erase(idx)
		if lod == _lod[idx] and _nodes[idx] != null:
			continue
		_build_index(idx, lod, true)
		left -= 1

func set_tint_stats(p50: float, p90: float, max_h: float) -> void:
	_p50 = p50
	_p90 = p90
	_max_h = max_h

func rebuild_existing() -> void:
	for idx in range(_lod.size()):
		if _lod[idx] >= 0:
			_build_index(idx, _lod[idx], false)

func rebuild_region(min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	if step <= 0.0:
		return
	var chunk_w := float(CHUNK_CELLS) * step
	var cx0 := clampi(int(floor(min_x / chunk_w)), 0, chunks_x - 1)
	var cx1 := clampi(int(floor(max_x / chunk_w)), 0, chunks_x - 1)
	var cz0 := clampi(int(floor(min_z / chunk_w)), 0, chunks_z - 1)
	var cz1 := clampi(int(floor(max_z / chunk_w)), 0, chunks_z - 1)
	for cz in range(cz0, cz1 + 1):
		for cx in range(cx0, cx1 + 1):
			var idx := cz * chunks_x + cx
			if _lod[idx] >= 0:
				_build_index(idx, _lod[idx], false)

func lod_at_world(x: float, z: float) -> int:
	if cols < 2 or step <= 0.0:
		return -1
	var cx := clampi(int(floor(x / step / float(CHUNK_CELLS))), 0, chunks_x - 1)
	var cz := clampi(int(floor(z / step / float(CHUNK_CELLS))), 0, chunks_z - 1)
	return _lod[cz * chunks_x + cx]

func apply_prop(node: Node3D) -> void:
	var lod := lod_at_world(node.position.x, node.position.z)
	node.visible = lod < 0 or lod < 2

func _enqueue(idx: int, lod: int) -> void:
	_want[idx] = lod
	if _queued.get(idx, false):
		return
	_queued[idx] = true
	_queue.append(idx)

func _desired_lod(idx: int, look: Vector2, current: int) -> int:
	var dist := _center(idx).distance_to(look) / (float(CHUNK_CELLS) * step)
	if current == 0 and dist < LOD_EXIT[0]:
		return 0
	if current == 1 and dist >= LOD_ENTER[0] and dist < LOD_EXIT[1]:
		return 1
	if current >= 2 and dist >= LOD_ENTER[1]:
		return 2
	if dist < LOD_ENTER[0]:
		return 0
	if dist < LOD_ENTER[1]:
		return 1
	return 2

func _center(idx: int) -> Vector2:
	var cx := idx % chunks_x
	var cz := int(idx / chunks_x)
	var i0 := cx * CHUNK_CELLS
	var j0 := cz * CHUNK_CELLS
	var i1 := mini(i0 + CHUNK_CELLS, cols - 1)
	var j1 := mini(j0 + CHUNK_CELLS, rows - 1)
	return Vector2(float(i0 + i1) * 0.5 * step, float(j0 + j1) * 0.5 * step)

func _build_index(idx: int, lod: int, cascade: bool) -> void:
	lod = clampi(lod, 0, STRIDES.size() - 1)
	_lod[idx] = lod
	var cx := idx % chunks_x
	var cz := int(idx / chunks_x)
	var mesh := _build_mesh(cx, cz, lod)
	var node: MeshInstance3D = _nodes[idx]
	if node == null or not is_instance_valid(node):
		node = MeshInstance3D.new()
		node.name = "Chunk_%d_%d" % [cx, cz]
		_root.add_child(node)
		_nodes[idx] = node
	node.mesh = mesh
	if _world != null and _world.get("_ground_mat") != null:
		node.material_override = _world._ground_mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	props_dirty = true
	if not cascade:
		return
	for nidx in _neighbor_indices(cx, cz):
		if _lod[nidx] > lod:
			_enqueue(nidx, _lod[nidx])

func _neighbor_indices(cx: int, cz: int) -> Array:
	var out: Array = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var delta := Vector2i(d)
		var nx: int = cx + delta.x
		var nz: int = cz + delta.y
		if nx < 0 or nz < 0 or nx >= chunks_x or nz >= chunks_z:
			continue
		out.append(nz * chunks_x + nx)
	return out

func _edge_stride(ncx: int, ncz: int, own: int) -> int:
	if ncx < 0 or ncz < 0 or ncx >= chunks_x or ncz >= chunks_z:
		return own
	var nlod: int = _lod[ncz * chunks_x + ncx]
	if nlod < 0:
		return own
	return mini(own, STRIDES[nlod])

func _build_mesh(cx: int, cz: int, lod: int) -> ArrayMesh:
	var i0 := cx * CHUNK_CELLS
	var j0 := cz * CHUNK_CELLS
	var i1 := mini(i0 + CHUNK_CELLS, cols - 1)
	var j1 := mini(j0 + CHUNK_CELLS, rows - 1)
	var mesh := ArrayMesh.new()
	if i1 <= i0 or j1 <= j0:
		return mesh
	var own: int = STRIDES[lod]
	var south := _edge_stride(cx, cz - 1, own)
	var north := _edge_stride(cx, cz + 1, own)
	var west := _edge_stride(cx - 1, cz, own)
	var east := _edge_stride(cx + 1, cz, own)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var lookup := {}
	var j := j0
	while j < j1:
		var dj := mini(own, j1 - j)
		var i := i0
		while i < i1:
			var di := mini(own, i1 - i)
			_emit_cell(
				i, j, di, dj, i0, j0, i1, j1,
				south, north, west, east, own,
				verts, norms, uvs, colors, indices, lookup
			)
			i += di
		j += dj
	if verts.is_empty():
		return mesh
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func _emit_cell(
	i: int, j: int, di: int, dj: int,
	i0: int, j0: int, i1: int, j1: int,
	south: int, north: int, west: int, east: int, own: int,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, colors: PackedColorArray,
	indices: PackedInt32Array, lookup: Dictionary
) -> void:
	var s_step := south if j == j0 else own
	var e_step := east if i + di == i1 else own
	var n_step := north if j + dj == j1 else own
	var w_step := west if i == i0 else own
	var poly := PackedVector2Array()
	_append_edge(poly, i, j, i + di, j, s_step, false)
	_append_edge(poly, i + di, j, i + di, j + dj, e_step, true)
	_append_edge(poly, i + di, j + dj, i, j + dj, n_step, true)
	_append_edge(poly, i, j + dj, i, j, w_step, true)
	if poly.size() < 3:
		return
	var ids: Array = []
	for p in poly:
		ids.append(_vertex(int(p.x), int(p.y), verts, norms, uvs, colors, lookup))
	if ids.size() == 4:
		# Same diagonal as the full-resolution ground: (a, c, b) (b, c, d)
		# with a SW, b SE, c NW, d NE. Poly order is SW, SE, NE, NW.
		indices.append(ids[0])
		indices.append(ids[3])
		indices.append(ids[1])
		indices.append(ids[1])
		indices.append(ids[3])
		indices.append(ids[2])
		return
	for k in range(1, ids.size() - 1):
		indices.append(ids[0])
		indices.append(ids[k])
		indices.append(ids[k + 1])

func _append_edge(
	poly: PackedVector2Array,
	x0: int, z0: int, x1: int, z1: int,
	step_cells: int, skip_first: bool
) -> void:
	var horiz := z0 == z1
	var dist := absi(x1 - x0) if horiz else absi(z1 - z0)
	var step_n := maxi(step_cells, 1)
	var n := maxi(int(ceil(float(dist) / float(step_n))), 1)
	var x_sign := 1 if x1 >= x0 else -1
	var z_sign := 1 if z1 >= z0 else -1
	var start := 1 if skip_first else 0
	for s in range(start, n + 1):
		var t := mini(s * step_n, dist)
		if horiz:
			poly.append(Vector2(x0 + x_sign * t, z0))
		else:
			poly.append(Vector2(x0, z0 + z_sign * t))

func _vertex(
	i: int, j: int,
	verts: PackedVector3Array, norms: PackedVector3Array,
	uvs: PackedVector2Array, colors: PackedColorArray,
	lookup: Dictionary
) -> int:
	var key := j * cols + i
	if lookup.has(key):
		return int(lookup[key])
	var y: float = _heights[key]
	var idx := verts.size()
	lookup[key] = idx
	verts.append(Vector3(float(i) * step, y, float(j) * step))
	var i0 := maxi(i - 1, 0)
	var i1 := mini(i + 1, cols - 1)
	var j0 := maxi(j - 1, 0)
	var j1 := mini(j + 1, rows - 1)
	var dhdx := (_heights[j * cols + i1] - _heights[j * cols + i0]) / maxf(float(i1 - i0) * step, 1.0)
	var dhdz := (_heights[j1 * cols + i] - _heights[j0 * cols + i]) / maxf(float(j1 - j0) * step, 1.0)
	norms.append(Vector3(-dhdx, 1.0, -dhdz).normalized())
	uvs.append(Vector2(float(i) / float(maxi(cols - 1, 1)), float(j) / float(maxi(rows - 1, 1))))
	var tint := Color(0.90, 0.95, 0.86)
	var walkable := 1.0
	if _world != null and _world.has_method("_terrain_vertex_color"):
		tint = _world._terrain_vertex_color(i, j, y, _p50, _p90, _max_h)
		walkable = tint.a
	colors.append(Color(tint.r, tint.g, tint.b, walkable))
	return idx

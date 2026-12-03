extends Node
## Parses map JSON once at startup and exposes the map description
## (size, terrain, capture points, start rally points, per-slot army loadouts).
## Every map-dependent constant in World.gd / Army3D.gd resolves through here.
##
## Map file is selected via --map=NAME (default S) → res://maps/map_{NAME}.json
## Custom editor maps also fall back to user://maps/map_{NAME}.json.

const MAPS_DIR := "res://maps"
const USER_MAPS_DIR := "user://maps"
const DEFAULT_MAP_SIZE := "S"

# Built-in fallback values — used only if map JSON is missing or unparseable so
# the game (and the test harness) never hangs on a bad config.
const _FALLBACK_WIDTH := 1280.0
const _FALLBACK_HEIGHT := 720.0

var map_size: String = DEFAULT_MAP_SIZE
var name_: String = "S"
var width: float = _FALLBACK_WIDTH
var height: float = _FALLBACK_HEIGHT
var terrain_type: String = "flat"
var terrain_features: Array = []
var capture_points: Array = []
var chests: Array = []
var player_starts: Array = []
var start_positions: Array = []
var neutral_dragon: Dictionary = {}
var neutral_dragons: Array = []
var lighting: Dictionary = {}
var walkability: Dictionary = {}
var vegetation: Dictionary = {}
var lakes: Array = []
var props: Array = []
var _raw: Dictionary = {}
## Absolute-or-res path of the JSON this config was loaded from. Lake cache uses its mtime.
var source_path: String = ""
## Precomputed hill parameters used ONLY by World._build_terrain() at startup
## to generate the ground mesh and collision heightmap. Runtime height queries
## must go through World.get_ground_height_at() (physics raycast) so that
## future on-ground objects (rocks, walls, buildings) also count.
## Each hill entry: {cx, cz, sigma, peak}.
var _hills: Array = []
## Each ridge entry: {x1, z1, x2, z2, sigma, peak}.
var _ridges: Array = []
## Each spline_ridge entry: {points: PackedVector2Array, sigma, peak}.
var _spline_ridges: Array = []
## Each plateau entry: {cx, cz, radius, sigma, peak}.
var _plateaus: Array = []
## Each valley entry: {cx, cz, sigma, depth}.
var _valleys: Array = []
## Each crater entry: {cx, cz, sigma, depth}. Inverse of a hill (Gaussian carve).
var _craters: Array = []
## Each valley_polygon entry: {points, depth, rim, sigma, bounds}.
var _valley_polygons: Array = []
## Each plateau_polygon entry: {points, peak, sigma, bounds}. bounds reaches 5 sigma past
## the polygon; beyond it the falloff is below peak * 4e-6.
var _plateau_polygons: Array = []

const GROUND_HEIGHT := 5.0

const _SPLINE_RIDGE_SAMPLES := 20

func _ready() -> void:
	_load()

func _parse_map_size_from_args() -> String:
	var args: PackedStringArray = OS.get_cmdline_args() + OS.get_cmdline_user_args()
	for i in range(args.size()):
		var a := str(args[i])
		if a.begins_with("--map="):
			return _normalize_map_name(a.split("=")[1].strip_edges())
		if a == "--map" and i + 1 < args.size():
			return _normalize_map_name(str(args[i + 1]).strip_edges())
	return DEFAULT_MAP_SIZE

func _normalize_map_name(raw: String) -> String:
	var upper := raw.to_upper()
	if upper == "S" or upper == "L" or upper == "XL":
		return upper
	return raw

func _map_json_path(size: String, dir: String = MAPS_DIR) -> String:
	return "%s/map_%s.json" % [dir, size]

func resolve_map_path(size: String) -> String:
	var res_path := _map_json_path(size, MAPS_DIR)
	if FileAccess.file_exists(res_path):
		return res_path
	var user_path := _map_json_path(size, USER_MAPS_DIR)
	if FileAccess.file_exists(user_path):
		return user_path
	return ""

func list_maps() -> PackedStringArray:
	var found: Dictionary = {}
	for dir_path in [MAPS_DIR, USER_MAPS_DIR]:
		var dir := DirAccess.open(dir_path)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname := dir.get_next()
		while fname != "":
			if fname.begins_with("map_") and fname.ends_with(".json"):
				var key := fname.substr(4, fname.length() - 9)
				if key != "":
					found[key] = true
			fname = dir.get_next()
		dir.list_dir_end()
	var names := PackedStringArray()
	for k in found.keys():
		names.append(str(k))
	names.sort()
	if names.is_empty():
		names.append(DEFAULT_MAP_SIZE)
	return names

func reload(size_name: String) -> bool:
	var wanted := size_name.strip_edges()
	if wanted == "":
		wanted = DEFAULT_MAP_SIZE
	var path := resolve_map_path(wanted)
	if path == "":
		push_warning("MapConfig: map '%s' missing; using %s" % [wanted, DEFAULT_MAP_SIZE])
		print("TEST_MAP_LOAD_FAIL: %s missing" % wanted)
		if wanted != DEFAULT_MAP_SIZE:
			return reload(DEFAULT_MAP_SIZE)
		_apply_fallback_player_starts()
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("MapConfig: could not open %s" % path)
		print("TEST_MAP_LOAD_FAIL: %s missing" % path)
		_apply_fallback_player_starts()
		return false
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("MapConfig: %s did not parse to a dictionary" % path)
		print("TEST_MAP_LOAD_FAIL: %s not a dict" % path)
		_apply_fallback_player_starts()
		return false
	map_size = wanted
	source_path = path
	load_from_dict(parsed)
	print("MapConfig: loaded '%s' from %s (%dx%d, terrain=%s, %d capture_points, %d player_starts, %d start_positions, %d hills, %d ridges, %d spline_ridges, %d plateaus, %d plateau_polygons, %d valleys, %d craters, %d valley_polygons, %d dragons, %d lakes, %d props)" % [
		name_, path, int(width), int(height), terrain_type, capture_points.size(), player_starts.size(),
		start_positions.size(), _hills.size(),
		_ridges.size(), _spline_ridges.size(), _plateaus.size(), _plateau_polygons.size(), _valleys.size(),
		_craters.size(), _valley_polygons.size(), get_neutral_dragons().size(), lakes.size(), props.size()
	])
	return true

func _load() -> void:
	reload(_parse_map_size_from_args())

func load_from_dict(parsed: Dictionary) -> void:
	_raw = parsed.duplicate(true)
	name_ = str(parsed.get("name", map_size))
	var size_dict = parsed.get("size", {})
	if size_dict is Dictionary:
		width = float(size_dict.get("width", width))
		height = float(size_dict.get("height", height))
	var terrain = parsed.get("terrain", {})
	if terrain is Dictionary:
		terrain_type = str(terrain.get("type", terrain_type))
		terrain_features = terrain.get("features", [])
	else:
		terrain_features = []
	capture_points = parsed.get("capture_points", [])
	if typeof(capture_points) != TYPE_ARRAY:
		capture_points = []
	chests = parsed.get("chests", [])
	if typeof(chests) != TYPE_ARRAY:
		chests = []
	neutral_dragons = parsed.get("neutral_dragons", [])
	if typeof(neutral_dragons) != TYPE_ARRAY:
		neutral_dragons = []
	neutral_dragon = parsed.get("neutral_dragon", {})
	if typeof(neutral_dragon) != TYPE_DICTIONARY:
		neutral_dragon = {}
	if neutral_dragons.is_empty() and not neutral_dragon.is_empty():
		neutral_dragons = [neutral_dragon.duplicate()]
	player_starts = parsed.get("player_starts", [])
	if typeof(player_starts) != TYPE_ARRAY:
		player_starts = []
	if player_starts.is_empty():
		_apply_fallback_player_starts()
	if parsed.has("start_positions"):
		start_positions = parsed.get("start_positions", [])
		if typeof(start_positions) != TYPE_ARRAY:
			start_positions = []
	else:
		start_positions = []
		_derive_start_positions_if_empty()
	var lighting_raw = parsed.get("lighting", {})
	lighting = lighting_raw if lighting_raw is Dictionary else {}
	var walkability_raw = parsed.get("walkability", {})
	walkability = walkability_raw if walkability_raw is Dictionary else {}
	var vegetation_raw = parsed.get("vegetation", {})
	vegetation = vegetation_raw if vegetation_raw is Dictionary else {}
	var lakes_raw = parsed.get("lakes", [])
	lakes = lakes_raw if lakes_raw is Array else []
	var props_raw = parsed.get("props", [])
	props = props_raw if props_raw is Array else []
	_precompute_terrain_features()

func to_dict() -> Dictionary:
	if not _raw.is_empty():
		var out: Dictionary = _raw.duplicate(true)
		out["name"] = name_
		out["size"] = {"width": width, "height": height}
		out["terrain"] = {"type": terrain_type, "features": terrain_features}
		out["capture_points"] = capture_points
		out["chests"] = chests
		out["player_starts"] = player_starts
		out["start_positions"] = start_positions
		out["lighting"] = lighting
		out["walkability"] = walkability
		out["vegetation"] = vegetation
		out["lakes"] = lakes
		out["props"] = props
		if not neutral_dragons.is_empty():
			out["neutral_dragons"] = neutral_dragons
			out.erase("neutral_dragon")
		elif not neutral_dragon.is_empty():
			out["neutral_dragon"] = neutral_dragon
		return out
	return {
		"name": name_,
		"size": {"width": width, "height": height},
		"terrain": {"type": terrain_type, "features": terrain_features},
		"capture_points": capture_points,
		"chests": chests,
		"player_starts": player_starts,
		"start_positions": start_positions,
		"lighting": lighting,
		"walkability": walkability,
		"vegetation": vegetation,
		"lakes": lakes,
		"props": props,
		"neutral_dragons": get_neutral_dragons(),
	}

func get_lakes() -> Array:
	return lakes

func get_neutral_dragons() -> Array:
	if not neutral_dragons.is_empty():
		return neutral_dragons
	if not neutral_dragon.is_empty():
		return [neutral_dragon]
	return []

func get_valley_polygons() -> Array:
	return _valley_polygons.duplicate(true)

func get_lighting() -> Dictionary:
	var color_raw = lighting.get("color", [1.0, 0.98, 0.95])
	var color_arr: Array = color_raw if color_raw is Array else [1.0, 0.98, 0.95]
	var shadow_raw = lighting.get("shadow_max_distance", null)
	var shadow_max_distance: float = -1.0
	if shadow_raw != null:
		shadow_max_distance = float(shadow_raw)
	return {
		"sun_azimuth_deg": float(lighting.get("sun_azimuth_deg", 275.0)),
		"sun_elevation_deg": float(lighting.get("sun_elevation_deg", 0.0)),
		"energy": float(lighting.get("energy", 0.12)),
		"color": [
			float(color_arr[0]) if color_arr.size() > 0 else 1.0,
			float(color_arr[1]) if color_arr.size() > 1 else 0.98,
			float(color_arr[2]) if color_arr.size() > 2 else 0.95,
		],
		"shadow_max_distance": shadow_max_distance,
	}

func get_walkability() -> Dictionary:
	return {
		"max_slope_deg": float(walkability.get("max_slope_deg", 45.0)),
	}

func get_vegetation() -> Dictionary:
	return {
		"count": int(vegetation.get("count", 30)),
		"forest_clusters": int(vegetation.get("forest_clusters", 5)),
	}

func max_armies_per_player() -> int:
	var max_count := 1
	for start in player_starts:
		if typeof(start) != TYPE_DICTIONARY:
			continue
		var armies: Array = start.get("armies", [])
		max_count = maxi(max_count, armies.size())
	return maxi(max_count, 2)

func max_players() -> int:
	if start_positions.size() > 0:
		return start_positions.size()
	return maxi(player_starts.size(), 2)

func get_start_position(slot: int) -> Vector2:
	if slot >= 0 and slot < start_positions.size():
		var p = start_positions[slot]
		if typeof(p) == TYPE_DICTIONARY:
			return Vector2(float(p.get("x", 0.0)), float(p.get("y", 0.0)))
	var start: Dictionary = get_player_start(slot)
	var armies: Array = start.get("armies", [])
	if not armies.is_empty() and typeof(armies[0]) == TYPE_DICTIONARY:
		return Vector2(float(armies[0].get("x", width * 0.2)), float(armies[0].get("y", height * 0.5)))
	return Vector2(width * 0.2, height * 0.5)

func _derive_start_positions_if_empty() -> void:
	if not start_positions.is_empty():
		return
	for start in player_starts:
		if typeof(start) != TYPE_DICTIONARY:
			continue
		var armies: Array = start.get("armies", [])
		if armies.is_empty() or typeof(armies[0]) != TYPE_DICTIONARY:
			continue
		start_positions.append({
			"x": float(armies[0].get("x", 0.0)),
			"y": float(armies[0].get("y", 0.0)),
		})
	if start_positions.is_empty():
		start_positions = [
			{"x": width * 0.16, "y": height * 0.25},
			{"x": width - 230.0, "y": height * 0.75},
			{"x": width - 230.0, "y": height * 0.25},
			{"x": width * 0.16, "y": height * 0.75},
		]

func _precompute_terrain_features() -> void:
	_hills.clear()
	_ridges.clear()
	_spline_ridges.clear()
	_plateaus.clear()
	_valleys.clear()
	_craters.clear()
	_valley_polygons.clear()
	_plateau_polygons.clear()
	for f in terrain_features:
		if typeof(f) != TYPE_DICTIONARY:
			continue
		var ftype := str(f.get("type", ""))
		if ftype == "hill":
			var bw := float(f.get("base_width", 0.0))
			var peak := float(f.get("height", 0.0))
			if bw <= 0.0 or peak == 0.0:
				continue
			var sigma := bw / 6.0
			_hills.append({
				"cx": float(f.get("x", 0.0)),
				"cz": float(f.get("y", 0.0)),
				"sigma": sigma,
				"peak": peak,
			})
		elif ftype == "ridge":
			var width := float(f.get("width", 0.0))
			var rpeak := float(f.get("height", 0.0))
			if width <= 0.0 or rpeak == 0.0:
				continue
			_ridges.append({
				"x1": float(f.get("x1", 0.0)),
				"z1": float(f.get("y1", 0.0)),
				"x2": float(f.get("x2", 0.0)),
				"z2": float(f.get("y2", 0.0)),
				"sigma": width / 6.0,
				"peak": rpeak,
			})
		elif ftype == "spline_ridge":
			var points_raw = f.get("points", [])
			if typeof(points_raw) != TYPE_ARRAY or points_raw.size() < 2:
				continue
			var width := float(f.get("width", 0.0))
			var sr_peak := float(f.get("height", 0.0))
			if width <= 0.0 or sr_peak == 0.0:
				continue
			var points := PackedVector2Array()
			for pt in points_raw:
				if typeof(pt) != TYPE_DICTIONARY:
					continue
				points.append(Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0))))
			if points.size() < 2:
				continue
			_spline_ridges.append({
				"points": points,
				"sigma": width / 6.0,
				"peak": sr_peak,
			})
		elif ftype == "plateau":
			var radius := float(f.get("radius", 0.0))
			var falloff := float(f.get("falloff", 0.0))
			var p_peak := float(f.get("height", 0.0))
			if radius <= 0.0 or falloff <= 0.0 or p_peak == 0.0:
				continue
			_plateaus.append({
				"cx": float(f.get("x", 0.0)),
				"cz": float(f.get("y", 0.0)),
				"radius": radius,
				"sigma": falloff / 6.0,
				"peak": p_peak,
			})
		elif ftype == "valley":
			var vbw := float(f.get("base_width", 0.0))
			var depth := float(f.get("depth", 0.0))
			if vbw <= 0.0 or depth <= 0.0:
				continue
			_valleys.append({
				"cx": float(f.get("x", 0.0)),
				"cz": float(f.get("y", 0.0)),
				"sigma": vbw / 6.0,
				"depth": depth,
			})
		elif ftype == "crater":
			var cbw := float(f.get("base_width", 0.0))
			var cdepth := float(f.get("depth", 0.0))
			if cbw <= 0.0 or cdepth <= 0.0:
				continue
			_craters.append({
				"cx": float(f.get("x", 0.0)),
				"cz": float(f.get("y", 0.0)),
				"sigma": cbw / 6.0,
				"depth": cdepth,
			})
		elif ftype == "valley_polygon":
			var points := _parse_feature_points(f)
			var vdepth := float(f.get("depth", 0.0))
			var vfalloff := float(f.get("falloff", 0.0))
			if points.size() < 3 or vdepth <= 0.0 or vfalloff <= 0.0:
				continue
			_valley_polygons.append({
				"points": points,
				"depth": vdepth,
				"rim": vfalloff,
				"sigma": vfalloff / 6.0,
				"bounds": _polygon_bounds(points, 0.0),
			})
		elif ftype == "plateau_polygon":
			var pp_points := _parse_feature_points(f)
			var pp_height := float(f.get("height", 0.0))
			var pp_falloff := float(f.get("falloff", 0.0))
			if pp_points.size() < 3 or pp_height <= 0.0 or pp_falloff <= 0.0:
				continue
			_plateau_polygons.append({
				"points": pp_points,
				"peak": pp_height,
				"sigma": pp_falloff / 6.0,
				"bounds": _polygon_bounds(pp_points, 5.0 * pp_falloff / 6.0),
			})
	_assign_feature_bounds()

## Gaussian tail past this many sigmas is below ~peak * 4e-6, under the height tests' tolerance.
const _FEATURE_SIGMAS := 5.0

func _disc_bounds(cx: float, cz: float, radius: float) -> Rect2:
	var r := maxf(radius, 0.0)
	return Rect2(Vector2(cx - r, cz - r), Vector2(r * 2.0, r * 2.0))

func _assign_feature_bounds() -> void:
	for hill in _hills:
		hill["bounds"] = _disc_bounds(hill.cx, hill.cz, hill.sigma * _FEATURE_SIGMAS)
	for valley in _valleys:
		valley["bounds"] = _disc_bounds(valley.cx, valley.cz, valley.sigma * _FEATURE_SIGMAS)
	for crater in _craters:
		crater["bounds"] = _disc_bounds(crater.cx, crater.cz, crater.sigma * _FEATURE_SIGMAS)
	for plateau in _plateaus:
		plateau["bounds"] = _disc_bounds(plateau.cx, plateau.cz, plateau.radius + plateau.sigma * _FEATURE_SIGMAS)
	for ridge in _ridges:
		var rect := Rect2(Vector2(ridge.x1, ridge.z1), Vector2.ZERO)
		rect = rect.expand(Vector2(ridge.x2, ridge.z2))
		ridge["bounds"] = rect.grow(ridge.sigma * _FEATURE_SIGMAS)
	for ridge in _spline_ridges:
		ridge["samples"] = _spline_sample_points(ridge)
		ridge["bounds"] = _spline_bounds(ridge)

func _spline_sample_points(ridge: Dictionary) -> PackedVector2Array:
	var points: PackedVector2Array = ridge.points
	var samples := PackedVector2Array()
	var count: int = points.size()
	if count < 2:
		return samples
	for seg in range(count - 1):
		var p0: Vector2 = points[mini(maxi(seg - 1, 0), count - 1)]
		var p1: Vector2 = points[seg]
		var p2: Vector2 = points[seg + 1]
		var p3: Vector2 = points[mini(seg + 2, count - 1)]
		var start := 0 if seg == 0 else 1
		for s in range(start, _SPLINE_RIDGE_SAMPLES + 1):
			var t: float = float(s) / float(_SPLINE_RIDGE_SAMPLES)
			samples.append(_catmull_rom_point(p0, p1, p2, p3, t))
	return samples

func _spline_bounds(ridge: Dictionary) -> Rect2:
	var samples: PackedVector2Array = ridge.samples
	var rect := Rect2(samples[0], Vector2.ZERO)
	for sp in samples:
		rect = rect.expand(sp)
	return rect.grow(ridge.sigma * _FEATURE_SIGMAS)

func _bounds_hit(feature: Dictionary, x: float, z: float) -> bool:
	var b = feature.get("bounds", null)
	if b is Rect2:
		return (b as Rect2).has_point(Vector2(x, z))
	return true

func _parse_feature_points(feature: Dictionary) -> PackedVector2Array:
	var points_raw = feature.get("points", [])
	if typeof(points_raw) != TYPE_ARRAY:
		return PackedVector2Array()
	var points := PackedVector2Array()
	for pt in points_raw:
		if typeof(pt) != TYPE_DICTIONARY:
			continue
		points.append(Vector2(float(pt.get("x", 0.0)), float(pt.get("y", 0.0))))
	return points

func _polygon_bounds(points: PackedVector2Array, margin: float) -> Rect2:
	var r := Rect2(points[0], Vector2.ZERO)
	for pt in points:
		r = r.expand(pt)
	return r.grow(margin)

func _distance_to_polygon_edge(p: Vector2, polygon: PackedVector2Array) -> float:
	var min_dist_sq := INF
	var count: int = polygon.size()
	if count < 2:
		return INF
	for i in range(count):
		var a: Vector2 = polygon[i]
		var b: Vector2 = polygon[(i + 1) % count]
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(p, a, b)
		min_dist_sq = minf(min_dist_sq, p.distance_squared_to(closest))
	return sqrt(min_dist_sq)

func _gaussian_falloff(dist_sq: float, sigma: float, peak: float) -> float:
	var s: float = sigma
	return peak * exp(-dist_sq / (2.0 * s * s))

func _radial_height_at(x: float, z: float, cx: float, cz: float, sigma: float, peak: float) -> float:
	var dx: float = x - cx
	var dz: float = z - cz
	return _gaussian_falloff(dx * dx + dz * dz, sigma, peak)

func _hill_height_at(x: float, z: float, hill: Dictionary) -> float:
	return _radial_height_at(x, z, hill.cx, hill.cz, hill.sigma, hill.peak)

func _valley_depth_at(x: float, z: float, valley: Dictionary) -> float:
	return _radial_height_at(x, z, valley.cx, valley.cz, valley.sigma, valley.depth)

func _polygon_valley_depth_at(x: float, z: float, valley: Dictionary) -> float:
	var p := Vector2(x, z)
	if valley.has("bounds") and not valley.bounds.has_point(p):
		return 0.0
	var polygon: PackedVector2Array = valley.points
	if Geometry2D.is_point_in_polygon(p, polygon):
		return valley.depth * smoothstep(0.0, valley.rim, _distance_to_polygon_edge(p, polygon))
	return 0.0

func _plateau_height_at(x: float, z: float, plateau: Dictionary) -> float:
	var dx: float = x - plateau.cx
	var dz: float = z - plateau.cz
	var dist: float = sqrt(dx * dx + dz * dz)
	var rim_dist: float = maxf(0.0, dist - plateau.radius)
	return _gaussian_falloff(rim_dist * rim_dist, plateau.sigma, plateau.peak)

func _polygon_plateau_height_at(x: float, z: float, plateau: Dictionary) -> float:
	var p := Vector2(x, z)
	if plateau.has("bounds") and not plateau.bounds.has_point(p):
		return 0.0
	var polygon: PackedVector2Array = plateau.points
	if Geometry2D.is_point_in_polygon(p, polygon):
		return plateau.peak
	var edge_dist: float = _distance_to_polygon_edge(p, polygon)
	return plateau.peak * exp(-(edge_dist * edge_dist) / (2.0 * plateau.sigma * plateau.sigma))

func _ridge_height_at(x: float, z: float, ridge: Dictionary) -> float:
	var ax: float = ridge.x1
	var az: float = ridge.z1
	var bx: float = ridge.x2
	var bz: float = ridge.z2
	var abx: float = bx - ax
	var abz: float = bz - az
	var ab_len_sq: float = abx * abx + abz * abz
	if ab_len_sq < 0.001:
		return 0.0
	var apx: float = x - ax
	var apz: float = z - az
	var t: float = clampf((apx * abx + apz * abz) / ab_len_sq, 0.0, 1.0)
	var cx: float = ax + abx * t
	var cz: float = az + abz * t
	var dx: float = x - cx
	var dz: float = z - cz
	return _gaussian_falloff(dx * dx + dz * dz, ridge.sigma, ridge.peak)

func _catmull_rom_point(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)

func _spline_ridge_height_at(x: float, z: float, ridge: Dictionary) -> float:
	var samples: PackedVector2Array = ridge.get("samples", PackedVector2Array())
	if samples.is_empty():
		samples = _spline_sample_points(ridge)
		ridge["samples"] = samples
	if samples.is_empty():
		return 0.0
	var min_dist_sq := INF
	for sp in samples:
		var dx: float = x - sp.x
		var dz: float = z - sp.y
		var dist_sq: float = dx * dx + dz * dz
		if dist_sq < min_dist_sq:
			min_dist_sq = dist_sq
	return _gaussian_falloff(min_dist_sq, ridge.sigma, ridge.peak)

## Analytical max-of-Gaussians ground elevation at (x, z). Used ONLY at terrain
## build time (World._build_terrain) to produce mesh vertices and the collision
## heightmap. Do NOT call this from gameplay code — use World.get_ground_height_at
## instead so later on-ground objects are accounted for.
func sample_height(x: float, z: float) -> float:
	var positive := 0.0
	for hill in _hills:
		if _bounds_hit(hill, x, z):
			positive = maxf(positive, _hill_height_at(x, z, hill))
	for ridge in _ridges:
		if _bounds_hit(ridge, x, z):
			positive = maxf(positive, _ridge_height_at(x, z, ridge))
	for spline_ridge in _spline_ridges:
		if _bounds_hit(spline_ridge, x, z):
			positive = maxf(positive, _spline_ridge_height_at(x, z, spline_ridge))
	for plateau in _plateaus:
		if _bounds_hit(plateau, x, z):
			positive = maxf(positive, _plateau_height_at(x, z, plateau))
	for plateau in _plateau_polygons:
		if _bounds_hit(plateau, x, z):
			positive = maxf(positive, _polygon_plateau_height_at(x, z, plateau))
	var carve := 0.0
	for valley in _valleys:
		if _bounds_hit(valley, x, z):
			carve = maxf(carve, _valley_depth_at(x, z, valley))
	for crater in _craters:
		if _bounds_hit(crater, x, z):
			carve = maxf(carve, _valley_depth_at(x, z, crater))
	for valley in _valley_polygons:
		if _bounds_hit(valley, x, z):
			carve = maxf(carve, _polygon_valley_depth_at(x, z, valley))
	return maxf(positive, GROUND_HEIGHT) - carve

## Paint each feature onto the cells inside its bounds. Same values as sample_height,
## without visiting every feature for every cell on a large map.
func build_height_grid(step: float, cols: int, rows: int) -> PackedFloat32Array:
	var positive := PackedFloat32Array()
	var carve := PackedFloat32Array()
	positive.resize(cols * rows)
	carve.resize(cols * rows)
	for hill in _hills:
		_splat_feature(positive, hill, cols, rows, step, Callable(self, "_hill_height_at"))
	for ridge in _ridges:
		_splat_feature(positive, ridge, cols, rows, step, Callable(self, "_ridge_height_at"))
	for spline_ridge in _spline_ridges:
		_splat_feature(positive, spline_ridge, cols, rows, step, Callable(self, "_spline_ridge_height_at"))
	for plateau in _plateaus:
		_splat_feature(positive, plateau, cols, rows, step, Callable(self, "_plateau_height_at"))
	for plateau in _plateau_polygons:
		_splat_feature(positive, plateau, cols, rows, step, Callable(self, "_polygon_plateau_height_at"))
	for valley in _valleys:
		_splat_feature(carve, valley, cols, rows, step, Callable(self, "_valley_depth_at"))
	for crater in _craters:
		_splat_feature(carve, crater, cols, rows, step, Callable(self, "_valley_depth_at"))
	for valley in _valley_polygons:
		_splat_feature(carve, valley, cols, rows, step, Callable(self, "_polygon_valley_depth_at"))
	var heights := PackedFloat32Array()
	heights.resize(cols * rows)
	for idx in range(cols * rows):
		heights[idx] = maxf(positive[idx], GROUND_HEIGHT) - carve[idx]
	return heights

func _splat_feature(
	grid: PackedFloat32Array,
	feature: Dictionary,
	cols: int,
	rows: int,
	step: float,
	height_at: Callable
) -> void:
	var b = feature.get("bounds", null)
	var i0 := 0
	var i1 := cols - 1
	var j0 := 0
	var j1 := rows - 1
	if b is Rect2:
		var rect := b as Rect2
		i0 = clampi(int(floor(rect.position.x / step)), 0, cols - 1)
		i1 = clampi(int(ceil((rect.position.x + rect.size.x) / step)), 0, cols - 1)
		j0 = clampi(int(floor(rect.position.y / step)), 0, rows - 1)
		j1 = clampi(int(ceil((rect.position.y + rect.size.y) / step)), 0, rows - 1)
	for j in range(j0, j1 + 1):
		var z := float(j) * step
		for i in range(i0, i1 + 1):
			var x := float(i) * step
			if not _bounds_hit(feature, x, z):
				continue
			var idx := j * cols + i
			grid[idx] = maxf(grid[idx], height_at.call(x, z, feature))

func _apply_fallback_player_starts() -> void:
	# Four corners matching today's hardcoded spawn layout.
	var w := width
	var h := height
	player_starts = [
		{"slot": 0, "corner": "NW", "armies": [
			{"x": w * 0.156, "y": h * 0.25, "direction": 0.0},
			{"x": w * 0.156, "y": h * 0.75, "direction": 0.0}
		]},
		{"slot": 1, "corner": "SE", "armies": [
			{"x": w - 230.0, "y": h * 0.75, "direction": PI},
			{"x": w - 230.0, "y": h * 0.25, "direction": PI}
		]},
		{"slot": 2, "corner": "NE", "armies": [
			{"x": w - 230.0, "y": h * 0.25, "direction": PI},
			{"x": w - 230.0, "y": h * 0.75, "direction": PI}
		]},
		{"slot": 3, "corner": "SW", "armies": [
			{"x": w * 0.156, "y": h * 0.75, "direction": 0.0},
			{"x": w * 0.156, "y": h * 0.25, "direction": 0.0}
		]}
	]

## Returns the player_starts entry for `slot`, or the slot-0 entry as a
## defensive fallback if `slot` is out of range.
func get_player_start(slot: int) -> Dictionary:
	if slot >= 0 and slot < player_starts.size():
		return player_starts[slot]
	if player_starts.size() > 0:
		return player_starts[0]
	return {"slot": 0, "corner": "NW", "armies": []}

extends Node3D
## Single world: server authority + 3D client; map size from MapConfig (S/L/XL).

const _Army3D = preload("res://Army3D.gd")
const _GroupFormation = preload("res://GroupFormation.gd")
const _MarqueeRectOverlay = preload("res://MarqueeRectOverlay.gd")
const _SelectionBar = preload("res://SelectionBar.gd")
const UNIT_SPRITE_PATHS = preload("res://UnitSpritePaths.gd")
## Data-oriented simulation core (see docs/architecture.md).
const _UnitSim = preload("res://sim/UnitSim.gd")
const _Formation = preload("res://sim/FormationController.gd")
const _NetSync = preload("res://sim/NetSync.gd")
const _UnitRenderer = preload("res://sim/UnitRenderer.gd")
const _FogOfWar = preload("res://sim/FogOfWar.gd")
const _UnitAudio = preload("res://sim/UnitAudio.gd")
const _TerrainChunks = preload("res://TerrainChunks.gd")

## Army size is a per-army parameter: map JSON `soldiers`, draft UI spin box, stress flag.
const DEFAULT_SOLDIERS_PER_ARMY := 10
const MIN_SOLDIERS_PER_ARMY := 10
const MAX_SOLDIERS_PER_ARMY := 200
const STRESS_SOLDIERS_PER_ARMY := 50
const OFFMAP_SPAWN_MARGIN := 120.0
## Map width/height come from `MapConfig` (maps/map_{S|L|XL}.json). Access via
## `MapConfig.width` / `MapConfig.height` elsewhere in this file.
const DRAFT_COST_PER_EQUIPMENT := 10
const MAX_ARROWS_PER_TICK := 40
const MAX_GHOST_MARKERS := 400

var _sim = null            # UnitSim
var _net = null            # NetSync
var _unit_renderer = null  # UnitRenderer (clients only)
var _fog = null  # FogOfWar (clients only)
var _fog_props_init_logged := false
var _ground_mat: ShaderMaterial
var _unit_audio = null     # UnitAudio (clients only)
var _sim_accum := 0.0
var _order_seq := 0
var _next_unit_id := 0
var _snapshot_bytes_sent := 0
var _army_by_id: Dictionary = {}
var _click_marker: MeshInstance3D = null
var _click_marker_t := 0.0
## Headless tests without a multiplayer peer set this so the local sim still steps.
var _local_sim_enabled := false
## Off-map spawn/stop lanes for the legacy draft-army path. Recomputed from
## MapConfig in `_init_offmap_lanes()` so they scale with map size.
var WEST_SPAWN: Vector2 = Vector2.ZERO
var WEST_STOP_X: float = 80.0
var EAST_STOP_X: float = 0.0
var NORTH_STOP_Y: float = 80.0
var SOUTH_STOP_Y: float = 0.0
const CP_CAPTURE_RADIUS := 120.0
const CP_RESOURCE_INTERVAL := 6.0
# Terrain height sampling: unit origin y = ground_height + UNIT_HALF_HEIGHT (box is 22 tall)
const UNIT_HALF_HEIGHT := 11.0
## Zoomed out: bird's-eye; zoomed in: pitch approaches horizontal + look-at near soldier head height.
const CAMERA_PITCH_MAX_DEG := 45.0
const CAMERA_PITCH_MIN_DEG := 8.0
const CAMERA_EYE_HEIGHT_MIN := UNIT_HALF_HEIGHT + 4.0
const CAMERA_EYE_HEIGHT_MAX := 0.0
const CAMERA_CLEARANCE_MIN := 18.0
const CAMERA_CLEARANCE_MAX := 100.0
const CAMERA_GROUND_SMOOTH_SPEED := 800.0
const CAMERA_PITCH_SMOOTH_SPEED := 900.0
const CAMERA_SLOPE_LOOK_AHEAD := 50.0
const CAMERA_PAN_EDGE_PADDING := 30.0
const CAMERA_MIN_DISTANCE := 200.0 / 3.0
const CAMERA_MAX_DISTANCE := 1200.0
const CAMERA_PAN_SPEED := 400.0
const CAMERA_ZOOM_SPEED := 80.0
## Free view camera (Total War style): yaw + free pitch, WASD relative to the view.
const CAMERA_SETTINGS_PATH := "user://camera_settings.cfg"
const FREE_VIEW_PITCH_MIN_DEG := 8.0
const FREE_VIEW_PITCH_MAX_DEG := 80.0
const FREE_VIEW_PITCH_DEFAULT_DEG := 35.0
const FREE_VIEW_KEY_ROTATE_DEG_PER_SEC := 90.0
const FREE_VIEW_DRAG_ROTATE_DEG_PER_PX := 0.3
const FREE_VIEW_DRAG_PITCH_DEG_PER_PX := 0.2
const ARMY_CLICK_RADIUS := 80.0
const MOVE_GOAL_MARKER_HIDE_DIST := 1.0
const BG_MUSIC_PATH := "res://sound/Glade_of_Sun_and_Water.mp3"
const GROUND_TEXTURE_PATH := "res://images/background/ground_grass.png"
const STEEP_HILLS_TEXTURE_PATH := "res://images/background/steep_hills.png"
const GROUND_WALKABLE_SHADER := preload("res://shaders/ground_walkable.gdshader")
const WalkabilityGrid = preload("res://WalkabilityGrid.gd")
const _VegetationBuilder = preload("res://VegetationBuilder.gd")
const _ArrowProjectile = preload("res://ArrowProjectile.gd")
const LAKES_WATER_TEXTURE_PATH := "res://images/background/lakes_water.png"
const _WaterBuilder = preload("res://WaterBuilder.gd")
const _WallBuilder = preload("res://WallBuilder.gd")
const _DigBuilder = preload("res://DigBuilder.gd")
const _InfoTooltip = preload("res://InfoTooltip.gd")
const CP_HOVER_PICK_RADIUS := 42.0
const UNIT_HOVER_PICK_RADIUS := 24.0
const WALL_STEEP_SHADER := preload("res://shaders/wall_steep.gdshader")
const CP_STABLES_TEXTURE_PATH := "res://images/background/stable.png"
const CP_BLACKSMITH_TEXTURE_PATH := "res://images/background/blacksmith2.png"
const CP_VILLAGE_TEXTURE_PATH := "res://images/capture_points/village/village.png"
const CP_ARCHERY_TEXTURE_PATH := "res://images/capture_points/archery/archery.png"
const CP_RESOURCE_BY_TYPE := {
	"Stables": "horses",
	"Blacksmith": "spears",
	"Village": "villagers",
	"Archery": "bows",
}
## Capture point billboard height in world units.
const CP_SPRITE_WORLD_HEIGHT := 80.0
const CHEST_PICKUP_RADIUS := 40.0
const CHEST_LOOT_AMOUNT := 10
const CHEST_SPRITE_WORLD_HEIGHT := 48.0
const LOOT_ICON_WORLD_HEIGHT := 36.0
const LOOT_FLOAT_RISE := 48.0
const LOOT_FLOAT_SECONDS := 1.0
const CHEST_TEXTURE_PATH := "res://images/background/treasure_chest.png"
const PALISADE_FRONT_PATH := "res://images/walls/palisade_front.png"
const PALISADE_BACK_PATH := "res://images/walls/palisade_back.png"
## Capture points per _client_update_capture RPC tick (XL has 11 CPs).
const CAPTURE_SYNC_BATCH_SIZE := 6

var sync_timer := 0.0
var _last_sent_cp_owner: Dictionary = {}
var _last_sent_resources: Dictionary = {}
var _capture_hud_sent := false
var player_slot := {}  # pid -> int (index into MapConfig.start_positions)
var army_index_per_player := {}
## Server-only capture sim: { id, type, x, y, owner_pid, resource_timer }
var _server_captures: Array = []
var _server_chests: Array = []
var _chest_nodes: Dictionary = {}
var _walls: Array = []
var _next_wall_id := 0
var _wall_root: Node3D
var _wall_preview: Node3D
var _wall_placing := false
var _wall_have_start := false
var _wall_start := Vector2.ZERO
var _palisade_front: Texture2D
var _palisade_back: Texture2D
var _palisade_section_len := 60.0
var _wall_steep_mats: Array = []
## A click this close to a live fence end joins that end.
const PALISADE_SNAP_RADIUS := 24.0
## Dig tool (defence system 2). One radio is active; the other polygon stays drawn.
const DIG_CLOSE_RADIUS := 18.0
const DIG_LINE_LIFT := 0.4
var _dig_placing := false
var _dig_raise := true
var _raise_pts := PackedVector2Array()
var _lower_pts := PackedVector2Array()
var _raise_closed := false
var _lower_closed := false
var _dig_cursor := Vector2.ZERO
var _dig_have_cursor := false
var _dig_tools: VBoxContainer
var _dig_radio_group: ButtonGroup
var _dig_start_btn: Button
var _dig_raise_lines: MeshInstance3D
var _dig_lower_lines: MeshInstance3D

var _camera: Camera3D
var _camera_pivot: Node3D
var _camera_distance: float = 500.0
var _look_at_xz: Vector2 = Vector2.ZERO
var _smoothed_ground_y: float = 0.0
var _smoothed_ahead_ground_y: float = 0.0
var _smoothed_pitch_deg: float = CAMERA_PITCH_MAX_DEG
var _camera_smoothing_initialized: bool = false
var _pan_bounds_cache_pivot: Vector2 = Vector2(INF, INF)
var _pan_bounds_cache_dist: float = -1.0
var _pan_bounds_cache_result: Vector4 = Vector4.ZERO
var _pan_drag := false
var _last_mouse: Vector2
var free_view_camera := false
## Radians; 0 = looking north (-Z), positive turns the view left (counter-clockwise from above).
var _camera_yaw := 0.0
## Portrait double-click: glide _look_at_xz toward this army until it arrives or the player pans.
var _camera_focus_army = null
var _free_pitch_deg := FREE_VIEW_PITCH_DEFAULT_DEG
var _free_view_checkbox: CheckBox = null

var armies: Array = []
var _map_dragons: Array = []
var _dragon_ai_timer: float = 0.0
const DRAGON_AI_TICK := 0.5
var capture_points: Array = []
var top_bar = null
var _info_tooltip = null
var _pinned_tooltip_kind := ""
var _pinned_tooltip_id: Variant = null
var _pinned_tooltip_pos := Vector2.ZERO
var _hover_resource_key := ""
## Bottom SelectionBar (clients only): order mode, stance, selected-army portraits, tools.
var _selection_bar = null
var _selection_bar_refresh_t := 0.0
var game_over := false
var selected_armies: Array = []
var _marquee_start_screen: Vector2 = Vector2.ZERO
var _marquee_end_screen: Vector2 = Vector2.ZERO
var _marquee_active: bool = false
var _marquee_moved: bool = false
var _marquee_overlay: Control
var _rmb_press_screen: Vector2 = Vector2.ZERO
var _rmb_press_ground: Vector2 = Vector2.ZERO
var _rmb_drag_active: bool = false
var _ghost_root_3d: Node3D
var _ghost_marker_mat: StandardMaterial3D
var _ghost_marker_invalid_mat: StandardMaterial3D
var _move_goal_markers_3d: Node3D
var _move_goal_slot_mat: StandardMaterial3D
var _move_goal_dot_mesh: Mesh
const MOVE_GOAL_DOT_RADIUS := 1.2
const MOVE_GOAL_DOT_LIFT := 0.08
var _pending_client_orders: Array = []
var _move_osc_logged := false
var _show_unit_range: bool = false
var _draft_size_spin: SpinBox = null
var _draft_status: Label = null
var _range_markers_3d: Node3D
var _sun_azimuth_deg: float = 275.0
var _sun_elevation_deg: float = 0.0
var _sun_energy: float = 0.12
var _sun_light_color: Color = Color(1.0, 0.98, 0.95)
var _lighting_azimuth_value_label: Label = null
var _lighting_elevation_value_label: Label = null
var _lighting_energy_value_label: Label = null
var _lighting_summary_label: Label = null
var _anim_speed_value_label: Label = null
const MARQUEE_DRAG_THRESHOLD := 6.0
const RMB_DRAG_CLICK_THRESHOLD := 14.0
## Terrain height grid built in `_build_terrain()`; used as fallback when physics raycast misses.
var _terrain_heights: PackedFloat32Array = PackedFloat32Array()
var _terrain_cols: int = 0
var _terrain_rows: int = 0
var _terrain_step: float = _TERRAIN_STEP
var _max_terrain_height: float = 0.0
var _water_basins: Array = []
var _walkability: WalkabilityGrid = null
var _chunks = null
var _terrain_p50: float = 0.0
var _terrain_p90: float = 0.0
var water_from_cache := false
## Tests set these before the node enters the tree.
var force_stream_terrain := false
var force_dedicated_visuals := false
## When true, World is a map-editor preview: terrain only, local camera, no match/UI/RPCs.
var preview_only := false

func _map_diagonal() -> float:
	return sqrt(MapConfig.width * MapConfig.width + MapConfig.height * MapConfig.height)

func _camera_max_distance() -> float:
	return maxf(CAMERA_MAX_DISTANCE, _map_diagonal() * 0.45)

func _camera_far() -> float:
	return maxf(8000.0, _map_diagonal() + _max_terrain_height + _camera_max_distance() * 2.0)

func _camera_pan_speed() -> float:
	return CAMERA_PAN_SPEED * (MapConfig.width / 1280.0)

func _ground_ray_length() -> float:
	return _map_diagonal() + _max_terrain_height + 2000.0

func _refresh_terrain_heights() -> void:
	_recompute_max_terrain_height()
	var percentiles := _terrain_percentiles(_terrain_heights)
	_terrain_p50 = percentiles.x
	_terrain_p90 = percentiles.y
	_sync_height_grids()
	if _chunks != null:
		_chunks.set_tint_stats(_terrain_p50, _terrain_p90, _max_terrain_height)

func _recompute_max_terrain_height() -> void:
	_max_terrain_height = 0.0
	for h in _terrain_heights:
		if h > _max_terrain_height:
			_max_terrain_height = h

func _sun_orbit_position(
	azimuth_deg: float,
	elevation_deg: float,
	center: Vector3,
	radius: float
) -> Vector3:
	var az := deg_to_rad(azimuth_deg)
	var el := deg_to_rad(elevation_deg)
	var cos_el := cos(el)
	return center + Vector3(
		sin(az) * cos_el * radius,
		sin(el) * radius,
		-cos(az) * cos_el * radius
	)

func _lighting_shadow_max_distance(lighting: Dictionary) -> float:
	var configured: float = float(lighting.get("shadow_max_distance", -1.0))
	if configured >= 0.0:
		return configured
	# Cap at the view. A shadow map the size of the whole map goes soft on large maps.
	return minf(2000.0, maxf(800.0, _map_diagonal() * 0.35 + _max_terrain_height * 1.5))

func _configure_map_lighting() -> void:
	var cfg := MapConfig.get_lighting()
	_sun_azimuth_deg = cfg.sun_azimuth_deg
	_sun_elevation_deg = cfg.sun_elevation_deg
	_sun_energy = cfg.energy
	var color_arr: Array = cfg.color
	_sun_light_color = Color(
		float(color_arr[0]),
		float(color_arr[1]),
		float(color_arr[2])
	)
	_apply_sun_lighting()
	var shadow_dist := _lighting_shadow_max_distance(cfg)
	print(
		"TEST_LIGHTING_OK: az=%.1f el=%.1f energy=%.2f shadow=%.1f max_h=%.1f"
		% [_sun_azimuth_deg, _sun_elevation_deg, _sun_energy, shadow_dist, _max_terrain_height]
	)

func _apply_sun_lighting() -> void:
	var light := get_node_or_null("DirectionalLight3D")
	if light == null:
		return
	var cfg := MapConfig.get_lighting()
	var center := Vector3(
		MapConfig.width * 0.5,
		_max_terrain_height * 0.5,
		MapConfig.height * 0.5
	)
	var orbit_radius := maxf(
		_map_diagonal() * 0.35,
		_max_terrain_height * 2.5 + 300.0
	)
	light.global_position = _sun_orbit_position(
		_sun_azimuth_deg, _sun_elevation_deg, center, orbit_radius
	)
	light.look_at(center, Vector3.UP)
	light.light_color = _sun_light_color
	light.light_energy = _sun_energy
	light.directional_shadow_max_distance = _lighting_shadow_max_distance(cfg)
	_update_lighting_tuning_display()

func _update_lighting_tuning_display() -> void:
	if _lighting_azimuth_value_label != null:
		_lighting_azimuth_value_label.text = "%.0f" % _sun_azimuth_deg
	if _lighting_elevation_value_label != null:
		_lighting_elevation_value_label.text = "%.0f" % _sun_elevation_deg
	if _lighting_energy_value_label != null:
		_lighting_energy_value_label.text = "%.2f" % _sun_energy
	if _anim_speed_value_label != null and _unit_renderer != null:
		_anim_speed_value_label.text = "%.2f" % _unit_renderer.anim_speed()
	if _lighting_summary_label != null:
		_lighting_summary_label.text = (
			'"sun_azimuth_deg": %.1f, "sun_elevation_deg": %.1f, "energy": %.2f'
			% [_sun_azimuth_deg, _sun_elevation_deg, _sun_energy]
		)

func _on_lighting_azimuth_changed(value: float) -> void:
	_sun_azimuth_deg = value
	_apply_sun_lighting()

func _on_lighting_elevation_changed(value: float) -> void:
	_sun_elevation_deg = value
	_apply_sun_lighting()

func _on_lighting_energy_changed(value: float) -> void:
	_sun_energy = value
	_apply_sun_lighting()

func _on_anim_speed_changed(value: float) -> void:
	if _unit_renderer != null:
		_unit_renderer.set_anim_speed(value)
	if _anim_speed_value_label != null:
		_anim_speed_value_label.text = "%.2f" % value

## Audio, sun lighting and sprite anim speed live in the top-right Menu fold-out (TopBar).
func _setup_settings_menu() -> void:
	if top_bar == null or not top_bar.has_method("settings_vbox"):
		return
	var vbox: VBoxContainer = top_bar.settings_vbox()
	if vbox == null:
		return

	var audio_title := Label.new()
	audio_title.text = "Audio"
	audio_title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(audio_title)
	var volume: Node = (load("res://VolumePanel.tscn") as PackedScene).instantiate()
	vbox.add_child(volume)

	var light_title := Label.new()
	light_title.text = "Sun lighting"
	light_title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(light_title)

	_add_lighting_slider_row(vbox, "Azimuth", 0.0, 360.0, 1.0, _sun_azimuth_deg, _on_lighting_azimuth_changed, "azimuth")
	_add_lighting_slider_row(vbox, "Elevation", 0.0, 90.0, 1.0, _sun_elevation_deg, _on_lighting_elevation_changed, "elevation")
	_add_lighting_slider_row(vbox, "Energy", 0.0, 2.0, 0.01, _sun_energy, _on_lighting_energy_changed, "energy")
	if not multiplayer.is_server():
		var anim_title := Label.new()
		anim_title.text = "Sprite anim"
		anim_title.add_theme_font_size_override("font_size", 14)
		vbox.add_child(anim_title)
		var initial_speed := _UnitRenderer.ANIM_SPEED_DEFAULT
		if _unit_renderer != null:
			initial_speed = _unit_renderer.anim_speed()
		_add_lighting_slider_row(
			vbox,
			"Speed",
			_UnitRenderer.ANIM_SPEED_MIN,
			_UnitRenderer.ANIM_SPEED_MAX,
			0.05,
			initial_speed,
			_on_anim_speed_changed,
			"anim_speed"
		)
		var cam_title := Label.new()
		cam_title.text = "Camera"
		cam_title.add_theme_font_size_override("font_size", 14)
		vbox.add_child(cam_title)
		_free_view_checkbox = CheckBox.new()
		_free_view_checkbox.name = "FreeViewCameraCheckBox"
		_free_view_checkbox.text = "free_view_camera"
		_free_view_checkbox.tooltip_text = "W/S forward/back, A/D strafe, Q clockwise / E counter-clockwise or middle-drag rotate, middle-drag up/down tilt"
		_free_view_checkbox.focus_mode = Control.FOCUS_NONE
		_free_view_checkbox.toggled.connect(set_free_view_camera)
		vbox.add_child(_free_view_checkbox)
		# Auto-test visibility checks assume the default camera.
		if not GameState.is_auto_test:
			set_free_view_camera(_load_free_view_setting(), false)

	var hint := Label.new()
	hint.text = "Copy for map JSON:"
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(0.85, 0.85, 0.85))
	vbox.add_child(hint)

	_lighting_summary_label = Label.new()
	_lighting_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lighting_summary_label.add_theme_font_size_override("font_size", 11)
	_lighting_summary_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.7))
	vbox.add_child(_lighting_summary_label)
	_update_lighting_tuning_display()

func _add_lighting_slider_row(
	parent: Control,
	label_text: String,
	min_v: float,
	max_v: float,
	step: float,
	initial: float,
	changed_cb: Callable,
	value_key: String
) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var name_label := Label.new()
	name_label.text = label_text
	name_label.custom_minimum_size = Vector2(70.0, 0.0)
	name_label.add_theme_font_size_override("font_size", 12)
	row.add_child(name_label)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value = initial
	slider.value_changed.connect(changed_cb)
	row.add_child(slider)

	var value_label := Label.new()
	value_label.custom_minimum_size = Vector2(44.0, 0.0)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	value_label.add_theme_font_size_override("font_size", 12)
	if value_key == "energy" or value_key == "anim_speed":
		value_label.text = "%.2f" % initial
	else:
		value_label.text = "%.0f" % initial
	match value_key:
		"azimuth":
			_lighting_azimuth_value_label = value_label
		"elevation":
			_lighting_elevation_value_label = value_label
		"energy":
			_lighting_energy_value_label = value_label
		"anim_speed":
			_anim_speed_value_label = value_label
	row.add_child(value_label)

## Client-only: log TEST_ALL_UNITS_* markers for automated detection (both teams visible, overview frustum).
## Units are GPU instances now, so "scene visible" means the renderer group for the unit is visible
## and the unit is alive; the frustum check uses sim positions.
func _log_unit_visibility(phase: String) -> void:
	if multiplayer.is_server() or _camera == null or _sim == null:
		return
	var pname: String = GameState.local_player_name
	var total := 0
	var vis := 0
	var renderer_visible: bool = _unit_renderer != null and _unit_renderer.is_visible_in_tree()
	for i in range(_sim.count):
		if not _sim.is_alive(i):
			continue
		total += 1
		if renderer_visible:
			vis += 1
	if total == 0:
		print("TEST_ALL_UNITS_SCENE_VISIBLE_FAIL: client=%s phase=%s visible=0 total=0" % [pname, phase])
	elif vis == total:
		print("TEST_ALL_UNITS_SCENE_VISIBLE: client=%s phase=%s visible=%d total=%d" % [pname, phase, vis, total])
	else:
		print("TEST_ALL_UNITS_SCENE_VISIBLE_FAIL: client=%s phase=%s visible=%d total=%d" % [pname, phase, vis, total])
	var saved_look := _look_at_xz
	var saved_dist := _camera_distance
	_look_at_xz = Vector2(MapConfig.width / 2.0, MapConfig.height / 2.0)
	_camera_distance = _camera_max_distance()
	_camera_smoothing_initialized = false
	_update_camera_position(0.0)
	var in_frustum := 0
	for i in range(_sim.count):
		if not _sim.is_alive(i):
			continue
		var x: float = _sim.pos_x[i]
		var z: float = _sim.pos_z[i]
		if _camera.is_position_in_frustum(Vector3(x, get_ground_height_at(x, z) + UNIT_HALF_HEIGHT, z)):
			in_frustum += 1
	if total > 0 and in_frustum == total:
		print("TEST_ALL_UNITS_IN_FRUSTUM: client=%s phase=%s ok=true visible=%d total=%d" % [pname, phase, in_frustum, total])
	else:
		print("TEST_ALL_UNITS_IN_FRUSTUM_FAIL: client=%s phase=%s in_frustum=%d total_alive=%d" % [pname, phase, in_frustum, total])
	_look_at_xz = saved_look
	_camera_distance = saved_dist
	_camera_smoothing_initialized = false
	_update_camera_position(0.0)

func _schedule_visibility_checks() -> void:
	if multiplayer.is_server():
		return
	get_tree().create_timer(0.2).timeout.connect(_on_visibility_spawn_timeout)
	get_tree().create_timer(25.0).timeout.connect(_on_visibility_mid_timeout)

func _on_visibility_spawn_timeout() -> void:
	_log_unit_visibility("spawn")

func _on_visibility_mid_timeout() -> void:
	if game_over:
		return
	_log_unit_visibility("mid_match")

func _log_load_ms(stage: String, t0: int) -> void:
	var ms := float(Time.get_ticks_usec() - t0) / 1000.0
	print("TEST_MAP_LOAD_MS: stage=%s ms=%.1f map=%s" % [stage, ms, MapConfig.map_size])

func _enet_peer() -> ENetMultiplayerPeer:
	var peer = multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer:
		return peer
	return null

func _dedicated_server() -> bool:
	if force_dedicated_visuals:
		return true
	var peer := _enet_peer()
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and multiplayer.is_server()

func _stream_terrain() -> bool:
	if _dedicated_server():
		return false
	if force_stream_terrain or preview_only:
		return true
	var peer := _enet_peer()
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and not multiplayer.is_server()

func _clear_ground_collision() -> void:
	var gc := get_node_or_null("GroundCollision")
	if gc is StaticBody3D:
		gc.collision_layer = 2
		gc.collision_mask = 0
		var shape_node := gc.get_node_or_null("CollisionShape3D")
		if shape_node is CollisionShape3D:
			shape_node.shape = null

func _load_map_content() -> void:
	var t_all := Time.get_ticks_usec()
	_build_terrain()
	var t_water := Time.get_ticks_usec()
	add_water()
	_log_load_ms("water", t_water)
	var t_walk := Time.get_ticks_usec()
	_build_walkability()
	_log_load_ms("walkability", t_walk)
	if _dedicated_server():
		var ground := get_node_or_null("Ground")
		if ground is MeshInstance3D:
			ground.mesh = null
		print("TEST_TERRAIN_VISUALS_SKIPPED: map=%s" % MapConfig.map_size)
		_log_load_ms("total", t_all)
		return
	if _multiplayer_active() and not multiplayer.is_server():
		_look_at_xz = _local_start_look_xz()
	_ensure_ground_material()
	_configure_map_lighting()
	var t_mesh := Time.get_ticks_usec()
	_build_terrain_view()
	_log_load_ms("mesh", t_mesh)
	var t_veg := Time.get_ticks_usec()
	_build_vegetation()
	_apply_foliage_lod()
	_log_load_ms("vegetation", t_veg)
	var t_bg := Time.get_ticks_usec()
	_build_background()
	_log_load_ms("background", t_bg)
	_log_load_ms("total", t_all)

func _build_terrain_view() -> void:
	var ground := get_node_or_null("Ground")
	if ground == null:
		ground = Node3D.new()
		ground.name = "Ground"
		add_child(ground)
	if ground is MeshInstance3D:
		ground.mesh = null
	_chunks = _TerrainChunks.new()
	_chunks.setup(
		self, ground, _terrain_heights, _terrain_cols, _terrain_rows, _terrain_step,
		_walkability, _terrain_p50, _terrain_p90, _max_terrain_height
	)
	if _stream_terrain():
		_chunks.build_near_and_queue(_look_at_xz)
	else:
		_chunks.build_all()
	_bind_fog_material()
	print("TEST_TERRAIN_CHUNKS: built=%d total=%d streamed=%s map=%s" % [
		_chunks.built_count(), _chunks.total_count(), _stream_terrain(), MapConfig.map_size
	])

func _pump_terrain_chunks() -> void:
	if _chunks == null or not _chunks.streaming:
		return
	_chunks.note_camera(_look_at_xz)
	_chunks.pump(_TerrainChunks.BUILDS_PER_FRAME)
	if _chunks.props_dirty:
		_chunks.props_dirty = false
		_apply_foliage_lod()

func _apply_foliage_lod() -> void:
	if _chunks == null:
		return
	var foliage := get_node_or_null("Foliage")
	if foliage == null:
		return
	for child in foliage.get_children():
		if child is Node3D:
			_chunks.apply_prop(child)

func ground_chunk_meshes() -> Array:
	var out: Array = []
	var ground := get_node_or_null("Ground")
	if ground == null:
		return out
	if ground is MeshInstance3D and ground.mesh != null:
		out.append(ground)
	for child in ground.get_children():
		if child is MeshInstance3D and child.mesh != null:
			out.append(child)
	return out

func _ready():
	_init_offmap_lanes()
	_look_at_xz = Vector2(MapConfig.width / 2.0, MapConfig.height / 2.0)
	_clear_ground_collision()
	_ensure_palisade_textures()
	_load_map_content()
	if preview_only:
		_setup_camera()
		_add_play_boundary_line()
		return
	_setup_sim()
	# Match setup only when real lobby has registered players (skip standalone tests with empty GameState).
	if multiplayer.is_server() and GameState.players.size() >= 2:
		GameState.reset_match_state()
		_set_player_sides()
		_spawn_armies()
		_spawn_capture_points()
		_spawn_chests()
	if not multiplayer.is_server():
		_look_at_xz = _local_start_look_xz()
		_setup_camera()
		_setup_selection_overlay()
		_setup_background_music()
	_setup_topbar()
	_setup_settings_menu()
	if not multiplayer.is_server():
		_setup_selection_bar()
	_add_play_boundary_line()
	_setup_perf_monitor()
	if not multiplayer.is_server():
		call_deferred("_notify_client_world_ready")

var _perf_monitor: Node = null

func _setup_perf_monitor() -> void:
	if not _multiplayer_active():
		return
	_perf_monitor = preload("res://PerfMonitor.gd").new()
	_perf_monitor.name = "PerfMonitor"
	_perf_monitor.set_unit_count_callback(_alive_unit_count)
	_perf_monitor.set_extra_stats_callback(_sim_health_stats)
	add_child(_perf_monitor)

## Anti-regression counters: hard position snaps (A->B->A teleports), units animated as
## walking without displacement, client tick drift against the server clock, medium
## (blended) corrections and orders that arrived after their execution tick. Reset after
## every report; see tests.json for the asserted bounds.
func _sim_health_stats() -> String:
	if _sim == null:
		return ""
	var s := "snaps=%d walk_in_place=%d tick_drift=%d corr=%d late_orders=%d" % [
		_sim.snap_count, _sim.walk_in_place_count, absi(_tick_drift), _sim.corr_count, _late_orders
	]
	if not multiplayer.is_server():
		print("TEST_SIM_CLIENT %s army_corr=%d repaths=%d units=%d" % [s, _army_sync_corrections, _anchor_repaths, _sim.alive_count])
		if _sim.move_oscillation and not _move_osc_logged:
			_move_osc_logged = true
			print("TEST_MOVE_OSCILLATION_FAIL: unit=%d reversals=%d window=2.0s %s" % [
				_sim.move_oscillation_id, _sim.move_oscillation_count, _sim.move_oscillation_info
			])
	_army_sync_corrections = 0
	_sim.snap_count = 0
	_sim.walk_in_place_count = 0
	_sim.corr_count = 0
	_late_orders = 0
	_anchor_repaths = 0
	return s

func _alive_unit_count() -> int:
	if _sim == null:
		return 0
	var n := 0
	for i in range(_sim.count):
		if _sim.is_alive(i):
			n += 1
	return n

## Simulation core shared by server and clients. The server is authoritative (damage, deaths,
## routs); clients run the same movement sim from the same order stream and get corrected by
## packed snapshots. Units are ids into the sim arrays; there are no unit nodes anywhere.
func _setup_sim() -> void:
	_sim = _UnitSim.new()
	_sim.setup(_walkability, float(MapConfig.width), float(MapConfig.height), multiplayer.is_server())
	if not _terrain_heights.is_empty():
		_sim.set_height_grid(_terrain_heights, _terrain_cols, _terrain_rows, _terrain_step)
	_net = _NetSync.new()
	_net.setup(float(MapConfig.width), float(MapConfig.height))
	if not multiplayer.is_server():
		_unit_renderer = _UnitRenderer.new()
		_unit_renderer.name = "UnitRenderer"
		_unit_renderer.sim = _sim
		_unit_renderer.set_tick_dt(_UnitSim.SIM_DT)
		if not _terrain_heights.is_empty():
			_unit_renderer.set_height_grid(_terrain_heights, _terrain_cols, _terrain_rows, _terrain_step)
		add_child(_unit_renderer)
		_fog = _FogOfWar.new()
		_fog.setup(float(MapConfig.width), float(MapConfig.height))
		_unit_renderer.viewer_pid = multiplayer.get_unique_id()
		_unit_renderer.fog_visible = Callable(_fog, "is_explored")
		_bind_fog_material()
		_apply_fog_to_props()
		_unit_audio = _UnitAudio.new()
		_unit_audio.name = "UnitAudio"
		_unit_audio.sim = _sim
		_unit_audio.ground_height_fn = get_ground_height_at
		add_child(_unit_audio)

## ---------------------------------------------------------------------------------------------
## Shared tick. The server is the tick master and runs a plain fixed-step accumulator. A
## client slaves its sim tick to the server's: the spawn payload seeds the tick, every
## snapshot header / _client_tick_sync refines a wall-clock -> server-tick offset, and the
## client steps until its sim reaches the estimated server tick (wall-time budgeted per
## frame, never dropping time). Orders carry the tick they execute on, so both sims apply
## them to identical state.
## ---------------------------------------------------------------------------------------------

## Max sim steps per physics frame on the server before the remainder is carried over.
const SERVER_MAX_STEPS_PER_FRAME := 8
## Client catch-up budget per physics frame (ms); leftover ticks are run next frame.
const CLIENT_STEP_BUDGET_MS := 12.0
## Backlog beyond which a client fast-forwards its tick instead of simulating every step.
const SIM_RESYNC_TICKS := 20
## Server sends _client_tick_sync every this many ticks (snapshots carry the tick as well).
const TICK_SYNC_PERIOD := 10

var _clock_offset_ticks: float = 0.0
var _clock_synced := false
var _tick_drift := 0
var _late_orders := 0
var _anchor_repaths := 0
## Client: sim and clock frozen from spawn payload until _client_clock_reseed (server start
## barrier while units/meshes are built). Stepping or accepting tick_sync during this window
## is what produced TEST_SIM_RESYNC and late_orders at match start under stress.
var _client_match_barrier := false

func _local_wall_ticks() -> float:
	return float(Time.get_ticks_usec()) / (_UnitSim.SIM_DT * 1000000.0)

func _half_rtt_ticks() -> float:
	var mp = multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer and _multiplayer_active():
		var p = mp.get_peer(1)
		if p != null:
			return float(p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME)) * 0.5 / (_UnitSim.SIM_DT * 1000.0)
	return 0.0

## Client: fold a server tick observation into the clock estimate. `hard` re-seeds it.
func _note_server_tick(server_tick: int, hard: bool = false) -> void:
	if multiplayer.is_server():
		return
	var est := float(server_tick) + _half_rtt_ticks() - _local_wall_ticks()
	if hard or not _clock_synced:
		_clock_offset_ticks = est
		_clock_synced = true
		return
	# Packets that were delayed in flight only look "older" (lower estimate); follow those
	# slowly, follow fresher ones faster so the estimate hugs the true clock.
	_clock_offset_ticks = lerpf(_clock_offset_ticks, est, 0.3 if est > _clock_offset_ticks else 0.05)

func _client_target_tick() -> int:
	return int(floor(_local_wall_ticks() + _clock_offset_ticks))

@rpc("authority", "unreliable")
func _client_tick_sync(server_tick: int) -> void:
	if _client_match_barrier:
		return
	_note_server_tick(server_tick)

func _step_sim(delta: float) -> void:
	if _sim == null:
		return
	if not multiplayer.is_server() and _client_match_barrier:
		return
	if multiplayer.is_server() or not _clock_synced:
		_step_sim_fixed(delta)
	else:
		_step_sim_slaved()

## Server (and clients with no server clock yet, e.g. headless tests): fixed accumulator,
## remainder always carried, backlog capped so a long stall cannot spiral.
func _step_sim_fixed(delta: float) -> void:
	_sim_accum += delta
	var steps := 0
	while _sim_accum >= _UnitSim.SIM_DT and steps < SERVER_MAX_STEPS_PER_FRAME:
		_sim_accum -= _UnitSim.SIM_DT
		_run_one_tick()
		steps += 1
	var cap := _UnitSim.SIM_DT * float(SIM_RESYNC_TICKS)
	if _sim_accum > cap:
		_sim_accum = cap

## Client: step until the sim tick reaches the estimated server tick.
func _step_sim_slaved() -> void:
	var target := _client_target_tick()
	var backlog: int = target - _sim.tick
	if backlog > SIM_RESYNC_TICKS:
		print("TEST_SIM_RESYNC: backlog=%d ticks, fast-forwarding sim tick %d -> %d" % [backlog, _sim.tick, target - 1])
		_sim.time += float(target - 1 - _sim.tick) * _UnitSim.SIM_DT
		_sim.tick = target - 1
		_run_due_orders()
	var t_start := Time.get_ticks_usec()
	var budget_usec := int(CLIENT_STEP_BUDGET_MS * 1000.0)
	while _sim.tick < target:
		_run_one_tick()
		if Time.get_ticks_usec() - t_start > budget_usec:
			break
	_tick_drift = target - _sim.tick

func _run_one_tick() -> void:
	_run_due_orders()
	var t0 := Time.get_ticks_usec()
	_sim.step(_UnitSim.SIM_DT)
	if _perf_monitor != null:
		_perf_monitor.record_sim_step_ms(float(Time.get_ticks_usec() - t0) / 1000.0)
	_after_sim_tick()

var _last_combat_sim_time: float = -999.0

func _after_sim_tick() -> void:
	if _sim.combat_hits > 0:
		GameState.last_combat_time = Time.get_ticks_msec() / 1000.0
		_last_combat_sim_time = _sim.time
	if multiplayer.is_server():
		_server_after_tick()
	else:
		_client_after_tick()

func _notify_client_world_ready() -> void:
	if multiplayer.is_server():
		return
	rpc_id(1, "_receive_client_world_ready")

@rpc("any_peer", "reliable")
func _receive_client_world_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_clients_world_ready[peer_id] = true
	print("TEST_CLIENT_WORLD_READY: peer %d finished loading World" % peer_id)

func _all_clients_world_ready() -> bool:
	for peer_id in multiplayer.get_peers():
		if not _clients_world_ready.get(peer_id, false):
			return false
	return true

func _init_offmap_lanes() -> void:
	var w: float = MapConfig.width
	var h: float = MapConfig.height
	WEST_SPAWN = Vector2(-120.0, h / 2.0)
	WEST_STOP_X = 80.0
	EAST_STOP_X = w - 80.0
	NORTH_STOP_Y = 80.0
	SOUTH_STOP_Y = h - 80.0

## Build the ground mesh (visible) and collision (physics) from MapConfig.
## This is the ONLY place `MapConfig.sample_height` is called. Every runtime
## height query goes through `get_ground_height_at()` which raycasts against
## collision layer 2, so later objects placed on top of the ground will
## automatically count without touching any call sites.
const _TERRAIN_STEP := 20.0
const _TERRAIN_FLOOR_H := 5.0
const _TERRAIN_TINT_RADIUS := 4
const _TERRAIN_FLAT_SPAN := 4.0
const _TERRAIN_VALLEY_TINT := Color(0.90, 0.95, 0.86)
const _TERRAIN_PEAK_TINT := Color(1.10, 1.06, 0.92)

func _terrain_height_stats(heights: PackedFloat32Array) -> Dictionary:
	var max_h := 0.0
	var sorted: Array = []
	sorted.resize(heights.size())
	for k in range(heights.size()):
		var hv: float = heights[k]
		max_h = maxf(max_h, hv)
		sorted[k] = hv
	sorted.sort()
	var n: int = sorted.size()
	var p50: float = sorted[mini(n / 2, n - 1)] if n > 0 else 0.0
	var p90: float = sorted[mini(int(n * 0.90), n - 1)] if n > 0 else 0.0
	return {"max_h": max_h, "p50": p50, "p90": p90}

func _terrain_local_height_range(
	heights: PackedFloat32Array,
	cols: int,
	rows: int,
	i: int,
	j: int,
	radius: int
) -> Vector2:
	var local_min := INF
	var local_max := -INF
	for dj in range(-radius, radius + 1):
		for di in range(-radius, radius + 1):
			var ni: int = clampi(i + di, 0, cols - 1)
			var nj: int = clampi(j + dj, 0, rows - 1)
			var hv: float = heights[nj * cols + ni]
			local_min = minf(local_min, hv)
			local_max = maxf(local_max, hv)
	return Vector2(local_min, local_max)

func _terrain_vertex_tint_t(
	y: float,
	heights: PackedFloat32Array,
	cols: int,
	rows: int,
	i: int,
	j: int,
	max_h: float,
	p50: float,
	p90: float
) -> float:
	var local_range: Vector2 = _terrain_local_height_range(
		heights, cols, rows, i, j, _TERRAIN_TINT_RADIUS
	)
	var local_min: float = local_range.x
	var span: float = local_range.y - local_min
	var t_local: float = clampf((y - local_min) / maxf(span, 1.0), 0.0, 1.0)
	var t_global: float = clampf((y - p50) / maxf(p90 - p50, 1.0), 0.0, 1.0)
	var t_absolute: float = 0.0
	if max_h > _TERRAIN_FLOOR_H:
		t_absolute = clampf((y - _TERRAIN_FLOOR_H) / (max_h - _TERRAIN_FLOOR_H), 0.0, 1.0)
	var t: float = t_local
	if span < _TERRAIN_FLAT_SPAN:
		t = maxf(t_global, t_absolute * 0.5)
	else:
		t = maxf(t_local, t_global * 0.25)
	return maxf(t, t_absolute)

func _build_terrain() -> void:
	var t_sample := Time.get_ticks_usec()
	var w: float = MapConfig.width
	var h: float = MapConfig.height
	var step: float = _TERRAIN_STEP
	var cols: int = int(ceil(w / step)) + 1
	var rows: int = int(ceil(h / step)) + 1
	var heights := MapConfig.build_height_grid(step, cols, rows)
	_log_load_ms("sample", t_sample)
	_terrain_heights = heights
	_terrain_cols = cols
	_terrain_rows = rows
	_terrain_step = step
	_sync_height_grids()
	_recompute_max_terrain_height()
	var percentiles := _terrain_percentiles(heights)
	_terrain_p50 = percentiles.x
	_terrain_p90 = percentiles.y
	print("TEST_TERRAIN_BUILT: %dx%d samples, step=%d, %d hills, %d ridges, %d spline_ridges, %d plateaus, %d plateau_polygons, %d valleys, %d craters, %d valley_polygons" % [
		cols, rows, int(step), MapConfig._hills.size(), MapConfig._ridges.size(),
		MapConfig._spline_ridges.size(), MapConfig._plateaus.size(), MapConfig._plateau_polygons.size(),
		MapConfig._valleys.size(), MapConfig._craters.size(), MapConfig._valley_polygons.size()
	])


func _sync_height_grids() -> void:
	if _unit_renderer != null:
		_unit_renderer.set_height_grid(_terrain_heights, _terrain_cols, _terrain_rows, _terrain_step)
	if _sim != null:
		_sim.set_height_grid(_terrain_heights, _terrain_cols, _terrain_rows, _terrain_step)

func _terrain_percentiles(heights: PackedFloat32Array) -> Vector2:
	if heights.is_empty():
		return Vector2.ZERO
	var min_h := INF
	var max_h := -INF
	for h in heights:
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
	if max_h <= min_h:
		return Vector2(min_h, max_h)
	var bins := PackedInt32Array()
	bins.resize(256)
	var scale := 255.0 / (max_h - min_h)
	for h in heights:
		bins[clampi(int((h - min_h) * scale), 0, 255)] += 1
	var need50 := int(heights.size() * 0.50)
	var need90 := int(heights.size() * 0.90)
	var acc := 0
	var p50 := min_h
	var p90 := max_h
	var got50 := false
	for i in range(256):
		acc += bins[i]
		var hv := min_h + (max_h - min_h) * (float(i) + 0.5) / 255.0
		if not got50 and acc >= need50:
			p50 = hv
			got50 = true
		if acc >= need90:
			p90 = hv
			break
	return Vector2(p50, p90)

func _terrain_vertex_color(i: int, j: int, y: float, p50: float, p90: float, max_h: float) -> Color:
	var t: float = _terrain_vertex_tint_t(y, _terrain_heights, _terrain_cols, _terrain_rows, i, j, max_h, p50, p90)
	var color := _TERRAIN_VALLEY_TINT.lerp(_TERRAIN_PEAK_TINT, t)
	var walkable := true
	if _walkability != null:
		walkable = _walkability.is_terrain_walkable_cell(i, j)
	color.a = 1.0 if walkable else 0.0
	return color

func _load_ground_texture() -> Texture2D:
	return _load_image_texture(GROUND_TEXTURE_PATH)

func _load_steep_hills_texture() -> Texture2D:
	return _load_image_texture(STEEP_HILLS_TEXTURE_PATH)

func _build_walkability() -> void:
	if _terrain_heights.is_empty():
		return
	var cfg := MapConfig.get_walkability()
	_walkability = WalkabilityGrid.new()
	_walkability.build(
		_terrain_heights,
		_terrain_cols,
		_terrain_rows,
		_terrain_step,
		_water_basins,
		cfg.max_slope_deg
	)
	_apply_ground_walkability_visual()
	print(
		"TEST_WALKABILITY_BUILT: walkable=%d/%d slope_max=%.0f lakes=%d"
		% [
			_walkability.walkable_count(),
			_terrain_cols * _terrain_rows,
			cfg.max_slope_deg,
			_water_basins.size(),
		]
	)

func _build_vegetation() -> void:
	if _walkability == null:
		return
	var foliage := get_node_or_null("Foliage")
	if foliage == null:
		foliage = Node3D.new()
		foliage.name = "Foliage"
		add_child(foliage)
	else:
		for child in foliage.get_children():
			child.queue_free()
	var builder := _VegetationBuilder.new()
	var anchors: Array = builder.build(self, MapConfig)
	for anchor in anchors:
		foliage.add_child(anchor)
	print("TEST_VEGETATION_BUILT: count=%d map=%s" % [anchors.size(), MapConfig.name_])

func _ensure_ground_material() -> void:
	if _ground_mat != null:
		return
	var mat := ShaderMaterial.new()
	mat.shader = GROUND_WALKABLE_SHADER
	var grass_tex := _load_ground_texture()
	var steep_tex := _load_steep_hills_texture()
	if grass_tex != null:
		mat.set_shader_parameter("grass_tex", grass_tex)
	if steep_tex != null:
		mat.set_shader_parameter("steep_tex", steep_tex)
	_ground_mat = mat
	_bind_fog_material()

func _apply_ground_walkability_visual() -> void:
	if _chunks == null:
		return
	_ensure_ground_material()
	_chunks.rebuild_existing()

func _bind_fog_material() -> void:
	var fog_tex: Texture2D
	var fog_enabled := 0.0
	if _fog != null and _fog.texture != null:
		fog_tex = _fog.texture
		fog_enabled = 1.0
	else:
		var blank := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		blank.fill(Color(1, 1, 1, 1))
		fog_tex = ImageTexture.create_from_image(blank)
	var map_size := Vector2(MapConfig.width, MapConfig.height)
	if _ground_mat != null:
		_ground_mat.set_shader_parameter("map_size", map_size)
		_ground_mat.set_shader_parameter("fog_tex", fog_tex)
		_ground_mat.set_shader_parameter("fog_enabled", fog_enabled)
	for mat in _wall_steep_mats:
		if mat == null:
			continue
		mat.set_shader_parameter("map_size", map_size)
		mat.set_shader_parameter("fog_tex", fog_tex)
		mat.set_shader_parameter("fog_enabled", fog_enabled)

## Friendly armies stamp a disc. The radius reaches SIGHT past the outermost living soldier.
func _update_fog() -> void:
	if _fog == null or _sim == null:
		return
	var me := multiplayer.get_unique_id()
	for a in armies:
		if a == null or not is_instance_valid(a) or a.is_routed or a.fc == null:
			continue
		if a.owner_id != me:
			continue
		if _sim.army_alive_count(a.fc) <= 0:
			continue
		_fog.stamp_circle(a.fc.anchor.x, a.fc.anchor.y, _fog_radius(a.fc))
	_fog.end_stamp()
	_apply_fog_to_props()

func _fog_radius(fc) -> float:
	var reach := 0.0
	var ax: float = fc.anchor.x
	var az: float = fc.anchor.y
	for id in fc.members:
		if not _sim.is_alive(id):
			continue
		var dx: float = _sim.pos_x[id] - ax
		var dz: float = _sim.pos_z[id] - az
		reach = maxf(reach, sqrt(dx * dx + dz * dz))
	return reach + _FogOfWar.SIGHT

func _army_in_sight(fc) -> bool:
	if _fog == null:
		return true
	for id in fc.members:
		if _sim.is_alive(id) and _fog.is_explored(_sim.pos_x[id], _sim.pos_z[id]):
			return true
	return false

func _apply_fog_to_props() -> void:
	var foliage := get_node_or_null("Foliage")
	var hidden := 0
	var total := 0
	if foliage != null:
		for anchor in foliage.get_children():
			var sprite := anchor.get_node_or_null("Sprite")
			if sprite is Sprite3D:
				_apply_fog_sprite(sprite, anchor.position.x, anchor.position.z, Color.WHITE)
				total += 1
				if not sprite.visible:
					hidden += 1
	if not _fog_props_init_logged:
		_fog_props_init_logged = true
		print("TEST_FOG_PROPS_INIT: hidden=%d total=%d" % [hidden, total])
	for cp in capture_points:
		var sprite: Sprite3D = cp.get("sprite", null)
		var node: Node3D = cp.get("node", null)
		if sprite == null or node == null:
			continue
		_apply_fog_sprite(sprite, node.position.x, node.position.z, _capture_point_modulate(int(cp.get("owner_pid", 0))))
	for cid in _chest_nodes.keys():
		var anchor: Node3D = _chest_nodes[cid]
		if anchor == null or not is_instance_valid(anchor):
			continue
		var chest_sprite := anchor.get_node_or_null("Sprite")
		if chest_sprite is Sprite3D:
			_apply_fog_sprite(chest_sprite, anchor.position.x, anchor.position.z, Color.WHITE)
	for wall in _walls:
		for sec in wall.sections:
			if not sec.alive:
				continue
			var node: Node = sec.get("node", null)
			if node == null or not is_instance_valid(node):
				continue
			var at: Vector3 = (node as Node3D).position
			for child in node.get_children():
				if child is Sprite3D:
					_apply_fog_sprite(child, at.x, at.z, Color.WHITE)

func _apply_fog_sprite(sprite: Sprite3D, x: float, z: float, base: Color) -> void:
	var shade: float = _fog.light_at(x, z)
	if shade <= 0.0:
		sprite.visible = false
		return
	sprite.visible = true
	sprite.modulate = Color(base.r * shade, base.g * shade, base.b * shade, base.a)

func is_walkable_at(x: float, z: float) -> bool:
	if _walkability == null:
		return true
	return _walkability.is_walkable_world(x, z)

func snap_move_goal_xz(xz: Vector2) -> Vector2:
	xz = _clamp_map_v2(xz)
	if _walkability == null:
		return xz
	return _walkability.nearest_walkable(xz.x, xz.y)

func find_unit_path(from_xz: Vector2, to_xz: Vector2) -> PackedVector2Array:
	if _walkability == null:
		return PackedVector2Array([to_xz])
	return _walkability.find_path(from_xz, to_xz)

func rebuild_from_mapconfig() -> void:
	_init_offmap_lanes()
	var bg := get_node_or_null("Background")
	if bg:
		bg.name = "BackgroundOld"
		bg.queue_free()
	var bounds := get_node_or_null("PlayBoundary")
	if bounds:
		bounds.name = "PlayBoundaryOld"
		bounds.queue_free()
	_load_map_content()
	if _fog != null:
		_apply_fog_to_props()
	_add_play_boundary_line()
	if _camera != null:
		_camera.far = _camera_far()
		_invalidate_pan_bounds_cache()
		_look_at_xz = _clamp_look_at_xz(_look_at_xz)

func add_water() -> void:
	var water_root := get_node_or_null("Water")
	if water_root == null:
		water_root = Node3D.new()
		water_root.name = "Water"
		add_child(water_root)
	for child in water_root.get_children():
		child.queue_free()
	if _terrain_heights.is_empty():
		print("TEST_WATER_BUILT: lakes=0 cells=0")
		_water_basins = []
		return
	var basins: Array = []
	var cached: Dictionary = _WaterBuilder.load_lakes_cache(
		MapConfig.map_size,
		MapConfig.source_path,
		_terrain_cols,
		_terrain_rows,
		_terrain_step,
		MapConfig.width,
		MapConfig.height
	)
	water_from_cache = bool(cached.get("hit", false))
	if water_from_cache:
		basins = cached.lakes
		print("TEST_WATER_CACHE: hit lakes=%d map=%s" % [basins.size(), MapConfig.map_size])
	else:
		basins = _detect_water_basins()
		_stamp_lake_polygons(basins)
		_WaterBuilder.save_lakes_cache(MapConfig.map_size, MapConfig.source_path, basins)
		print("TEST_WATER_CACHE: miss lakes=%d map=%s" % [basins.size(), MapConfig.map_size])
	_water_basins = basins
	var total_cells := 0
	for basin in basins:
		total_cells += int(basin.get("cell_count", 0))
	if _dedicated_server():
		print("TEST_WATER_BUILT: lakes=%d cells=%d" % [basins.size(), total_cells])
		return
	var water_tex := _load_image_texture(LAKES_WATER_TEXTURE_PATH)
	for basin in basins:
		var mat: StandardMaterial3D = _WaterBuilder.make_water_material(water_tex)
		var lake_mesh: MeshInstance3D = _WaterBuilder.make_lake_mesh(basin, mat)
		if lake_mesh.mesh == null:
			continue
		water_root.add_child(lake_mesh)
	print("TEST_WATER_BUILT: lakes=%d cells=%d" % [basins.size(), total_cells])

func _detect_water_basins() -> Array:
	var params: Dictionary = _WaterBuilder.default_params()
	var authored: Array = MapConfig.get_lakes()
	if not authored.is_empty():
		return _WaterBuilder.detect_lakes_from_seeds(
			_terrain_heights,
			_terrain_cols,
			_terrain_rows,
			_terrain_step,
			MapConfig.width,
			MapConfig.height,
			authored
		)
	if MapConfig.map_size == "XL":
		params.min_cells = 12
		params.water_depth = 10.0
		return _WaterBuilder.detect_valley_polygon_lakes(
			_terrain_heights,
			_terrain_cols,
			_terrain_rows,
			_terrain_step,
			MapConfig.width,
			MapConfig.height,
			MapConfig.get_valley_polygons(),
			params
		)
	return _WaterBuilder.detect_lake_basins(
		_terrain_heights,
		_terrain_cols,
		_terrain_rows,
		_terrain_step,
		MapConfig.width,
		MapConfig.height,
		params
	)

func _stamp_lake_polygons(basins: Array) -> void:
	for basin in basins:
		if typeof(basin) != TYPE_DICTIONARY:
			continue
		var poly: PackedVector2Array = basin.get("polygon", PackedVector2Array())
		if poly.size() >= 3:
			continue
		basin["polygon"] = _WaterBuilder.build_polygon_from_basin(basin)

func _build_background() -> void:
	# Painted horizon on every map edge. Each quad stands vertically, bottom
	# flush with y=0, and its front faces the map. Back faces are culled, so a
	# camera outside that edge (looking at the back) does not see it.
	var path := "res://images/background/background.png"
	var tex: Texture2D = null
	var img := Image.new()
	if img.load(path) == OK:
		tex = ImageTexture.create_from_image(img)
	elif ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			tex = res as Texture2D
	if tex == null:
		push_warning("Background image not found at %s" % path)
		return
	var old_bg := get_node_or_null("Background")
	if old_bg:
		old_bg.name = "BackgroundOld"
		old_bg.queue_free()
	var src_w: float = float(tex.get_width())
	var src_h: float = float(tex.get_height())
	if src_w <= 0.0 or src_h <= 0.0:
		push_warning("Background image has invalid dimensions")
		return
	const MARGIN: float = 20.0
	var aspect: float = src_h / src_w
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	# One unit outside the playable edge. Local +Z is the visible face; yaw
	# turns that face toward the interior. Span is the edge length.
	var edges: Array[Dictionary] = [
		{"span": MapConfig.width, "pos": Vector3(MapConfig.width * 0.5, 0.0, -1.0), "yaw": 0.0},
		{"span": MapConfig.width, "pos": Vector3(MapConfig.width * 0.5, 0.0, MapConfig.height + 1.0), "yaw": PI},
		{"span": MapConfig.height, "pos": Vector3(-1.0, 0.0, MapConfig.height * 0.5), "yaw": PI * 0.5},
		{"span": MapConfig.height, "pos": Vector3(MapConfig.width + 1.0, 0.0, MapConfig.height * 0.5), "yaw": -PI * 0.5},
	]
	var root := Node3D.new()
	root.name = "Background"
	for edge in edges:
		var panel_w: float = float(edge["span"]) + 2.0 * MARGIN
		var panel_h: float = panel_w * aspect
		var quad := QuadMesh.new()
		quad.size = Vector2(panel_w, panel_h)
		var panel := MeshInstance3D.new()
		panel.mesh = quad
		panel.material_override = mat
		var pos: Vector3 = edge["pos"]
		panel.position = Vector3(pos.x, panel_h * 0.5, pos.z)
		panel.rotation.y = float(edge["yaw"])
		panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(panel)
	add_child(root)
	print("TEST_BACKGROUND_BUILT: edges=%d" % edges.size())

func _setup_selection_overlay():
	var layer := CanvasLayer.new()
	layer.layer = 50
	layer.name = "SelectionMarqueeLayer"
	add_child(layer)
	_marquee_overlay = _MarqueeRectOverlay.new()
	layer.add_child(_marquee_overlay)

func _setup_background_music() -> void:
	if get_node_or_null("BackgroundMusic") != null:
		return
	var stream: AudioStream = load(BG_MUSIC_PATH)
	if stream == null:
		push_warning("World: background music missing at %s" % BG_MUSIC_PATH)
		return
	if stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = true
	var player := AudioStreamPlayer.new()
	player.name = "BackgroundMusic"
	player.stream = stream
	player.bus = AudioSettings.get_music_bus_name()
	if AudioServer.get_bus_index(player.bus) < 0:
		push_warning("World: Music bus missing; background music will use Master")
		player.bus = &"Master"
	add_child(player)
	player.play()

func _setup_camera():
	_camera = get_node_or_null("Camera3D")
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		add_child(_camera)
	# Pivot: position at look-at; camera is child, offset by distance
	_camera_pivot = Node3D.new()
	_camera_pivot.name = "CameraPivot"
	add_child(_camera_pivot)
	_camera.reparent(_camera_pivot)
	# Closer views: reduce clipping through nearby geometry
	_camera.near = 0.35
	_camera.far = _camera_far()
	# Default is false; without an active camera the viewport draws no 3D (ground, units, CPs all missing).
	_camera.current = true
	_camera_smoothing_initialized = false
	_update_camera_position(0.0)

## 0 = zoomed out (overview), 1 = zoomed in (soldier-like framing).
func _camera_zoom_t() -> float:
	var max_dist := _camera_max_distance()
	var span := max_dist - CAMERA_MIN_DISTANCE
	if span <= 0.001:
		return 0.0
	return clampf((max_dist - _camera_distance) / span, 0.0, 1.0)

func _target_pitch_deg_for_zoom() -> float:
	if free_view_camera:
		return _free_pitch_deg
	var t := _camera_zoom_t()
	return lerpf(CAMERA_PITCH_MAX_DEG, CAMERA_PITCH_MIN_DEG, t)

## Ground direction the camera looks along (map X/Z).
func camera_forward_xz() -> Vector2:
	return Vector2(-sin(_camera_yaw), -cos(_camera_yaw))

func camera_right_xz() -> Vector2:
	return Vector2(cos(_camera_yaw), -sin(_camera_yaw))

## Camera position relative to the focus point for the given pitch.
func _camera_offset(pitch_rad: float) -> Vector3:
	var horiz := _camera_distance * cos(pitch_rad)
	return Vector3(horiz * sin(_camera_yaw), _camera_distance * sin(pitch_rad), horiz * cos(_camera_yaw))

## Free view pan per second for inputs in -1..1 (forward = W, strafe = D).
func free_view_pan_vector(forward: float, strafe: float) -> Vector2:
	var v := camera_forward_xz() * forward + camera_right_xz() * strafe
	if v.length_squared() > 1.0:
		v = v.normalized()
	return v * _camera_pan_speed()

func rotate_free_view(yaw_delta_rad: float, pitch_delta_deg: float = 0.0) -> void:
	_camera_yaw = wrapf(_camera_yaw + yaw_delta_rad, -PI, PI)
	_free_pitch_deg = clampf(_free_pitch_deg + pitch_delta_deg, FREE_VIEW_PITCH_MIN_DEG, FREE_VIEW_PITCH_MAX_DEG)

func set_free_view_camera(enabled: bool, save := true) -> void:
	free_view_camera = enabled
	_camera_yaw = 0.0
	_free_pitch_deg = FREE_VIEW_PITCH_DEFAULT_DEG
	_pan_drag = false
	_camera_smoothing_initialized = false
	_invalidate_pan_bounds_cache()
	_look_at_xz = _clamp_look_at_xz(_look_at_xz)
	if _free_view_checkbox != null and _free_view_checkbox.button_pressed != enabled:
		_free_view_checkbox.set_pressed_no_signal(enabled)
	if save:
		var cfg := ConfigFile.new()
		cfg.load(CAMERA_SETTINGS_PATH)
		cfg.set_value("camera", "free_view_camera", enabled)
		cfg.save(CAMERA_SETTINGS_PATH)

func _load_free_view_setting() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(CAMERA_SETTINGS_PATH) != OK:
		return true
	return bool(cfg.get_value("camera", "free_view_camera", true))

func _terrain_focus_y(zoom_t: float, ground_y: float) -> float:
	var eye := lerpf(CAMERA_EYE_HEIGHT_MAX, CAMERA_EYE_HEIGHT_MIN, zoom_t)
	return ground_y + eye

func _terrain_camera_clearance(zoom_t: float) -> float:
	return lerpf(CAMERA_CLEARANCE_MAX, CAMERA_CLEARANCE_MIN, zoom_t)

func _look_ahead_xz_unclamped(base: Vector2) -> Vector2:
	return base + camera_forward_xz() * CAMERA_SLOPE_LOOK_AHEAD

func _viewport_ground_sample_screens() -> Array:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var points: Array = []
	var cols := 3
	var rows := 3
	for row in range(rows):
		for col in range(cols):
			points.append(
				Vector2(
					vp_size.x * float(col) / float(cols - 1),
					vp_size.y * float(row) / float(rows - 1)
				)
			)
	return points

func _invalidate_pan_bounds_cache() -> void:
	_pan_bounds_cache_pivot = Vector2(INF, INF)
	_pan_bounds_cache_dist = -1.0

## Apply camera pose for ground sampling (matches _update_camera_position when at current pivot).
func _apply_camera_pose_for_extents(look_xz: Vector2) -> void:
	if _camera_pivot == null or _camera == null:
		return
	var ahead_xz := _look_ahead_xz_unclamped(look_xz)
	var zoom_t := _camera_zoom_t()
	var ground_y: float
	var ahead_ground: float
	if look_xz.is_equal_approx(_look_at_xz) and _camera_smoothing_initialized:
		ground_y = _smoothed_ground_y
		ahead_ground = _smoothed_ahead_ground_y
	else:
		ground_y = get_ground_height_at(look_xz.x, look_xz.y)
		ahead_ground = get_ground_height_at(ahead_xz.x, ahead_xz.y)
	var focus_y := _terrain_focus_y(zoom_t, ground_y)
	var focus := Vector3(look_xz.x, focus_y, look_xz.y)
	_camera_pivot.position = focus
	var rad := deg_to_rad(_smoothed_pitch_deg)
	var cam_pos := focus + _camera_offset(rad)
	var ground_cam := get_ground_height_at(cam_pos.x, cam_pos.z)
	var min_cam_y := ground_cam + _terrain_camera_clearance(zoom_t)
	if cam_pos.y < min_cam_y:
		cam_pos.y = min_cam_y
	_camera.global_position = cam_pos
	var look_target_xz := look_xz.lerp(ahead_xz, zoom_t)
	var look_ground := lerpf(ground_y, ahead_ground, zoom_t)
	var look_y := _terrain_focus_y(zoom_t, look_ground)
	_camera.look_at(Vector3(look_target_xz.x, look_y, look_target_xz.y), Vector3.UP)

func _raycast_ground_along_camera_ray(from: Vector3, dir: Vector3) -> Vector3:
	dir = dir.normalized()
	var ray_len := _ground_ray_length()
	var to := from + dir * ray_len
	var best := Vector3.ZERO
	var best_t := INF
	var space_state := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 2
	query.hit_back_faces = true
	var phys_hit := space_state.intersect_ray(query)
	if not phys_hit.is_empty():
		var pp: Vector3 = phys_hit.position
		if _terrain_in_map_bounds(pp.x, pp.z):
			best = pp
			best_t = _ray_param_from(from, dir, pp)
	for crossing in _terrain_grid_crossings_along_ray(from, to):
		var pt: Vector3 = crossing
		if not _terrain_in_map_bounds(pt.x, pt.z):
			continue
		var t := _ray_param_from(from, dir, pt)
		if t < best_t:
			best_t = t
			best = pt
	return best

func _raycast_ground_at_screen_with_current_pose(screen: Vector2) -> Vector3:
	if _camera == null:
		return Vector3.ZERO
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	return _raycast_ground_along_camera_ray(from, dir)

## Visible ground AABB from viewport samples: (min_x, max_x, min_z, max_z).
func _visible_ground_xz_bounds(look_xz: Vector2) -> Vector4:
	if _camera == null:
		return Vector4.ZERO
	if look_xz.is_equal_approx(_pan_bounds_cache_pivot) and is_equal_approx(_camera_distance, _pan_bounds_cache_dist):
		return _pan_bounds_cache_result
	_apply_camera_pose_for_extents(look_xz)
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for sp in _viewport_ground_sample_screens():
		var screen: Vector2 = sp
		var hit: Vector3 = _raycast_ground_at_screen_with_current_pose(screen)
		if hit == Vector3.ZERO:
			continue
		min_x = minf(min_x, hit.x)
		max_x = maxf(max_x, hit.x)
		min_z = minf(min_z, hit.z)
		max_z = maxf(max_z, hit.z)
	if min_z == INF and max_z == -INF and min_x == INF and max_x == -INF:
		_pan_bounds_cache_pivot = look_xz
		_pan_bounds_cache_dist = _camera_distance
		_pan_bounds_cache_result = Vector4.ZERO
		return Vector4.ZERO
	var result := Vector4(min_x, max_x, min_z, max_z)
	_pan_bounds_cache_pivot = look_xz
	_pan_bounds_cache_dist = _camera_distance
	_pan_bounds_cache_result = result
	return result

func _clamp_look_at_xz(v: Vector2) -> Vector2:
	var zoom_t := _camera_zoom_t()
	# The visible-ground clamp below assumes a north-facing camera.
	if zoom_t > 0.85 or free_view_camera:
		return Vector2(
			clampf(v.x, 0.0, MapConfig.width),
			clampf(v.y, 0.0, MapConfig.height)
		)
	_invalidate_pan_bounds_cache()
	var pad := CAMERA_PAN_EDGE_PADDING if zoom_t < 0.05 else CAMERA_PAN_EDGE_PADDING * maxf(zoom_t, 0.35)
	var recover_y := maxf(40.0, _camera_pan_speed() / 60.0)
	for _i in range(3):
		var b := _visible_ground_xz_bounds(v)
		if b == Vector4.ZERO:
			if zoom_t < 0.05:
				v.y += recover_y
			continue
		var delta := Vector2.ZERO
		if b.z < pad:
			delta.y -= b.z - pad
		if b.w > MapConfig.height - pad:
			delta.y -= b.w - (MapConfig.height - pad)
		if b.x < pad:
			delta.x -= b.x - pad
		if b.y > MapConfig.width - pad:
			delta.x -= b.y - (MapConfig.width - pad)
		if delta.length_squared() < 0.01:
			break
		v += delta
		_invalidate_pan_bounds_cache()
	return v

## Ground footprint beyond pivot: (west, east, north, south) in map X/Z units.
func _camera_ground_view_extents_raw(look_xz: Vector2) -> Vector4:
	var b := _visible_ground_xz_bounds(look_xz)
	if b == Vector4.ZERO:
		return Vector4.ZERO
	var pad := CAMERA_PAN_EDGE_PADDING
	return Vector4(
		look_xz.x - b.x + pad,
		b.y - look_xz.x + pad,
		look_xz.y - b.z + pad,
		b.w - look_xz.y + pad
	)

func _camera_ground_view_extents_for(look_xz: Vector2) -> Vector4:
	var raw := _camera_ground_view_extents_raw(look_xz)
	var margin_t := 1.0 - _camera_zoom_t()
	return Vector4(raw.x * margin_t, raw.y * margin_t, raw.z * margin_t, raw.w * margin_t)

func _camera_look_ahead_xz() -> Vector2:
	return _clamp_look_at_xz(_look_ahead_xz_unclamped(_look_at_xz))

func _update_camera_position(delta: float = 0.0) -> void:
	if _camera_pivot == null or _camera == null:
		return
	var ahead_xz := _look_ahead_xz_unclamped(_look_at_xz)
	var target_ground := get_ground_height_at(_look_at_xz.x, _look_at_xz.y)
	var target_ahead_ground := get_ground_height_at(ahead_xz.x, ahead_xz.y)
	var target_pitch := _target_pitch_deg_for_zoom()
	if not _camera_smoothing_initialized or delta <= 0.0:
		_smoothed_ground_y = target_ground
		_smoothed_ahead_ground_y = target_ahead_ground
		_smoothed_pitch_deg = target_pitch
		_camera_smoothing_initialized = true
	else:
		_smoothed_ground_y = move_toward(_smoothed_ground_y, target_ground, CAMERA_GROUND_SMOOTH_SPEED * delta)
		_smoothed_ahead_ground_y = move_toward(
			_smoothed_ahead_ground_y, target_ahead_ground, CAMERA_GROUND_SMOOTH_SPEED * delta
		)
		_smoothed_pitch_deg = move_toward(_smoothed_pitch_deg, target_pitch, CAMERA_PITCH_SMOOTH_SPEED * delta)
	ahead_xz = _look_ahead_xz_unclamped(_look_at_xz)
	var zoom_t := _camera_zoom_t()
	var focus_y := _terrain_focus_y(zoom_t, _smoothed_ground_y)
	var focus := Vector3(_look_at_xz.x, focus_y, _look_at_xz.y)
	_camera_pivot.position = focus
	var rad := deg_to_rad(_smoothed_pitch_deg)
	var cam_pos := focus + _camera_offset(rad)
	var ground_cam := get_ground_height_at(cam_pos.x, cam_pos.z)
	var min_cam_y := ground_cam + _terrain_camera_clearance(zoom_t)
	if cam_pos.y < min_cam_y:
		cam_pos.y = min_cam_y
	_camera.global_position = cam_pos
	var look_xz := _look_at_xz.lerp(ahead_xz, zoom_t)
	var look_ground := lerpf(_smoothed_ground_y, _smoothed_ahead_ground_y, zoom_t)
	var look_y := _terrain_focus_y(zoom_t, look_ground)
	var look_target := Vector3(look_xz.x, look_y, look_xz.y)
	_camera.look_at(look_target, Vector3.UP)

func _unhandled_input(event: InputEvent):
	if preview_only:
		_preview_camera_input(event)
		return
	if multiplayer.is_server() or game_over:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_camera_distance = maxf(CAMERA_MIN_DISTANCE, _camera_distance - CAMERA_ZOOM_SPEED)
			_invalidate_pan_bounds_cache()
			_look_at_xz = _clamp_look_at_xz(_look_at_xz)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_camera_distance = minf(_camera_max_distance(), _camera_distance + CAMERA_ZOOM_SPEED)
			_invalidate_pan_bounds_cache()
			_look_at_xz = _clamp_look_at_xz(_look_at_xz)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_pan_drag = mb.pressed
			if mb.pressed:
				_last_mouse = mb.position
				_camera_focus_army = null
				_clear_pinned_tooltip()
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_handle_world3d_mouse_extended(event)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if _pan_drag and free_view_camera:
			var mm := event as InputEventMouseMotion
			var delta := mm.position - _last_mouse
			_last_mouse = mm.position
			rotate_free_view(
				-deg_to_rad(delta.x * FREE_VIEW_DRAG_ROTATE_DEG_PER_PX),
				delta.y * FREE_VIEW_DRAG_PITCH_DEG_PER_PX
			)
			get_viewport().set_input_as_handled()
		elif _pan_drag:
			var mm := event as InputEventMouseMotion
			var delta := mm.position - _last_mouse
			_last_mouse = mm.position
			var pan_scale := _camera_distance / 600.0
			_look_at_xz.x -= delta.x * 0.5 * pan_scale
			_look_at_xz.y -= delta.y * 0.5 * pan_scale
			_invalidate_pan_bounds_cache()
			_look_at_xz = _clamp_look_at_xz(_look_at_xz)
			get_viewport().set_input_as_handled()
		else:
			_handle_world3d_mouse_extended(event)
	elif event is InputEventKey and event.pressed:
		_handle_key(event)

func _multiplayer_active() -> bool:
	var peer = multiplayer.multiplayer_peer
	return peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _preview_camera_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_camera_distance = maxf(CAMERA_MIN_DISTANCE, _camera_distance - CAMERA_ZOOM_SPEED)
			_invalidate_pan_bounds_cache()
			_look_at_xz = _clamp_look_at_xz(_look_at_xz)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_camera_distance = minf(_camera_max_distance(), _camera_distance + CAMERA_ZOOM_SPEED)
			_invalidate_pan_bounds_cache()
			_look_at_xz = _clamp_look_at_xz(_look_at_xz)
			get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_MIDDLE:
			_pan_drag = mb.pressed
			if mb.pressed:
				_last_mouse = mb.position
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseMotion and _pan_drag:
		var mm := event as InputEventMouseMotion
		var delta := mm.position - _last_mouse
		_last_mouse = mm.position
		var pan_scale := _camera_distance / 600.0
		_look_at_xz.x -= delta.x * 0.5 * pan_scale
		_look_at_xz.y -= delta.y * 0.5 * pan_scale
		_invalidate_pan_bounds_cache()
		_look_at_xz = _clamp_look_at_xz(_look_at_xz)
		get_viewport().set_input_as_handled()

func _process(delta: float):
	_pump_terrain_chunks()
	if preview_only:
		_preview_camera_process(delta)
		return
	if not _multiplayer_active():
		return
	if not multiplayer.is_server():
		_update_move_goal_markers_3d()
		_update_unit_range_markers_3d()
		_update_click_marker(delta)
		_selection_bar_refresh_t += delta
		if _selection_bar_refresh_t >= 0.5 and _selection_bar != null:
			_selection_bar_refresh_t = 0.0
			_selection_bar.refresh_counts()
	if _camera_pivot == null:
		return
	if multiplayer.is_server():
		return
	var pan := Vector2.ZERO
	if free_view_camera:
		var forward := float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S))
		var strafe := float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
		pan = free_view_pan_vector(forward, strafe)
		var turn := float(Input.is_key_pressed(KEY_E)) - float(Input.is_key_pressed(KEY_Q))
		if turn != 0.0:
			rotate_free_view(deg_to_rad(turn * FREE_VIEW_KEY_ROTATE_DEG_PER_SEC) * delta)
	else:
		var pan_speed := _camera_pan_speed()
		if Input.is_key_pressed(KEY_A):
			pan.x -= pan_speed
		if Input.is_key_pressed(KEY_D):
			pan.x += pan_speed
		if Input.is_key_pressed(KEY_W):
			pan.y -= pan_speed
		if Input.is_key_pressed(KEY_S):
			pan.y += pan_speed
	if pan != Vector2.ZERO:
		_camera_focus_army = null
		_look_at_xz += pan * delta
		_invalidate_pan_bounds_cache()
		_look_at_xz = _clamp_look_at_xz(_look_at_xz)
	else:
		_step_camera_focus(delta)
	_update_camera_position(delta)

func _preview_camera_process(delta: float) -> void:
	if _camera_pivot == null:
		return
	var pan_speed := _camera_pan_speed()
	var pan := Vector2.ZERO
	if Input.is_key_pressed(KEY_A):
		pan.x -= pan_speed
	if Input.is_key_pressed(KEY_D):
		pan.x += pan_speed
	if Input.is_key_pressed(KEY_W):
		pan.y -= pan_speed
	if Input.is_key_pressed(KEY_S):
		pan.y += pan_speed
	if pan != Vector2.ZERO:
		_look_at_xz += pan * delta
		_invalidate_pan_bounds_cache()
		_look_at_xz = _clamp_look_at_xz(_look_at_xz)
	_update_camera_position(delta)

## Move-goal markers: one small flat dot per living soldier's destination slot.
## A move rotates by dest_direction, the facing stored with the order. `direction` follows
## the path while marching, so the dots would twist if they used it.
## The dot sits on the exact terrain triangle (see _terrain_grid_height_at) with depth
## testing on, so it reads as painted on the ground rather than floating.
func _update_move_goal_markers_3d():
	if _move_goal_markers_3d == null:
		_move_goal_markers_3d = Node3D.new()
		_move_goal_markers_3d.name = "MoveGoalMarkers3D"
		add_child(_move_goal_markers_3d)
	if _move_goal_slot_mat == null:
		_move_goal_slot_mat = StandardMaterial3D.new()
		_move_goal_slot_mat.albedo_color = Color(0.35, 0.85, 0.45, 0.85)
		_move_goal_slot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_move_goal_slot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_move_goal_slot_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_move_goal_slot_mat.no_depth_test = false
	if _move_goal_dot_mesh == null:
		_move_goal_dot_mesh = _make_ground_dot_mesh(MOVE_GOAL_DOT_RADIUS)
	var used := 0
	var pool: Array = _move_goal_markers_3d.get_children()
	var my_id := multiplayer.get_unique_id()
	for a in armies:
		if used >= MAX_GHOST_MARKERS:
			break
		if a == null or not is_instance_valid(a) or a.fc == null or a.is_routed:
			continue
		if a.owner_id != my_id:
			continue
		var fc = a.fc
		if not fc.moving:
			continue
		var d: Vector2 = fc.dest
		if d.distance_to(fc.anchor) <= MOVE_GOAL_MARKER_HIDE_DIST:
			continue
		var n_alive: int = _sim.army_alive_count(fc) if _sim != null else fc.members.size()
		if n_alive <= 0:
			continue
		var offs: PackedVector2Array = fc.slot_offsets(maxi(fc.packed_count, 1))
		var face: float = fc.direction
		if fc.order_type == _Formation.OrderType.MOVE or fc.order_type == _Formation.OrderType.ATTACK_MOVE:
			face = fc.dest_direction
		var cs := cos(face)
		var sn := sin(face)
		var last: int = maxi(offs.size() - 1, 0)
		for k in range(fc.members.size()):
			if used >= MAX_GHOST_MARKERS:
				break
			var id: int = fc.members[k]
			if _sim != null and not _sim.is_alive(id):
				continue
			var o: Vector2 = offs[mini(fc.slot_index[k], last)]
			var gx: float = d.x + o.x * cs - o.y * sn
			var gz: float = d.y + o.x * sn + o.y * cs
			var snapped := snap_move_goal_xz(Vector2(gx, gz))
			var mi: MeshInstance3D
			if used < pool.size():
				mi = pool[used]
			else:
				mi = MeshInstance3D.new()
				mi.material_override = _move_goal_slot_mat
				_move_goal_markers_3d.add_child(mi)
				pool.append(mi)
			if mi.mesh != _move_goal_dot_mesh:
				mi.mesh = _move_goal_dot_mesh
			mi.visible = true
			mi.position = Vector3(snapped.x, get_ground_height_at(snapped.x, snapped.y) + MOVE_GOAL_DOT_LIFT, snapped.y)
			used += 1
	for i in range(used, pool.size()):
		pool[i].visible = false

func _on_show_range_toggled(pressed: bool) -> void:
	_show_unit_range = pressed
	if not pressed:
		_clear_range_markers()

func _clear_range_markers() -> void:
	if _range_markers_3d == null:
		return
	for c in _range_markers_3d.get_children():
		c.visible = false

func _range_color_for_owner(owner_pid: int) -> Color:
	var local_pid := multiplayer.get_unique_id()
	if owner_pid == local_pid:
		return Color(0.25, 0.85, 0.35, 0.55)
	if UNIT_SPRITE_PATHS.is_neutral_owner(owner_pid):
		return Color(1.0, 0.55, 0.1, 0.55)
	return Color(0.9, 0.25, 0.25, 0.55)

## Flat disc lying in the XZ plane, used for the small ground-hugging goal dots.
func _make_ground_dot_mesh(radius: float) -> Mesh:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.05
	cyl.radial_segments = 16
	cyl.rings = 0
	return cyl

func _make_range_ring_mesh(radius: float) -> ArrayMesh:
	var segments := 64
	var line_width := 1.4
	var inner_r := maxf(0.5, radius - line_width * 0.5)
	var outer_r := radius + line_width * 0.5
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		var base := verts.size()
		verts.append_array([
			Vector3(c0.x * inner_r, 0.0, c0.y * inner_r),
			Vector3(c0.x * outer_r, 0.0, c0.y * outer_r),
			Vector3(c1.x * outer_r, 0.0, c1.y * outer_r),
			Vector3(c1.x * inner_r, 0.0, c1.y * inner_r),
		])
		uvs.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Ring whose radius follows bow reach. Vertices sit in local XZ around the origin.
func _make_directional_range_ring(origin: Vector2, base_range: float, half_width: float) -> ArrayMesh:
	var segments := 64
	var line_width := 1.4
	var radii := PackedFloat32Array()
	radii.resize(segments)
	for i in range(segments):
		var a := TAU * float(i) / float(segments)
		radii[i] = _sim.ranged_reach_along(origin.x, origin.y, a, base_range) + half_width
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in range(segments):
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var r0: float = radii[i]
		var r1: float = radii[(i + 1) % segments]
		var inner0 := maxf(0.5, r0 - line_width * 0.5)
		var outer0 := r0 + line_width * 0.5
		var inner1 := maxf(0.5, r1 - line_width * 0.5)
		var outer1 := r1 + line_width * 0.5
		var c0 := Vector2(cos(a0), sin(a0))
		var c1 := Vector2(cos(a1), sin(a1))
		var base := verts.size()
		verts.append_array([
			Vector3(c0.x * inner0, 0.0, c0.y * inner0),
			Vector3(c0.x * outer0, 0.0, c0.y * outer0),
			Vector3(c1.x * outer1, 0.0, c1.y * outer1),
			Vector3(c1.x * inner1, 0.0, c1.y * inner1),
		])
		uvs.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
		indices.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Range rings: one ring per selected army (attack range + formation half width), pooled.
func _update_unit_range_markers_3d() -> void:
	if not _show_unit_range or _sim == null:
		return
	if _range_markers_3d == null:
		_range_markers_3d = Node3D.new()
		_range_markers_3d.name = "UnitRangeMarkers3D"
		add_child(_range_markers_3d)
	var pool: Array = _range_markers_3d.get_children()
	var used := 0
	for a in selected_armies:
		if a == null or not is_instance_valid(a) or a.fc == null or a.is_routed:
			continue
		var fc = a.fc
		var rng := 0.0
		var ranged := false
		for id in fc.members:
			if _sim.is_alive(id):
				rng = _sim.attack_range[id]
				ranged = (_sim.flags[id] & _UnitSim.F_RANGED) != 0
				break
		if rng <= 0.0:
			continue
		var radius: float = rng + fc.half_width()
		var mi: MeshInstance3D
		if used < pool.size():
			mi = pool[used]
		else:
			mi = MeshInstance3D.new()
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat
			_range_markers_3d.add_child(mi)
			pool.append(mi)
		mi.visible = true
		var c: Vector2 = _sim.army_centroid(fc)
		var built_at: Vector2 = mi.get_meta("range_origin", Vector2(INF, INF))
		var built_ranged: bool = bool(mi.get_meta("range_directional", false))
		var same_army: bool = str(mi.get_meta("range_army", "")) == str(fc.army_id)
		var rebuild := mi.mesh == null or not same_army or built_ranged != ranged
		if not rebuild and ranged:
			rebuild = built_at.distance_to(c) > 2.0
		elif not rebuild:
			rebuild = absf(radius - _range_ring_radius(mi.mesh)) > 0.5
		if rebuild:
			if ranged:
				mi.mesh = _make_directional_range_ring(c, rng, fc.half_width())
			else:
				mi.mesh = _make_range_ring_mesh(radius)
			mi.set_meta("range_origin", c)
			mi.set_meta("range_directional", ranged)
			mi.set_meta("range_army", str(fc.army_id))
		var mat2: StandardMaterial3D = mi.material_override as StandardMaterial3D
		if mat2 != null:
			mat2.albedo_color = _range_color_for_owner(a.owner_id)
		mi.position = Vector3(c.x, get_ground_height_at(c.x, c.y) + 0.18, c.y)
		used += 1
	for i in range(used, pool.size()):
		pool[i].visible = false

func _range_ring_radius(mesh: Mesh) -> float:
	if mesh == null or mesh.get_surface_count() == 0:
		return 0.0
	var arrays: Array = mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if verts.is_empty():
		return 0.0
	var max_r := 0.0
	for v in verts:
		max_r = maxf(max_r, Vector2(v.x, v.z).length())
	return max_r

func _setup_topbar():
	var tb_script = preload("res://TopBar.gd")
	top_bar = CanvasLayer.new()
	top_bar.set_script(tb_script)
	top_bar.name = "TopBar"
	top_bar.layer = 10
	add_child(top_bar)
	_info_tooltip = _InfoTooltip.new()
	_info_tooltip.name = "InfoTooltip"
	add_child(_info_tooltip)
	top_bar.resource_hovered.connect(_on_topbar_resource_hovered)
	top_bar.resource_unhovered.connect(_on_topbar_resource_unhovered)
	top_bar.resource_clicked.connect(_on_topbar_resource_clicked)

## Clients: the bottom bar hosts order mode / stance, the selected-army portraits and the
## tools block (range toggle + draft popup). The draft controls live in the bar's popup panel
## instead of a fixed bottom-left panel so nothing collides with the bar.
func _setup_selection_bar() -> void:
	_selection_bar = _SelectionBar.new()
	_selection_bar.name = "SelectionBar"
	_selection_bar.sim = _sim
	add_child(_selection_bar)
	_selection_bar.stance_pressed.connect(_on_command_bar_stance)
	_selection_bar.army_pressed.connect(_on_selection_bar_army_pressed)
	_selection_bar.army_focus_requested.connect(_on_selection_bar_army_focus)
	_selection_bar.show_range_toggled.connect(_on_show_range_toggled)
	_build_draft_controls(_selection_bar.draft_panel())

func _build_draft_controls(panel: PanelContainer) -> void:
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)
	var title := Label.new()
	title.text = "Draft a new army"
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)
	var horse_cb = CheckBox.new()
	horse_cb.name = "HorseCheck"
	horse_cb.text = "Horse"
	vbox.add_child(horse_cb)
	var spear_cb = CheckBox.new()
	spear_cb.name = "SpearCheck"
	spear_cb.text = "Spear"
	vbox.add_child(spear_cb)
	var bow_cb = CheckBox.new()
	bow_cb.name = "BowCheck"
	bow_cb.text = "Bow"
	vbox.add_child(bow_cb)
	var armour_cb = CheckBox.new()
	armour_cb.name = "ArmourCheck"
	armour_cb.text = "Armour"
	vbox.add_child(armour_cb)
	var sword_cb = CheckBox.new()
	sword_cb.name = "SwordCheck"
	sword_cb.text = "Sword"
	vbox.add_child(sword_cb)
	var long_spear_cb = CheckBox.new()
	long_spear_cb.name = "LongSpearCheck"
	long_spear_cb.text = "Long spear"
	vbox.add_child(long_spear_cb)
	var shield_cb = CheckBox.new()
	shield_cb.name = "ShieldCheck"
	shield_cb.text = "Shield"
	vbox.add_child(shield_cb)
	var size_row := HBoxContainer.new()
	var size_label := Label.new()
	size_label.text = "Soldiers"
	size_row.add_child(size_label)
	_draft_size_spin = SpinBox.new()
	_draft_size_spin.name = "SoldierCount"
	_draft_size_spin.min_value = MIN_SOLDIERS_PER_ARMY
	_draft_size_spin.max_value = MAX_SOLDIERS_PER_ARMY
	_draft_size_spin.step = 10
	_draft_size_spin.value = DEFAULT_SOLDIERS_PER_ARMY
	size_row.add_child(_draft_size_spin)
	vbox.add_child(size_row)
	var create_btn = Button.new()
	create_btn.name = "CreateArmyBtn"
	create_btn.text = "Create army"
	create_btn.pressed.connect(_on_draft_create_pressed.bind(horse_cb, spear_cb, bow_cb, armour_cb, sword_cb, long_spear_cb, shield_cb))
	vbox.add_child(create_btn)
	_draft_status = Label.new()
	_draft_status.name = "DraftStatus"
	_draft_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_draft_status.custom_minimum_size = Vector2(240, 0)
	vbox.add_child(_draft_status)
	_add_defence_controls(vbox)

func _on_draft_create_pressed(horse_cb: CheckBox, spear_cb: CheckBox, bow_cb: CheckBox, armour_cb: CheckBox, sword_cb: CheckBox, long_spear_cb: CheckBox, shield_cb: CheckBox):
	var count := DEFAULT_SOLDIERS_PER_ARMY
	if _draft_size_spin != null:
		count = int(_draft_size_spin.value)
	if _draft_status != null:
		_draft_status.text = ""
	_request_draft(horse_cb.button_pressed, spear_cb.button_pressed, bow_cb.button_pressed, count, armour_cb.button_pressed, sword_cb.button_pressed, long_spear_cb.button_pressed, shield_cb.button_pressed)

func _request_draft(use_horse: bool, use_spear: bool, use_bow: bool, soldier_count: int = DEFAULT_SOLDIERS_PER_ARMY, use_armour: bool = false, use_sword: bool = false, use_long_spear: bool = false, use_shield: bool = false):
	rpc_id(1, "request_draft_army", use_horse, use_spear, use_bow, soldier_count, use_armour, use_sword, use_long_spear, use_shield)

## ---------------------------------------------------------------------------------------------
## Orders: formation-level, tiny and reliable, tick-scheduled. Client -> server request, server
## validates ownership and *schedules* the order at exec_tick = tick + ORDER_DELAY (raised
## from the slowest peer's RTT), then sends (seq, exec_tick, kind, payload) reliably to every
## peer. Both server and clients pop due orders right before the sim step for that tick, so
## the order is applied to identical state -> same anchor, same A* path, same movement.
## After the server applies a MOVE it confirms the anchors (_client_order_applied); a client
## whose anchor differs by more than ANCHOR_CONFIRM_TOLERANCE adopts the server's and re-paths.
## ---------------------------------------------------------------------------------------------

const ORDER_DELAY_TICKS_MIN := 4
const ANCHOR_CONFIRM_TOLERANCE := 2.0
enum OrderKind { MOVE, ATTACK, CLEAR, STANCE, ROTATE, REPACK, DEATHS, DOUBLE_TIME }

## Sorted by (exec, seq): [{"exec": int, "seq": int, "kind": int, "p": Dictionary}, ...]
var _order_queue: Array = []
## Client: seq -> {"tick": exec_tick, "anchors": {aid: Vector2}} for moves it applied.
var _my_anchor_by_seq: Dictionary = {}
## Client: seq -> {aid: Vector2} confirmations that arrived before the order executed.
var _srv_anchor_by_seq: Dictionary = {}

func _stamp_order() -> int:
	_order_seq += 1
	return _order_seq

## Server: ticks between scheduling and execution — enough for the order to reach the
## slowest peer before its sim gets there.
func _order_delay_ticks() -> int:
	var delay := ORDER_DELAY_TICKS_MIN
	var mp = multiplayer.multiplayer_peer
	if mp is ENetMultiplayerPeer:
		for pid in multiplayer.get_peers():
			var p = mp.get_peer(pid)
			if p == null:
				continue
			var rtt_ms := float(p.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
			delay = maxi(delay, ceili(rtt_ms / (_UnitSim.SIM_DT * 1000.0)) + 2)
	return delay

func _enqueue_order(exec: int, seq: int, kind: int, payload: Dictionary) -> void:
	var o := {"exec": exec, "seq": seq, "kind": kind, "p": payload}
	var i := _order_queue.size()
	while i > 0:
		var prev: Dictionary = _order_queue[i - 1]
		if prev["exec"] < exec or (prev["exec"] == exec and prev["seq"] <= seq):
			break
		i -= 1
	_order_queue.insert(i, o)

## Server: schedule `kind` for both peers. Returns the order seq.
func _schedule_order(kind: int, payload: Dictionary) -> int:
	if multiplayer.is_server() and not _pending_march.is_empty():
		match kind:
			OrderKind.MOVE, OrderKind.ATTACK:
				_deferred_march_orders.append({"kind": kind, "p": payload})
				return 0
	var seq := _stamp_order()
	var exec: int = _sim.tick + _order_delay_ticks()
	_enqueue_order(exec, seq, kind, payload)
	rpc("_client_order", seq, exec, kind, payload)
	return seq

@rpc("authority", "reliable")
func _client_order(seq: int, exec: int, kind: int, payload: Dictionary) -> void:
	if multiplayer.is_server():
		return
	if _client_match_barrier:
		_enqueue_order(exec, seq, kind, payload)
		return
	if _clock_synced and exec < _sim.tick:
		# Arrived after its tick: apply now and count it (should stay 0; see TEST_SIM_CLIENT).
		_late_orders += 1
		_execute_order({"exec": exec, "seq": seq, "kind": kind, "p": payload})
		return
	_enqueue_order(exec, seq, kind, payload)

## Both peers: apply every order whose exec tick has been reached (called before each step).
func _run_due_orders() -> void:
	while not _order_queue.is_empty():
		var o: Dictionary = _order_queue[0]
		if int(o["exec"]) > _sim.tick:
			break
		_order_queue.pop_front()
		_execute_order(o)

func _execute_order(o: Dictionary) -> void:
	var p: Dictionary = o["p"]
	var seq: int = o["seq"]
	if not multiplayer.is_server():
		if p.has("aid"):
			_army_last_order_tick[str(p["aid"])] = int(o["exec"])
		if p.has("ids"):
			for x in p["ids"]:
				_army_last_order_tick[str(x)] = int(o["exec"])
	match int(o["kind"]):
		OrderKind.MOVE:
			var ids: Array = p["ids"]
			var n := _apply_move_orders(ids, p["dests"], p["facings"], p["widths"], bool(p.get("attack_move", false)))
			if n > 0:
				_after_move_applied(seq, int(o["exec"]), ids)
			_queue_unresolved_client_move(ids, p["dests"], p["facings"], p["widths"], bool(p.get("attack_move", false)))
		OrderKind.ATTACK:
			_apply_attack_order(p["ids"], str(p.get("target_army_id", "")), int(p.get("target_unit", -1)))
			_queue_unresolved_client_attack(p["ids"], str(p.get("target_army_id", "")), int(p.get("target_unit", -1)))
		OrderKind.CLEAR:
			var army = _find_army(str(p.get("aid", "")))
			if army != null and army.fc != null:
				army.fc.clear_order()
			elif not multiplayer.is_server():
				_pending_client_orders.append({"kind": "clear", "aid": str(p.get("aid", ""))})
		OrderKind.STANCE:
			var stance: int = int(p.get("stance", _Formation.Stance.DEFENSIVE))
			for aid in p["ids"]:
				var army = _find_army(str(aid))
				if army == null or army.fc == null:
					continue
				army.fc.set_stance(stance)
				if stance == _Formation.Stance.AGGRESSIVE:
					army.fc.clear_order()
		OrderKind.DOUBLE_TIME:
			var cap: float = _Formation.double_time_tired_max
			for aid in p["ids"]:
				var army = _find_army(str(aid))
				if army == null or army.fc == null or army.is_routed:
					continue
				if army.fc.double_time:
					army.fc.double_time = false
				elif army.fc.tiredness > -cap:
					army.fc.double_time = true
		OrderKind.ROTATE:
			var army = _find_army(str(p.get("aid", "")))
			if army != null and army.fc != null:
				army.fc.rotate(float(p.get("delta", 0.0)))
		OrderKind.REPACK:
			var army = _find_army(str(p.get("aid", "")))
			if army != null and army.fc != null:
				_sim.repack_army(army.fc)
		OrderKind.DEATHS:
			if not multiplayer.is_server():
				_apply_client_deaths(p["ids"])

## MOVE applied at its exec tick: server confirms anchors, client records its own.
func _after_move_applied(seq: int, exec: int, ids: Array) -> void:
	var anchors := {}
	var flat: Array = []
	for aid in ids:
		var army = _find_army(str(aid))
		if army == null or army.fc == null:
			continue
		anchors[army.army_id] = army.fc.anchor
		flat.append(army.army_id)
		flat.append(army.fc.anchor.x)
		flat.append(army.fc.anchor.y)
	if multiplayer.is_server():
		if not flat.is_empty():
			rpc("_client_order_applied", seq, flat)
		return
	_my_anchor_by_seq[seq] = {"tick": exec, "anchors": anchors}
	if _srv_anchor_by_seq.has(seq):
		_check_anchor_confirm(seq, _srv_anchor_by_seq[seq])
	# Bound the bookkeeping: confirmations older than 200 orders are never going to arrive.
	for k in _my_anchor_by_seq.keys():
		if int(k) < seq - 200:
			_my_anchor_by_seq.erase(k)
	for k in _srv_anchor_by_seq.keys():
		if int(k) < seq - 200:
			_srv_anchor_by_seq.erase(k)

## `flat` = [aid, anchor_x, anchor_y, ...] as the server computed them at the exec tick.
@rpc("authority", "reliable")
func _client_order_applied(seq: int, flat: Array) -> void:
	if multiplayer.is_server():
		return
	var srv := {}
	var k := 0
	while k + 2 < flat.size():
		srv[str(flat[k])] = Vector2(float(flat[k + 1]), float(flat[k + 2]))
		k += 3
	if _my_anchor_by_seq.has(seq):
		_check_anchor_confirm(seq, srv)
	else:
		_srv_anchor_by_seq[seq] = srv

func _check_anchor_confirm(seq: int, srv: Dictionary) -> void:
	var mine: Dictionary = _my_anchor_by_seq[seq]
	_my_anchor_by_seq.erase(seq)
	_srv_anchor_by_seq.erase(seq)
	var exec: int = int(mine["tick"])
	var anchors: Dictionary = mine["anchors"]
	for aid in srv.keys():
		if not anchors.has(aid):
			continue
		var sa: Vector2 = srv[aid]
		var ma: Vector2 = anchors[aid]
		if sa.distance_to(ma) <= ANCHOR_CONFIRM_TOLERANCE:
			continue
		var army = _find_army(str(aid))
		if army == null or army.fc == null or army.is_routed:
			continue
		# Replay the ticks since exec so the adopted anchor is where the server's is now.
		var elapsed := float(maxi(_sim.tick - exec, 0)) * _UnitSim.SIM_DT
		army.fc.repath_from(sa, elapsed)
		_anchor_repaths += 1
		print("TEST_ANCHOR_REPATH: army=%s seq=%d off=%.1f" % [aid, seq, sa.distance_to(ma)])

func _owned_live_armies(sender: int, army_ids: Array) -> Array:
	var out: Array = []
	for aid in army_ids:
		var army = _find_army(str(aid))
		if army == null or army.owner_id != sender or army.is_routed:
			continue
		out.append(army)
	return out

## Shared by server and clients: apply a batch of MOVE / ATTACK_MOVE orders to the sim.
## `dests` = [x0, z0, x1, z1, ...], `facings` front angle per army (< -100 keeps travel
## direction), `widths` drag segment length per army (<= 0 click move; > 0 corner-anchored drag).
func _apply_move_orders(army_ids: Array, dests: PackedFloat32Array, facings: PackedFloat32Array, widths: PackedFloat32Array, attack_move: bool) -> int:
	var n := 0
	for k in range(army_ids.size()):
		var army = _find_army(str(army_ids[k]))
		if army == null or army.fc == null or army.is_routed:
			continue
		var fc = army.fc
		var dest := snap_move_goal_xz(_clamp_map_v2(Vector2(dests[k * 2], dests[k * 2 + 1])))
		var facing: float = facings[k] if k < facings.size() else -999.0
		var width: float = widths[k] if k < widths.size() else 0.0
		if width > 0.0:
			# Drag: anchor = front-rank file 1 at dest (press); width = segment length to release.
			_sim.repack_army(fc)
			var line_dir: float = (facing - PI * 0.5) if facing > -100.0 else fc.direction
			var line_end := dest + Vector2.from_angle(line_dir) * width
			var layout: Dictionary = _GroupFormation.drag_layout(dest, line_end, fc.packed_count, fc.spacing)
			fc.set_drag_layout(true, layout["front_span"], int(layout["cols"]))
			fc.set_rows(layout["rows"])
			fc.issue_move(dest, line_dir, attack_move)
		else:
			fc.end_drag_layout()
			_sim.recentre_anchor(fc)
			var line_dir := -999.0
			if facing > -100.0:
				line_dir = _Formation.line_direction_for_front(facing)
			fc.issue_move(dest, line_dir, attack_move)
		n += 1
	return n

func _apply_attack_order(army_ids: Array, target_army_id: String, target_unit: int) -> int:
	var n := 0
	var target_army = _find_army(target_army_id) if target_army_id != "" else null
	for aid in army_ids:
		var army = _find_army(str(aid))
		if army == null or army.fc == null or army.is_routed:
			continue
		_sim.recentre_anchor(army.fc)
		if target_army != null and target_army.fc != null and not target_army.is_routed:
			army.fc.issue_attack_army(target_army.fc.index)
			n += 1
		elif target_unit >= 0 and _sim.is_alive(target_unit):
			army.fc.issue_attack_unit(target_unit)
			n += 1
	return n

@rpc("any_peer", "reliable")
func _server_set_all_armies_aggressive():
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0 or not GameState.players.has(sender):
		return
	var pname := str(GameState.players[sender].get("name", sender))
	var ids: Array = []
	for a in armies:
		if a == null or not is_instance_valid(a) or a.is_routed or a.owner_id != sender:
			continue
		ids.append(a.army_id)
	if not ids.is_empty():
		_schedule_order(OrderKind.STANCE, {"ids": ids, "stance": _Formation.Stance.AGGRESSIVE})
	var marker = "TEST_A_AGGRESSIVE" if pname == "A" else "TEST_B_AGGRESSIVE"
	print("%s: Player '%s' set %d armies to aggressive" % [marker, pname, ids.size()])

@rpc("any_peer", "reliable")
func _server_armies_set_stance(army_ids: Array, stance: int):
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var ids: Array = []
	for army in _owned_live_armies(sender, army_ids):
		ids.append(army.army_id)
	if not ids.is_empty():
		_schedule_order(OrderKind.STANCE, {"ids": ids, "stance": stance})

@rpc("any_peer", "reliable")
func _server_armies_toggle_double_time(army_ids: Array):
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var ids: Array = []
	for army in _owned_live_armies(sender, army_ids):
		ids.append(army.army_id)
	if not ids.is_empty():
		_schedule_order(OrderKind.DOUBLE_TIME, {"ids": ids})

@rpc("any_peer", "reliable")
func _server_armies_order_attack(army_ids: Array, target_army_id: String, target_unit: int):
	if not multiplayer.is_server():
		return
	var sender := multiplayer.get_remote_sender_id()
	var owned := _owned_live_armies(sender, army_ids)
	if owned.is_empty():
		return
	var ids: Array = []
	for a in owned:
		ids.append(a.army_id)
	var target_army = _find_army(target_army_id) if target_army_id != "" else null
	var valid_army: bool = target_army != null and target_army.fc != null and not target_army.is_routed
	if not valid_army and not (target_unit >= 0 and _sim.is_alive(target_unit)):
		return
	_schedule_order(OrderKind.ATTACK, {"ids": ids, "target_army_id": target_army_id, "target_unit": target_unit})
	if target_army_id != "":
		print("TEST_ARMY_ATTACK: %s -> army %s" % [",".join(ids), target_army_id])
	else:
		print("TEST_ARMY_ATTACK: %s -> unit %d" % [",".join(ids), target_unit])

## MockPlayer / simple move: one army to a point, facing the travel direction.
@rpc("any_peer", "reliable")
func _server_move_army(aid: String, target: Vector2):
	if not multiplayer.is_server():
		return
	var army = _find_army(aid)
	if army == null or army.is_routed:
		return
	var sender = multiplayer.get_remote_sender_id()
	if sender != army.owner_id:
		return
	var marker = "TEST_009_MOVE" if army.owner_name == "A" else "TEST_009_MOVE_B"
	print("%s: Server moving army '%s' to (%d,%d)" % [marker, aid, int(target.x), int(target.y)])
	_server_broadcast_move([aid], PackedFloat32Array([target.x, target.y]), PackedFloat32Array(), PackedFloat32Array(), false)

## Formation orders from click / drag: per-army destination, facing and line width.
@rpc("any_peer", "reliable")
func _server_order_move(army_ids: Array, dests: PackedFloat32Array, facings: PackedFloat32Array, widths: PackedFloat32Array, attack_move: bool):
	if not multiplayer.is_server():
		return
	if dests.size() < army_ids.size() * 2:
		return
	var sender := multiplayer.get_remote_sender_id()
	var ids: Array = []
	var d2 := PackedFloat32Array()
	var f2 := PackedFloat32Array()
	var w2 := PackedFloat32Array()
	for k in range(army_ids.size()):
		var army = _find_army(str(army_ids[k]))
		if army == null or army.owner_id != sender or army.is_routed:
			continue
		ids.append(army.army_id)
		d2.append(dests[k * 2])
		d2.append(dests[k * 2 + 1])
		f2.append(facings[k] if k < facings.size() else -999.0)
		w2.append(widths[k] if k < widths.size() else 0.0)
	if ids.is_empty():
		return
	_server_broadcast_move(ids, d2, f2, w2, attack_move)
	print("TEST_GROUP_FORMATION: server armies=%d sender=%d attack_move=%s" % [ids.size(), sender, attack_move])

## Server: schedule a MOVE / ATTACK_MOVE for both peers. Returns the order seq (0 = nothing).
func _server_broadcast_move(ids: Array, dests: PackedFloat32Array, facings: PackedFloat32Array, widths: PackedFloat32Array, attack_move: bool) -> int:
	var live: Array = []
	var d2 := PackedFloat32Array()
	var f2 := PackedFloat32Array()
	var w2 := PackedFloat32Array()
	for k in range(ids.size()):
		var army = _find_army(str(ids[k]))
		if army == null or army.fc == null or army.is_routed:
			continue
		live.append(army.army_id)
		d2.append(dests[k * 2])
		d2.append(dests[k * 2 + 1])
		f2.append(facings[k] if k < facings.size() else -999.0)
		w2.append(widths[k] if k < widths.size() else 0.0)
	if live.is_empty():
		return 0
	return _schedule_order(OrderKind.MOVE, {
		"ids": live, "dests": d2, "facings": f2, "widths": w2, "attack_move": attack_move,
	})

@rpc("any_peer", "reliable")
func _server_rotate_army(aid: String, delta_angle: float):
	if not multiplayer.is_server():
		return
	var army = _find_army(aid)
	if army == null or army.fc == null:
		return
	var sender = multiplayer.get_remote_sender_id()
	if sender != army.owner_id:
		return
	_schedule_order(OrderKind.ROTATE, {"aid": aid, "delta": delta_angle})

@rpc("any_peer", "reliable")
func request_draft_army(use_horse: bool, use_spear: bool, use_bow: bool = false, soldier_count: int = DEFAULT_SOLDIERS_PER_ARMY, use_armour: bool = false, use_sword: bool = false, use_long_spear: bool = false, use_shield: bool = false, as_peer: int = 0):
	if not multiplayer.is_server() or game_over:
		return
	var sender_id = multiplayer.get_remote_sender_id()
	if sender_id == 0:
		sender_id = as_peer if as_peer != 0 else 1
	if sender_id not in GameState.players:
		return
	soldier_count = clampi(soldier_count, MIN_SOLDIERS_PER_ARMY, MAX_SOLDIERS_PER_ARMY)
	var utype := _UnitSim.unit_type_for_loadout(use_horse, use_spear, use_bow, use_armour, use_sword, use_long_spear, use_shield)
	if utype < 0:
		print("TEST_DRAFT_FAIL: Player %d selection is not an exact recipe" % sender_id)
		rpc_id(sender_id, "_client_draft_failed", "That selection is not a unit. Only an exact recipe produces soldiers.")
		return
	if not GameState.resources.has(sender_id):
		GameState.resources[sender_id] = GameState.default_resources()
	var res = GameState.resources[sender_id]
	# Cost scales with size: DRAFT_COST_PER_EQUIPMENT covers DEFAULT_SOLDIERS_PER_ARMY soldiers.
	var cost_units: int = ceili(float(DRAFT_COST_PER_EQUIPMENT) * float(soldier_count) / float(DEFAULT_SOLDIERS_PER_ARMY))
	var need_villagers := cost_units
	var need_horses = cost_units if use_horse else 0
	var need_spears = cost_units if use_spear else 0
	var need_bows = cost_units if use_bow else 0
	var need_armour = cost_units if use_armour else 0
	var need_swords = cost_units if use_sword else 0
	var need_long_spears = cost_units if use_long_spear else 0
	var need_shields = cost_units if use_shield else 0
	if int(res.get("villagers", 0)) < need_villagers \
			or int(res.get("horses", 0)) < need_horses \
			or int(res.get("spears", 0)) < need_spears \
			or int(res.get("bows", 0)) < need_bows \
			or int(res.get("armour", 0)) < need_armour \
			or int(res.get("sword", 0)) < need_swords \
			or int(res.get("long_spear", 0)) < need_long_spears \
			or int(res.get("shield", 0)) < need_shields:
		print("TEST_DRAFT_FAIL: Player %d insufficient resources (need vill=%d horse=%d spear=%d bow=%d armour=%d sword=%d long_spear=%d shield=%d)" % [
			sender_id, need_villagers, need_horses, need_spears, need_bows, need_armour, need_swords, need_long_spears, need_shields
		])
		rpc_id(sender_id, "_client_draft_failed", "Not enough resources.")
		return
	res["villagers"] = int(res.get("villagers", 0)) - need_villagers
	res["horses"] = int(res.get("horses", 0)) - need_horses
	res["spears"] = int(res.get("spears", 0)) - need_spears
	res["bows"] = int(res.get("bows", 0)) - need_bows
	res["armour"] = int(res.get("armour", 0)) - need_armour
	res["sword"] = int(res.get("sword", 0)) - need_swords
	res["long_spear"] = int(res.get("long_spear", 0)) - need_long_spears
	res["shield"] = int(res.get("shield", 0)) - need_shields
	var pid = sender_id
	var pname = GameState.players[pid]["name"]
	var idx = army_index_per_player.get(pid, 3)
	army_index_per_player[pid] = idx + 1
	var aid = "P%d_%d" % [pid, idx]
	var slot: int = int(player_slot.get(pid, 0))
	var dest: Vector2 = MapConfig.get_start_position(slot)
	var edge: Dictionary = _offmap_spawn_for(dest)
	var spawn_pos: Vector2 = edge.get("spawn", WEST_SPAWN)
	var dir: float = float(edge.get("dir", 0.0))
	var stop_pos: Vector2 = _onmap_entry_for(spawn_pos, str(edge.get("side", "west")))
	var equipment = {
		"horse": use_horse, "spear": use_spear, "bow": use_bow,
		"armour": use_armour, "sword": use_sword, "long_spear": use_long_spear, "shield": use_shield,
		"soldiers": soldier_count,
	}
	var army = _create_army(aid, pid, pname, spawn_pos, dir, equipment)
	if army == null:
		return
	armies.append(army)
	# Spawn idle (reliable, ordered) and march via a normal scheduled order: the client has
	# the army by the time the exec tick arrives, and both sims start the march on that tick.
	rpc("_client_spawn_drafted_army", _serialize_one_army(army), _sim.tick)
	_server_broadcast_move([aid], PackedFloat32Array([stop_pos.x, stop_pos.y]), PackedFloat32Array([dir]), PackedFloat32Array(), false)
	_sync_capture_state()
	print("TEST_DRAFT_SUCCESS: Army '%s' drafted (type=%d horse=%s spear=%s bow=%s armour=%s sword=%s long_spear=%s soldiers=%d)" % [aid, utype, use_horse, use_spear, use_bow, use_armour, use_sword, use_long_spear, soldier_count])

func _set_player_sides():
	# Assign each player a start-position index by join order. Draft spawns off the
	# nearer of the west and east edges of that start marker.
	var player_ids = GameState.players.keys()
	for i in range(player_ids.size()):
		var pid = player_ids[i]
		player_slot[pid] = i
	for pid in player_ids:
		army_index_per_player[pid] = MapConfig.max_armies_per_player() + 1

## Sprites only face left or right, so the opening march has to be horizontal: the nearer
## of the west and east edges, at the rally's height. `dir` is the front angle (0 faces +X).
func _offmap_spawn_for(dest: Vector2) -> Dictionary:
	var w: float = MapConfig.width
	var h: float = MapConfig.height
	var m := OFFMAP_SPAWN_MARGIN
	var y := clampf(dest.y, 0.0, h)
	if dest.x <= w - dest.x:
		return {"spawn": Vector2(-m, y), "dir": 0.0, "side": "west"}
	return {"spawn": Vector2(w + m, y), "dir": PI, "side": "east"}

func _onmap_entry_for(spawn: Vector2, side: String) -> Vector2:
	match side:
		"west":
			return Vector2(WEST_STOP_X, spawn.y)
		"east":
			return Vector2(EAST_STOP_X, spawn.y)
		"north":
			return Vector2(spawn.x, NORTH_STOP_Y)
		_:
			return Vector2(spawn.x, SOUTH_STOP_Y)

func _default_start_armies() -> Array:
	return [
		{"spear": true},
		{"horse": true},
	]

func _soldiers_for_army_cfg(ac: Dictionary) -> int:
	return clampi(int(ac.get("soldiers", DEFAULT_SOLDIERS_PER_ARMY)), MIN_SOLDIERS_PER_ARMY, MAX_SOLDIERS_PER_ARMY)

func _spawn_armies():
	var player_ids = GameState.players.keys()
	if player_ids.size() < 2:
		print("ERROR: Need at least 2 players to spawn armies")
		return
	var max_p: int = MapConfig.max_players()
	var total_soldiers := 0
	var march_ids: Array = []
	var march_dests := PackedFloat32Array()
	var march_dirs := PackedFloat32Array()
	for p in range(mini(player_ids.size(), max_p)):
		var pid = player_ids[p]
		var pname = GameState.players[pid]["name"]
		var slot: int = player_slot.get(pid, p)
		var dest: Vector2 = MapConfig.get_start_position(slot)
		var edge: Dictionary = _offmap_spawn_for(dest)
		var spawn_pos: Vector2 = edge.get("spawn", Vector2.ZERO)
		var dir: float = float(edge.get("dir", 0.0))
		var perp := Vector2(-sin(dir), cos(dir))
		var start: Dictionary = MapConfig.get_player_start(slot)
		var start_armies: Array = start.get("armies", [])
		if start_armies.is_empty():
			start_armies = _default_start_armies()
		var n_armies: int = start_armies.size()
		for i in range(n_armies):
			var ac: Dictionary = start_armies[i]
			var spread: float = (float(i) - float(n_armies - 1) * 0.5) * 80.0
			var spawn_i: Vector2 = spawn_pos + perp * spread
			var dest_i: Vector2 = dest + perp * spread
			var army_id = "P%d_%d" % [pid, i + 1]
			var equipment = {
				"horse": ac.get("horse", false),
				"spear": ac.get("spear", false),
				"bow": ac.get("bow", false),
				"soldiers": _soldiers_for_army_cfg(ac),
			}
			var army = _create_army(army_id, pid, pname, spawn_i, dir, equipment)
			armies.append(army)
			total_soldiers += army.soldier_count()
			march_ids.append(army_id)
			march_dests.append(dest_i.x)
			march_dests.append(dest_i.y)
			march_dirs.append(dir)
		total_soldiers += _spawn_stress_armies(pid, pname, start_armies, dest, dir, perp)
	var armies_per_player := MapConfig.max_armies_per_player()
	print("TEST_ARMIES_SPAWNED: %d armies spawned (%d per player, %d soldiers total)" % [armies.size(), armies_per_player, total_soldiers])
	_match_started = true
	_match_elapsed = 0.0
	for a in armies:
		var axz: Vector2 = a.anchor()
		print("  Army '%s' at (%d,%d) dir=%.1f owner=%s soldiers=%d" % [a.army_id, int(axz.x), int(axz.y), a.direction, a.owner_name, a.soldier_count()])
	# Armies stand idle until every client has loaded World (see _flush_pending_spawn): then
	# the spawn payload (a full snapshot in itself) goes out and the march is scheduled like
	# any other order, so it starts on the same tick everywhere.
	_pending_spawn = {
		"march_ids": march_ids,
		"march_dests": march_dests,
		"march_dirs": march_dirs,
		"dragons": _spawn_map_dragons(),
		"since_msec": Time.get_ticks_msec(),
	}

## Server: once every connected client reports World ready (or SPAWN_READY_TIMEOUT_MS passed),
## send armies + dragons, a full snapshot of every unit, and schedule the opening march.
const SPAWN_READY_TIMEOUT_MS := 15000
var _pending_spawn: Dictionary = {}

func _flush_pending_spawn() -> void:
	if _pending_spawn.is_empty():
		return
	if not _all_clients_world_ready():
		if Time.get_ticks_msec() - int(_pending_spawn.get("since_msec", 0)) < SPAWN_READY_TIMEOUT_MS:
			return
		print("TEST_SPAWN_READY_TIMEOUT: not every client reported World ready; spawning anyway")
	var ps: Dictionary = _pending_spawn
	_pending_spawn = {}
	rpc("_client_spawn_armies", _serialize_armies(), _sim.tick)
	var dragons: Array = ps.get("dragons", [])
	if not dragons.is_empty():
		rpc("_client_spawn_dragons", dragons)
	# Phase 2 (start barrier): the server sim pauses and the opening march is only scheduled
	# once every client has built its units and rendered a frame with them. Building 2000
	# soldiers stalls a client for a second or two; with the server ticking on, that client
	# would come back 30+ ticks behind and have to skip them — and skipped ticks are the one
	# thing prediction cannot recover from (jammed idle units evolve differently ever after).
	_clients_armies_ready.clear()
	_pending_march = {
		"since_msec": Time.get_ticks_msec(),
		"march_ids": ps.get("march_ids", []),
		"march_dests": ps.get("march_dests", PackedFloat32Array()),
		"march_dirs": ps.get("march_dirs", PackedFloat32Array()),
	}

var _pending_march: Dictionary = {}
var _clients_armies_ready: Dictionary = {}
## Move/attack orders that arrived while the start barrier was up (before the spawn march
## was scheduled). If applied first they would execute at the same exec tick as the march
## but with a lower seq and get overwritten by the march, so the test armies never reach
## the capture points.
var _deferred_march_orders: Array = []

func _all_clients_armies_ready() -> bool:
	for peer_id in multiplayer.get_peers():
		if not _clients_armies_ready.get(peer_id, false):
			return false
	return true

func _flush_pending_march() -> void:
	if _pending_march.is_empty():
		return
	if not _all_clients_armies_ready():
		if Time.get_ticks_msec() - int(_pending_march.get("since_msec", 0)) < SPAWN_READY_TIMEOUT_MS:
			return
		print("TEST_SPAWN_READY_TIMEOUT: not every client reported armies ready; marching anyway")
	var pm: Dictionary = _pending_march
	_pending_march = {}
	# Clients kept their own clocks running through the barrier: re-seed them to the paused
	# server tick (nothing moved, so setting the tick is exact), then hand out the state.
	rpc("_client_clock_reseed", _sim.tick)
	_send_full_snapshot()
	var march_ids: Array = pm.get("march_ids", [])
	if not march_ids.is_empty():
		_server_broadcast_move(march_ids, pm["march_dests"], pm["march_dirs"], PackedFloat32Array(), false)
	for o in _deferred_march_orders:
		_schedule_order(int(o["kind"]), o["p"])
	_deferred_march_orders.clear()

@rpc("authority", "reliable")
func _client_clock_reseed(server_tick: int) -> void:
	if multiplayer.is_server() or _sim == null:
		return
	_client_match_barrier = false
	_sim.tick = server_tick
	_sim.time = float(server_tick) * _UnitSim.SIM_DT
	_sim_accum = 0.0
	_note_server_tick(server_tick, true)
	_tick_drift = 0
	_flush_pending_client_orders()

@rpc("any_peer", "reliable")
func _receive_client_armies_ready() -> void:
	if not multiplayer.is_server():
		return
	var peer_id := multiplayer.get_remote_sender_id()
	_clients_armies_ready[peer_id] = true
	print("TEST_CLIENT_ARMIES_READY: peer %d built its units" % peer_id)

## Client: report once the spawned units have been through a rendered frame (the renderer
## builds its meshes lazily on the first frame after spawn, which is the expensive part).
func _notify_client_armies_ready() -> void:
	if multiplayer.is_server() or not _multiplayer_active():
		return
	await get_tree().process_frame
	await get_tree().process_frame
	if is_inside_tree():
		rpc_id(1, "_receive_client_armies_ready")

func _send_full_snapshot() -> void:
	if _sim == null or _net == null:
		return
	var ids := PackedInt32Array()
	for i in range(_sim.count):
		if _sim.is_alive(i):
			ids.append(i)
	if ids.is_empty():
		return
	for chunk in _net.pack_chunks(_sim, ids, _sim.tick):
		rpc("_client_snapshot", chunk)
		_snapshot_bytes_sent += chunk.size()

## `--stress-units=N`: top up each player with extra armies laid out in a grid around
## that player's start marker until N soldiers exist. Returns the number of soldiers added.
func _spawn_stress_armies(pid: int, pname: String, start_armies: Array, dest: Vector2, dir: float, perp: Vector2) -> int:
	var want: int = GameState.stress_units_per_player
	if want <= 0:
		return 0
	var have := 0
	for ac in start_armies:
		have += _soldiers_for_army_cfg(ac)
	var per_army := STRESS_SOLDIERS_PER_ARMY
	var extra_armies: int = ceili(float(want - have) / float(per_army))
	if extra_armies <= 0:
		return 0
	var back := Vector2(-cos(dir), -sin(dir))
	var per_row: int = maxi(1, int(sqrt(float(extra_armies))))
	var pitch := 140.0
	var equipment_cycle: Array = [
		{"spear": true}, {}, {"bow": true}, {"horse": true},
	]
	var added := 0
	for k in range(extra_armies):
		var row: int = k / per_row
		var col: int = k % per_row
		var offset: Vector2 = perp * (float(col - per_row / 2) * pitch) + back * float(row + 1) * pitch
		var pos := _clamp_map_v2(snap_move_goal_xz(dest + offset))
		var eq: Dictionary = equipment_cycle[k % equipment_cycle.size()]
		var army_id := "P%d_S%d" % [pid, k + 1]
		var army = _create_army(army_id, pid, pname, pos, dir, {
			"horse": eq.get("horse", false),
			"spear": eq.get("spear", false),
			"bow": eq.get("bow", false),
			"soldiers": per_army,
		})
		armies.append(army)
		added += army.soldier_count()
	print("TEST_STRESS_SPAWN: pid=%d extra_armies=%d target_units=%d" % [pid, extra_armies, want])
	return added

## Neutral dragons are one-unit armies owned by NEUTRAL_DRAGON_OWNER_ID with a simple aggro AI.
## Returns the client spawn payload (sent by _flush_pending_spawn together with the armies).
func _spawn_map_dragons() -> Array:
	var dragon_data: Array = []
	if not multiplayer.is_server():
		return dragon_data
	# Auto-test skips dragons by default (S-map dragon can stall the match cap); use CLI --dragons.
	if GameState.is_auto_test and not GameState.spawn_map_dragons:
		return dragon_data
	var cfgs: Array = MapConfig.get_neutral_dragons()
	if cfgs.is_empty():
		return dragon_data
	for i in range(cfgs.size()):
		var cfg: Dictionary = cfgs[i]
		if cfg.is_empty():
			continue
		var pos := Vector2(float(cfg.get("x", MapConfig.width * 0.5)), float(cfg.get("y", MapConfig.height * 0.5)))
		var color := str(cfg.get("color", "red"))
		var aid := "neutral_dragon_%d" % i
		var unit_name := str(cfg.get("unit", "dragon"))
		var army = _create_army(aid, UNIT_SPRITE_PATHS.NEUTRAL_DRAGON_OWNER_ID, "Dragon", pos, 0.0, {
			"dragon": unit_name != "dragon_2",
			"unit": unit_name,
			"soldiers": 1,
			"color": color,
		})
		armies.append(army)
		_map_dragons.append(army)
		print("TEST_MAP_DRAGON_SPAWN: dragon %d at (%d,%d) aggro=%.0f attack=%.0f" % [
			i, int(pos.x), int(pos.y), UNIT_SPRITE_PATHS.dragon_aggro_radius(), _UnitSim.DRAGON_ATTACK_RANGE
		])
		var d := _serialize_one_army(army)
		d["index"] = i
		d["color"] = color
		dragon_data.append(d)
	return dragon_data

func _update_map_dragon_ai(delta: float) -> void:
	if _map_dragons.is_empty():
		return
	_dragon_ai_timer += delta
	if _dragon_ai_timer < DRAGON_AI_TICK:
		return
	_dragon_ai_timer = 0.0
	for army in _map_dragons:
		if army == null or not is_instance_valid(army) or army.is_routed or army.fc == null:
			continue
		if _sim.army_alive_count(army.fc) == 0:
			continue
		_update_one_map_dragon_ai(army)

func _update_one_map_dragon_ai(army) -> void:
	var fc = army.fc
	var center: Vector2 = _sim.army_centroid(fc)
	var aggro := UNIT_SPRITE_PATHS.dragon_aggro_radius()
	var best: int = _sim.nearest_unit(center, aggro, UNIT_SPRITE_PATHS.NEUTRAL_DRAGON_OWNER_ID, true)
	if best < 0:
		if fc.order_type != _Formation.OrderType.NONE:
			_schedule_order(OrderKind.CLEAR, {"aid": army.army_id})
		return
	if fc.order_type == _Formation.OrderType.ATTACK and fc.order_target_unit == best:
		return
	if fc.stance != _Formation.Stance.AGGRESSIVE:
		_schedule_order(OrderKind.STANCE, {"ids": [army.army_id], "stance": _Formation.Stance.AGGRESSIVE})
	_schedule_order(OrderKind.ATTACK, {"ids": [army.army_id], "target_army_id": "", "target_unit": best})

func _queue_unresolved_client_move(army_ids: Array, dests: PackedFloat32Array, facings: PackedFloat32Array, widths: PackedFloat32Array, attack_move: bool) -> void:
	if multiplayer.is_server():
		return
	for aid in army_ids:
		if _find_army(str(aid)) == null:
			_pending_client_orders.append({
				"kind": "move",
				"ids": army_ids.duplicate(),
				"dests": dests.duplicate(),
				"facings": facings.duplicate(),
				"widths": widths.duplicate(),
				"attack_move": attack_move,
			})
			return

func _queue_unresolved_client_attack(army_ids: Array, target_army_id: String, target_unit: int) -> void:
	if multiplayer.is_server():
		return
	for aid in army_ids:
		if _find_army(str(aid)) == null:
			_pending_client_orders.append({
				"kind": "attack",
				"ids": army_ids.duplicate(),
				"target_army_id": target_army_id,
				"target_unit": target_unit,
			})
			return

## Safety net only: with world-ready gating the spawn always lands before any order, so this
## list should stay empty. Anything in it is applied as soon as the army exists (late).
func _flush_pending_client_orders() -> void:
	if _pending_client_orders.is_empty():
		return
	var pending: Array = _pending_client_orders
	_pending_client_orders = []
	for o in pending:
		var kind := str(o.get("kind", ""))
		if kind == "move":
			_apply_move_orders(o["ids"], o["dests"], o["facings"], o["widths"], bool(o.get("attack_move", false)))
			_queue_unresolved_client_move(o["ids"], o["dests"], o["facings"], o["widths"], bool(o.get("attack_move", false)))
		elif kind == "attack":
			_apply_attack_order(o["ids"], str(o.get("target_army_id", "")), int(o.get("target_unit", -1)))
			_queue_unresolved_client_attack(o["ids"], str(o.get("target_army_id", "")), int(o.get("target_unit", -1)))
		elif kind == "clear":
			var army = _find_army(str(o.get("aid", "")))
			if army != null and army.fc != null:
				army.fc.clear_order()
			elif not multiplayer.is_server():
				_pending_client_orders.append(o)

## Server: create an army (FormationController in the sim + thin Army3D handle) with `soldiers`
## units at `pos` facing `dir` (front angle). Unit ids are allocated sequentially by the server.
func _create_army(aid: String, pid: int, pname: String, pos: Vector2, dir: float, equipment: Dictionary = {}) -> Node:
	var use_horse: bool = equipment.get("horse", false)
	var use_spear: bool = equipment.get("spear", false)
	var use_bow: bool = equipment.get("bow", false)
	var use_armour: bool = equipment.get("armour", false)
	var use_sword: bool = equipment.get("sword", false)
	var use_long_spear: bool = equipment.get("long_spear", false)
	var use_shield: bool = equipment.get("shield", false)
	# The knight picture is horse + sword. A map horse with no weapon is that rider.
	if use_horse and not use_spear and not use_bow and not use_sword and not use_long_spear:
		use_sword = true
	var is_dragon: bool = equipment.get("dragon", false)
	var named := str(equipment.get("unit", ""))
	var n: int = clampi(int(equipment.get("soldiers", DEFAULT_SOLDIERS_PER_ARMY)), 1, MAX_SOLDIERS_PER_ARMY)
	var utype: int = _UnitSim.unit_type_for_loadout(use_horse, use_spear, use_bow, use_armour, use_sword, use_long_spear, use_shield)
	if named == "dragon_2":
		utype = _UnitSim.UnitType.DRAGON_2
	elif is_dragon or named == "dragon":
		utype = _UnitSim.UnitType.DRAGON
	if utype < 0:
		push_error("Army '%s' equipment is not an exact recipe" % aid)
		return null
	var fc = _make_formation(aid, pid, pname, pos, dir, n, use_horse, use_spear, use_bow)
	var first_id := _next_unit_id
	_next_unit_id += n
	_sim.spawn_army_units(fc, first_id, n, utype)
	return _make_army_handle(aid, pid, pname, fc)

func _make_formation(aid: String, pid: int, pname: String, pos: Vector2, front_dir: float, n: int, use_horse: bool, use_spear: bool, use_bow: bool):
	var fc = _Formation.new()
	fc.army_id = aid
	fc.owner_pid = pid
	fc.owner_name = pname
	fc.is_npc = UNIT_SPRITE_PATHS.is_neutral_owner(pid)
	fc.initial_count = n
	fc.has_horse = use_horse
	fc.has_spear = use_spear
	fc.has_bow = use_bow
	fc.spacing = _Formation.MOUNTED_SPACING if use_horse else _Formation.FOOT_SPACING
	fc.rows = fc.default_rows_for(n)
	fc.direction = _Formation.line_direction_for_front(front_dir)
	fc.anchor = _clamp_map_v2(pos)
	fc.hold_position = fc.anchor
	_sim.add_army(fc)
	return fc

func _make_army_handle(aid: String, pid: int, pname: String, fc, color: String = "") -> Node:
	var army = _Army3D.new()
	army.setup(aid, pid, pname, fc)
	army.selection_changed.connect(_on_army_selection_changed)
	add_child(army)
	if _unit_renderer != null:
		if color.is_empty():
			color = "red" if fc.is_npc else UNIT_SPRITE_PATHS.color_folder_for_peer(pid)
		for id in fc.members:
			_unit_renderer.add_unit(id, color, _UnitSim.unit_type_name(_sim.utype[id]))
	return army

func _on_army_selection_changed(army, selected: bool) -> void:
	if _unit_renderer != null and army.fc != null:
		_unit_renderer.set_selected_ids(army.fc.members, selected)

func _serialize_armies() -> Array:
	var data := []
	for army in armies:
		data.append(_serialize_one_army(army))
	return data

## Compact spawn payload: ids are contiguous from `first_id`; positions as packed arrays.
func _serialize_one_army(army) -> Dictionary:
	var fc = army.fc
	var pp: Dictionary = _sim.army_positions(fc)
	var first_id: int = fc.members[0] if fc.members.size() > 0 else 0
	var utype: int = _sim.utype[first_id] if fc.members.size() > 0 else _UnitSim.UnitType.CLUBMAN
	return {
		"army_id": army.army_id,
		"pid": army.owner_id,
		"name": army.owner_name,
		"x": fc.anchor.x,
		"y": fc.anchor.y,
		"dir": fc.front_angle(),
		"count": fc.members.size(),
		"first_id": first_id,
		"type": utype,
		"spear": fc.has_spear,
		"horse": fc.has_horse,
		"bow": fc.has_bow,
		"stance": fc.stance,
		"xs": pp["xs"],
		"zs": pp["zs"],
	}

func _spawn_capture_points():
	for cfg in MapConfig.capture_points:
		_server_captures.append({
			"id": str(cfg.get("id", "")),
			"type": str(cfg.get("type", "")),
			"x": float(cfg.get("x", 0.0)),
			"y": float(cfg.get("y", 0.0)),
			"owner_pid": 0,
			"resource_timer": 0.0
		})
	var ids := []
	for c in _server_captures:
		ids.append(c["id"])
	print("TEST_CAPTURE_SPAWN: %d capture points spawned (%s)" % [_server_captures.size(), ", ".join(ids)])
	rpc("_client_spawn_capture_points", _serialize_capture_points())

func _spawn_chests() -> void:
	_server_chests.clear()
	for cfg in MapConfig.chests:
		if typeof(cfg) != TYPE_DICTIONARY:
			continue
		_server_chests.append({
			"id": str(cfg.get("id", "chest_%d" % _server_chests.size())),
			"x": float(cfg.get("x", 0.0)),
			"y": float(cfg.get("y", 0.0)),
		})
	print("TEST_CHEST_SPAWN: %d chests" % _server_chests.size())
	rpc("_client_spawn_chests", _serialize_chests())

func _serialize_chests() -> Array:
	var data: Array = []
	for c in _server_chests:
		data.append({"id": c["id"], "x": c["x"], "y": c["y"]})
	return data

func _server_pickup_chests() -> void:
	if _sim == null:
		return
	var i := _server_chests.size() - 1
	while i >= 0:
		var c: Dictionary = _server_chests[i]
		var center := Vector2(float(c["x"]), float(c["y"]))
		var uid: int = _sim.nearest_unit(center, CHEST_PICKUP_RADIUS, -1, true)
		if uid >= 0:
			var pid := int(_sim.owner_pid[uid])
			if GameState.players.has(pid):
				if not GameState.resources.has(pid):
					GameState.resources[pid] = GameState.default_resources()
				var keys: Array = GameState.RESOURCE_KEYS
				var key: String = keys[randi() % keys.size()]
				if key == "stones":
					GameState.resources[pid][key] = _WallBuilder.snap_stones(float(GameState.resources[pid].get(key, 0)) + float(CHEST_LOOT_AMOUNT))
				else:
					GameState.resources[pid][key] = int(GameState.resources[pid].get(key, 0)) + CHEST_LOOT_AMOUNT
				print("TEST_CHEST_LOOT: %s gave %d %s to pid %d" % [c["id"], CHEST_LOOT_AMOUNT, key, pid])
				_server_chests.remove_at(i)
				rpc("_client_remove_chest", str(c["id"]), key)
				_sync_capture_state()
		i -= 1

func _serialize_capture_points() -> Array:
	var data := []
	for c in _server_captures:
		data.append({
			"id": c["id"],
			"type": c["type"],
			"x": c["x"],
			"y": c["y"],
			"owner_pid": c["owner_pid"]
		})
	return data

func _resource_dicts_equal(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for pid in a.keys():
		if not b.has(pid):
			return false
		var ra = a[pid]
		var rb = b[pid]
		if not (ra is Dictionary) or not (rb is Dictionary):
			return false
		for key in GameState.RESOURCE_KEYS:
			if int(ra.get(key, 0)) != int(rb.get(key, 0)):
				return false
	return true

func _sync_capture_state():
	var cp_data := []
	var dirty_cps := []
	for c in _server_captures:
		var owner_name := "---"
		if c["owner_pid"] != 0 and GameState.players.has(c["owner_pid"]):
			owner_name = GameState.players[c["owner_pid"]]["name"]
		var entry := {
			"id": c["id"],
			"type": c["type"],
			"owner_pid": c["owner_pid"],
			"owner_name": owner_name,
		}
		cp_data.append(entry)
		var prev_owner = _last_sent_cp_owner.get(c["id"], null)
		if prev_owner == null or int(prev_owner) != int(c["owner_pid"]):
			dirty_cps.append(entry)
	var res_data := {}
	for pid in GameState.resources.keys():
		res_data[pid] = GameState.resources[pid]
	var res_changed := not _resource_dicts_equal(res_data, _last_sent_resources)
	if _capture_hud_sent and dirty_cps.is_empty() and not res_changed:
		return
	var to_send: Array = cp_data if not _capture_hud_sent else dirty_cps
	var batch_count := int(ceil(float(to_send.size()) / float(CAPTURE_SYNC_BATCH_SIZE)))
	if batch_count == 0:
		batch_count = 1
	for b in range(batch_count):
		var start := b * CAPTURE_SYNC_BATCH_SIZE
		var batch = to_send.slice(start, start + CAPTURE_SYNC_BATCH_SIZE)
		var res_batch := res_data if b == batch_count - 1 else {}
		rpc("_client_update_capture", batch, res_batch)
	_update_topbar_local(cp_data, res_data)
	_last_sent_cp_owner.clear()
	for d in cp_data:
		_last_sent_cp_owner[d["id"]] = d["owner_pid"]
	_last_sent_resources = res_data.duplicate(true)
	_capture_hud_sent = true

func _get_closest_enemy_army(army) -> Node:
	var best = null
	var best_dist := 1e10
	var a_xz: Vector2 = _sim.army_centroid(army.fc)
	for a in armies:
		if a.owner_id == army.owner_id or a.is_routed or a.fc == null:
			continue
		if UNIT_SPRITE_PATHS.is_neutral_owner(a.owner_id) and UNIT_SPRITE_PATHS.is_neutral_owner(army.owner_id):
			continue
		var d = a_xz.distance_to(_sim.army_centroid(a.fc))
		if d < best_dist:
			best_dist = d
			best = a
	return best

func _server_capture_and_resources(delta: float):
	if not multiplayer.is_server() or _sim == null:
		return
	_server_pickup_chests()
	for c in _server_captures:
		var nearby_pids := {}
		var center = Vector2(c["x"], c["y"])
		for id in _sim.units_in_radius(center, CP_CAPTURE_RADIUS):
			var pid: int = _sim.owner_pid[id]
			if UNIT_SPRITE_PATHS.is_neutral_owner(pid):
				continue
			nearby_pids[pid] = true
		if nearby_pids.size() == 1:
			var new_owner = nearby_pids.keys()[0]
			if new_owner != c["owner_pid"]:
				var old_owner = c["owner_pid"]
				c["owner_pid"] = new_owner
				var owner_name = GameState.players[new_owner]["name"] if GameState.players.has(new_owner) else str(new_owner)
				if old_owner == 0:
					print("TEST_CAPTURE: %s '%s' captured by %s (pid=%d)" % [c["type"], c["id"], owner_name, new_owner])
				else:
					print("TEST_CAPTURE: %s '%s' taken over by %s (pid=%d)" % [c["type"], c["id"], owner_name, new_owner])
				# Player-specific control markers (match tests.json events).
				if owner_name == "A" and c["id"] == "Stables":
					print("TEST_A_CONTROLS_STABLES: Player A controls Stables")
				elif owner_name == "B" and c["id"] == "Blacksmith":
					print("TEST_B_CONTROLS_BLACKSMITH: Player B controls Blacksmith")
				elif owner_name == "A" and c["id"] == "Blacksmith":
					print("TEST_A_CONTROLS_BLACKSMITH: Player A controls Blacksmith")
				elif owner_name == "B" and c["id"] == "Stables":
					print("TEST_B_CONTROLS_STABLES: Player B controls Stables")
		if c["owner_pid"] != 0:
			c["resource_timer"] = float(c.get("resource_timer", 0.0)) + delta
			if c["resource_timer"] >= CP_RESOURCE_INTERVAL:
				c["resource_timer"] -= CP_RESOURCE_INTERVAL
				var cp_type: String = str(c["type"])
				var key: String = CP_RESOURCE_BY_TYPE.get(cp_type, "")
				if key.is_empty():
					continue
				if not GameState.resources.has(c["owner_pid"]):
					GameState.resources[c["owner_pid"]] = GameState.default_resources()
				GameState.resources[c["owner_pid"]][key] += 1
				var total = GameState.resources[c["owner_pid"]][key]
				print("TEST_RESOURCE: %s '%s' produced 1 %s for pid=%d (total=%d)" % [c["type"], c["id"], key, c["owner_pid"], total])

var _aggressive_timer: float = 0.0
const AGGRESSIVE_TICK_INTERVAL := 1.0
## Hard cap on a single automated match; if exceeded the server declares a timeout
## game-over so the test never hangs forever.
const MATCH_TIMEOUT_SECONDS := 120.0
var _match_elapsed: float = 0.0
var _match_started: bool = false
var _clients_world_ready: Dictionary = {}

## Server: aggressive stance with no explicit order — chase closest enemy periodically.
## Server: aggressive stance with no explicit order — engage the closest enemy army periodically.
func _update_aggressive_armies(delta: float):
	_aggressive_timer += delta
	if _aggressive_timer < AGGRESSIVE_TICK_INTERVAL:
		return
	_aggressive_timer = 0.0
	for a in armies:
		if a == null or not is_instance_valid(a) or a.is_routed or a.fc == null:
			continue
		if UNIT_SPRITE_PATHS.is_neutral_owner(a.owner_id):
			continue
		var fc = a.fc
		if fc.stance != _Formation.Stance.AGGRESSIVE:
			continue
		if fc.has_player_order():
			# Stay locked while closing or fighting. If they have fallen out of
			# contact, pick the closest enemy again so swapped blobs re-engage.
			# (Sim time, not wall time: the decision must not depend on frame rate.)
			if fc.order_type != _Formation.OrderType.ATTACK or _last_combat_sim_time < 0.0 or (_sim.time - _last_combat_sim_time) < 4.0:
				continue
		var enemy = _get_closest_enemy_army(a)
		if enemy == null or enemy.fc == null:
			continue
		if fc.order_type == _Formation.OrderType.ATTACK and fc.order_target_army == enemy.fc.index:
			continue
		_schedule_order(OrderKind.ATTACK, {"ids": [a.army_id], "target_army_id": enemy.army_id, "target_unit": -1})
		var exz: Vector2 = _sim.army_centroid(enemy.fc)
		print("TEST_AGGRESSIVE_TICK: army=%s owner=%s target_enemy=%s at=(%d,%d)" % [
			a.army_id, a.owner_name, enemy.army_id, int(exz.x), int(exz.y)
		])

func _physics_process(delta: float):
	if preview_only or _sim == null:
		return
	var t0 := Time.get_ticks_usec()
	if multiplayer.is_server():
		if game_over:
			return
		_check_match_timeout(delta)
		if game_over:
			return
		_flush_pending_spawn()
		_flush_pending_march()
		if not _pending_march.is_empty():
			# Start barrier: the sim does not tick while clients build their units, so no
			# client starts the match with a backlog it has to skip (see _flush_pending_march).
			return
		_server_capture_and_resources(delta)
		_advance_wall_sections(delta)
		_update_aggressive_armies(delta)
		_update_map_dragon_ai(delta)
		_step_sim(delta)
		sync_timer += delta
		if sync_timer >= 0.5:
			sync_timer = 0.0
			_sync_capture_state()
	else:
		if not _multiplayer_active() and not _local_sim_enabled:
			return
		_step_sim(delta)
	if _perf_monitor != null:
		_perf_monitor.record_physics_ms(float(Time.get_ticks_usec() - t0) / 1000.0)

## Server: after every sim tick send batched events (reliable) and prioritised snapshots.
func _server_after_tick() -> void:
	# Grid compaction requested by the sim becomes a scheduled order so every peer applies
	# it on the same tick (and only while the army is idle).
	for ix in _sim.repack_requests:
		var fc = _sim.armies[ix]
		if fc.repack_pending or fc.is_routed:
			continue
		fc.repack_pending = true
		_schedule_order(OrderKind.REPACK, {"aid": fc.army_id})
	if not _all_clients_world_ready():
		_sim.died_ids.clear()
		_sim.routed_armies.clear()
		return
	if _sim.died_ids.size() > 0:
		rpc("_client_units_died", _sim.tick, _sim.died_ids.duplicate())
	for ai in _sim.routed_armies:
		var fc = _sim.armies[ai]
		var army = _find_army(fc.army_id)
		if army != null:
			_on_army_routed(army)
	if _sim.arrows.size() > 0:
		rpc("_client_arrows", _sim.arrows.duplicate())
	_sim.died_ids.clear()
	_sim.routed_armies.clear()
	if _sim.tick % TICK_SYNC_PERIOD == 0:
		rpc("_client_tick_sync", _sim.tick)
	if _sim.tick % ARMY_SYNC_PERIOD == 0:
		_send_army_sync()
	var budget: int = _net.budget_for(_sim.alive_count)
	var ids: PackedInt32Array = _net.select_units(_sim, _sim.tick, budget)
	if ids.is_empty():
		return
	for chunk in _net.pack_chunks(_sim, ids, _sim.tick):
		rpc("_client_snapshot", chunk)
		_snapshot_bytes_sent += chunk.size()

func _client_after_tick() -> void:
	if _sim.died_ids.size() > 0:
		# Local (non-authoritative) sims never kill units; this only fires for reconciled deaths.
		_sim.died_ids.clear()
	_sim.routed_armies.clear()
	if _sim.move_oscillation and not _move_osc_logged:
		_move_osc_logged = true
		print("TEST_MOVE_OSCILLATION_FAIL: unit=%d reversals=%d window=2.0s %s" % [
			_sim.move_oscillation_id, _sim.move_oscillation_count, _sim.move_oscillation_info
		])
	if _fog != null:
		_update_fog()
	if _unit_renderer != null:
		_unit_renderer.write_tick()
	if _unit_audio != null:
		_unit_audio.tick()

## Snapshot: packed unit records (see sim/NetSync.gd). Stale records are dropped per unit.
@rpc("authority", "unreliable_ordered")
func _client_snapshot(bytes: PackedByteArray) -> void:
	if _sim == null or _net == null:
		return
	var snap: Dictionary = _net.unpack(bytes)
	if snap.is_empty():
		return
	if not _client_match_barrier:
		_note_server_tick(int(snap["tick"]))
	_net.apply_snapshot(_sim, snap)
	if _sim.died_ids.size() > 0:
		_sim.died_ids.clear()

## ---------------------------------------------------------------------------------------------
## Army sync. Soldiers are predicted from orders, but combat (damage, deaths, target choice)
## is server-owned and the formation's discrete decisions hang off it: contact pause, attack
## re-path, arrival. Left alone, one differing target flips such a decision on one peer only
## and the whole block's slots drift. So every ARMY_SYNC_PERIOD ticks the server sends each
## army's anchor / dest / moving / paused and clients adopt them (anchor blended, see
## FormationController.sync_from_server). ~24 bytes per army, unreliable.
## ---------------------------------------------------------------------------------------------
const ARMY_SYNC_PERIOD := 10
const ARMY_SYNC_TOLERANCE := 1.0
var _army_sync_corrections := 0

func _send_army_sync() -> void:
	var data := PackedFloat32Array()
	for fc in _sim.armies:
		if fc.is_routed or fc.members.is_empty():
			continue
		data.append(float(fc.index))
		data.append(fc.anchor.x)
		data.append(fc.anchor.y)
		data.append(fc.dest.x)
		data.append(fc.dest.y)
		data.append((1.0 if fc.moving else 0.0) + (2.0 if fc.paused_for_contact else 0.0))
	if not data.is_empty():
		rpc("_client_army_sync", _sim.tick, data)

@rpc("authority", "unreliable_ordered")
func _client_army_sync(server_tick: int, data: PackedFloat32Array) -> void:
	if _sim == null or multiplayer.is_server():
		return
	_note_server_tick(server_tick)
	# Anchors advance anchor_speed per tick; widen the tolerance by the tick offset so a packet
	# from a slightly different tick is not mistaken for drift.
	var lag := absi(_sim.tick - server_tick)
	var k := 0
	while k + 5 < data.size():
		var idx := int(data[k])
		if idx >= 0 and idx < _sim.armies.size():
			var fc = _sim.armies[idx]
			# The packet straddles an order: the server has already applied one we still have
			# queued (or vice versa), so its state is legitimately different from ours for a
			# tick or two. Skip; the next packet is on the same side of the order as we are.
			if _army_order_straddles(fc.army_id, server_tick):
				k += 6
				continue
			var bits := int(data[k + 5])
			var tol: float = ARMY_SYNC_TOLERANCE + fc.anchor_speed * _UnitSim.SIM_DT * float(lag)
			if fc.sync_from_server(Vector2(data[k + 1], data[k + 2]), Vector2(data[k + 3], data[k + 4]), (bits & 1) != 0, (bits & 2) != 0, tol):
				_army_sync_corrections += 1
		k += 6

## Client: exec tick of the last order applied to each army (aid -> tick).
var _army_last_order_tick: Dictionary = {}

func _order_touches(o: Dictionary, aid: String) -> bool:
	var p: Dictionary = o["p"]
	if str(p.get("aid", "")) == aid:
		return true
	if p.has("ids"):
		for x in p["ids"]:
			if str(x) == aid:
				return true
	return false

func _army_order_straddles(aid: String, server_tick: int) -> bool:
	if server_tick < int(_army_last_order_tick.get(aid, -1)):
		return true
	for o in _order_queue:
		if int(o["exec"]) <= server_tick and _order_touches(o, aid):
			return true
	return false

## Deaths carry the server tick they happened on; a client still behind that tick applies
## them when it gets there (same tick as the server), otherwise immediately.
@rpc("authority", "reliable")
func _client_units_died(tick: int, ids: PackedInt32Array) -> void:
	if _sim == null or multiplayer.is_server():
		return
	if _clock_synced and tick > _sim.tick:
		_enqueue_order(tick, _stamp_order(), OrderKind.DEATHS, {"ids": ids})
		return
	_apply_client_deaths(ids)

func _apply_client_deaths(ids: PackedInt32Array) -> void:
	_sim.kill_units(ids)
	_sim.died_ids.clear()
	if _unit_audio != null:
		_unit_audio.on_deaths(ids)

## Batched arrows for this tick: [from_x, from_z, to_x, to_z, duration, peak, ...] (map coords).
@rpc("authority", "unreliable")
func _client_arrows(data: PackedFloat32Array) -> void:
	var n := int(data.size() / 6)
	var shown := mini(n, MAX_ARROWS_PER_TICK)
	for k in range(shown):
		var o := k * 6
		var arrow := Node3D.new()
		arrow.set_script(_ArrowProjectile)
		add_child(arrow)
		var from := Vector3(data[o], get_ground_height_at(data[o], data[o + 1]) + UNIT_HALF_HEIGHT, data[o + 1])
		var to := Vector3(data[o + 2], get_ground_height_at(data[o + 2], data[o + 3]) + UNIT_HALF_HEIGHT, data[o + 3])
		arrow.setup(from, to, data[o + 4], data[o + 5])

func _check_match_timeout(delta: float) -> void:
	if not _match_started or game_over:
		return
	# The timeout is a safety net for automated tests only; in human play we
	# want the match to continue until someone actually wins (no draw).
	if not GameState.is_auto_test:
		return
	_match_elapsed += delta
	var cap: float = GameState.match_timeout_seconds if GameState.match_timeout_seconds > 0.0 else MATCH_TIMEOUT_SECONDS
	if _match_elapsed < cap:
		return
	game_over = true
	print("TEST_GAME_OVER_TIMEOUT: match exceeded %.0f seconds, forcing game over" % cap)
	# Pick whichever side has more non-routed armies as the winner; tie → draw.
	var counts := {}
	var names := {}
	for a in armies:
		if a and is_instance_valid(a) and not a.is_routed and not UNIT_SPRITE_PATHS.is_neutral_owner(a.owner_id):
			counts[a.owner_id] = int(counts.get(a.owner_id, 0)) + 1
			names[a.owner_id] = a.owner_name
	var winner_pid := 0
	var winner_count := -1
	var tied := false
	for pid in counts.keys():
		var c: int = counts[pid]
		if c > winner_count:
			winner_count = c
			winner_pid = pid
			tied = false
		elif c == winner_count:
			tied = true
	var winner_name := ""
	if winner_pid != 0 and not tied:
		winner_name = str(names[winner_pid])
	print("TEST_GAME_OVER: Timeout reached. Winner: %s" % (winner_name if winner_name != "" else "(draw)"))
	rpc("_announce_winner", winner_name)
	_announce_winner(winner_name)

func _on_army_routed(army):
	if game_over:
		return
	rpc("_client_army_routed", army.army_id)
	if army in selected_armies:
		selected_armies.erase(army)
	var loser_pid = army.owner_id
	var loser_name = army.owner_name
	if UNIT_SPRITE_PATHS.is_neutral_owner(loser_pid):
		print("TEST_MAP_DRAGON_DEAD: %s" % army.army_id)
		return
	var all_routed = true
	for a in armies:
		if a.owner_id == loser_pid and not a.is_routed:
			all_routed = false
			break
	if all_routed:
		print("TEST_PLAYER_ELIMINATED: Player '%s' has no armies left (all routed)" % loser_name)
	var players_with_armies := {}
	for a in armies:
		if not a.is_routed and not UNIT_SPRITE_PATHS.is_neutral_owner(a.owner_id):
			players_with_armies[a.owner_id] = a.owner_name
	if players_with_armies.size() == 1:
		game_over = true
		var winner_name = players_with_armies.values()[0]
		print("TEST_GAME_OVER: Last player standing. Winner: %s" % winner_name)
		rpc("_announce_winner", winner_name)
		_announce_winner(winner_name)
	elif players_with_armies.size() == 0:
		game_over = true
		print("TEST_GAME_OVER: Draw (no armies left)")
		rpc("_announce_winner", "")
		_announce_winner("")

func _terrain_in_map_bounds(x: float, z: float) -> bool:
	return x >= 0.0 and z >= 0.0 and x <= MapConfig.width and z <= MapConfig.height

func _ray_param_from(from: Vector3, dir: Vector3, pt: Vector3) -> float:
	return (pt - from).dot(dir)

## Terrain pick: closest hit along the camera ray. Grid crossings are preferred over a later
## trimesh hit — shallow rays can skim peak trimesh and strike the backslope instead.
func _raycast_ground_at_screen(screen: Vector2) -> Vector3:
	if _camera == null:
		return Vector3.ZERO
	var from := _camera.project_ray_origin(screen)
	var dir := _camera.project_ray_normal(screen)
	return _raycast_ground_along_camera_ray(from, dir)

## Collect every ray/terrain Y-crossing along the camera ray (not just the first).
func _terrain_grid_crossings_along_ray(from: Vector3, to: Vector3) -> Array:
	var out: Array = []
	if _terrain_heights.is_empty():
		return out
	var dir := to - from
	var ray_len := dir.length()
	if ray_len < 0.001:
		return out
	dir /= ray_len
	var step := maxf(_terrain_step * 0.25, 2.0)
	var max_steps := mini(ceili(ray_len / step) + 4, 2048)
	var traveled := 0.0
	var prev := from
	var prev_in_bounds := _terrain_in_map_bounds(prev.x, prev.z)
	var steps := 0
	while traveled <= ray_len and steps < max_steps:
		steps += 1
		var seg_end := minf(traveled + step, ray_len)
		var p := from + dir * seg_end
		var in_bounds := _terrain_in_map_bounds(p.x, p.z)
		if prev_in_bounds and in_bounds:
			var gy := _terrain_grid_height_at(p.x, p.z)
			var prev_gy := _terrain_grid_height_at(prev.x, prev.z)
			if prev.y >= prev_gy - 0.01 and p.y <= gy + 0.05:
				var above0 := prev.y - prev_gy
				var above1 := p.y - gy
				var denom := above0 - above1
				var frac := 0.5
				if absf(denom) > 0.0001:
					frac = clampf(above0 / denom, 0.0, 1.0)
				var hit := prev.lerp(p, frac)
				hit.y = _terrain_grid_height_at(hit.x, hit.z)
				out.append(hit)
		prev = p
		prev_in_bounds = in_bounds
		traveled = seg_end
	return out

## First crossing only; used by tests and legacy callers.
func _raycast_terrain_grid_along_ray(from: Vector3, to: Vector3) -> Vector3:
	var crossings := _terrain_grid_crossings_along_ray(from, to)
	if crossings.is_empty():
		return Vector3.ZERO
	return crossings[0]

func _rect_from_points(a: Vector2, b: Vector2) -> Rect2:
	var p := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var s := (a - b).abs()
	return Rect2(p, s)

## ---------------------------------------------------------------------------------------------
## Selection model. Plain click / marquee replaces the selection; Shift + click toggles one
## army; Shift + marquee adds. The SelectionBar mirrors `selected_armies` after every change,
## so when Shift is released the bar shows exactly what is selected.
## ---------------------------------------------------------------------------------------------

func _clear_selection():
	for a in selected_armies:
		if a and is_instance_valid(a):
			a.deselect()
	selected_armies.clear()
	_refresh_selection_bar()

## Replace the selection with `new_armies`, or add them to it when `additive`.
func _set_selection(new_armies: Array, additive: bool = false):
	if not additive:
		for a in selected_armies:
			if a and is_instance_valid(a):
				a.deselect()
		selected_armies.clear()
	for a in new_armies:
		if a and is_instance_valid(a) and not a.is_routed and not (a in selected_armies):
			selected_armies.append(a)
			a.select()
	_refresh_selection_bar()

## Shift + click: add the army if it is not selected, remove it if it is.
func _toggle_selection(army) -> void:
	if army == null or not is_instance_valid(army) or army.is_routed:
		return
	if army in selected_armies:
		selected_armies.erase(army)
		army.deselect()
	else:
		selected_armies.append(army)
		army.select()
	_refresh_selection_bar()

func _refresh_selection_bar() -> void:
	if _selection_bar != null:
		_selection_bar.set_roster(get_my_armies(), selected_armies)

## Bar portrait clicked: toggle this army in the selection.
func _on_selection_bar_army_pressed(army, _shift: bool) -> void:
	_toggle_selection(army)

## Portrait double-click: keep the army selected and glide the camera onto it.
func _on_selection_bar_army_focus(army) -> void:
	if army == null or not is_instance_valid(army) or army.is_routed:
		return
	if army not in selected_armies:
		selected_armies.append(army)
		army.select()
		_refresh_selection_bar()
	_camera_focus_army = army

func _local_start_look_xz() -> Vector2:
	var center := Vector2(MapConfig.width / 2.0, MapConfig.height / 2.0)
	if not _multiplayer_active() or multiplayer.is_server():
		return center
	var my_id := multiplayer.get_unique_id()
	var ids = GameState.players.keys()
	for i in range(ids.size()):
		if int(ids[i]) == my_id:
			return MapConfig.get_start_position(i)
	return center

func _step_camera_focus(delta: float) -> void:
	if _camera_focus_army == null:
		return
	if not is_instance_valid(_camera_focus_army) or _camera_focus_army.is_routed or _camera_focus_army.fc == null:
		_camera_focus_army = null
		return
	var target: Vector2 = _camera_focus_army.anchor()
	if _sim != null:
		target = _sim.army_centroid(_camera_focus_army.fc)
	var to := target - _look_at_xz
	var dist := to.length()
	var step := _camera_pan_speed() * delta
	if dist <= 1.0 or step >= dist:
		_look_at_xz = _clamp_look_at_xz(target)
		_invalidate_pan_bounds_cache()
		_camera_focus_army = null
		return
	_look_at_xz += to / dist * step
	_invalidate_pan_bounds_cache()
	_look_at_xz = _clamp_look_at_xz(_look_at_xz)

func _get_selected_non_routed() -> Array:
	var out := []
	for a in selected_armies:
		if a and is_instance_valid(a) and not a.is_routed:
			out.append(a)
	return out

## Marquee: an army is picked when any living soldier projects inside the screen rect.
func _armies_in_screen_rect_3d(rect: Rect2, my_id: int) -> Array:
	var out := []
	if _camera == null or _sim == null:
		return out
	for army in armies:
		if army.owner_id != my_id or army.is_routed or army.fc == null:
			continue
		var any_inside := false
		for id in army.fc.members:
			if not _sim.is_alive(id):
				continue
			var x: float = _sim.pos_x[id]
			var z: float = _sim.pos_z[id]
			var sp := _camera.unproject_position(Vector3(x, get_ground_height_at(x, z) + UNIT_HALF_HEIGHT, z))
			if rect.has_point(sp):
				any_inside = true
				break
		if any_inside:
			out.append(army)
	return out

func _clamp_map_v2(v: Vector2) -> Vector2:
	return Vector2(clampf(v.x, 0, MapConfig.width), clampf(v.y, 0, MapConfig.height))

func _is_attack_move_mode() -> bool:
	return _selection_bar != null \
		and _selection_bar.get_order_mode() == _SelectionBar.OrderMode.ATTACK_MOVE

## Single RMB click: the selected group's centroid goes to the click; each army keeps its
## offset from that centroid. Facing follows travel direction. Instant local click marker.
func _issue_group_move_click(click_xz: Vector2):
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var click_c := snap_move_goal_xz(_clamp_map_v2(click_xz))
	var centroid := Vector2.ZERO
	var centres: Array = []
	for a in sel:
		var c: Vector2 = _sim.army_centroid(a.fc)
		centres.append(c)
		centroid += c
	centroid /= float(sel.size())
	var ids: Array = []
	var dests := PackedFloat32Array()
	var facings := PackedFloat32Array()
	for k in range(sel.size()):
		var d: Vector2 = _clamp_map_v2(click_c + (centres[k] - centroid))
		ids.append(sel[k].army_id)
		dests.append(d.x)
		dests.append(d.y)
		facings.append(-999.0)
	var marker = "TEST_009_MOVE" if GameState.local_player_name == "A" else "TEST_009_MOVE_B"
	print("%s: Group move %d armies to click (%d,%d)" % [marker, ids.size(), int(click_c.x), int(click_c.y)])
	_show_click_marker(click_c)
	rpc_id(1, "_server_order_move", ids, dests, facings, PackedFloat32Array(), _is_attack_move_mode())

func _show_click_marker(p: Vector2) -> void:
	if _click_marker == null:
		_click_marker = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 6.0
		cm.bottom_radius = 6.0
		cm.height = 0.3
		_click_marker.mesh = cm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.3, 1.0, 0.4, 0.8)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_click_marker.material_override = mat
		add_child(_click_marker)
	_click_marker.position = Vector3(p.x, get_ground_height_at(p.x, p.y) + 0.3, p.y)
	_click_marker.visible = true
	_click_marker_t = 0.6

func _update_click_marker(delta: float) -> void:
	if _click_marker == null or not _click_marker.visible:
		return
	_click_marker_t -= delta
	if _click_marker_t <= 0.0:
		_click_marker.visible = false

func _ensure_ghost_marker_material(valid: bool = true) -> StandardMaterial3D:
	if valid:
		if _ghost_marker_mat == null:
			_ghost_marker_mat = StandardMaterial3D.new()
			_ghost_marker_mat.albedo_color = Color(0.35, 0.85, 0.45, 0.35)
			_ghost_marker_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_ghost_marker_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_ghost_marker_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		return _ghost_marker_mat
	if _ghost_marker_invalid_mat == null:
		_ghost_marker_invalid_mat = StandardMaterial3D.new()
		_ghost_marker_invalid_mat.albedo_color = Color(0.85, 0.25, 0.25, 0.45)
		_ghost_marker_invalid_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_ghost_marker_invalid_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_ghost_marker_invalid_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _ghost_marker_invalid_mat

func _selection_counts_and_mounts(sel: Array) -> Dictionary:
	var counts: Array = []
	var mounted: Array = []
	for a in sel:
		counts.append(_sim.army_alive_count(a.fc))
		mounted.append(a.has_horse)
	return {"counts": counts, "mounted": mounted}

func _update_formation_ghosts_3d(line_start: Vector2, line_end: Vector2):
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var cm := _selection_counts_and_mounts(sel)
	var positions: Array[Vector2] = _GroupFormation.preview_positions(line_start, line_end, cm["counts"], cm["mounted"])
	if positions.is_empty():
		return
	if _ghost_root_3d == null:
		_ghost_root_3d = Node3D.new()
		_ghost_root_3d.name = "FormationGhosts3D"
		add_child(_ghost_root_3d)
	var mat := _ensure_ghost_marker_material(true)
	var invalid_mat := _ensure_ghost_marker_material(false)
	var ghosts: Array = _ghost_root_3d.get_children()
	var shown: int = mini(positions.size(), MAX_GHOST_MARKERS)
	while ghosts.size() < shown:
		var box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(12, 4, 12)
		box.mesh = bm
		box.material_override = mat
		_ghost_root_3d.add_child(box)
		ghosts.append(box)
	for i in range(ghosts.size()):
		var box: MeshInstance3D = ghosts[i]
		if i >= shown:
			box.visible = false
			continue
		var p: Vector2 = positions[i]
		box.visible = true
		# Same triangle-exact ground sampler as the goal dots; box is 4 tall so +2 rests on it.
		box.position = Vector3(p.x, get_ground_height_at(p.x, p.y) + 2.0, p.y)
		box.material_override = mat if is_walkable_at(p.x, p.y) else invalid_mat

func _clear_formation_ghosts_3d():
	if _ghost_root_3d:
		for c in _ghost_root_3d.get_children():
			c.visible = false

## RMB drag: each army gets a sub-segment; dest = segment start (file 1), width = segment length.
func _commit_group_formation_line_3d(line_start: Vector2, line_end: Vector2):
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var spacings: Array = []
	for a in sel:
		spacings.append(_GroupFormation.spacing_for(a.has_horse))
	var segs: Array = _GroupFormation.split_segments(line_start, line_end, sel.size(), spacings)
	var ids: Array = []
	var dests := PackedFloat32Array()
	var facings := PackedFloat32Array()
	var widths := PackedFloat32Array()
	var front := _GroupFormation.front_angle_for_segment(line_start, line_end)
	for k in range(sel.size()):
		var seg: Dictionary = segs[k]
		var s: Vector2 = _clamp_map_v2(seg["start"])
		var e: Vector2 = seg["end"]
		ids.append(sel[k].army_id)
		dests.append(s.x)
		dests.append(s.y)
		facings.append(front)
		widths.append(s.distance_to(e))
	_show_click_marker((line_start + line_end) * 0.5)
	rpc_id(1, "_server_order_move", ids, dests, facings, widths, _is_attack_move_mode())

func _handle_world3d_mouse_extended(event: InputEvent):
	if _dig_placing and _handle_dig_input(event):
		return
	if _wall_placing and _handle_wall_place_input(event):
		return
	var my_id := multiplayer.get_unique_id()
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var screen_pos := mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_marquee_start_screen = screen_pos
				_marquee_end_screen = screen_pos
				_marquee_active = true
				_marquee_moved = false
				if _marquee_overlay:
					_marquee_overlay.set_marquee_rect(Rect2(), false)
			else:
				if _marquee_active:
					var shift := mb.shift_pressed
					if _marquee_moved:
						var r := _rect_from_points(_marquee_start_screen, _marquee_end_screen)
						var picked := _armies_in_screen_rect_3d(r, my_id)
						_set_selection(picked, shift)
					else:
						var hit := _raycast_ground_at_screen(_marquee_start_screen)
						if hit != Vector3.ZERO:
							var click_xz := Vector2(hit.x, hit.z)
							if _selection_bar != null \
									and _selection_bar.get_order_mode() == _SelectionBar.OrderMode.ATTACK \
									and not _get_selected_non_routed().is_empty():
								_issue_armies_attack_at(click_xz)
							else:
								var army = _get_army_at(click_xz, my_id)
								if army:
									if shift:
										_toggle_selection(army)
									else:
										_set_selection([army])
								elif not shift:
									_clear_selection()
							_update_world_click_tooltip(click_xz, _marquee_start_screen)
						elif not shift:
							_clear_selection()
							_clear_pinned_tooltip()
						else:
							_clear_pinned_tooltip()
				_marquee_active = false
				if _marquee_overlay:
					_marquee_overlay.set_marquee_rect(Rect2(), false)
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_clear_pinned_tooltip()
				_rmb_press_screen = screen_pos
				var gh := _raycast_ground_at_screen(screen_pos)
				_rmb_press_ground = Vector2(gh.x, gh.z) if gh != Vector3.ZERO else Vector2.ZERO
				_rmb_drag_active = gh != Vector3.ZERO
				_clear_formation_ghosts_3d()
			else:
				if _rmb_drag_active:
					var gh2 := _raycast_ground_at_screen(screen_pos)
					var world_xz := Vector2(gh2.x, gh2.z) if gh2 != Vector3.ZERO else _rmb_press_ground
					var drag_len := _rmb_press_screen.distance_to(screen_pos)
					if drag_len < RMB_DRAG_CLICK_THRESHOLD:
						_issue_group_move_click(world_xz)
					else:
						_commit_group_formation_line_3d(_rmb_press_ground, world_xz)
				_rmb_drag_active = false
				_clear_formation_ghosts_3d()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var screen_pos := mm.position
		if _marquee_active:
			_marquee_end_screen = screen_pos
			if _marquee_start_screen.distance_to(_marquee_end_screen) >= MARQUEE_DRAG_THRESHOLD:
				_marquee_moved = true
				if _marquee_overlay:
					_marquee_overlay.set_marquee_rect(_rect_from_points(_marquee_start_screen, _marquee_end_screen), true)
		if _rmb_drag_active:
			var gh := _raycast_ground_at_screen(screen_pos)
			if gh != Vector3.ZERO:
				var cur := Vector2(gh.x, gh.z)
				_update_formation_ghosts_3d(_rmb_press_ground, cur)
		if _marquee_active or _rmb_drag_active:
			if _info_tooltip != null:
				_info_tooltip.hide_tooltip()
		elif _hover_resource_key.is_empty():
			_update_world_hover_tooltip(screen_pos)

func _handle_key(event: InputEventKey):
	if event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _wall_placing:
			_cancel_wall_place()
			return
		if _dig_placing:
			_dig_placing = false
			_dig_have_cursor = false
			_refresh_dig_lines()
			_refresh_dig_status()
			return
		if not _pinned_tooltip_kind.is_empty():
			_clear_pinned_tooltip()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		if _selection_bar != null:
			if event.keycode == KEY_M:
				_selection_bar._set_order_mode(_SelectionBar.OrderMode.MOVE)
			elif event.keycode == KEY_A:
				_selection_bar._set_order_mode(_SelectionBar.OrderMode.ATTACK)
			elif event.keycode == KEY_G:
				_selection_bar._set_order_mode(_SelectionBar.OrderMode.ATTACK_MOVE)
			elif event.keycode == KEY_SPACE:
				var ids: Array = []
				for a in _get_selected_non_routed():
					ids.append(a.army_id)
				if not ids.is_empty():
					rpc_id(1, "_server_armies_toggle_double_time", ids)
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var rotate_amount := deg_to_rad(15.0)
	# Free view uses Q/E to turn the camera.
	var q_rotates := not free_view_camera
	if event.keycode == KEY_LEFT or (q_rotates and event.keycode == KEY_Q):
		for army in sel:
			rpc_id(1, "_server_rotate_army", army.army_id, -rotate_amount)
	elif event.keycode == KEY_RIGHT or (q_rotates and event.keycode == KEY_E):
		for army in sel:
			rpc_id(1, "_server_rotate_army", army.army_id, rotate_amount)

func _on_command_bar_stance(stance: int) -> void:
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var ids: Array = []
	for a in sel:
		ids.append(a.army_id)
	rpc_id(1, "_server_armies_set_stance", ids, stance)

func _get_enemy_army_at(pos_2d: Vector2, for_peer_id: int):
	var best = null
	var best_dist = ARMY_CLICK_RADIUS
	for army in armies:
		if army.owner_id == for_peer_id or army.is_routed or army.fc == null:
			continue
		if _sim.army_alive_count(army.fc) == 0:
			continue
		if _fog != null and not _army_in_sight(army.fc):
			continue
		var dist = pos_2d.distance_to(_sim.army_centroid(army.fc))
		if dist < best_dist:
			best_dist = dist
			best = army
	return best

## Nearest hostile unit id near the click (dragons included), or -1.
func _get_attackable_unit_at(pos_2d: Vector2, for_peer_id: int) -> int:
	var id: int = _sim.nearest_unit(pos_2d, ARMY_CLICK_RADIUS, for_peer_id, false)
	if id >= 0 and _fog != null and not _fog.is_explored(_sim.pos_x[id], _sim.pos_z[id]):
		return -1
	return id

func _issue_armies_attack_at(pos: Vector2) -> void:
	var sel := _get_selected_non_routed()
	if sel.is_empty():
		return
	var my_id := multiplayer.get_unique_id()
	var ids: Array = []
	for a in sel:
		ids.append(a.army_id)
	var enemy_army = _get_enemy_army_at(pos, my_id)
	if enemy_army != null:
		_show_click_marker(pos)
		rpc_id(1, "_server_armies_order_attack", ids, enemy_army.army_id, -1)
		return
	var unit := _get_attackable_unit_at(pos, my_id)
	if unit >= 0:
		_show_click_marker(pos)
		rpc_id(1, "_server_armies_order_attack", ids, "", unit)

func _get_army_at(pos_2d: Vector2, peer_id: int):
	var best = null
	var best_dist = ARMY_CLICK_RADIUS
	for army in armies:
		if army.owner_id != peer_id or army.is_routed or army.fc == null:
			continue
		# Distance to the nearest soldier, so wide formations are clickable anywhere.
		var d := 1e10
		for id in army.fc.members:
			if not _sim.is_alive(id):
				continue
			var dx: float = _sim.pos_x[id] - pos_2d.x
			var dz: float = _sim.pos_z[id] - pos_2d.y
			d = minf(d, sqrt(dx * dx + dz * dz))
		if d < best_dist:
			best_dist = d
			best = army
	return best

func _pick_unit_for_tooltip(pos_2d: Vector2, my_id: int) -> int:
	if _sim == null:
		return -1
	var best_id := -1
	var best_dist := 1e10
	for id in _sim.units_in_radius(pos_2d, 70.0):
		if not _sim.is_alive(id):
			continue
		var ux: float = _sim.pos_x[id]
		var uz: float = _sim.pos_z[id]
		if _fog != null and _sim.owner_pid[id] != my_id and not _fog.is_explored(ux, uz):
			continue
		var pick_r := maxf(UNIT_HOVER_PICK_RADIUS, _sim.radius[id] + 10.0)
		var d := pos_2d.distance_to(Vector2(ux, uz))
		if d <= pick_r and d < best_dist:
			best_dist = d
			best_id = id
	return best_id

func _pick_capture_point_for_tooltip(pos_2d: Vector2) -> Dictionary:
	var best_cp := {}
	var best_dist := CP_HOVER_PICK_RADIUS
	for cp in capture_points:
		var node: Node3D = cp.get("node", null)
		if node == null or not is_instance_valid(node):
			continue
		var cx := node.position.x
		var cz := node.position.z
		if _fog != null and not _fog.is_explored(cx, cz):
			continue
		var d := pos_2d.distance_to(Vector2(cx, cz))
		if d <= best_dist:
			best_dist = d
			best_cp = cp
	return best_cp

func _player_display_name(pid: int) -> String:
	if pid == 0:
		return ""
	var pdata: Variant = GameState.players.get(pid, null)
	if typeof(pdata) == TYPE_DICTIONARY:
		return str(pdata.get("name", "Player %d" % pid))
	if typeof(pdata) == TYPE_STRING and not str(pdata).is_empty():
		return str(pdata)
	return "Player %d" % pid

func _build_unit_tooltip(unit_id: int, my_id: int) -> Dictionary:
	var utype_key: String = _UnitSim.unit_type_name(_sim.utype[unit_id])
	var owner_pid: int = _sim.owner_pid[unit_id]
	var is_neutral: bool = owner_pid == _UnitSim.NEUTRAL_OWNER or (int(_sim.flags[unit_id]) & _UnitSim.F_NEUTRAL) != 0
	var is_local: bool = not is_neutral and owner_pid == my_id
	var owner_name := _player_display_name(owner_pid)
	var army_alive := 0
	var stance_name := ""
	var army_idx: int = _sim.army[unit_id]
	if army_idx >= 0 and army_idx < _sim.armies.size():
		var fc = _sim.armies[army_idx]
		if fc != null:
			army_alive = _sim.army_alive_count(fc)
			if fc.stance >= 0 and fc.stance < _SelectionBar.STANCE_LABELS.size():
				stance_name = _SelectionBar.STANCE_LABELS[fc.stance]
			if owner_name.is_empty() and not fc.owner_name.is_empty():
				owner_name = fc.owner_name
	return _InfoTooltip.format_unit_info(
		utype_key,
		_sim.hp[unit_id],
		_sim.max_hp[unit_id],
		_sim.attack[unit_id],
		_sim.defense[unit_id],
		_sim.attack_range[unit_id],
		_sim.speed[unit_id],
		(_sim.flags[unit_id] & _UnitSim.F_RANGED) != 0,
		(_sim.flags[unit_id] & _UnitSim.F_HORSE) != 0,
		owner_name,
		is_local,
		is_neutral,
		army_alive,
		stance_name
	)

func _build_capture_point_tooltip(cp: Dictionary, my_id: int) -> Dictionary:
	var cp_type := str(cp.get("type", cp.get("id", "Capture Point")))
	var owner_pid := int(cp.get("owner_pid", 0))
	var is_neutral := owner_pid == 0
	var is_local := not is_neutral and owner_pid == my_id
	var owner_name := _player_display_name(owner_pid)
	return _InfoTooltip.format_capture_point_info(cp_type, owner_name, is_local, is_neutral)

func _build_resource_tooltip(key: String) -> Dictionary:
	var my_id := multiplayer.get_unique_id() if _multiplayer_active() else 0
	var my_res: Dictionary = GameState.resources.get(my_id, {})
	var amt: Variant = my_res.get(key, null) if not my_res.is_empty() else null
	return _InfoTooltip.format_resource_info(key, amt)

func _update_world_hover_tooltip(screen_pos: Vector2) -> void:
	if _info_tooltip == null:
		return
	var hit := _raycast_ground_at_screen(screen_pos)
	if hit == Vector3.ZERO:
		if _pinned_tooltip_kind.is_empty():
			_info_tooltip.hide_tooltip()
		return
	var world_xz := Vector2(hit.x, hit.z)
	var my_id := multiplayer.get_unique_id() if _multiplayer_active() else 0
	var unit_id := _pick_unit_for_tooltip(world_xz, my_id)
	if unit_id >= 0:
		var info := _build_unit_tooltip(unit_id, my_id)
		_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)
		return
	var cp := _pick_capture_point_for_tooltip(world_xz)
	if not cp.is_empty():
		var info := _build_capture_point_tooltip(cp, my_id)
		_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)
		return
	if _pinned_tooltip_kind.is_empty():
		_info_tooltip.hide_tooltip()

func _update_world_click_tooltip(world_xz: Vector2, screen_pos: Vector2) -> void:
	if _info_tooltip == null:
		return
	var my_id := multiplayer.get_unique_id() if _multiplayer_active() else 0
	var unit_id := _pick_unit_for_tooltip(world_xz, my_id)
	if unit_id >= 0:
		_pinned_tooltip_kind = "unit"
		_pinned_tooltip_id = unit_id
		_pinned_tooltip_pos = screen_pos
		var info := _build_unit_tooltip(unit_id, my_id)
		_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)
		return
	var cp := _pick_capture_point_for_tooltip(world_xz)
	if not cp.is_empty():
		_pinned_tooltip_kind = "capture_point"
		_pinned_tooltip_id = str(cp.get("id", ""))
		_pinned_tooltip_pos = screen_pos
		var info := _build_capture_point_tooltip(cp, my_id)
		_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)
		return
	_clear_pinned_tooltip()

func _on_topbar_resource_hovered(key: String, screen_pos: Vector2) -> void:
	_hover_resource_key = key
	if _info_tooltip == null:
		return
	var info := _build_resource_tooltip(key)
	_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)

func _on_topbar_resource_unhovered(key: String) -> void:
	if _hover_resource_key == key:
		_hover_resource_key = ""
	if _info_tooltip == null:
		return
	if _pinned_tooltip_kind == "resource":
		var info := _build_resource_tooltip(str(_pinned_tooltip_id))
		_info_tooltip.show_tooltip(info["title"], info["body"], _pinned_tooltip_pos)
	elif _pinned_tooltip_kind.is_empty():
		_info_tooltip.hide_tooltip()

func _on_topbar_resource_clicked(key: String, screen_pos: Vector2) -> void:
	if _info_tooltip == null:
		return
	if _pinned_tooltip_kind == "resource" and str(_pinned_tooltip_id) == key:
		_clear_pinned_tooltip()
		return
	_pinned_tooltip_kind = "resource"
	_pinned_tooltip_id = key
	_pinned_tooltip_pos = screen_pos
	var info := _build_resource_tooltip(key)
	_info_tooltip.show_tooltip(info["title"], info["body"], screen_pos)

func _clear_pinned_tooltip() -> void:
	_pinned_tooltip_kind = ""
	_pinned_tooltip_id = null
	if _info_tooltip != null and _hover_resource_key.is_empty():
		_info_tooltip.hide_tooltip()

func _find_army(aid: String):
	var a = _army_by_id.get(aid, null)
	if a != null and is_instance_valid(a):
		return a
	for army in armies:
		if army.army_id == aid:
			_army_by_id[aid] = army
			return army
	return null

func _terrain_grid_height_at(x: float, z: float) -> float:
	if _terrain_heights.is_empty() or _terrain_cols < 2 or _terrain_rows < 2:
		return 0.0
	var gx: float = clampf(x / _terrain_step, 0.0, float(_terrain_cols - 1))
	var gz: float = clampf(z / _terrain_step, 0.0, float(_terrain_rows - 1))
	var i0: int = int(floor(gx))
	var j0: int = int(floor(gz))
	var i1: int = mini(i0 + 1, _terrain_cols - 1)
	var j1: int = mini(j0 + 1, _terrain_rows - 1)
	var tx: float = gx - float(i0)
	var tz: float = gz - float(j0)
	var h00: float = _terrain_heights[j0 * _terrain_cols + i0]
	var h10: float = _terrain_heights[j0 * _terrain_cols + i1]
	var h01: float = _terrain_heights[j1 * _terrain_cols + i0]
	var h11: float = _terrain_heights[j1 * _terrain_cols + i1]
	# The ground mesh splits every cell along the b-c diagonal (see _build_terrain):
	# triangle (a,c,b) holds tx+tz<=1, triangle (b,c,d) the rest. Interpolate on the
	# same plane so markers and units sit exactly on the visible surface.
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

## Triangle-exact lookup in the terrain height grid (the same samples and diagonal split the
## ground mesh was built from). Called per unit per tick, so it must never hit the physics server.
func get_ground_height_at(x: float, z: float) -> float:
	return _terrain_grid_height_at(x, z)

func _add_play_boundary_line():
	var existing := get_node_or_null("PlayBoundary")
	if existing:
		existing.queue_free()
	var root := Node3D.new()
	root.name = "PlayBoundary"
	add_child(root)
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.15, 0.2, 1.0)
	var line_height := 0.2
	var line_width := 4.0
	# Left edge
	var box_left = BoxMesh.new()
	box_left.size = Vector3(line_width, line_height, MapConfig.height)
	var left = MeshInstance3D.new()
	left.mesh = box_left
	left.position = Vector3(0.0, 0.1, MapConfig.height / 2.0)
	left.material_override = mat
	root.add_child(left)
	# Right edge
	var box_right = BoxMesh.new()
	box_right.size = Vector3(line_width, line_height, MapConfig.height)
	var right = MeshInstance3D.new()
	right.mesh = box_right
	right.position = Vector3(MapConfig.width, 0.1, MapConfig.height / 2.0)
	right.material_override = mat
	root.add_child(right)
	# Bottom edge
	var box_bottom = BoxMesh.new()
	box_bottom.size = Vector3(MapConfig.width, line_height, line_width)
	var bottom = MeshInstance3D.new()
	bottom.mesh = box_bottom
	bottom.position = Vector3(MapConfig.width / 2.0, 0.1, 0.0)
	bottom.material_override = mat
	root.add_child(bottom)
	# Top edge
	var box_top = BoxMesh.new()
	box_top.size = Vector3(MapConfig.width, line_height, line_width)
	var top = MeshInstance3D.new()
	top.mesh = box_top
	top.position = Vector3(MapConfig.width / 2.0, 0.1, MapConfig.height)
	top.material_override = mat
	root.add_child(top)

## `server_tick` seeds the client's sim tick: the payload positions are the server's state at
## that tick and the client runs forward from there (see _step_sim_slaved).
@rpc("authority", "reliable")
func _client_spawn_armies(data: Array, server_tick: int = -1):
	if multiplayer.is_server():
		return
	_client_match_barrier = true
	# The renderer was created in _setup_sim, before any RPC can land: no deferral needed.
	_client_spawn_armies_impl(data, server_tick)

## Client (and headless tests): build armies + units in the local sim from the compact payload
## produced by `_serialize_one_army`. Ids come from the server so snapshots address the same units.
func _client_spawn_armies_impl(data: Array, server_tick: int = -1):
	if server_tick >= 0 and _sim != null:
		_sim.tick = server_tick
		_sim.time = float(server_tick) * _UnitSim.SIM_DT
		_note_server_tick(server_tick, true)
	for ad in data:
		if typeof(ad) != TYPE_DICTIONARY:
			continue
		_client_spawn_one_army(ad, "")
	# The sim is held at the match barrier for a few frames; show the armies where they stand.
	if _unit_renderer != null:
		_unit_renderer.write_tick()
	print("TEST_ARMIES_SPAWNED: Client received %d armies" % armies.size())
	print("TEST_3D_CLIENT_UNITS_SPAWNED: units=%d armies=%d" % [_alive_unit_count(), armies.size()])
	_refresh_selection_bar()
	_schedule_visibility_checks()
	_notify_client_armies_ready()

func _client_spawn_one_army(ad: Dictionary, color: String) -> Node:
	var aid := str(ad.get("army_id", ""))
	if aid.is_empty() or _find_army(aid) != null:
		return null
	var pid := int(ad.get("pid", 0))
	var pname := str(ad.get("name", ""))
	var use_horse: bool = ad.get("horse", false)
	var use_spear: bool = ad.get("spear", false)
	var use_bow: bool = ad.get("bow", false)
	var n := int(ad.get("count", 0))
	var xs: PackedFloat32Array = ad.get("xs", PackedFloat32Array())
	var zs: PackedFloat32Array = ad.get("zs", PackedFloat32Array())
	if n <= 0:
		n = xs.size()
	var first_id := int(ad.get("first_id", _next_unit_id))
	var utype := int(ad.get("type", _UnitSim.unit_type_for_equipment(use_horse, use_spear, use_bow)))
	var pos := Vector2(float(ad.get("x", 0.0)), float(ad.get("y", 0.0)))
	var fc = _make_formation(aid, pid, pname, pos, float(ad.get("dir", 0.0)), n, use_horse, use_spear, use_bow)
	fc.stance = int(ad.get("stance", fc.stance))
	_sim.spawn_army_units(fc, first_id, n, utype, xs, zs)
	_next_unit_id = maxi(_next_unit_id, first_id + n)
	var army = _make_army_handle(aid, pid, pname, fc, color)
	armies.append(army)
	_flush_pending_client_orders()
	return army

@rpc("authority", "reliable")
func _client_spawn_dragons(data: Array) -> void:
	for entry in data:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var army = _client_spawn_one_army(entry, str(entry.get("color", "red")))
		if army != null:
			_map_dragons.append(army)
			var pos := Vector2(float(entry.get("x", 0.0)), float(entry.get("y", 0.0)))
			print("TEST_MAP_DRAGON_SPAWN: client dragon %d at (%d,%d)" % [int(entry.get("index", 0)), int(pos.x), int(pos.y)])

func _load_image_texture(path: String) -> Texture2D:
	var img := Image.new()
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is Texture2D:
			return res as Texture2D
	push_warning("Texture not found at %s" % path)
	return null

func _capture_point_texture(cp_type: String) -> Texture2D:
	match cp_type:
		"Blacksmith":
			return _load_image_texture(CP_BLACKSMITH_TEXTURE_PATH)
		"Village":
			return _load_image_texture(CP_VILLAGE_TEXTURE_PATH)
		"Archery":
			return _load_image_texture(CP_ARCHERY_TEXTURE_PATH)
		_:
			return _load_image_texture(CP_STABLES_TEXTURE_PATH)

func _capture_point_modulate(owner_pid: int) -> Color:
	if owner_pid != 0 and owner_pid in GameState.players:
		var ci = GameState.players[owner_pid].get("color_index", 0)
		if ci >= 0 and ci < GameState.PLAYER_COLORS.size():
			return GameState.PLAYER_COLORS[ci]
	return Color(1.0, 1.0, 1.0, 1.0)

func _create_capture_point_sprite(d: Dictionary) -> Node3D:
	var anchor := Node3D.new()
	var gx := float(d["x"])
	var gz := float(d["y"])
	anchor.position = Vector3(gx, get_ground_height_at(gx, gz), gz)
	anchor.name = "CP_%s" % d["id"]
	var tex := _capture_point_texture(str(d.get("type", d["id"])))
	if tex == null:
		push_error("Capture point '%s' missing texture" % d["id"])
		return null
	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var tex_h := float(tex.get_height())
	var pixel_size := CP_SPRITE_WORLD_HEIGHT / tex_h
	sprite.pixel_size = pixel_size
	sprite.modulate = _capture_point_modulate(int(d.get("owner_pid", 0)))
	# Sprite3D origin is center; lift so opaque base sits on terrain.
	sprite.position.y = tex_h * pixel_size * 0.5
	anchor.add_child(sprite)
	return anchor

@rpc("authority", "reliable")
func _client_spawn_capture_points(data: Array):
	for d in data:
		GameState.capture_points[d["id"]] = ""
		var anchor := _create_capture_point_sprite(d)
		if anchor == null:
			continue
		add_child(anchor)
		capture_points.append({
			"id": d["id"],
			"type": d.get("type", d["id"]),
			"owner_pid": int(d.get("owner_pid", 0)),
			"node": anchor,
			"sprite": anchor.get_node("Sprite"),
		})
		if _fog != null:
			_apply_fog_sprite(anchor.get_node("Sprite"), anchor.position.x, anchor.position.z, _capture_point_modulate(int(d.get("owner_pid", 0))))
	print("TEST_CAPTURE_SPAWN: Client received %d capture points" % data.size())

@rpc("authority", "reliable")
func _client_spawn_chests(data: Array) -> void:
	for d in data:
		if typeof(d) != TYPE_DICTIONARY:
			continue
		var cid := str(d.get("id", ""))
		if cid.is_empty() or _chest_nodes.has(cid):
			continue
		var anchor := _create_chest_sprite(d)
		if anchor == null:
			continue
		add_child(anchor)
		_chest_nodes[cid] = anchor
		var sprite := anchor.get_node_or_null("Sprite")
		if sprite is Sprite3D:
			if _fog != null:
				_apply_fog_sprite(sprite, anchor.position.x, anchor.position.z, Color.WHITE)
			else:
				sprite.visible = true
	print("TEST_CHEST_SPAWN: Client received %d chests" % data.size())

func _create_chest_sprite(d: Dictionary) -> Node3D:
	var tex := _load_image_texture(CHEST_TEXTURE_PATH)
	if tex == null:
		push_error("Treasure chest texture missing")
		return null
	var anchor := Node3D.new()
	var gx := float(d["x"])
	var gz := float(d["y"])
	anchor.position = Vector3(gx, get_ground_height_at(gx, gz), gz)
	anchor.name = "Chest_%s" % d["id"]
	var sprite := Sprite3D.new()
	sprite.name = "Sprite"
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var tex_h := float(tex.get_height())
	var pixel_size := CHEST_SPRITE_WORLD_HEIGHT / tex_h
	sprite.pixel_size = pixel_size
	sprite.position.y = tex_h * pixel_size * 0.5
	sprite.visible = false
	anchor.add_child(sprite)
	return anchor

@rpc("authority", "reliable")
func _client_remove_chest(chest_id: String, resource_key: String) -> void:
	var node: Node = _chest_nodes.get(chest_id, null)
	var origin := Vector3.ZERO
	var have_origin := false
	if node is Node3D and is_instance_valid(node):
		origin = (node as Node3D).global_position
		have_origin = true
		node.queue_free()
	_chest_nodes.erase(chest_id)
	if have_origin:
		_show_loot_icon(origin, resource_key)

func _show_loot_icon(origin: Vector3, resource_key: String) -> void:
	var tex := _load_image_texture("res://images/resources/%s.png" % resource_key)
	if tex == null:
		return
	var sprite := Sprite3D.new()
	sprite.name = "Loot_%s" % resource_key
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	var tex_h := maxf(float(tex.get_height()), 1.0)
	var pixel_size := LOOT_ICON_WORLD_HEIGHT / tex_h
	sprite.pixel_size = pixel_size
	sprite.position = origin + Vector3(0.0, tex_h * pixel_size * 0.5, 0.0)
	add_child(sprite)
	var tween := create_tween()
	tween.tween_property(sprite, "position:y", sprite.position.y + LOOT_FLOAT_RISE, LOOT_FLOAT_SECONDS)
	tween.tween_callback(sprite.queue_free)

@rpc("authority", "reliable")
func _client_draft_failed(reason: String) -> void:
	if _draft_status != null:
		_draft_status.text = reason

@rpc("authority", "unreliable")
func _client_update_capture(cp_data: Array, res_data: Dictionary):
	for d in cp_data:
		GameState.capture_points[d["id"]] = d.get("owner_name", "")
		var pid = d.get("owner_pid", 0)
		for cp in capture_points:
			if cp.get("id") == d["id"]:
				cp["owner_pid"] = pid
				var sprite: Sprite3D = cp.get("sprite", null)
				if sprite != null:
					sprite.modulate = _capture_point_modulate(pid)
	if res_data.is_empty():
		return
	for pid_str in res_data.keys():
		GameState.resources[int(pid_str)] = res_data[pid_str]
	_update_topbar_local(_capture_points_data_for_topbar(), res_data)

func _capture_points_data_for_topbar() -> Array:
	var out: Array = []
	for cp in capture_points:
		out.append({
			"id": cp["id"],
			"type": cp.get("type", cp["id"]),
			"owner_pid": cp.get("owner_pid", 0),
		})
	return out

func _count_owned_cps_by_type(cp_data: Array, owner_pid: int) -> Dictionary:
	var counts := {"Stables": 0, "Blacksmith": 0, "Village": 0, "Archery": 0}
	for d in cp_data:
		if d.get("owner_pid", 0) != owner_pid:
			continue
		var cp_type: String = str(d.get("type", d.get("id", "")))
		if counts.has(cp_type):
			counts[cp_type] += 1
	return counts

func _update_topbar_local(cp_data: Array, res_data):
	if top_bar == null:
		return
	var my_pid = multiplayer.get_unique_id()
	var cp_counts := _count_owned_cps_by_type(cp_data, my_pid)
	var my_res: Dictionary = {}
	if res_data is Dictionary:
		var res = res_data.get(my_pid, res_data.get(str(my_pid), null))
		if res is Dictionary:
			my_res = res
	var player_name = GameState.local_player_name
	if player_name == "":
		player_name = "Unknown Player"
	var player_color = Color.WHITE
	if GameState.players.has(my_pid) and GameState.players[my_pid].has("color_index"):
		var ci = GameState.players[my_pid]["color_index"]
		if ci >= 0 and ci < GameState.PLAYER_COLORS.size():
			player_color = GameState.PLAYER_COLORS[ci]
	top_bar.update_display(
		cp_counts["Stables"],
		cp_counts["Blacksmith"],
		cp_counts["Village"],
		cp_counts["Archery"],
		my_res,
		player_name,
		player_color,
	)

@rpc("authority", "reliable")
func _client_spawn_drafted_army(army_data: Dictionary, server_tick: int = -1):
	if multiplayer.is_server():
		return
	if server_tick >= 0:
		_note_server_tick(server_tick)
	var army = _client_spawn_one_army(army_data, "")
	if army == null:
		return
	if int(army_data.get("pid", -1)) == multiplayer.get_unique_id() and _selection_bar != null:
		_selection_bar.hide_draft_panel()
	print("TEST_DRAFT_SUCCESS: Client received drafted army '%s' (soldiers=%d)" % [army.army_id, army.soldier_count()])
	_refresh_selection_bar()

@rpc("authority", "reliable")
func _client_army_routed(army_id: String):
	var army = _find_army(army_id)
	if army == null or army.fc == null:
		return
	if army in selected_armies:
		selected_armies.erase(army)
		army.deselect()
		_refresh_selection_bar()
	_sim.rout_army(army.fc)
	_sim.died_ids.clear()
	_sim.routed_armies.clear()

@rpc("authority", "reliable")
func _announce_winner(winner_name: String):
	print("TEST_GAME_OVER: Winner announced: %s" % winner_name)
	get_tree().create_timer(1.0).timeout.connect(func():
		get_tree().root.get_node("Main").load_game_over(winner_name)
	)

func get_my_armies() -> Array:
	var my_id = multiplayer.get_unique_id()
	var result := []
	for army in armies:
		if army.owner_id == my_id and not army.is_routed:
			result.append(army)
	return result


func _palisade_on_ridge() -> bool:
	return GameState.defence_system != GameState.DEFENCE_DIG

func _fence_lips(start: Vector2, end: Vector2, index: int, with_ridge: bool) -> Dictionary:
	var lips: Dictionary = _WallBuilder.section_lips(start, end, index, _palisade_section_len)
	if with_ridge:
		return lips
	var a: Vector2 = lips.a
	var b: Vector2 = lips.b
	return {
		"a": a,
		"b": b,
		"lip_a": a,
		"lip_b": b,
		"mid": (a + b) * 0.5,
		"front": lips.front,
	}

func _add_defence_controls(vbox: VBoxContainer) -> void:
	if _palisade_on_ridge():
		var wall_btn := Button.new()
		wall_btn.name = "CreateWallBtn"
		wall_btn.text = "Create wall"
		wall_btn.pressed.connect(_on_create_wall_pressed)
		vbox.add_child(wall_btn)
		return
	var dig_btn := Button.new()
	dig_btn.name = "DigBtn"
	dig_btn.text = "Dig"
	dig_btn.pressed.connect(_on_dig_pressed)
	vbox.add_child(dig_btn)
	var palisade_btn := Button.new()
	palisade_btn.name = "CreateWallBtn"
	palisade_btn.text = "Build palisade"
	palisade_btn.pressed.connect(_on_create_wall_pressed)
	vbox.add_child(palisade_btn)
	_dig_tools = VBoxContainer.new()
	_dig_tools.name = "DigTools"
	_dig_tools.visible = false
	_dig_radio_group = ButtonGroup.new()
	var raise_radio := CheckBox.new()
	raise_radio.text = "Raise ground"
	raise_radio.button_group = _dig_radio_group
	raise_radio.button_pressed = true
	raise_radio.toggled.connect(_on_dig_raise_toggled)
	_dig_tools.add_child(raise_radio)
	var lower_radio := CheckBox.new()
	lower_radio.text = "Lower ground"
	lower_radio.button_group = _dig_radio_group
	lower_radio.toggled.connect(_on_dig_lower_toggled)
	_dig_tools.add_child(lower_radio)
	_dig_start_btn = Button.new()
	_dig_start_btn.text = "Start digging"
	_dig_start_btn.disabled = true
	_dig_start_btn.pressed.connect(_on_start_digging_pressed)
	_dig_tools.add_child(_dig_start_btn)
	vbox.add_child(_dig_tools)

func _on_dig_pressed() -> void:
	_cancel_wall_place()
	_dig_placing = true
	if _dig_tools != null:
		_dig_tools.visible = true
	_refresh_dig_lines()
	_refresh_dig_status()

func _on_dig_raise_toggled(on: bool) -> void:
	if not on:
		return
	_dig_raise = true
	_refresh_dig_lines()
	_refresh_dig_status()

func _on_dig_lower_toggled(on: bool) -> void:
	if not on:
		return
	_dig_raise = false
	_refresh_dig_lines()
	_refresh_dig_status()

func _on_create_wall_pressed() -> void:
	_dig_placing = false
	_dig_have_cursor = false
	_refresh_dig_lines()
	_ensure_palisade_textures()
	_wall_placing = true
	_wall_have_start = false
	_clear_wall_preview()
	if _draft_status != null:
		var noun := "wall" if _palisade_on_ridge() else "palisade"
		_draft_status.text = "Click the start of the %s. Right-click cancels." % noun

func _cancel_wall_place() -> void:
	_wall_placing = false
	_wall_have_start = false
	_clear_wall_preview()

func _clear_wall_preview() -> void:
	if _wall_preview == null:
		return
	for child in _wall_preview.get_children():
		child.queue_free()

func _handle_wall_place_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if not mb.pressed:
			return false
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_cancel_wall_place()
			return true
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return false
		var hit := _raycast_ground_at_screen(mb.position)
		if hit == Vector3.ZERO:
			return true
		var xz := _snap_palisade_point(Vector2(hit.x, hit.z))
		if not _wall_have_start:
			_wall_have_start = true
			_wall_start = xz
			if _draft_status != null:
				var noun := "wall" if _palisade_on_ridge() else "palisade"
				_draft_status.text = "Click the end of the %s." % noun
			return true
		rpc_id(1, "request_build_wall", _wall_start.x, _wall_start.y, xz.x, xz.y, _palisade_on_ridge())
		_cancel_wall_place()
		return true
	if event is InputEventMouseMotion and _wall_have_start:
		var mm := event as InputEventMouseMotion
		var aim_hit := _raycast_ground_at_screen(mm.position)
		if aim_hit != Vector3.ZERO:
			_update_wall_preview(_snap_palisade_point(Vector2(aim_hit.x, aim_hit.z)))
		return true
	return false

func _local_stone_count() -> float:
	var pid := multiplayer.get_unique_id()
	if GameState.resources.has(pid):
		return float(GameState.resources[pid].get("stones", 0))
	return float(GameState.default_resources().get("stones", 0))

func _snap_palisade_point(point: Vector2) -> Vector2:
	var best := point
	var best_d := PALISADE_SNAP_RADIUS
	for wall in _walls:
		for sec in wall.sections:
			if not sec.alive:
				continue
			for end_point in [sec.lip_a, sec.lip_b]:
				var end: Vector2 = end_point
				var dist := point.distance_to(end)
				if dist < best_d:
					best_d = dist
					best = end
	return best

func _kept_wall_pieces(pieces: Array) -> Array:
	var kept: Array = []
	for piece in pieces:
		var start: Vector2 = piece.start
		var end: Vector2 = piece.end
		if _wall_segment_placeable(start, end):
			kept.append(piece)
	return kept

func _update_wall_preview(aim: Vector2) -> void:
	_clear_wall_preview()
	_ensure_palisade_textures()
	var planned: Dictionary = _WallBuilder.plan(_wall_start, aim, _local_stone_count(), _palisade_section_len)
	if not planned.ok:
		if _draft_status != null:
			_draft_status.text = "One stone builds one wall section."
		return
	var kept: Array = _kept_wall_pieces(planned.pieces)
	if kept.is_empty():
		if _draft_status != null:
			_draft_status.text = "Cannot build a wall there."
		return
	if _wall_preview == null:
		_wall_preview = Node3D.new()
		_wall_preview.name = "WallPreview"
		add_child(_wall_preview)
	var on_ridge := _palisade_on_ridge()
	var cost := 0.0
	for piece in kept:
		var start: Vector2 = piece.start
		var end: Vector2 = piece.end
		var lips: Dictionary = _fence_lips(start, end, 0, on_ridge)
		var along := clampf(float(piece.length) / _palisade_section_len, 0.05, 1.0)
		_wall_preview.add_child(_make_section_node(lips, 0.55, -1.0, along))
		cost += float(piece.cost)
	if _draft_status != null:
		_draft_status.text = "Sections: %d. Stones: %.1f. Click to build." % [kept.size(), _WallBuilder.snap_stones(cost)]

func _ensure_palisade_textures() -> void:
	if _palisade_front == null:
		_palisade_front = _load_image_texture(PALISADE_FRONT_PATH)
	if _palisade_back == null:
		_palisade_back = _load_image_texture(PALISADE_BACK_PATH)
	var tw := 1792.0
	var th := 524.0
	if _palisade_front != null:
		tw = float(_palisade_front.get_width())
		th = float(_palisade_front.get_height())
	_palisade_section_len = _WallBuilder.section_length(tw, th)

func _ensure_wall_root() -> Node3D:
	if _wall_root == null or not is_instance_valid(_wall_root):
		_wall_root = Node3D.new()
		_wall_root.name = "Walls"
		add_child(_wall_root)
	return _wall_root

func _make_palisade_sprite(tex: Texture2D, facing: Vector2, along_scale: float = 1.0) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	var tex_h := 1.0
	if tex != null:
		tex_h = maxf(float(tex.get_height()), 1.0)
	sprite.pixel_size = _WallBuilder.PALISADE_WORLD_HEIGHT / tex_h
	var z_axis := Vector3(facing.x, 0.0, facing.y)
	if z_axis.length_squared() < 0.0001:
		z_axis = Vector3(0, 0, 1)
	z_axis = z_axis.normalized()
	var x_axis := Vector3.UP.cross(z_axis).normalized()
	sprite.basis = Basis(x_axis, Vector3.UP, z_axis)
	sprite.position = z_axis * 0.45
	sprite.position.y = _WallBuilder.PALISADE_WORLD_HEIGHT * 0.5
	sprite.scale = Vector3(clampf(along_scale, 0.05, 1.0), 1.0, 1.0)
	return sprite

func _make_section_node(lips: Dictionary, alpha: float, crest_y: float = -1.0, along_scale: float = 1.0) -> Node3D:
	var mid: Vector2 = lips.mid
	var ground_y: float = crest_y if crest_y >= 0.0 else _terrain_grid_height_at(mid.x, mid.y)
	var node := Node3D.new()
	node.position = Vector3(mid.x, ground_y, mid.y)
	var front: Vector2 = lips.front
	if _palisade_front != null:
		var front_sprite := _make_palisade_sprite(_palisade_front, front, along_scale)
		front_sprite.name = "Front"
		front_sprite.modulate.a = alpha
		node.add_child(front_sprite)
	if _palisade_back != null:
		var back_sprite := _make_palisade_sprite(_palisade_back, -front, along_scale)
		back_sprite.name = "Back"
		back_sprite.modulate.a = alpha
		node.add_child(back_sprite)
	return node

func _wall_segment_placeable(start: Vector2, end: Vector2) -> bool:
	var length := start.distance_to(end)
	var steps := maxi(int(ceil(length / 10.0)), 1)
	for i in range(steps + 1):
		var point: Vector2 = start.lerp(end, float(i) / float(steps))
		if point.x < 0.0 or point.y < 0.0 or point.x > MapConfig.width or point.y > MapConfig.height:
			return false
		# An existing palisade blocks walking, but a new section may meet it.
		if not _terrain_walkable_at(point.x, point.y):
			return false
	return true

func _terrain_walkable_at(x: float, z: float) -> bool:
	if _walkability == null:
		return true
	var cell: Vector2i = _walkability.world_to_cell(x, z)
	return _walkability.is_terrain_walkable_cell(cell.x, cell.y)

func _wall_sample_bounds(start: Vector2, end: Vector2) -> Dictionary:
	var reach := _WallBuilder.reach()
	var min_x := minf(start.x, end.x) - reach
	var max_x := maxf(start.x, end.x) + reach
	var min_z := minf(start.y, end.y) - reach
	var max_z := maxf(start.y, end.y) + reach
	return {
		"i0": clampi(int(floor(min_x / _terrain_step)), 0, _terrain_cols - 1),
		"i1": clampi(int(ceil(max_x / _terrain_step)), 0, _terrain_cols - 1),
		"j0": clampi(int(floor(min_z / _terrain_step)), 0, _terrain_rows - 1),
		"j1": clampi(int(ceil(max_z / _terrain_step)), 0, _terrain_rows - 1),
	}

func _wall_crest_y(start: Vector2, end: Vector2) -> float:
	var bounds: Dictionary = _wall_sample_bounds(start, end)
	var highest := -1.0e9
	var found := false
	for j in range(int(bounds.j0), int(bounds.j1) + 1):
		for i in range(int(bounds.i0), int(bounds.i1) + 1):
			var point := Vector2(float(i) * _terrain_step, float(j) * _terrain_step)
			var frame: Dictionary = _WallBuilder._frame(point, start, end)
			if not frame.ok:
				continue
			if _WallBuilder.lateral_factor(float(frame.signed)) < 1.0:
				continue
			if _WallBuilder.along_factor(float(frame.along), float(frame.length)) < 1.0:
				continue
			highest = maxf(highest, _terrain_heights[j * _terrain_cols + i])
			found = true
	if not found:
		highest = _terrain_grid_height_at((start.x + end.x) * 0.5, (start.y + end.y) * 0.5)
	return highest + _WallBuilder.PEAK

func _stamp_wall_heights(start: Vector2, end: Vector2) -> float:
	var crest_y := _wall_crest_y(start, end)
	var bounds: Dictionary = _wall_sample_bounds(start, end)
	for j in range(int(bounds.j0), int(bounds.j1) + 1):
		for i in range(int(bounds.i0), int(bounds.i1) + 1):
			var idx := j * _terrain_cols + i
			var point := Vector2(float(i) * _terrain_step, float(j) * _terrain_step)
			var ground_y: float = _terrain_heights[idx]
			var delta := _WallBuilder.added_height(point, start, end, ground_y, crest_y)
			if delta <= 0.0:
				continue
			_terrain_heights[idx] = ground_y + delta
	return crest_y

func _rebuild_movement_grid() -> void:
	if _walkability == null or _terrain_heights.is_empty():
		return
	var cfg := MapConfig.get_walkability()
	_walkability.build(
		_terrain_heights,
		_terrain_cols,
		_terrain_rows,
		_terrain_step,
		_water_basins,
		cfg.max_slope_deg
	)
	_reapply_wall_blocks()
	_apply_ground_walkability_visual()

func _reapply_wall_blocks() -> void:
	if _walkability == null:
		return
	var cells: Array = []
	for wall in _walls:
		for sec in wall.sections:
			if not sec.alive:
				continue
			cells.append_array(_WallBuilder.cells_near_segment(
				sec.lip_a, sec.lip_b, _terrain_cols, _terrain_rows, _terrain_step, _WallBuilder.BLOCK_RADIUS
			))
	_walkability.apply_blocked_cells(cells)
	if _sim != null:
		_sim.refresh_walk_grid()

func _build_steep_overlay(start: Vector2, end: Vector2, crest_y: float) -> MeshInstance3D:
	var seg := end - start
	var length := seg.length()
	if length < 1.0:
		return null
	var dir := seg / length
	var front := _WallBuilder.left_normal(dir)
	var sample := 4.0
	var count := maxi(int(ceil(length / sample)), 1)
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	for s in range(count + 1):
		var along := minf(float(s) * sample, length)
		var base := start + dir * along
		var lip := base + front * _WallBuilder.FLAT_HALF
		var toe := base + front * (_WallBuilder.FLAT_HALF + _WallBuilder.STEEP_WIDTH)
		verts.append(Vector3(lip.x, crest_y + 0.2, lip.y))
		verts.append(Vector3(toe.x, _terrain_grid_height_at(toe.x, toe.y) + 0.3, toe.y))
		var u := along / 16.0
		uvs.append(Vector2(u, 0.0))
		uvs.append(Vector2(u, 1.0))
	for s in range(count):
		var i := s * 2
		indices.append(i)
		indices.append(i + 1)
		indices.append(i + 2)
		indices.append(i + 2)
		indices.append(i + 1)
		indices.append(i + 3)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var inst := MeshInstance3D.new()
	inst.name = "SteepFace"
	inst.mesh = mesh
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = WALL_STEEP_SHADER
	var steep := _load_steep_hills_texture()
	if steep != null:
		mat.set_shader_parameter("steep_tex", steep)
	_wall_steep_mats.append(mat)
	inst.material_override = mat
	_bind_fog_material()
	return inst

func _apply_built_wall(wall_id: int, owner: int, start: Vector2, end: Vector2, with_ridge: bool = true) -> void:
	_ensure_palisade_textures()
	var length := start.distance_to(end)
	var count := maxi(int(round(length / _palisade_section_len)), 1)
	var crest_y := -1.0
	if with_ridge:
		crest_y = _stamp_wall_heights(start, end)
		_refresh_terrain_heights()
		var reach := _WallBuilder.reach()
		if _chunks != null:
			_chunks.rebuild_region(
				minf(start.x, end.x) - reach, maxf(start.x, end.x) + reach,
				minf(start.y, end.y) - reach, maxf(start.y, end.y) + reach
			)
	var sections: Array = []
	for i in range(count):
		var lips: Dictionary = _fence_lips(start, end, i, with_ridge)
		sections.append({
			"index": i,
			"alive": true,
			"timer": 0.0,
			"lip_a": lips.lip_a,
			"lip_b": lips.lip_b,
			"node": null,
		})
	var wall := {
		"id": wall_id,
		"owner": owner,
		"start": start,
		"end": end,
		"sections": sections,
	}
	_walls.append(wall)
	_rebuild_movement_grid()
	var root := _ensure_wall_root()
	var anchor := Node3D.new()
	anchor.name = "Wall_%d" % wall_id
	root.add_child(anchor)
	if with_ridge:
		var steep := _build_steep_overlay(start, end, crest_y)
		if steep != null:
			anchor.add_child(steep)
	for sec in sections:
		var lips: Dictionary = _fence_lips(start, end, int(sec.index), with_ridge)
		var piece_len := minf(_palisade_section_len, length - float(sec.index) * _palisade_section_len)
		var along := clampf(piece_len / _palisade_section_len, 0.05, 1.0)
		var node := _make_section_node(lips, 1.0, crest_y if with_ridge else -1.0, along)
		node.name = "Section_%d" % int(sec.index)
		anchor.add_child(node)
		sec.node = node
	print("TEST_WALL_BUILT: id=%d owner=%d sections=%d length=%.1f" % [wall_id, owner, count, length])

func _remove_wall_section(wall_id: int, index: int) -> void:
	for wall in _walls:
		if int(wall.id) != wall_id:
			continue
		for sec in wall.sections:
			if int(sec.index) != index or not sec.alive:
				continue
			sec.alive = false
			var node: Node = sec.node
			if node != null and is_instance_valid(node):
				node.queue_free()
			sec.node = null
			_reapply_wall_blocks()
			print("TEST_WALL_SECTION_REMOVED: id=%d index=%d" % [wall_id, index])
			return

func _section_under_melee(sec: Dictionary, owner: int) -> bool:
	if _sim == null:
		return false
	var cap := _WallBuilder.MELEE_REACH_CAP
	for i in range(_sim.count):
		if not _sim.is_alive(i):
			continue
		if (_sim.flags[i] & _UnitSim.F_RANGED) != 0:
			continue
		if int(_sim.owner_pid[i]) == owner:
			continue
		var reach := minf(float(_sim.attack_range[i]), cap)
		var pos := Vector2(_sim.pos_x[i], _sim.pos_z[i])
		if _WallBuilder.distance_to_segment(pos, sec.lip_a, sec.lip_b) <= reach:
			return true
	return false

func _advance_wall_sections(delta: float) -> void:
	if _sim == null or _walls.is_empty():
		return
	var dt := minf(maxf(delta, 0.0), 0.1)
	var broken: Array = []
	for wall in _walls:
		var owner := int(wall.owner)
		for sec in wall.sections:
			if not sec.alive:
				continue
			if _section_under_melee(sec, owner):
				sec.timer = float(sec.timer) + dt
			if float(sec.timer) + 0.001 >= _WallBuilder.BREAK_SECONDS:
				broken.append([int(wall.id), int(sec.index)])
	for pair in broken:
		_remove_wall_section(int(pair[0]), int(pair[1]))
		if _multiplayer_active():
			rpc("_client_remove_wall_section", int(pair[0]), int(pair[1]))

@rpc("any_peer", "reliable")
func request_build_wall(x1: float, z1: float, x2: float, z2: float, with_ridge: bool = true) -> void:
	if not multiplayer.is_server() or game_over:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if sender not in GameState.players:
		return
	_ensure_palisade_textures()
	if not GameState.resources.has(sender):
		GameState.resources[sender] = GameState.default_resources()
	var stones := float(GameState.resources[sender].get("stones", 0))
	var planned: Dictionary = _WallBuilder.plan(Vector2(x1, z1), Vector2(x2, z2), stones, _palisade_section_len)
	if not planned.ok:
		rpc_id(sender, "_client_wall_failed", "One stone builds one wall section.")
		return
	var kept: Array = _kept_wall_pieces(planned.pieces)
	if kept.is_empty():
		rpc_id(sender, "_client_wall_failed", "Cannot build a wall there.")
		return
	var cost := 0.0
	for piece in kept:
		cost += float(piece.cost)
	cost = _WallBuilder.snap_stones(cost)
	var left := _WallBuilder.snap_stones(stones - cost)
	GameState.resources[sender]["stones"] = left
	_sync_capture_state()
	# The lobby choice decides the ridge. A client cannot raise ground in the dig system.
	with_ridge = GameState.defence_system != GameState.DEFENCE_DIG
	print("TEST_WALL_PAID: pid=%d stones=%.1f sections=%d" % [sender, left, kept.size()])
	for piece in kept:
		var start: Vector2 = piece.start
		var end: Vector2 = piece.end
		_next_wall_id += 1
		_apply_built_wall(_next_wall_id, sender, start, end, with_ridge)
		rpc("_client_add_wall", _next_wall_id, sender, start.x, start.y, end.x, end.y, with_ridge)

@rpc("authority", "reliable")
func _client_add_wall(wall_id: int, owner: int, x1: float, z1: float, x2: float, z2: float, with_ridge: bool = true) -> void:
	if multiplayer.is_server():
		return
	_apply_built_wall(wall_id, owner, Vector2(x1, z1), Vector2(x2, z2), with_ridge)

@rpc("authority", "reliable")
func _client_remove_wall_section(wall_id: int, index: int) -> void:
	if multiplayer.is_server():
		return
	_remove_wall_section(wall_id, index)

@rpc("authority", "reliable")
func _client_wall_failed(reason: String) -> void:
	if _draft_status != null:
		_draft_status.text = reason

func _handle_dig_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return false
		if not mb.pressed:
			return true
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_dig_undo_point()
			return true
		var hit := _raycast_ground_at_screen(mb.position)
		if hit == Vector3.ZERO:
			return true
		_dig_add_point(Vector2(hit.x, hit.z))
		return true
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var aim := _raycast_ground_at_screen(mm.position)
		if aim != Vector3.ZERO:
			_dig_cursor = Vector2(aim.x, aim.z)
			_dig_have_cursor = true
			_refresh_dig_lines()
		return true
	return false

func _dig_add_point(point: Vector2) -> void:
	if _dig_raise:
		if _raise_closed:
			return
		if _raise_pts.size() >= 3 and point.distance_to(_raise_pts[0]) <= DIG_CLOSE_RADIUS:
			_raise_closed = true
		else:
			_raise_pts.append(point)
	else:
		if _lower_closed:
			return
		if _lower_pts.size() >= 3 and point.distance_to(_lower_pts[0]) <= DIG_CLOSE_RADIUS:
			_lower_closed = true
		else:
			_lower_pts.append(point)
	_refresh_dig_lines()
	_refresh_dig_status()

func _dig_undo_point() -> void:
	if _dig_raise:
		if _raise_closed:
			_raise_closed = false
		elif _raise_pts.size() > 0:
			_raise_pts.resize(_raise_pts.size() - 1)
	else:
		if _lower_closed:
			_lower_closed = false
		elif _lower_pts.size() > 0:
			_lower_pts.resize(_lower_pts.size() - 1)
	_refresh_dig_lines()
	_refresh_dig_status()

func _refresh_dig_status() -> void:
	var both := _raise_closed and _lower_closed and _raise_pts.size() >= 3 and _lower_pts.size() >= 3
	var solved := {"ok": false, "reason": "The pit is too small."}
	if both and _terrain_cols >= 2 and _terrain_rows >= 2:
		solved = _DigBuilder.solve(_raise_pts, _lower_pts, _terrain_cols, _terrain_rows, _terrain_step)
	if _dig_start_btn != null:
		_dig_start_btn.disabled = not bool(solved.get("ok", false))
	if _draft_status == null or _wall_placing:
		return
	if both and not bool(solved.get("ok", false)):
		_draft_status.text = "The pit is too small."
		return
	if both:
		_draft_status.text = "Start digging."
		return
	if not _dig_placing:
		return
	var closed := _raise_closed if _dig_raise else _lower_closed
	if closed:
		_draft_status.text = "Shape closed. Right-click reopens it."
	else:
		_draft_status.text = "Click to add a point. Click the first point to close. Right-click removes the last point."

func _on_start_digging_pressed() -> void:
	if _terrain_cols < 2 or _terrain_rows < 2:
		return
	var solved: Dictionary = _DigBuilder.solve(_raise_pts, _lower_pts, _terrain_cols, _terrain_rows, _terrain_step)
	if not bool(solved.get("ok", false)):
		if _dig_start_btn != null:
			_dig_start_btn.disabled = true
		if _draft_status != null:
			_draft_status.text = "The pit is too small."
		return
	rpc_id(1, "request_dig", _pack_poly(_raise_pts), _pack_poly(_lower_pts))

func _pack_poly(pts: PackedVector2Array) -> PackedFloat32Array:
	var flat := PackedFloat32Array()
	flat.resize(pts.size() * 2)
	for i in range(pts.size()):
		flat[i * 2] = pts[i].x
		flat[i * 2 + 1] = pts[i].y
	return flat

func _unpack_poly(flat: PackedFloat32Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := int(flat.size() / 2)
	pts.resize(n)
	for i in range(n):
		pts[i] = Vector2(flat[i * 2], flat[i * 2 + 1])
	return pts

func _ensure_dig_lines() -> void:
	if _dig_raise_lines != null and is_instance_valid(_dig_raise_lines):
		return
	_dig_raise_lines = _make_dig_line_node("DigRaise", Color.WHITE)
	_dig_lower_lines = _make_dig_line_node("DigLower", Color.BLACK)

func _make_dig_line_node(node_name: String, color: Color) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.name = node_name
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst

func _refresh_dig_lines() -> void:
	if _raise_pts.is_empty() and _lower_pts.is_empty() and _dig_raise_lines == null:
		return
	_ensure_dig_lines()
	_set_dig_line_mesh(_dig_raise_lines, _raise_pts, _raise_closed, _dig_placing and _dig_raise and not _raise_closed)
	_set_dig_line_mesh(_dig_lower_lines, _lower_pts, _lower_closed, _dig_placing and not _dig_raise and not _lower_closed)

func _set_dig_line_mesh(inst: MeshInstance3D, pts: PackedVector2Array, closed: bool, rubber: bool) -> void:
	if inst == null:
		return
	var count := pts.size()
	var rubber_on := rubber and not closed and count >= 1 and _dig_have_cursor
	if count < 2 and not rubber_on and not (closed and count >= 3):
		inst.mesh = null
		return
	var mesh := ImmediateMesh.new()
	mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in range(maxi(count - 1, 0)):
		mesh.surface_add_vertex(_dig_line_vertex(pts[i]))
		mesh.surface_add_vertex(_dig_line_vertex(pts[i + 1]))
	if closed and count >= 3:
		mesh.surface_add_vertex(_dig_line_vertex(pts[count - 1]))
		mesh.surface_add_vertex(_dig_line_vertex(pts[0]))
	if rubber_on:
		mesh.surface_add_vertex(_dig_line_vertex(pts[count - 1]))
		mesh.surface_add_vertex(_dig_line_vertex(_dig_cursor))
	mesh.surface_end()
	inst.mesh = mesh

func _dig_line_vertex(point: Vector2) -> Vector3:
	return Vector3(point.x, _terrain_grid_height_at(point.x, point.y) + DIG_LINE_LIFT, point.y)

func _clear_dig_shapes() -> void:
	_raise_pts = PackedVector2Array()
	_lower_pts = PackedVector2Array()
	_raise_closed = false
	_lower_closed = false
	_refresh_dig_lines()
	_refresh_dig_status()

func _dig_rebuild_bounds(raise: PackedVector2Array, lower: PackedVector2Array) -> Dictionary:
	var min_x := INF
	var max_x := -INF
	var min_z := INF
	var max_z := -INF
	for poly in [raise, lower]:
		for point in poly:
			min_x = minf(min_x, point.x)
			max_x = maxf(max_x, point.x)
			min_z = minf(min_z, point.y)
			max_z = maxf(max_z, point.y)
	var skirt := _DigBuilder.SPEARMAN_HEIGHT
	return {
		"min_x": min_x - skirt,
		"max_x": max_x + skirt,
		"min_z": min_z - skirt,
		"max_z": max_z + skirt,
	}

func _apply_dig(raise: PackedVector2Array, lower: PackedVector2Array, depth: float, owner: int) -> void:
	_DigBuilder.apply(_terrain_heights, _terrain_cols, _terrain_rows, _terrain_step, raise, lower, depth)
	_refresh_terrain_heights()
	var bounds: Dictionary = _dig_rebuild_bounds(raise, lower)
	if _chunks != null:
		_chunks.rebuild_region(bounds.min_x, bounds.max_x, bounds.min_z, bounds.max_z)
	_rebuild_movement_grid()
	print("TEST_DIG_APPLIED: depth=%.2f raise=%d lower=%d" % [depth, raise.size(), lower.size()])
	if owner == multiplayer.get_unique_id():
		_clear_dig_shapes()

@rpc("any_peer", "reliable")
func request_dig(raise_xy: PackedFloat32Array, lower_xy: PackedFloat32Array) -> void:
	if not multiplayer.is_server() or game_over:
		return
	var sender := multiplayer.get_remote_sender_id()
	if sender == 0:
		sender = 1
	if sender not in GameState.players:
		return
	if GameState.defence_system != GameState.DEFENCE_DIG:
		rpc_id(sender, "_client_dig_failed", "Digging is not in use.")
		return
	var raise := _unpack_poly(raise_xy)
	var lower := _unpack_poly(lower_xy)
	var solved: Dictionary = _DigBuilder.solve(raise, lower, _terrain_cols, _terrain_rows, _terrain_step)
	if not bool(solved.get("ok", false)):
		rpc_id(sender, "_client_dig_failed", str(solved.get("reason", "The pit is too small.")))
		return
	var depth := float(solved.depth)
	_apply_dig(raise, lower, depth, sender)
	rpc("_client_apply_dig", raise_xy, lower_xy, depth, sender)

@rpc("authority", "reliable")
func _client_apply_dig(raise_xy: PackedFloat32Array, lower_xy: PackedFloat32Array, depth: float, owner: int) -> void:
	if multiplayer.is_server():
		return
	_apply_dig(_unpack_poly(raise_xy), _unpack_poly(lower_xy), depth, owner)

@rpc("authority", "reliable")
func _client_dig_failed(reason: String) -> void:
	if _draft_status != null:
		_draft_status.text = reason
	if _dig_start_btn != null:
		_dig_start_btn.disabled = true

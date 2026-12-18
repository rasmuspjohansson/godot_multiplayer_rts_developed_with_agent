extends SceneTree
## Headless checks for InfoTooltip and TopBar resource hover/click wiring:
## - Every resource key has a readable title and explanation
## - Capture point tooltips include type, owner/status, and what capturing produces
## - Unit tooltips include readable type, role, allegiance, and stats
## - Tooltip positioning clamps strictly inside the viewport at all edges/corners
## - InfoTooltip shows and hides cleanly, and TopBar exposes interactive resource items

const InfoTooltip := preload("res://InfoTooltip.gd")
const TopBarScript := preload("res://TopBar.gd")
const UnitSim := preload("res://sim/UnitSim.gd")

var _fail := 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail += 1
		print("TEST_INFO_TOOLTIPS_FAIL: %s" % msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	_test_resource_formatting()
	_test_capture_point_formatting()
	_test_unit_formatting()
	_test_viewport_clamping()
	_test_scene_nodes()
	if _fail == 0:
		print("TEST_INFO_TOOLTIPS_OK")
		quit(0)
	else:
		print("TEST_INFO_TOOLTIPS_FAILED: %d failures" % _fail)
		quit(1)

func _test_resource_formatting() -> void:
	for key in GameState.RESOURCE_KEYS:
		var info := InfoTooltip.format_resource_info(key, 12.5 if key == "stones" else 15)
		_check(not str(info.get("title", "")).is_empty(), "resource title empty for %s" % key)
		_check(not str(info.get("body", "")).is_empty(), "resource body empty for %s" % key)
		if key == "stones":
			_check(str(info["title"]).find("12.5") >= 0, "stones amount formatted: %s" % info["title"])
		else:
			_check(str(info["title"]).find("15") >= 0, "%s amount formatted: %s" % [key, info["title"]])

func _test_capture_point_formatting() -> void:
	for cp_type in ["Stables", "Blacksmith", "Village", "Archery"]:
		var neutral := InfoTooltip.format_capture_point_info(cp_type, "", false, true)
		_check(str(neutral["body"]).find("Neutral") >= 0, "%s neutral status" % cp_type)
		_check(str(neutral["body"]).find("Produces") >= 0, "%s production description" % cp_type)
		var yours := InfoTooltip.format_capture_point_info(cp_type, "Alice", true, false)
		_check(str(yours["body"]).find("Alice (Yours)") >= 0, "%s local owner" % cp_type)
		var enemy := InfoTooltip.format_capture_point_info(cp_type, "Bob", false, false)
		_check(str(enemy["body"]).find("Bob (Enemy)") >= 0, "%s enemy owner" % cp_type)

func _test_unit_formatting() -> void:
	var archer := InfoTooltip.format_unit_info(
		UnitSim.unit_type_name(UnitSim.UnitType.HORSE_ARCHER),
		120.0, 120.0, 12.0, 4.0, 120.0, 45.0,
		true, true, "Alice", true, false, 10, "Defensive"
	)
	_check(archer["title"] == "Horse Archer", "readable horse archer name: %s" % archer["title"])
	_check(str(archer["body"]).find("Alice (Yours)") >= 0, "unit local owner")
	_check(str(archer["body"]).find("HP: 120/120") >= 0, "unit HP stat")
	_check(str(archer["body"]).find("Army: 10 alive (Defensive)") >= 0, "unit army summary")

	var dragon := InfoTooltip.format_unit_info(
		UnitSim.unit_type_name(UnitSim.UnitType.DRAGON),
		800.0, 1000.0, 40.0, 15.0, 106.0, 35.0,
		false, false, "", false, true
	)
	_check(dragon["title"] == "Dragon", "readable dragon name")
	_check(str(dragon["body"]).find("Allegiance: Neutral") >= 0, "dragon neutral allegiance")
	_check(str(dragon["body"]).find("monster") >= 0, "dragon role summary")

func _test_viewport_clamping() -> void:
	var vp := Vector2(1280.0, 720.0)
	var panel := Vector2(300.0, 140.0)
	var positions := [
		Vector2(0.0, 0.0),
		Vector2(1279.0, 0.0),
		Vector2(0.0, 719.0),
		Vector2(1279.0, 719.0),
		Vector2(640.0, 360.0),
	]
	for p in positions:
		var clamped := InfoTooltip.clamp_to_viewport(p, panel, vp)
		_check(clamped.x >= InfoTooltip.VIEWPORT_MARGIN, "clamped.x >= margin for %s" % str(p))
		_check(clamped.y >= InfoTooltip.VIEWPORT_MARGIN, "clamped.y >= margin for %s" % str(p))
		_check(clamped.x + panel.x <= vp.x - InfoTooltip.VIEWPORT_MARGIN + 0.01, "clamped right edge for %s" % str(p))
		_check(clamped.y + panel.y <= vp.y - InfoTooltip.VIEWPORT_MARGIN + 0.01, "clamped bottom edge for %s" % str(p))

func _test_scene_nodes() -> void:
	var tooltip := InfoTooltip.new()
	root.add_child(tooltip)
	_check(not tooltip.is_showing(), "tooltip starts hidden")
	tooltip.show_tooltip("Horses (10)", "Mounts used to draft cavalry.", Vector2(1250.0, 700.0))
	_check(tooltip.is_showing(), "tooltip visible after show_tooltip")
	_check(tooltip.current_title() == "Horses (10)", "tooltip title set")
	_check(tooltip.current_body().find("cavalry") >= 0, "tooltip body set")
	tooltip.hide_tooltip()
	_check(not tooltip.is_showing(), "tooltip hidden after hide_tooltip")

	var tb := CanvasLayer.new()
	tb.set_script(TopBarScript)
	root.add_child(tb)
	var res_row := tb.get_node_or_null("ResourceRow")
	_check(res_row != null, "TopBar has ResourceRow")
	if res_row != null:
		for key in GameState.RESOURCE_KEYS:
			var item := res_row.get_node_or_null("Resource_" + key)
			_check(item != null, "TopBar has Resource_%s" % key)
			if item != null:
				_check(item.mouse_filter == Control.MOUSE_FILTER_STOP, "Resource_%s accepts mouse events" % key)
	tb.queue_free()
	tooltip.queue_free()

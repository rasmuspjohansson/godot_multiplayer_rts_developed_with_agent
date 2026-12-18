extends SceneTree
## Earth moved between a raised polygon and a lowered one.
## A smaller pit goes deeper than one spearman, a wide pit stays shallower,
## a pit that cannot supply the platform is refused, and the 45° samples
## are 21 high one unit outside the raise and 1 deep one unit inside the pit.

const Dig = preload("res://DigBuilder.gd")

func _init() -> void:
	call_deferred("_begin")

func _fail(msg: String) -> void:
	print("TEST_DIG_BUILDER_FAIL: %s" % msg)
	quit(1)

func _square(x: float, y: float, side: float) -> PackedVector2Array:
	return PackedVector2Array([
		Vector2(x, y),
		Vector2(x + side, y),
		Vector2(x + side, y + side),
		Vector2(x, y + side),
	])

func _begin() -> void:
	var sample := _square(0.0, 0.0, 100.0)
	var outside := Dig.raise_added(sample, Vector2(101.0, 50.0))
	if not is_equal_approx(outside, 21.0):
		_fail("one unit outside the raise should be 21 high, got %.3f" % outside)
		return
	var inside := Dig.lower_removed(sample, Vector2(1.0, 50.0), 22.0)
	if not is_equal_approx(inside, 1.0):
		_fail("one unit inside the lower edge should be 1 deep, got %.3f" % inside)
		return
	var cols := 180
	var rows := 180
	var raised := PackedFloat32Array()
	raised.resize(cols * rows)
	Dig.apply(raised, cols, rows, 1.0, sample, PackedVector2Array(), 0.0)
	if not is_equal_approx(raised[50 * cols + 101], 21.0):
		_fail("stamped cell outside the raise should be 21, got %.3f" % raised[50 * cols + 101])
		return
	var lowered := PackedFloat32Array()
	lowered.resize(cols * rows)
	Dig.apply(lowered, cols, rows, 1.0, _square(150.0, 150.0, 10.0), sample, 22.0)
	if not is_equal_approx(lowered[50 * cols + 1], -1.0):
		_fail("stamped cell inside the lower edge should be 1 deep, got %.3f" % lowered[50 * cols + 1])
		return
	# Side 100 platform against a side 130 pit: full spearman depth is short, the pit can still fill it.
	var deep := Dig.solve(_square(40.0, 40.0, 100.0), _square(40.0, 220.0, 130.0), 420, 420, 1.0)
	if not deep.ok or float(deep.depth) <= 22.0:
		_fail("smaller pit should dig deeper than 22, got %s" % str(deep))
		return
	# Side 40 platform against a side 200 pit: a shallow cut is enough.
	var wide := Dig.solve(_square(40.0, 40.0, 40.0), _square(160.0, 40.0, 200.0), 420, 280, 1.0)
	if not wide.ok or float(wide.depth) >= 22.0:
		_fail("wide pit should stay shallower than 22, got %s" % str(wide))
		return
	var short := Dig.solve(_square(40.0, 40.0, 80.0), _square(200.0, 40.0, 30.0), 280, 160, 1.0)
	if short.ok:
		_fail("a pit that cannot supply the platform should be refused, got %s" % str(short))
		return
	if str(short.reason).find("too small") < 0:
		_fail("refusal should say the pit is too small, got %s" % str(short.reason))
		return
	# Single-polygon: raise-only should succeed with depth 0.
	var raise_only := Dig.solve(_square(40.0, 40.0, 60.0), PackedVector2Array(), 180, 180, 1.0)
	if not raise_only.ok or not is_equal_approx(float(raise_only.depth), 0.0) or float(raise_only.raise_volume) <= 0.0:
		_fail("raise-only polygon should succeed with depth 0, got %s" % str(raise_only))
		return
	# Single-polygon: lower-only should succeed with spearman depth (capped by pit half-width).
	var lower_only := Dig.solve(PackedVector2Array(), _square(40.0, 40.0, 80.0), 180, 180, 1.0)
	if not lower_only.ok or not is_equal_approx(float(lower_only.depth), Dig.SPEARMAN_HEIGHT) or float(lower_only.lower_volume) <= 0.0:
		_fail("lower-only polygon should succeed with spearman depth, got %s" % str(lower_only))
		return
	var lower_only_grid := PackedFloat32Array()
	lower_only_grid.resize(cols * rows)
	Dig.apply(lower_only_grid, cols, rows, 1.0, PackedVector2Array(), _square(40.0, 40.0, 80.0), float(lower_only.depth))
	if not is_equal_approx(lower_only_grid[80 * cols + 80], -Dig.SPEARMAN_HEIGHT):
		_fail("lower-only apply should lower pit center by %.1f, got %.3f" % [Dig.SPEARMAN_HEIGHT, lower_only_grid[80 * cols + 80]])
		return
	# Neither polygon defined should fail.
	var neither := Dig.solve(PackedVector2Array([Vector2(0, 0), Vector2(10, 0)]), PackedVector2Array(), 180, 180, 1.0)
	if neither.ok:
		_fail("dig with fewer than 3 points in both polygons should fail, got %s" % str(neither))
		return
	# World dig UI: single unclosed polygon with >= 3 points enables Start digging and auto-closes on click.
	var world_script = load("res://World.gd")
	var world = world_script.new()
	world._terrain_cols = 180
	world._terrain_rows = 180
	world._terrain_step = 1.0
	world._dig_start_btn = Button.new()
	world._dig_start_btn.disabled = true
	world._dig_placing = true
	world._dig_raise = true
	world._dig_add_point(Vector2(40.0, 40.0))
	world._dig_add_point(Vector2(100.0, 40.0))
	if not world._dig_start_btn.disabled:
		_fail("Start digging should stay disabled with only 2 points")
		return
	world._dig_add_point(Vector2(70.0, 100.0))
	if world._raise_closed:
		_fail("3rd point away from 1st should not close polygon yet")
		return
	if world._dig_start_btn.disabled:
		_fail("Start digging should be enabled once 3 points are placed in one polygon")
		return
	# Auto-close check: calling _on_start_digging_pressed should close the unfinished polygon.
	world._on_start_digging_pressed()
	if not world._raise_closed:
		_fail("clicking Start digging should auto-close an unfinished polygon with >= 3 points")
		return
	# Also check lower-only unclosed polygon auto-close.
	world._raise_pts = PackedVector2Array()
	world._raise_closed = false
	world._lower_pts = PackedVector2Array()
	world._lower_closed = false
	world._dig_raise = false
	world._dig_add_point(Vector2(40.0, 40.0))
	world._dig_add_point(Vector2(120.0, 40.0))
	world._dig_add_point(Vector2(80.0, 120.0))
	if world._dig_start_btn.disabled:
		_fail("Start digging should be enabled with only a lower polygon of 3 points")
		return
	world._on_start_digging_pressed()
	if not world._lower_closed:
		_fail("clicking Start digging should auto-close an unfinished lower polygon with >= 3 points")
		return
	world._dig_start_btn.free()
	world.free()
	print("TEST_DIG_BUILDER_DEPTH: deep=%.2f wide=%.2f" % [float(deep.depth), float(wide.depth)])
	print("TEST_DIG_BUILDER_OK")
	quit()

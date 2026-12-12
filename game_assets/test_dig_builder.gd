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
	print("TEST_DIG_BUILDER_DEPTH: deep=%.2f wide=%.2f" % [float(deep.depth), float(wide.depth)])
	print("TEST_DIG_BUILDER_OK")
	quit()

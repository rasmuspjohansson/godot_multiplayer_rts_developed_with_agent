extends SceneTree
## Headless stance checks. Bowshot is the unmounted bowman's attack range.
## Run: godot --headless --path . -s test_stances.gd

const UnitSim := preload("res://sim/UnitSim.gd")
const Formation := preload("res://sim/FormationController.gd")

var _fail := 0

func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fail += 1
		print("TEST_STANCES_FAIL: %s" % msg)

func _spawn_army(sim, aid: String, pid: int, x: float, z: float, n: int, t: int, dir: float):
	var fc = Formation.new()
	fc.army_id = aid
	fc.owner_pid = pid
	fc.owner_name = aid
	fc.initial_count = n
	fc.direction = dir
	fc.rows = 1
	fc.anchor = Vector2(x, z)
	var idx = sim.add_army(fc)
	var offs: PackedVector2Array = fc.slot_offsets(n)
	for k in range(n):
		var o: Vector2 = offs[k].rotated(dir)
		sim.add_unit(sim.count, x + o.x, z + o.y, pid, idx, t)
	fc.packed_count = n
	fc.anchor_speed = sim.army_min_speed(fc) * Formation.ANCHOR_SPEED_SCALE
	sim._assign_slots(fc)
	return fc

func _park(sim, fc, x: float, z: float) -> void:
	fc.anchor = Vector2(x, z)
	fc.clear_order()
	sim._assign_slots(fc)
	for id in fc.members:
		sim.pos_x[id] = sim.goal_x[id]
		sim.pos_z[id] = sim.goal_z[id]
		sim.prev_x[id] = sim.pos_x[id]
		sim.prev_z[id] = sim.pos_z[id]
		sim._cruise[id] = 0.0

func _gap(sim, a: int, b: int) -> float:
	return Vector2(sim.pos_x[a] - sim.pos_x[b], sim.pos_z[a] - sim.pos_z[b]).length()

func _init() -> void:
	var bowshot: float = float(UnitSim.stats_for_type(UnitSim.UnitType.BOWMAN).get("range", 0.0))
	_check(is_equal_approx(bowshot, 120.0), "unmounted bowman range should be 120, got %.1f" % bowshot)
	_test_aggressive_melee_closes(bowshot)
	_test_aggressive_ignores_beyond_bowshot(bowshot)
	_test_aggressive_bow_holds_and_pursues(bowshot)
	_test_move_breaks_fight(bowshot)
	_test_horse_archer_fires_while_aggressive(bowshot)
	_test_defensive_half_bowshot(bowshot)
	_test_passive_shoots_without_moving(bowshot)
	_test_attack_move_engages(bowshot)
	if _fail == 0:
		print("TEST_STANCES_OK")
		quit(0)
	else:
		print("TEST_STANCES_FAILED: %d" % _fail)
		quit(1)

func _test_aggressive_melee_closes(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 400.0 + bowshot - 20.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 400.0 + bowshot - 20.0, 300.0)
	a.set_stance(Formation.Stance.AGGRESSIVE)
	sim.speed[b.members[0]] = 0.0
	var start_x: float = sim.pos_x[a.members[0]]
	for _i in range(20 * 14):
		sim.step(UnitSim.SIM_DT)
	_check(sim.pos_x[a.members[0]] > start_x + 20.0, "aggressive clubman did not walk toward an enemy inside bowshot")
	_check(sim.hp[b.members[0]] < sim.max_hp[b.members[0]], "aggressive clubman did not attack after closing")

func _test_aggressive_ignores_beyond_bowshot(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var far := bowshot + 40.0
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 400.0 + far, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 400.0 + far, 300.0)
	a.set_stance(Formation.Stance.AGGRESSIVE)
	sim.speed[b.members[0]] = 0.0
	var start_x: float = sim.pos_x[a.members[0]]
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
	_check(absf(sim.pos_x[a.members[0]] - start_x) < 2.0, "aggressive clubman chased an enemy beyond bowshot")
	_check(sim.target[a.members[0]] < 0, "aggressive clubman targeted an enemy beyond bowshot")

func _test_aggressive_bow_holds_and_pursues(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.BOWMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 400.0 + bowshot - 15.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 400.0 + bowshot - 15.0, 300.0)
	a.set_stance(Formation.Stance.AGGRESSIVE)
	sim.speed[b.members[0]] = 0.0
	var shots := 0
	for _i in range(30):
		sim.step(UnitSim.SIM_DT)
		if sim.arrows.size() > 0:
			shots += 1
	_check(shots > 0, "aggressive bowman did not shoot an enemy inside bowshot")
	var hold_x: float = sim.pos_x[a.members[0]]
	# Enemy walks out of bowshot. The bowman should follow.
	sim.speed[b.members[0]] = 12.0
	b.issue_move(Vector2(400.0 + bowshot + 80.0, 300.0))
	for _i in range(20 * 8):
		sim.step(UnitSim.SIM_DT)
	_check(sim.pos_x[a.members[0]] > hold_x + 15.0, "aggressive bowman did not pursue when the enemy moved away (x %.1f -> %.1f)" % [hold_x, sim.pos_x[a.members[0]]])

func _test_move_breaks_fight(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 418.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 418.0, 300.0)
	a.set_stance(Formation.Stance.AGGRESSIVE)
	b.set_stance(Formation.Stance.PASSIVE)
	sim.speed[b.members[0]] = 0.0
	for _i in range(20):
		sim.step(UnitSim.SIM_DT)
	_check(sim.hp[b.members[0]] < sim.max_hp[b.members[0]], "setup fight never started")
	var hp_at_order: float = sim.hp[b.members[0]]
	a.issue_move(Vector2(250.0, 300.0))
	var start_x: float = sim.pos_x[a.members[0]]
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
	_check(sim.pos_x[a.members[0]] < start_x - 8.0, "move order did not pull the fighting clubman away")
	_check(sim.hp[b.members[0]] >= hp_at_order - 0.01, "clubman kept attacking after a move-away order")
	_check(_gap(sim, a.members[0], b.members[0]) > 24.0, "fighters stayed in contact after the move order")

func _test_horse_archer_fires_while_aggressive(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 360.0, 300.0, 1, UnitSim.UnitType.HORSE_ARCHER, 0.0)
	var b = _spawn_army(sim, "B", 2, 360.0 + bowshot - 10.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 360.0, 300.0)
	_park(sim, b, 360.0 + bowshot - 10.0, 300.0)
	a.set_stance(Formation.Stance.AGGRESSIVE)
	sim.speed[b.members[0]] = 0.0
	# Walk the horse archer while the enemy stays inside bowshot.
	a.issue_move(Vector2(400.0, 300.0), -999.0, true)
	var shots_moving := 0
	var steps := 0
	while a.moving and steps < 200:
		sim.step(UnitSim.SIM_DT)
		if sim.arrows.size() > 0 and a.moving:
			shots_moving += 1
		steps += 1
	_check(shots_moving > 0, "aggressive horse archer did not fire while moving")

func _test_defensive_half_bowshot(bowshot: float) -> void:
	var half := bowshot * 0.5
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.BOWMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 400.0 + half + 15.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 400.0 + half + 15.0, 300.0)
	a.set_stance(Formation.Stance.DEFENSIVE)
	b.set_stance(Formation.Stance.PASSIVE)
	sim.speed[b.members[0]] = 0.0
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
	_check(sim.hp[b.members[0]] >= sim.max_hp[b.members[0]] - 0.01, "defensive bowman shot an enemy outside half a bowshot")
	_park(sim, b, 400.0 + half - 8.0, 300.0)
	var shots := 0
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
		if sim.arrows.size() > 0:
			shots += 1
	_check(shots > 0, "defensive bowman did not shoot an enemy inside half a bowshot")

	var sim2 = UnitSim.new()
	sim2.setup(null, 1280.0, 720.0, true)
	var m = _spawn_army(sim2, "M", 1, 400.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var e = _spawn_army(sim2, "E", 2, 400.0 + half + 12.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim2, m, 400.0, 300.0)
	_park(sim2, e, 400.0 + half + 12.0, 300.0)
	m.set_stance(Formation.Stance.DEFENSIVE)
	sim2.speed[e.members[0]] = 0.0
	var mx: float = sim2.pos_x[m.members[0]]
	for _i in range(30):
		sim2.step(UnitSim.SIM_DT)
	_check(absf(sim2.pos_x[m.members[0]] - mx) < 2.0, "defensive clubman walked toward an enemy outside half a bowshot")

func _test_passive_shoots_without_moving(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var a = _spawn_army(sim, "A", 1, 400.0, 300.0, 1, UnitSim.UnitType.BOWMAN, 0.0)
	var b = _spawn_army(sim, "B", 2, 400.0 + bowshot - 20.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, a, 400.0, 300.0)
	_park(sim, b, 400.0 + bowshot - 20.0, 300.0)
	a.set_stance(Formation.Stance.PASSIVE)
	sim.speed[b.members[0]] = 0.0
	var ax: float = sim.pos_x[a.members[0]]
	var shots := 0
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
		if sim.arrows.size() > 0:
			shots += 1
	_check(shots > 0, "passive bowman did not shoot an enemy already in range")
	_check(absf(sim.pos_x[a.members[0]] - ax) < 2.0, "passive bowman moved to attack")

	var sim2 = UnitSim.new()
	sim2.setup(null, 1280.0, 720.0, true)
	var m = _spawn_army(sim2, "M", 1, 400.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var e = _spawn_army(sim2, "E", 2, 440.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim2, m, 400.0, 300.0)
	_park(sim2, e, 440.0, 300.0)
	m.set_stance(Formation.Stance.PASSIVE)
	sim2.speed[e.members[0]] = 0.0
	var mx: float = sim2.pos_x[m.members[0]]
	for _i in range(30):
		sim2.step(UnitSim.SIM_DT)
	_check(absf(sim2.pos_x[m.members[0]] - mx) < 2.0, "passive clubman walked into melee")
	_check(sim2.hp[e.members[0]] >= sim2.max_hp[e.members[0]] - 0.01, "passive clubman attacked from outside weapon reach")

	_park(sim2, e, 414.0, 300.0)
	for _i in range(30):
		sim2.step(UnitSim.SIM_DT)
	_check(sim2.hp[e.members[0]] < sim2.max_hp[e.members[0]], "passive clubman did not attack an enemy already in reach")

func _test_attack_move_engages(bowshot: float) -> void:
	var sim = UnitSim.new()
	sim.setup(null, 1280.0, 720.0, true)
	var bows = _spawn_army(sim, "Bows", 1, 300.0, 300.0, 1, UnitSim.UnitType.BOWMAN, 0.0)
	var foe = _spawn_army(sim, "Foe", 2, 300.0 + bowshot - 10.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim, bows, 300.0, 300.0)
	_park(sim, foe, 300.0 + bowshot - 10.0, 300.0)
	sim.speed[foe.members[0]] = 0.0
	bows.issue_move(Vector2(520.0, 300.0), -999.0, true)
	var shots := 0
	var stopped := false
	for _i in range(40):
		sim.step(UnitSim.SIM_DT)
		if sim.arrows.size() > 0:
			shots += 1
		if not bows.moving:
			stopped = true
	_check(bows.attack_move_engaged, "attack-move bowmen did not switch to aggressive inside bowshot")
	_check(stopped, "attack-move bowmen did not stop to shoot")
	_check(shots > 0, "attack-move bowmen did not shoot")

	var hold_x: float = sim.pos_x[bows.members[0]]
	sim.speed[foe.members[0]] = 12.0
	foe.issue_move(Vector2(300.0 + bowshot + 70.0, 300.0))
	for _i in range(20 * 6):
		sim.step(UnitSim.SIM_DT)
	_check(sim.pos_x[bows.members[0]] > hold_x + 10.0, "attack-move bowmen did not pursue")

	var sim2 = UnitSim.new()
	sim2.setup(null, 1280.0, 720.0, true)
	var melee = _spawn_army(sim2, "Melee", 1, 300.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, 0.0)
	var prey = _spawn_army(sim2, "Prey", 2, 300.0 + bowshot - 15.0, 300.0, 1, UnitSim.UnitType.CLUBMAN, PI)
	_park(sim2, melee, 300.0, 300.0)
	_park(sim2, prey, 300.0 + bowshot - 15.0, 300.0)
	sim2.speed[prey.members[0]] = 0.0
	melee.issue_move(Vector2(560.0, 300.0), -999.0, true)
	var mx: float = sim2.pos_x[melee.members[0]]
	for _i in range(20 * 16):
		sim2.step(UnitSim.SIM_DT)
	_check(melee.attack_move_engaged or sim2.hp[prey.members[0]] < sim2.max_hp[prey.members[0]], "attack-move clubman did not engage an enemy inside bowshot")
	_check(sim2.pos_x[melee.members[0]] > mx + 20.0, "attack-move clubman did not pursue")
	_check(sim2.hp[prey.members[0]] < sim2.max_hp[prey.members[0]], "attack-move clubman did not attack")

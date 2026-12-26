extends SceneTree

const CitySim = preload("res://game/city_sim.gd")

var checks := 0
var failures := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", msg)
		failures += 1

func step_frames(cs: CitySim, n: int, steer := 0.0, gas := false, brake := false, hb := false, nitro := false) -> void:
	for i in n:
		cs.step(1.0 / 60.0, steer, gas, brake, hb, nitro)

func _initialize() -> void:
	var cs := CitySim.new()

	# 1. City Turn: 4-way junction route, blinker + PERFECT TURN scoring
	cs.start(CitySim.M_CITY_TURN)
	cs.traffic.clear()
	cs.barricades.clear()
	check(cs.route_nodes.size() >= 4, "city turn route generated")
	var first_turn: int = int(cs.route_turns[0])
	check(first_turn == -1 or first_turn == 1, "first junction requests left or right turn")
	cs.toggle_signal(first_turn)
	check(cs.signal_dir == first_turn, "blinker matches requested turn")
	# Drive gently North toward (0,0) intersection, turn smoothly onto target avenue
	var target_dir := posmod(0 + first_turn, 4)
	var target_yaw := wrapf(float(target_dir) * PI * 0.5, -PI, PI)
	var turned := false
	for i in 480:
		var st := 0.0
		var gas := cs.speed < 10.0
		var brk := cs.speed > 13.0
		if cs.turn_in_progress:
			var err := wrapf(target_yaw - cs.yaw, -PI, PI)
			st = clampf(err * 2.4, -1.0, 1.0)
			gas = cs.speed < 7.0
			brk = cs.speed > 9.0
		cs.step(1.0 / 60.0, st, gas, brk, false, false)
		if cs.completed_turns >= 1:
			turned = true
			break
	check(turned, "player completes 90-degree junction turn")
	check(cs.perfect_turns >= 1, "blinker + controlled speed awards PERFECT TURN")
	check(cs.cur_dir == target_dir, "cardinal direction updated after turn")

	# 2. Wrong turn triggers dynamic reroute without crashing
	cs.start(CitySim.M_CITY_TURN)
	cs.traffic.clear()
	cs.barricades.clear()
	var req_t: int = int(cs.route_turns[0])
	var wrong_dir := posmod(0 - req_t, 4)
	var wrong_yaw := wrapf(float(wrong_dir) * PI * 0.5, -PI, PI)
	var rerouted := false
	for i in 540:
		var st := 0.0
		if cs.turn_in_progress:
			st = clampf(wrapf(wrong_yaw - cs.yaw, -PI, PI) * 2.4, -1.0, 1.0)
		cs.step(1.0 / 60.0, st, cs.speed < 10.0, cs.speed > 13.0, false, false)
		for ev in cs.events:
			if str(ev.get("type", "")) == "reroute":
				rerouted = true
		cs.events.clear()
		if rerouted:
			break
	check(rerouted, "wrong turn triggers dynamic reroute")
	check(cs.route_nodes.size() >= 2, "reroute produces valid new nodes")

	# 3. PRND shift safety & Parking lot bay + P lock win
	cs.start(CitySim.M_PARK, -1, 0)
	cs.traffic.clear()
	step_frames(cs, 60, 0.0, true, false)
	var hi_spd := cs.speed
	check(hi_spd > 4.6, "park car accelerates cleanly in D")
	cs.set_gear(CitySim.GEAR_P)
	check(cs.gear_mode == CitySim.GEAR_D, "cannot shift directly to P at speed")
	# Place aligned inside pull-in bay, stop, shift to P
	cs.wx = cs.park_pos.x
	cs.wz = cs.park_pos.y
	cs.yaw = cs.park_yaw
	cs.speed = 0.0
	cs.set_gear(CitySim.GEAR_P)
	check(cs.gear_mode == CitySim.GEAR_P, "shifts to P when stopped")
	step_frames(cs, 2)
	check(cs.won and cs.stars == 3, "parking bay + P lock wins with 3 stars")

	# 4. Reverse parking bay requires R gear before win
	cs.start(CitySim.M_PARK, -1, 1)
	cs.traffic.clear()
	cs.wx = cs.park_pos.x
	cs.wz = cs.park_pos.y
	cs.yaw = cs.park_yaw
	cs.speed = 0.0
	cs.set_gear(CitySim.GEAR_P)
	step_frames(cs, 5)
	check(not cs.park_aligned, "reverse bay rejects forward-only arrival")
	cs.set_gear(CitySim.GEAR_R)
	step_frames(cs, 20, 0.0, true, false)
	check(cs.park_reversed, "backing in R sets park_reversed flag")
	cs.wx = cs.park_pos.x
	cs.wz = cs.park_pos.y
	cs.yaw = cs.park_yaw
	cs.speed = 0.0
	cs.set_gear(CitySim.GEAR_P)
	step_frames(cs, 2)
	check(cs.won, "reverse bay wins after R entry and P lock")

	# 5. Broken Brake ignores foot brake, N coasts gently down
	cs.start(CitySim.M_BROKEN_BRAKE)
	cs.traffic.clear()
	cs.barricades.clear()
	step_frames(cs, 120, 0.0, true, false)
	var spd_before := cs.speed
	check(cs.brake_failed and spd_before > 12.0, "broken brake mission accelerates")
	step_frames(cs, 60, 0.0, false, true)
	check(cs.speed > spd_before * 0.72, "foot brake does not hard-stop in broken brake mode")
	var spd_coast0 := cs.speed
	cs.set_gear(CitySim.GEAR_N)
	check(cs.gear_mode == CitySim.GEAR_N, "neutral gear selectable at speed")
	step_frames(cs, 90, 0.0, false, false)
	check(cs.speed < spd_coast0 and cs.speed > 5.0, "neutral coasts gently")

	# 6. Drift King accumulates drift distance on handbrake turn in open intersection
	cs.start(CitySim.M_DRIFT)
	cs.traffic.clear()
	cs.barricades.clear()
	cs.wx = 0.0; cs.wz = 10.0; cs.yaw = 0.0; cs.speed = 16.0
	step_frames(cs, 55, 1.0, true, false, true)
	check(cs.drift_total > 10.0, "handbrake turn accumulates drift_total (%.1f m)" % cs.drift_total)

	# 7. Barricade collision registers hit
	cs.start(CitySim.M_BROKEN_BRAKE)
	cs.traffic.clear()
	check(cs.barricades.size() >= 1, "broken brake spawns barricades")
	var bar: Dictionary = cs.barricades[0]
	cs.wx = float(bar.x)
	cs.wz = float(bar.z) + 1.5
	cs.speed = 10.0
	step_frames(cs, 15, 0.0, true, false)
	check(cs.collisions >= 1, "barricade impact increments collisions")

	# 8. Hot Pursuit patrol waits while player is idle on start line (no instant bust!)
	cs.start(CitySim.M_PURSUIT)
	cs.traffic.clear()
	cs.barricades.clear()
	step_frames(cs, 180, 0.0, false, false)
	check(cs.result.is_empty() and cs.police_gap > 32.0, "pursuit patrol holds position before launch")

	print("%d city checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

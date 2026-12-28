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

	# 7. Barricade collision registers hit ONCE (cooldown!) and pushes head-on dead-center clear
	cs.start(CitySim.M_BROKEN_BRAKE)
	cs.traffic.clear()
	check(cs.barricades.size() >= 1, "broken brake spawns barricades")
	var bar: Dictionary = cs.barricades[0]
	check(Vector2(float(bar.x), float(bar.z)).distance_to(Vector2(cs.wx, cs.wz)) >= 22.0, "barricades clear of player spawn")
	cs.wx = float(bar.x)
	cs.wz = float(bar.z) + 1.1
	cs.yaw = 0.0
	cs.speed = 10.0
	step_frames(cs, 15, 0.0, true, false)
	check(cs.collisions == 1, "barricade impact uses cooldown (got %d)" % cs.collisions)
	check(Vector2(cs.wx - float(bar.x), cs.wz - float(bar.z)).length() > 1.2, "head-on barricade separates cleanly")

	# 8. Hot Pursuit patrol holds before launch and follows roads (no cutting across blocks!)
	cs.start(CitySim.M_PURSUIT)
	cs.traffic.clear()
	cs.barricades.clear()
	step_frames(cs, 180, 0.0, false, false)
	check(cs.result.is_empty() and cs.police_gap > 32.0, "pursuit patrol holds position before launch")
	cs.wx = 26.0; cs.wz = 2.0; cs.yaw = PI * 0.5; cs.speed = 10.0; cs.started = true
	cs.police_pos = Vector2(2.0, 26.0)
	var patrol_in_block := false
	for _i in 180:
		cs.step(1.0 / 60.0, 0.0, false, false, false)
		var dpx := absf(cs.police_pos.x - roundf(cs.police_pos.x / CitySim.GRID) * CitySim.GRID)
		var dpz := absf(cs.police_pos.y - roundf(cs.police_pos.y / CitySim.GRID) * CitySim.GRID)
		if dpx > CitySim.ROAD_HALF - 0.8 and dpz > CitySim.ROAD_HALF - 0.8:
			patrol_in_block = true
	check(not patrol_in_block, "pursuit patrol stays on street grid outside corner blocks")

	# 9. Traffic cars follow/stop behind a stopped car ahead without stacking
	cs.start(CitySim.M_FREE_CITY)
	cs.barricades.clear()
	cs.wx = -20.0; cs.wz = 38.0
	cs.traffic.clear()
	cs.traffic.append({"x": 2.0, "z": 30.0, "dir": 0, "lane": 2.0, "v": 0.0, "v_base": 0.0, "kind": "sedan", "wid": 1.88, "len": 4.4, "color_idx": 0, "braking": true, "passed": false})
	cs.traffic.append({"x": 2.0, "z": 46.0, "dir": 0, "lane": 2.0, "v": 10.0, "v_base": 10.0, "kind": "sedan", "wid": 1.88, "len": 4.4, "color_idx": 1, "braking": false, "passed": false})
	step_frames(cs, 180)
	var tc_gap := absf(float(cs.traffic[1].z) - float(cs.traffic[0].z))
	check(tc_gap > 5.5, "city traffic car-following prevents stacking (gap=%.2f)" % tc_gap)

	# 10. VIP & Heavy Haul fail when comfort / cargo reaches 0
	cs.start(CitySim.M_VIP)
	cs.traffic.clear(); cs.barricades.clear()
	cs.comfort = 0.0
	step_frames(cs, 2)
	check(not cs.won and cs.result == "Passenger left", "VIP fails when comfort hits 0")
	cs.start(CitySim.M_HEAVY)
	cs.traffic.clear(); cs.barricades.clear()
	cs.cargo_hp = 0.0
	step_frames(cs, 2)
	check(not cs.won and cs.result == "Cargo damaged", "Heavy Haul fails when cargo HP hits 0")

	# 11. Parking bays sit clear of crosswalk/stop bar; Stage 2 shows turn guidance; slow park < 3 stars
	cs.start(CitySim.M_PARK, -1, 0)
	check(cs.park_pos.y - 2.8 > 11.6, "park stage 0 bay clears stop bar & crosswalk")
	cs.elapsed = 45.0
	cs.wx = cs.park_pos.x; cs.wz = cs.park_pos.y; cs.yaw = cs.park_yaw; cs.speed = 0.0
	cs.set_gear(CitySim.GEAR_P)
	step_frames(cs, 2)
	check(cs.won and cs.stars < 3, "slow park does not auto-award 3 stars")
	cs.start(CitySim.M_PARK, -1, 2)
	check(cs.next_junction().has("pos") and int(cs.next_junction().turn) == 1, "park stage 2 guides right turn")

	# 12. Reversing back out of intersection cancels turn without counting completed_turns
	cs.start(CitySim.M_CITY_TURN)
	cs.traffic.clear(); cs.barricades.clear()
	cs.wx = 2.0; cs.wz = 10.5; cs.yaw = 0.0; cs.speed = 2.0
	step_frames(cs, 5, 0.0, true, false)
	check(cs.turn_in_progress, "entering junction starts turn_in_progress")
	cs.turn_entry_vec = Vector2(0, 1)
	cs.wx = 2.0; cs.wz = 14.0; cs.speed = -2.0; cs.set_gear(CitySim.GEAR_R)
	step_frames(cs, 2)
	check(not cs.turn_in_progress and cs.completed_turns == 0 and cs.missed_turns == 0, "reversing out cancels turn cleanly")

	# 13. Wrong turn does NOT increment completed_turns
	cs.start(CitySim.M_CITY_TURN)
	cs.traffic.clear(); cs.barricades.clear()
	var req_t2: int = int(cs.route_turns[0])
	var w_dir2 := posmod(0 - req_t2, 4)
	var w_yaw2 := wrapf(float(w_dir2) * PI * 0.5, -PI, PI)
	for _i in 540:
		var st2 := clampf(wrapf(w_yaw2 - cs.yaw, -PI, PI) * 2.4, -1.0, 1.0) if cs.turn_in_progress else 0.0
		cs.step(1.0 / 60.0, st2, cs.speed < 10.0, cs.speed > 13.0, false, false)
		if cs.missed_turns >= 1:
			break
	check(cs.missed_turns >= 1 and cs.completed_turns == 0, "wrong turn reroutes without awarding completed_turns")

	# 14. Lane Drive enforces right-lane compliance; Free City detects red lights; Broken Brake runaway D vs N coast
	cs.start(CitySim.M_LANE)
	cs.traffic.clear(); cs.barricades.clear()
	cs.wx = -3.0; cs.wz = 44.0; cs.yaw = 0.0; cs.speed = 8.0; cs.started = true
	step_frames(cs, 300, 0.0, true, false)
	check(not cs.won and cs.result == "Outside the lane", "city lane drive fails when staying wrong-way off-lane (res='%s' off=%.2f)" % [cs.result, cs.off_lane_timer])

	cs.start(CitySim.M_FREE_CITY)
	cs.traffic.clear(); cs.barricades.clear()
	# Elapsed=7.5 -> N-S light at (0,0) is RED (phase 7.5 >= 7.0)
	cs.elapsed = 7.5; cs.wx = 2.0; cs.wz = 9.0; cs.yaw = 0.0; cs.speed = 8.0; cs.started = true
	step_frames(cs, 2)
	check(cs.red_violations == 1, "free city detects red light violation")

	cs.start(CitySim.M_BROKEN_BRAKE)
	cs.traffic.clear(); cs.barricades.clear()
	cs.speed = 11.0; cs.started = true
	step_frames(cs, 120, 0.0, false, false)
	var spd_d := cs.speed
	cs.set_gear(CitySim.GEAR_N)
	step_frames(cs, 120, 0.0, false, false)
	check(spd_d > 12.0 and cs.speed < spd_d - 1.5, "broken brake runaway in D requires N to slow (D=%.1f N=%.1f)" % [spd_d, cs.speed])

	# 15. Fuel idle burn in D vs N, monotonic city RPM, honk event
	cs.start(CitySim.M_FUEL)
	cs.traffic.clear(); cs.barricades.clear()
	cs.started = true; cs.fuel = 1.0
	step_frames(cs, 60, 0.0, false, false)
	var fuel_after_d := cs.fuel
	cs.set_gear(CitySim.GEAR_N)
	step_frames(cs, 60, 0.0, false, false)
	check(fuel_after_d < 1.0 and absf(cs.fuel - fuel_after_d) < 0.0001, "fuel idles in D and saves in N")
	cs.speed = 10.0; cs.set_gear(CitySim.GEAR_D); cs.rpm()
	var r1 := cs.rpm()
	cs.speed = 12.0
	var r2 := cs.rpm()
	check(r2 >= r1, "city RPM rises smoothly with speed")
	cs.events.clear(); cs.honk()
	check(cs.events.size() == 1 and str(cs.events[0].type) == "horn", "city honk emits horn event")

	print("%d city checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

extends RefCounted

# Doctrate Driving v4.0 — True 2D City Grid Simulation (100% original code)
# Inspired by classic urban driving-mission mechanics:
# - 72m x 72m city block grid with real 4-way intersections & 90° left/right turns
# - Real 4-position PRND transmission (P=Park, R=Reverse, N=Neutral coast, D=Drive)
# - Turn-signal blinker validation & PERFECT TURN scoring at junctions
# - Broken Brake, Drift King, Fuel Saver, Lane Drive, Parking (w/ P lock), Heavy Haul, VIP, Pursuit, Free City
# - Dynamic Side Submissions, cross-traffic, red-light detection, construction barricades

const Drive = preload("res://game/drive.gd")

const GRID := 72.0
const ROAD_HALF := 7.0
const LANE_INNER := 2.0
const LANE_OUTER := 4.9

const GEAR_P := 0
const GEAR_R := 1
const GEAR_N := 2
const GEAR_D := 3

# City Mission IDs (mapped neatly alongside Highway/Coast modes in Drive/main.gd)
const M_CITY_TURN := 1
const M_LANE := 2
const M_PARK := 3
const M_FUEL := 4
const M_BROKEN_BRAKE := 6
const M_DRIFT := 7
const M_HEAVY := 9
const M_VIP := 10
const M_PURSUIT := 11
const M_FREE_CITY := 12

# Cardinal directions: 0=N (0,-1), 1=E (1,0), 2=S (0,1), 3=W (-1,0)
const DIRS := [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]

var mode := M_CITY_TURN
var biome := Drive.BIOME_METRO
var vehicle_id := 0
var park_stage := 0
var difficulty := 1
var weather := 0
var traffic_density := 1
var upgrade := 0
var brake_lv := 0
var grip_lv := 0
var eco_lv := 0
var body_hp := 100
var engine_hp := 100
var tire_hp := 100
var condition := 100
var owned_truck_bonus := false

# 2D Vehicle state (Godot XZ plane; yaw=0 faces -Z North, +PI/2 faces +X East)
var wx := LANE_INNER
var wz := 36.0
var yaw := 0.0
var speed := 0.0
var steering := 0.0
var gear_mode := GEAR_D
var gear := 1
var braking := false
var handbraking := false
var headlights := false
var signal_dir := 0 # -1 left, 0 off, +1 right
var drift_slip := 0.0
var drift_active := false
var drift_chain := 0.0
var drift_total := 0.0
var drift_target := 140.0
var on_curb := false
var body_roll := 0.0
var body_pitch := 0.0
var shake := 0.0
var impact := 0.0
var hitstop_req := 0.0
var prev_dir_idx := 0

# Route / Junction navigation state
var cur_cell := Vector2i(0, 0)
var cur_dir := 0 # 0=N, 1=E, 2=S, 3=W
var route_nodes: Array = [] # Array of Vector2i intersections
var route_turns: Array = [] # Array of int (-1 left, 0 straight, +1 right) at each node
var route_idx := 0
var target_turns := 4
var completed_turns := 0
var perfect_turns := 0
var missed_turns := 0
var red_violations := 0
var lane_score_dist := 0.0
var lane_target_dist := 260.0
var wrong_way := false
var last_junction_key := ""
var turn_entered_sig := 0
var turn_entered_cell := Vector2i(999, 999)
var turn_entered_ok := false
var turn_in_progress := false
var turn_start_dir := 0
var turn_cmd_dir := 0
var brake_failed := false
var brake_warn_timer := 0.0

# Parking lot bay state (in world XZ)
var park_pos := Vector2(18.0, -32.0)
var park_yaw := 0.0
var park_requires_rev := false
var park_reversed := false
var park_aligned := false
var park_hold := 0.0

# Run stats & scoring
var elapsed := 0.0
var travel_dist := 0.0
var max_speed_kmh := 0.0
var fuel := 1.0
var comfort := 100.0
var cargo_hp := 100.0
var nitro := 1.0
var nitro_active := false
var collisions := 0
var near_misses := 0
var combo := 0
var combo_timer := 0.0
var police_pos := Vector2(2.0, 62.0)
var police_yaw := 0.0
var police_gap := 26.0
var result := ""
var won := false
var stars := 0
var reward := 0
var bonus_credits := 0
var star_notes := []
var new_badges := []
var events := []
var started := false

# Side Submission mini-goal
var sub_kind := "" # "signal", "drift", "lane"
var sub_prog := 0.0
var sub_goal := 1.0
var sub_done := false

# World entities
var traffic := []     # {x, z, dir, lane, v, v_base, kind, color_idx, braking, passed}
var barricades := []  # {x, z, axis}
var rng := RandomNumberGenerator.new()

func vspec() -> Dictionary:
	return Drive.VEHICLES[clampi(vehicle_id, 0, Drive.VEHICLES.size() - 1)]

func sync_condition() -> void:
	condition = clampi(int(roundf((body_hp + engine_hp + tire_hp) / 3.0)), 0, 100)

func rpm() -> float:
	if gear_mode == GEAR_P:
		return 0.12
	var spd := absf(speed)
	if spd < 0.5:
		return 0.14
	var kmh := spd * 3.6
	var gmax := maxf(18.0, float(gear) * 32.0)
	return clampf(0.24 + (kmh - float(gear - 1) * 28.0) / gmax * 0.72, 0.22, 0.98)

func toggle_signal(dir: int) -> void:
	signal_dir = 0 if signal_dir == dir else dir
	events.append({"type": "signal", "dir": signal_dir})

func set_gear(mode_id: int) -> void:
	var m := clampi(mode_id, GEAR_P, GEAR_D)
	if m == GEAR_P and absf(speed) > 4.5:
		events.append({"type": "warn", "msg": "SLOW TO SHIFT P"})
		return
	if m == GEAR_R and speed > 3.5:
		events.append({"type": "warn", "msg": "STOP TO SHIFT R"})
		return
	if gear_mode != m:
		gear_mode = m
		events.append({"type": "shift", "gear": m})

func cycle_prnd() -> void:
	# Quick cycle for single-button or keyboard (D -> N -> R -> P -> D)
	if gear_mode == GEAR_D:
		set_gear(GEAR_N)
	elif gear_mode == GEAR_N and absf(speed) < 3.5:
		set_gear(GEAR_R)
	elif gear_mode == GEAR_R and absf(speed) < 3.5:
		set_gear(GEAR_P)
	else:
		set_gear(GEAR_D)

func light_state_for_axis(cell: Vector2i, axis_ew: bool) -> int:
	# 0=GREEN, 1=AMBER, 2=RED (14s cycle per intersection, offset by cell parity!)
	var phase := fmod(elapsed + float(absi(cell.x * 5 + cell.y * 7) % 14), 14.0)
	var active_ew := phase >= 7.0
	var local := fmod(phase, 7.0)
	var is_green := (axis_ew == active_ew)
	if is_green:
		return 0 if local < 5.0 else 1
	return 2

func start(new_mode: int, biome_override := -1, new_park_stage := 0) -> void:
	mode = new_mode
	park_stage = clampi(new_park_stage, 0, 2)
	rng.randomize()
	if biome_override >= 0:
		biome = clampi(biome_override, 0, Drive.BIOMES.size() - 1)
	elif mode == M_PURSUIT:
		biome = Drive.BIOME_NIGHT
	elif mode == M_HEAVY or mode == M_FUEL:
		biome = Drive.BIOME_CANYON
	elif mode == M_DRIFT:
		biome = Drive.BIOME_NIGHT
	else:
		biome = Drive.BIOME_METRO

	# Start in center of south arm heading North (0) toward intersection (0, 0)
	wx = LANE_INNER
	wz = 44.0
	yaw = 0.0
	speed = 0.0
	steering = 0.0
	gear_mode = GEAR_D
	gear = 1
	braking = false
	handbraking = false
	headlights = (biome == Drive.BIOME_NIGHT or weather == 1)
	signal_dir = 0
	drift_slip = 0.0
	drift_active = false
	drift_chain = 0.0
	drift_total = 0.0
	on_curb = false
	body_roll = 0.0
	body_pitch = 0.0
	shake = 0.0
	impact = 0.0
	hitstop_req = 0.0
	wrong_way = false
	cur_cell = Vector2i(0, 0)
	cur_dir = 0
	prev_dir_idx = 0
	turn_in_progress = false
	turn_entered_sig = 0
	turn_entered_ok = false
	last_junction_key = ""

	elapsed = 0.0
	travel_dist = 0.0
	max_speed_kmh = 0.0
	fuel = 1.0
	comfort = 100.0
	cargo_hp = 100.0
	nitro = 1.0
	nitro_active = false
	collisions = 0
	near_misses = 0
	combo = 0
	combo_timer = 0.0
	completed_turns = 0
	perfect_turns = 0
	missed_turns = 0
	red_violations = 0
	lane_score_dist = 0.0
	result = ""
	won = false
	stars = 0
	reward = 0
	bonus_credits = 0
	star_notes.clear()
	new_badges.clear()
	events.clear()
	started = false

	brake_failed = (mode == M_BROKEN_BRAKE)
	brake_warn_timer = 0.0
	police_pos = Vector2(LANE_INNER, wz + 38.0)
	police_yaw = 0.0
	police_gap = 38.0

	match mode:
		M_CITY_TURN: target_turns = 4
		M_BROKEN_BRAKE: target_turns = 3
		M_LANE: target_turns = 3
		M_FUEL: target_turns = 4
		M_HEAVY: target_turns = 3
		M_VIP: target_turns = 4
		M_PURSUIT: target_turns = 4
		M_DRIFT: target_turns = 5; drift_target = 120.0
		_: target_turns = 0

	_build_route()
	_setup_parking_bay()
	_spawn_city_traffic()
	_spawn_barricades()
	_pick_submission()

func _build_route() -> void:
	route_nodes.clear()
	route_turns.clear()
	route_idx = 0
	if mode == M_PARK or mode == M_FREE_CITY:
		return
	var cell := Vector2i(0, 0)
	var d := 0 # North
	for i in maxi(target_turns, 4) + 2:
		var turn := 0
		if i == 0:
			turn = [-1, 1][rng.randi() % 2]
		elif mode == M_DRIFT:
			turn = [-1, 1][rng.randi() % 2]
		else:
			var roll := rng.randi() % 5
			turn = -1 if roll <= 1 else (1 if roll <= 3 else 0)
		route_nodes.append(cell)
		route_turns.append(turn)
		d = posmod(d + turn, 4)
		var dv: Vector2 = DIRS[d]
		cell += Vector2i(int(dv.x), int(dv.y))

func _setup_parking_bay() -> void:
	park_reversed = false
	park_aligned = false
	park_hold = 0.0
	if mode != M_PARK:
		return
	# Crisp off-lane curb/lot bays right near intersection (0, 0) -> reachable in seconds!
	match park_stage:
		0: # Pull-In Bay ahead on the right shoulder before junction
			park_pos = Vector2(5.1, 12.0)
			park_yaw = 0.0
			park_requires_rev = false
		1: # Reverse Bay — drive past, shift R, back straight into bay!
			park_pos = Vector2(5.1, 14.0)
			park_yaw = 0.0
			park_requires_rev = true
		2: # Parallel Curb Bay on the east arm (turn right at first junction!)
			park_pos = Vector2(24.0, 5.1)
			park_yaw = PI * 0.5
			park_requires_rev = false

func _spawn_city_traffic() -> void:
	traffic.clear()
	var count: int = [9, 14, 18][clampi(traffic_density, 0, 2)]
	var kinds := ["sedan", "coupe", "suv", "hatch", "taxi", "van"]
	for i in count:
		var gx := rng.randi_range(-2, 2)
		var gz := rng.randi_range(-2, 1)
		var d := rng.randi() % 4
		var t_pos := _road_pos_for(gx, gz, d, rng.randf_range(16.0, 56.0), LANE_INNER if (i % 2 == 0) else LANE_OUTER)
		if t_pos.distance_to(Vector2(wx, wz)) < 22.0:
			t_pos.y -= 30.0
		var v_b := rng.randf_range(8.0, 14.0)
		traffic.append({
			"x": t_pos.x, "z": t_pos.y, "dir": d, "lane": LANE_INNER if (i % 2 == 0) else LANE_OUTER,
			"v": v_b, "v_base": v_b, "kind": kinds[i % kinds.size()],
			"color_idx": i, "braking": false, "passed": false,
		})

func _spawn_barricades() -> void:
	barricades.clear()
	if mode == M_PARK:
		return
	for i in route_nodes.size():
		if i % 2 == 1 or mode == M_BROKEN_BRAKE:
			var n: Vector2i = route_nodes[i]
			var bx := float(n.x) * GRID + (LANE_OUTER if (i % 2 == 0) else -LANE_OUTER)
			var bz := float(n.y) * GRID + 24.0
			barricades.append({"x": bx, "z": bz, "axis": 0})

func _pick_submission() -> void:
	sub_done = false
	sub_prog = 0.0
	if mode == M_DRIFT:
		sub_kind = "drift"; sub_goal = 30.0
	elif mode == M_LANE:
		sub_kind = "lane"; sub_goal = 100.0
	elif mode != M_PARK:
		sub_kind = "signal"; sub_goal = 1.0
	else:
		sub_kind = ""

func _road_pos_for(gx: int, gz: int, d: int, along: float, lane_off: float) -> Vector2:
	var base := Vector2(float(gx) * GRID, float(gz) * GRID)
	var fwd: Vector2 = DIRS[d]
	var right := Vector2(-fwd.y, fwd.x)
	return base + fwd * along + right * lane_off

func next_junction() -> Dictionary:
	if mode == M_PARK:
		var dist_p := Vector2(wx, wz).distance_to(park_pos)
		return {"cell": Vector2i(0, 0), "dist": dist_p, "turn": 0, "state": 0, "label": "PARK BAY"}
	if route_nodes.is_empty() or route_idx >= route_nodes.size():
		var cx := int(roundf(wx / GRID))
		var cz := int(roundf(wz / GRID))
		return {"cell": Vector2i(cx, cz), "dist": Vector2(wx, wz).distance_to(Vector2(cx * GRID, cz * GRID)), "turn": 0, "state": 0, "label": "FREE"}
	var cell: Vector2i = route_nodes[route_idx]
	var cpos := Vector2(float(cell.x) * GRID, float(cell.y) * GRID)
	var fwd := Vector2(sin(yaw), -cos(yaw))
	var d_vec := cpos - Vector2(wx, wz)
	var dist_ahead := d_vec.dot(fwd)
	if dist_ahead < -16.0:
		dist_ahead = d_vec.length()
	var turn: int = int(route_turns[route_idx])
	var axis_ew := (cur_dir == 1 or cur_dir == 3)
	var st := light_state_for_axis(cell, axis_ew)
	return {
		"cell": cell,
		"pos": cpos,
		"dist": maxf(0.0, dist_ahead),
		"turn": turn,
		"state": st,
		"label": ["↰ LEFT", "↑ STRAIGHT", "↱ RIGHT"][turn + 1],
	}

func step(dt: float, steer_in: float, gas_in: bool, brake_in: bool, hbrake_in: bool, nitro_in := false) -> void:
	if not result.is_empty():
		return
	var spec := vspec()
	var cond_spd := 1.0 - (1.0 - float(engine_hp) * 0.01) * 0.14
	var cond_grp := 1.0 - (1.0 - float(tire_hp) * 0.01) * 0.16
	var vmax := float(spec.vmax) * (0.72 if mode != M_FREE_CITY else 0.85) * cond_spd + float(upgrade) * 2.4
	var accel := float(spec.accel) * (1.0 + float(upgrade) * 0.08)
	var brake_pwr := float(spec.brake) * (1.0 + float(brake_lv) * 0.12)
	var grip := float(spec.grip) * (1.0 + float(grip_lv) * 0.08) * cond_grp * (0.74 if weather == 1 else 1.0)
	var eco_mult := float(spec.eco) * (1.0 + float(eco_lv) * 0.10)

	if gas_in or brake_in or absf(steer_in) > 0.1:
		started = true
	if started:
		elapsed += dt
	combo_timer = maxf(0.0, combo_timer - dt)
	if combo_timer <= 0.0:
		combo = 0
	impact = maxf(0.0, impact - dt * 2.2)
	shake = maxf(0.0, shake - dt * 3.8)
	brake_warn_timer = maxf(0.0, brake_warn_timer - dt)

	# Smooth steering wheel angle with generous low-speed lock for effortless 90° turns!
	var steer_target := clampf(steer_in, -1.0, 1.0)
	steering = lerpf(steering, steer_target, 1.0 - exp(-dt * 11.0))

	# Nitro boost
	nitro_active = nitro_in and nitro > 0.04 and gear_mode == GEAR_D and speed > 4.0 and mode != M_FUEL
	if nitro_active:
		nitro = maxf(0.0, nitro - dt * 0.34)
		vmax += 11.0
		accel *= 1.48
	else:
		nitro = minf(1.0, nitro + dt * 0.08)

	# Broken Brake mission: foot brake does NOT stop the car (use Neutral coasting + steering!)
	var eff_brake := brake_in
	if brake_failed and brake_in:
		eff_brake = false
		if brake_warn_timer <= 0.0:
			brake_warn_timer = 1.6
			events.append({"type": "warn", "msg": "BRAKES FAILED! SHIFT N & STEER"})
	braking = eff_brake or hbrake_in
	handbraking = hbrake_in

	# Longitudinal force by PRND gear mode
	match gear_mode:
		GEAR_P:
			speed = move_toward(speed, 0.0, 22.0 * dt)
		GEAR_N:
			# Pure free-wheeling coasting (subtle rolling drag only!)
			var drag := (0.65 + 0.015 * speed * speed) * dt
			speed = move_toward(speed, 0.0, drag)
			if eff_brake:
				speed = move_toward(speed, 0.0, brake_pwr * dt)
		GEAR_R:
			if gas_in:
				speed = move_toward(speed, -8.5, accel * 0.65 * dt)
				if mode == M_PARK and park_requires_rev:
					park_reversed = true
			elif eff_brake:
				speed = move_toward(speed, 0.0, brake_pwr * dt)
			else:
				speed = move_toward(speed, 0.0, 3.6 * dt)
		GEAR_D:
			if gas_in and (mode != M_FUEL or fuel > 0.001):
				var target_v := vmax * (0.85 if mode == M_HEAVY else 1.0)
				speed = move_toward(speed, target_v, accel * dt)
				if mode == M_FUEL:
					fuel = maxf(0.0, fuel - (0.018 + absf(speed) * 0.00055) / eco_mult * dt)
			elif eff_brake:
				speed = move_toward(speed, 0.0, brake_pwr * dt)
			elif hbrake_in:
				speed = move_toward(speed, 0.0, brake_pwr * 0.52 * dt)
			else:
				var coast_drag := (0.65 + 0.004 * speed * speed) if brake_failed else (2.6 + 0.012 * speed * speed)
				speed = move_toward(speed, 0.0, coast_drag * dt)

	gear = clampi(int(absf(speed) / 6.2) + 1, 1, 6)

	# True 2D bicycle turning radius (~4.8m tight city turns, stable at high speed!)
	var spd_abs := absf(speed)
	var max_steer_rad := lerpf(0.56, 0.24, clampf(spd_abs / 30.0, 0.0, 1.0))
	if bool(spec.truck):
		max_steer_rad *= 0.86
	var wb := 2.65 if not bool(spec.truck) else 3.85
	var turn_rate := 0.0
	if spd_abs > 0.15:
		turn_rate = (speed / wb) * tan(steering * max_steer_rad)
		if hbrake_in and spd_abs > 5.0:
			turn_rate *= 1.48
	yaw = wrapf(yaw + turn_rate * dt, -PI, PI)

	# Smooth arcade drift slip angle
	var target_slip := 0.0
	if spd_abs > 6.5 and (hbrake_in or absf(steering) > 0.72):
		target_slip = clampf(steering * (0.48 if hbrake_in else 0.24) * (spd_abs / 18.0), -0.58, 0.58)
	drift_slip = lerpf(drift_slip, target_slip, 1.0 - exp(-dt * (5.5 if hbrake_in else 7.0)))
	drift_active = absf(drift_slip) > 0.20 and spd_abs > 7.5
	if drift_active:
		var dd := spd_abs * dt
		drift_chain += dd
		drift_total += dd
		if sub_kind == "drift" and not sub_done:
			sub_prog += dd
			if sub_prog >= sub_goal:
				sub_done = true
				bonus_credits += 40
				events.append({"type": "submission", "msg": "SUBMISSION: DRIFT +40 CR!"})
	elif drift_chain > 12.0:
		bonus_credits += int(drift_chain * 0.6)
		events.append({"type": "drift_bank", "meters": roundi(drift_chain)})
		drift_chain = 0.0
	else:
		drift_chain = 0.0

	# Move in 2D XZ world
	var move_yaw := yaw - drift_slip * 0.35
	var mv := Vector2(sin(move_yaw), -cos(move_yaw)) * speed * dt
	wx += mv.x
	wz += mv.y
	travel_dist += mv.length()
	max_speed_kmh = maxf(max_speed_kmh, spd_abs * 3.6)

	# Body roll & pitch feel
	body_roll = lerpf(body_roll, clampf(-turn_rate * spd_abs * 0.0085, -0.095, 0.095), 1.0 - exp(-dt * 12.0))
	var accel_feel := 0.035 if (gas_in and gear_mode == GEAR_D) else (-0.048 if braking else 0.0)
	body_pitch = lerpf(body_pitch, accel_feel, 1.0 - exp(-dt * 9.0))

	# VIP comfort & Cargo stability
	if mode == M_VIP:
		comfort = clampf(comfort - maxf(0.0, absf(turn_rate) - 0.85) * 9.0 * dt - (8.0 * dt if braking and spd_abs > 8.0 else 0.0), 0.0, 100.0)
	if mode == M_HEAVY:
		cargo_hp = clampf(cargo_hp - maxf(0.0, absf(turn_rate) - 0.72) * 11.0 * dt, 0.0, 100.0)

	# Road curb containment (smoothly keeps player inside road corridors & intersections!)
	_resolve_curbs(dt, spec)
	# Update heading quadrant & junction turn tracking
	_update_junctions(dt)
	# Update city traffic & barricades
	_update_traffic(dt)
	_update_barricades()
	# Pursuit AI (waits until player starts driving; fair thrilling chase across junctions!)
	if mode == M_PURSUIT and started:
		var p_dist := Vector2(wx, wz).distance_to(police_pos)
		var p_spd := clampf(11.0 + float(difficulty) * 2.2 + (p_dist - 22.0) * 0.22, 10.5, 22.5)
		var to_p := Vector2(wx, wz) - police_pos
		if to_p.length() > 0.5:
			var tgt_yaw := atan2(to_p.x, -to_p.y)
			police_yaw = lerp_angle(police_yaw, tgt_yaw, 1.0 - exp(-dt * 4.5))
			police_pos += to_p.normalized() * p_spd * dt
		police_gap = Vector2(wx, wz).distance_to(police_pos)
		if police_gap < 3.6 and elapsed > 3.5:
			_finish(false, "Caught by patrol")

	# Parking bay detection (shift to P or hold cleanly inside for 1.0s!)
	if mode == M_PARK:
		var dp := Vector2(wx, wz).distance_to(park_pos)
		var d_ang := absf(wrapf(yaw - park_yaw, -PI, PI))
		var rev_ok := (not park_requires_rev) or park_reversed
		park_aligned = dp < 1.95 and d_ang < 0.34 and rev_ok
		if park_aligned and spd_abs < 0.9:
			park_hold += dt
			if gear_mode == GEAR_P or park_hold >= 1.1:
				_finish(true, "Perfect park")
		else:
			park_hold = 0.0

	# Fuel-empty loss
	if mode == M_FUEL and fuel <= 0.001 and spd_abs < 0.3:
		_finish(false, "Out of fuel")
	# Drift mission win
	if mode == M_DRIFT and drift_total >= drift_target:
		_finish(true, "Drift master!")
	# Route complete win
	if mode != M_PARK and mode != M_FREE_CITY and mode != M_DRIFT and completed_turns >= target_turns:
		_finish(true, "Route complete")

func _resolve_curbs(dt: float, spec: Dictionary) -> void:
	# Find distance to nearest horizontal (Z = k*GRID) and vertical (X = k*GRID) road centerline
	var near_gx := roundf(wx / GRID) * GRID
	var near_gz := roundf(wz / GRID) * GRID
	var dx := wx - near_gx
	var dz := wz - near_gz
	var half_car := float(spec.width) * 0.44
	var limit := ROAD_HALF - half_car
	on_curb = false
	if absf(dx) > limit and absf(dz) > limit:
		# Inside a corner building block! Gently clamp back to the closer road edge
		on_curb = true
		if absf(dx) < absf(dz):
			wx = near_gx + signf(dx) * limit
			if absf(speed) > 4.0:
				speed *= 0.88
		else:
			wz = near_gz + signf(dz) * limit
			if absf(speed) > 4.0:
				speed *= 0.88
		shake = maxf(shake, 0.25)
		if mode == M_VIP:
			comfort = maxf(0.0, comfort - 12.0 * dt)
		if mode == M_HEAVY:
			cargo_hp = maxf(0.0, cargo_hp - 14.0 * dt)

func _cardinal_dir() -> int:
	# 0=N (-Z), 1=E (+X), 2=S (+Z), 3=W (-X)
	var a := wrapf(yaw, -PI, PI)
	if a > -PI * 0.25 and a <= PI * 0.25:
		return 0
	elif a > PI * 0.25 and a <= PI * 0.75:
		return 1
	elif a <= -PI * 0.25 and a > -PI * 0.75:
		return 3
	return 2

func _update_junctions(dt: float) -> void:
	var near_cx := int(roundf(wx / GRID))
	var near_cz := int(roundf(wz / GRID))
	var cell := Vector2i(near_cx, near_cz)
	var d_center := Vector2(wx - float(near_cx) * GRID, wz - float(near_cz) * GRID).length()
	var card := _cardinal_dir()

	# Center-lane tracking in Lane Drive & Signal submission
	if d_center > 12.0:
		var is_ew := (card == 1 or card == 3)
		var off := (wz - float(near_cz) * GRID) if is_ew else (wx - float(near_cx) * GRID)
		var in_lane := absf(absf(off) - LANE_INNER) < 1.25 or absf(absf(off) - LANE_OUTER) < 1.25
		if in_lane and absf(speed) > 3.0:
			lane_score_dist += absf(speed) * dt
			if sub_kind == "lane" and not sub_done:
				sub_prog += absf(speed) * dt
				if sub_prog >= sub_goal:
					sub_done = true
					bonus_credits += 40
					events.append({"type": "submission", "msg": "SUBMISSION: CLEAN LANE +40 CR!"})

	if sub_kind == "signal" and not sub_done and signal_dir != 0 and route_idx < route_nodes.size():
		var nj := next_junction()
		if int(nj.turn) == signal_dir and float(nj.dist) < 42.0:
			sub_done = true
			bonus_credits += 35
			events.append({"type": "submission", "msg": "SUBMISSION: BLINKER +35 CR!"})

	if mode == M_PARK or route_nodes.is_empty() or route_idx >= route_nodes.size():
		cur_dir = card
		return

	var target_cell: Vector2i = route_nodes[route_idx]
	var target_turn: int = int(route_turns[route_idx])
	if cell == target_cell and d_center < 11.5:
		if not turn_in_progress:
			turn_in_progress = true
			turn_start_dir = cur_dir
			turn_cmd_dir = posmod(cur_dir + target_turn, 4)
			turn_entered_sig = signal_dir
			turn_entered_cell = cell
			# Check red light at entry!
			var key := "%d_%d_%d" % [cell.x, cell.y, route_idx]
			if key != last_junction_key and absf(speed) > 4.2:
				var axis_ew := (cur_dir == 1 or cur_dir == 3)
				var lst := light_state_for_axis(cell, axis_ew)
				if lst == 2:
					red_violations += 1
					last_junction_key = key
					events.append({"type": "red_light"})
					if mode == M_VIP:
						comfort = maxf(0.0, comfort - 15.0)
	elif turn_in_progress and d_center > 12.5:
		turn_in_progress = false
		cur_dir = card
		completed_turns += 1
		if card == turn_cmd_dir:
			var sig_ok := (target_turn == 0) or (turn_entered_sig == target_turn)
			var spd_ok := absf(speed) * 3.6 < 66.0
			if sig_ok and spd_ok:
				perfect_turns += 1
				combo += 1
				combo_timer = 8.0
				var gain := 45 + combo * 15
				bonus_credits += gain
				events.append({"type": "perfect_turn", "gain": gain, "combo": combo})
			else:
				events.append({"type": "good_turn", "need_sig": not sig_ok})
		else:
			missed_turns += 1
			events.append({"type": "reroute"})
			# Dynamically rebuild next route segments from player's ACTUAL cell & direction!
			_rebuild_from(cell, card)
			return
		route_idx += 1
		signal_dir = 0
		if route_idx >= route_nodes.size() and completed_turns < target_turns:
			_rebuild_from(cell, card)
	else:
		cur_dir = card

func _rebuild_from(cell: Vector2i, d: int) -> void:
	route_nodes.clear()
	route_turns.clear()
	route_idx = 0
	var dv0: Vector2 = DIRS[d]
	var nc := cell + Vector2i(int(dv0.x), int(dv0.y))
	var cd := d
	for i in maxi(2, target_turns - completed_turns + 1):
		var turn: int = [-1, 1][rng.randi() % 2]
		route_nodes.append(nc)
		route_turns.append(turn)
		cd = posmod(cd + turn, 4)
		var dv: Vector2 = DIRS[cd]
		nc += Vector2i(int(dv.x), int(dv.y))

func _update_traffic(dt: float) -> void:
	var ppos := Vector2(wx, wz)
	var p_fwd := Vector2(sin(yaw), -cos(yaw))
	var p_right := Vector2(cos(yaw), sin(yaw))
	for car in traffic:
		var d: int = int(car.dir)
		var fwd: Vector2 = DIRS[d]
		var cx := float(car.x)
		var cz := float(car.z)
		# Stop gently for red lights right before intersections!
		var gx := int(roundf(cx / GRID))
		var gz := int(roundf(cz / GRID))
		var inter := Vector2(float(gx) * GRID, float(gz) * GRID)
		var ahead := (inter - Vector2(cx, cz)).dot(fwd)
		var stop := false
		if ahead > 7.5 and ahead < 13.5:
			var axis_ew := (d == 1 or d == 3)
			if light_state_for_axis(Vector2i(gx, gz), axis_ew) == 2:
				stop = true
		car.braking = stop
		var tgt_v := 0.0 if stop else float(car.v_base)
		car.v = move_toward(float(car.v), tgt_v, (12.0 if stop else 4.5) * dt)
		cx += fwd.x * float(car.v) * dt
		cz += fwd.y * float(car.v) * dt
		# Wrap/recycle cars farther than 140m from player
		if Vector2(cx, cz).distance_to(ppos) > 155.0:
			var nd := rng.randi() % 4
			var nfwd: Vector2 = DIRS[nd]
			var pgx := int(roundf(wx / GRID)) + rng.randi_range(-1, 1)
			var pgz := int(roundf(wz / GRID)) + rng.randi_range(-1, 1)
			var np := _road_pos_for(pgx, pgz, nd, rng.randf_range(-52.0, 52.0), float(car.lane))
			if np.distance_to(ppos) < 35.0:
				np += nfwd * 55.0
			cx = np.x; cz = np.y; car.dir = nd
		car.x = cx; car.z = cz

		# Player-vs-traffic collision & near-miss!
		var rel := Vector2(cx, cz) - ppos
		var dist := rel.length()
		if dist < 3.05:
			var r_fwd := rel.dot(p_fwd)
			var r_lat := rel.dot(p_right)
			if absf(r_fwd) < 3.15 and absf(r_lat) < 1.80:
				_on_hit(maxf(4.0, absf(speed)), "traffic")
				wx -= p_fwd.x * 1.15
				wz -= p_fwd.y * 1.15
				car.passed = true
		elif dist < 5.0 and not bool(car.passed) and absf(speed) > 9.0:
			car.passed = true
			near_misses += 1
			combo += 1
			combo_timer = 5.0
			bonus_credits += 25
			events.append({"type": "near_miss", "combo": combo, "gain": 25})
		elif dist > 10.0:
			car.passed = false

func _update_barricades() -> void:
	for b in barricades:
		var d := Vector2(wx - float(b.x), wz - float(b.z)).length()
		if d < 2.25:
			_on_hit(maxf(5.0, absf(speed) * 0.8), "barricade")
			wx += signf(wx - float(b.x)) * 1.4

func _on_hit(spd: float, kind: String) -> void:
	var armor := float(vspec().armor)
	collisions += 1
	var dmg := clampi(int((0.28 * spd + 1.5) / armor), 1, 14)
	body_hp = maxi(0, body_hp - dmg)
	engine_hp = maxi(0, engine_hp - int(dmg * 0.4))
	tire_hp = maxi(0, tire_hp - int(dmg * 0.3))
	sync_condition()
	speed *= 0.38
	impact = 1.0
	shake = 1.0
	hitstop_req = 0.045
	if mode == M_VIP:
		comfort = maxf(0.0, comfort - 18.0)
	if mode == M_HEAVY:
		cargo_hp = maxf(0.0, cargo_hp - 20.0)
	events.append({"type": "crash", "strength": clampf(spd / 25.0, 0.4, 1.0), "kind": kind})

func _finish(ok: bool, msg: String) -> void:
	won = ok
	result = msg
	stars = 0
	star_notes.clear()
	if ok:
		stars = 1
		if collisions == 0:
			stars += 1
			star_notes.append("0 CRASHES")
		if mode == M_CITY_TURN and perfect_turns >= 2 and red_violations == 0:
			stars += 1
			star_notes.append("PERFECT TURNS")
		elif mode == M_PARK and park_hold >= 0.0 and collisions == 0:
			stars = 3
			star_notes.append("CLEAN PARK")
		elif mode == M_DRIFT and drift_total >= drift_target * 1.25:
			stars += 1
			star_notes.append("LONG DRIFTS")
		elif mode == M_VIP and comfort >= 82.0:
			stars += 1
			star_notes.append("VIP HAPPY")
		elif mode == M_HEAVY and cargo_hp >= 82.0:
			stars += 1
			star_notes.append("CARGO SAFE")
		elif red_violations == 0 and missed_turns == 0:
			stars += 1
			star_notes.append("CLEAN ROUTE")
		stars = clampi(stars, 1, 3)
		var base_pay := 125 + stars * 40
		if owned_truck_bonus and mode == M_HEAVY:
			base_pay = int(base_pay * 1.35)
		reward = base_pay + bonus_credits + (45 if weather == 1 else 0)
	else:
		reward = 25 if (elapsed >= 10.0 or travel_dist >= 200.0) else 0

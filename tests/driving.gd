extends SceneTree

const Drive = preload("res://game/drive.gd")
const DT := 1.0 / 60.0

var failures := 0
var checks := 0

func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)

func drive_smart(mode: int, assist: bool, park_stage := 0, biome := -1, weather := 0) -> Drive:
	var d := Drive.new()
	d.weather = weather
	d.start(mode, biome, park_stage)
	var target := 0.0
	for frame in 7200:
		var gas := true
		var brake := false
		var hbrake := false
		var use_nitro := false
		if assist:
			var goal := d.goal_distance()
			match mode:
				Drive.PARK:
					target = d.park_target_x() if d.s > 36.0 else 0.0
					var dist := goal - d.s
					var stop_d := d.speed * d.speed / (2.0 * 14.5)
					brake = dist <= stop_d + 0.8 or d.s > goal - 0.1
					gas = not brake and d.speed < 13.5
				Drive.ECO:
					gas = d.speed < 13.5
					target = _avoid_lane(d, target)
				Drive.LANE:
					target = 0.0
				Drive.SPEED:
					use_nitro = d.speed < 44.0
					target = _avoid_lane(d, target)
				Drive.CITY, Drive.TAXI:
					var inter := d.next_intersection_ahead()
					if not inter.is_empty() and int(inter.state) == 2 and float(inter.dist) < 28.0 and float(inter.dist) > 5.0:
						gas = false
						brake = true
					elif mode == Drive.TAXI:
						gas = d.speed < 21.0
					target = _avoid_lane(d, target)
				_:
					if mode in [Drive.CLOCK, Drive.PURSUIT]:
						use_nitro = d.nitro > 0.35
					target = _avoid_lane(d, target)
		d.step(DT, (target - d.x) * 0.9 if assist else 0.0, gas, brake, hbrake, use_nitro)
		if not d.result.is_empty():
			break
	return d

func _avoid_lane(d: Drive, current_target: float) -> float:
	var best_lane := current_target
	var best_clear := -1.0
	var lanes := [current_target, 0.0, -3.8, 3.8]
	for lx in lanes:
		var min_gap := 999.0
		for car in d.traffic:
			if absf(float(car.x) - lx) < 2.25:
				var ds := float(car.s) - d.s
				if ds > -5.5 and ds < 55.0:
					min_gap = minf(min_gap, ds if ds > 0.0 else 0.0)
		if min_gap > best_clear + 1.0:
			best_clear = min_gap
			best_lane = lx
	return best_lane

func _initialize() -> void:
	# 1. Verify all 12 modes can be completed cleanly
	for mode in Drive.MODES.size():
		var d := drive_smart(mode, true)
		print("%-12s %-18s %.2fs  stars=%d  cond=%d%%  hits=%d" % [Drive.MODES[mode][0], d.result, d.elapsed, d.stars, d.condition, d.collisions])
		if mode == Drive.FREE:
			check(d.result.is_empty() and d.s >= 0.0 and d.s < Drive.LENGTH, "free drive loops seamlessly")
		else:
			check(d.won, "win " + Drive.MODES[mode][0])
			check(d.stars >= 1, "stars >= 1 " + Drive.MODES[mode][0])
			if mode != Drive.DUEL:
				check(d.reward > 0, "reward > 0 " + Drive.MODES[mode][0])
		if mode in [Drive.CLOCK, Drive.DUEL]:
			check(d.ghost_samples.size() > 10, "ghost recorded " + Drive.MODES[mode][0])

	# 2. Verify all 3 parking stages (enforcing reverse for stage 1!) + Rain weather completion
	for st in Drive.PARK_STAGES.size():
		var dp: Drive
		if st == 1:
			# Test reverse-bay enforcement: forward stop must NOT win; reverse entry MUST win!
			var cheat := Drive.new()
			cheat.start(Drive.PARK, -1, 1)
			cheat.s = cheat.goal_distance()
			cheat.x = cheat.park_target_x()
			cheat.speed = 0.0
			cheat.started = true
			cheat.check_objective(DT, false)
			check(not cheat.won, "reverse bay rejects forward-only stop")
			dp = Drive.new()
			dp.start(Drive.PARK, -1, 1)
			dp.s = dp.goal_distance() + 2.0
			dp.x = dp.park_target_x()
			dp.speed = -2.0
			dp.started = true
			dp.step(DT, 0.0, false, true)
			dp.s = dp.goal_distance()
			dp.speed = 0.0
			dp.check_objective(DT, false)
			check(dp.park_reversed and dp.won, "reverse bay accepts reverse entry")
		else:
			dp = drive_smart(Drive.PARK, true, st)
			check(dp.won, "parking stage " + str(st))
	var drain := drive_smart(Drive.HIGHWAY, true, 0, -1, 1)
	check(drain.won, "highway completes in rain")

	# 2b. Verify cross-traffic collision (incl. stopped!) & Hot Pursuit short-fail exploit fix
	var xcol := Drive.new()
	xcol.start(Drive.CITY)
	xcol.started = true
	xcol.s = float(xcol.cross_traffic[0].s)
	xcol.x = 0.0
	xcol.speed = 15.0
	xcol.cross_traffic[0].x = 0.0
	xcol.update_cross_traffic(DT, xcol.vspec())
	check(xcol.collisions >= 1, "cross traffic collides on overlap")

	var xstop := Drive.new()
	xstop.start(Drive.CITY)
	xstop.started = true
	xstop.s = float(xstop.cross_traffic[0].s)
	xstop.x = 0.0
	xstop.speed = 0.0
	xstop.cross_traffic[0].x = 0.0
	xstop.update_cross_traffic(DT, xstop.vspec())
	check(xstop.collisions >= 1, "cross traffic collides even when player is stopped")

	# 2c. SPEED mode overrides Titan Haul so 130 km/h is achievable
	var sp_trk := Drive.new()
	sp_trk.vehicle_id = 3
	sp_trk.start(Drive.SPEED)
	check(not bool(sp_trk.vspec().truck) and float(sp_trk.vspec().vmax) * 3.6 >= 130.0, "SPEED mode substitutes reachable car for Titan Haul")

	# 2d. Traffic behind stopped player brakes instead of pushing at full cruise; wrap avoids overlap
	var rear_t := Drive.new()
	rear_t.start(Drive.HIGHWAY)
	rear_t.started = true
	rear_t.s = 50.0; rear_t.x = 0.0; rear_t.speed = 0.0
	rear_t.traffic.clear()
	rear_t.traffic.append({"x": 0.0, "target_x": 0.0, "lane": 1, "s": 40.0, "v": 16.0, "cruise": 16.0, "id": 0, "kind": "sedan", "len": 4.4, "wid": 1.88, "braking": false, "signal_dir": 0, "signal_t": 0.0, "passed": false, "color_idx": 0})
	rear_t.update_traffic(DT, rear_t.vspec())
	check(bool(rear_t.traffic[0].braking) and float(rear_t.traffic[0].v) < 16.0, "highway traffic brakes for stopped player ahead")

	var wrap_t := Drive.new()
	wrap_t.start(Drive.HIGHWAY)
	wrap_t.started = true
	wrap_t.s = 200.0
	wrap_t.traffic.clear()
	wrap_t.traffic.append({"x": -3.8, "target_x": -3.8, "lane": 0, "s": 685.0, "v": 15.0, "cruise": 15.0, "id": 0, "kind": "sedan", "len": 4.4, "wid": 1.88, "braking": false, "signal_dir": 0, "signal_t": 0.0, "passed": false, "color_idx": 0})
	wrap_t.traffic.append({"x": -3.8, "target_x": -3.8, "lane": 0, "s": 5.0, "v": 15.0, "cruise": 15.0, "id": 1, "kind": "sedan", "len": 4.4, "wid": 1.88, "braking": false, "signal_dir": 0, "signal_t": 0.0, "passed": false, "color_idx": 1})
	wrap_t.update_traffic(DT, wrap_t.vspec())
	check(Vector2(float(wrap_t.traffic[1].x), float(wrap_t.traffic[1].s)).distance_to(Vector2(float(wrap_t.traffic[0].x), float(wrap_t.traffic[0].s))) > 10.0, "wrapped traffic avoids overlapping existing car")

	var afk := Drive.new()
	afk.start(Drive.PURSUIT)
	afk.started = true
	afk.elapsed = 4.0
	afk.distance_total = 40.0
	afk.finish(false, "Caught by patrol")
	check(afk.reward == 0, "short idle fail gives 0 CR")

	# 3. Verify failure conditions
	for mode in [Drive.PARK, Drive.ECO, Drive.CLOCK, Drive.TRUCK, Drive.PURSUIT, Drive.LANE]:
		var df := drive_smart(mode, false)
		check(not df.won and not df.result.is_empty(), "fail condition " + Drive.MODES[mode][0])

	# 4. Verify all 6 vehicles
	check(Drive.VEHICLES.size() == 6, "six playable vehicles")
	for vid in Drive.VEHICLES.size():
		var dv := Drive.new()
		dv.vehicle_id = vid
		dv.start(Drive.FREE)
		for i in 120:
			dv.step(DT, 0.0, true, false)
		check(dv.speed > 5.0 and dv.gear >= 1, "vehicle accelerates: " + str(Drive.VEHICLES[vid].name))

	# 5. Moving shift interlock + reverse + manual gear paddles
	var sim := Drive.new()
	sim.start(Drive.FREE)
	for i in 80:
		sim.step(DT, 0.0, true, false)
	sim.shift()
	check(not sim.reverse, "moving shift interlock")
	for i in 100:
		sim.step(DT, 0.0, false, true)
	var stopped := sim.s
	sim.shift()
	for i in 18:
		sim.step(DT, 0.0, true, false)
	check(sim.s < stopped and sim.speed < 0.0, "backing up works")

	var mg := Drive.new()
	mg.manual_gear = true
	mg.start(Drive.FREE)
	for i in 180:
		mg.step(DT, 0.0, true, false)
	check(mg.gear == 1 and mg.speed <= 10.1, "manual gear 1 caps speed")
	mg.shift_up()
	check(mg.gear == 2, "manual shift up to gear 2")
	mg.shift_down()
	check(mg.gear == 1, "manual shift down to gear 1")

	# 6. Cross-traffic, cones, speed cameras, slipstream, horn, signals
	var city := Drive.new()
	city.start(Drive.CITY)
	check(city.cross_traffic.size() == 6, "city has cross traffic")
	var park := Drive.new()
	park.start(Drive.PARK)
	check(park.cones.size() == 4, "park has bay cones")
	var pursuit := Drive.new()
	pursuit.start(Drive.PURSUIT)
	check(pursuit.cones.size() > 8, "pursuit has roadblock cones")
	# Force cone collision
	var c0: Dictionary = pursuit.cones[0]
	pursuit.s = float(c0.s) - 1.0
	pursuit.x = float(c0.x)
	pursuit.speed = 18.0
	pursuit.started = true
	pursuit.update_cones(DT)
	check(bool(pursuit.cones[0].hit), "cone tumbles when hit")

	var sp := Drive.new()
	sp.start(Drive.SPEED)
	sp.s = float(Drive.SPEED_CAMS[0]) + 1.0
	sp.speed = 42.0
	sp.check_speed_cams()
	check(sp.traps_hit == 1, "speed camera triggers above 125 kmh")

	var draft := Drive.new()
	draft.start(Drive.HIGHWAY)
	draft.started = true
	draft.speed = 28.0
	draft.traffic.clear()
	draft.traffic.append({"x": 0.0, "target_x": 0.0, "lane": 1, "s": 12.0, "v": 27.0, "cruise": 27.0, "id": 0, "kind": "sedan", "len": 4.4, "wid": 1.88, "braking": false, "signal_dir": 0, "signal_t": 0.0, "passed": false, "color_idx": 0})
	for i in 60:
		draft.step(DT, 0.0, true, false)
	check(draft.draft_count >= 1, "slipstream triggers behind traffic")

	# 7. Horn, signals, biomes, badges uniqueness
	sim.toggle_signal(-1)
	check(sim.signal_dir == -1, "left signal on")
	sim.honk()
	check(sim.events.size() > 0, "horn emits event")
	for b in Drive.BIOMES.size():
		check(absf(Drive.bend_for(Drive.LENGTH, b) - Drive.bend_for(0.0, b)) < 0.001, "seamless biome " + str(b))
	var seen := {}
	for bd in Drive.BADGES:
		seen[str(bd.id)] = true
	check(Drive.BADGES.size() == 12 and seen.size() == 12, "12 unique badges defined")

	print("%d simulation checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

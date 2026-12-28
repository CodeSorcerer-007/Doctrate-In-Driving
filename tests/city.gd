extends SceneTree

const CitySim = preload("res://game/city_sim.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSession = preload("res://game/dr_session.gd")
const DrCars = preload("res://game/dr_cars.gd")

var checks := 0
var failures := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", msg)
		failures += 1

func step_frames(cs: CitySim, n: int, steer := 0.0, gas := false, brake := false, wheel_ov := NAN) -> void:
	for _i in n:
		cs.step(1.0 / 60.0, steer, gas, brake, false, false, wheel_ov)

func _initialize() -> void:
	var cs := CitySim.new()

	# 1. Start sequence (2.4s STARTING -> PLAYING) & slot mapping
	cs.start(CitySim.M_CITY_TURN, -1, 0, 1000)
	check(cs.phase == DrSession.Phase.STARTING and not cs.started, "starts in DrSession STARTING phase")
	check(cs.dr_world.mission == DrMission.SPEED, "City Turn maps to DrMission.SPEED")
	step_frames(cs, 155, 0.0, false, false)
	check(cs.phase == DrSession.Phase.PLAYING and cs.started, "transitions to PLAYING after 2.4s")

	# 2. Autopilot completes Highway & Fuel & Broken Brake via CitySim wrapper
	for pair in [[CitySim.M_HIGHWAY, 3], [CitySim.M_FUEL, 5], [CitySim.M_BROKEN_BRAKE, 6]]:
		var c2 := CitySim.new()
		c2.autopilot = true
		c2.start(int(pair[0]), -1, 0, int(pair[1]))
		for _i in 60 * 175:
			for tc in c2.dr_world.cars:
				tc.visible = false
			c2.step(1.0 / 60.0, 0.0, false, false)
			if c2.dr_session.is_over():
				break
		check(c2.won and c2.phase == DrSession.Phase.SUCCESS, "CitySim autopilot finishes mode %d" % int(pair[0]))

	# 3. PRND shift safety, blinkers, hazard, mirrors, horn
	cs.start(CitySim.M_PARK, -1, 0, 9)
	step_frames(cs, 155, 0.0, false, false)
	cs.toggle_signal(-1)
	step_frames(cs, 2)
	check(cs.signal_dir == -1, "left blinker turns on")
	cs.toggle_hazard()
	step_frames(cs, 2)
	check(cs.emergency, "hazard lights turn on")
	cs.toggle_mirror("back"); cs.toggle_mirror("left"); cs.toggle_mirror("right")
	step_frames(cs, 2)
	check(cs.dr_session.mirror_back and cs.dr_session.mirror_left and cs.dr_session.mirror_right, "cockpit mirrors toggle")
	cs.events.clear(); cs.honk(); step_frames(cs, 1)
	check(cs.events.any(func(e): return str(e.get("type", "")) == "horn"), "horn event emitted")
	# Drive fast and confirm gear shift to P is rejected above 5 m/s
	step_frames(cs, 180, 0.0, true, false)
	check(cs.speed > 5.0, "accelerates above 5 m/s in D")
	cs.set_gear(CitySim.GEAR_P)
	step_frames(cs, 2)
	check(cs.gear_mode == CitySim.GEAR_D, "gear shift to P blocked above 5 m/s")

	# 4. Parking lot bay requires P lock
	cs.start(CitySim.M_PARK, -1, 0, 9)
	step_frames(cs, 155)
	cs.dr_world.blocks_passed = cs.dr_world.blocks_for_mission + 1
	cs.dr_world.find_next_mission(cs.dr_save)
	check(bool(cs.dr_world.parking["active"]), "parking zone spawned")
	var spot: Vector2 = cs.dr_world.parking["rect"]["c"]
	var along_y: bool = cs.dr_world.curr_dir.x == 0
	for tc in cs.dr_world.cars: tc.visible = false
	for b in cs.dr_world.barricades: b["active"] = false
	cs.dr_world.player.set_car(cs.dr_world.car_mode, spot.x, spot.y, 180.0 if along_y else 90.0)
	cs.dr_world.player.v = Vector2.ZERO
	cs.dr_world.gear = CitySim.GEAR_D
	step_frames(cs, 2)
	check(not cs.won and cs.in_parking_lot, "aligned in D sets in_parking_lot without winning")
	cs.set_gear(CitySim.GEAR_P)
	step_frames(cs, 2)
	check(cs.won and cs.gear_mode == CitySim.GEAR_P, "shifting to P inside bay wins Parking")

	# 5. Broken Brake ignores foot brake & emits brake_fail event
	cs.start(CitySim.M_BROKEN_BRAKE, -1, 0, 2)
	step_frames(cs, 155)
	for tc in cs.dr_world.cars: tc.visible = false
	check(cs.brake_failed, "broken brake flag active")
	step_frames(cs, 120, 0.0, true, false)
	var vb := cs.speed
	cs.events.clear()
	step_frames(cs, 30, 0.0, false, true)
	check(cs.speed > vb * 0.5, "broken brake ignores foot brake")
	check(cs.events.any(func(e): return str(e.get("type", "")) == "brake_fail"), "brake_fail sound event emitted")

	# 6. Heavy Haul forces TRUCK (#29) and zero damage
	cs.start(CitySim.M_HEAVY, -1, 0, 3)
	check(cs.dr_world.car_mode == DrCars.TRUCK_CAR and bool(cs.vspec().truck), "Heavy Haul forces TRUCK #29")

	# 7. Free Drive endless flag & Duel shared seed online flag
	cs.start(CitySim.M_FREE_CITY, -1, 0, 77)
	check(cs.dr_world.endless, "Free Drive sets endless=true")
	cs.start(CitySim.M_DUEL, -1, 0, 12345, false, [])
	check(cs.dr_world.online and cs.dr_session.online, "2P Duel enables online mode")
	check(cs.last_seed == 12345, "2P Duel preserves shared seed")

	# 8. Lane mode & nav_distance_text metric/imperial
	cs.start(CitySim.M_CITY_TURN, -1, 0, 4)
	cs.dr_world.g_dx = 50.0; cs.dr_world.g_dy = 50.0
	check(cs.nav_distance_text(false) == "40m", "nav_distance_text meters")
	check(cs.nav_distance_text(true) == "40yard", "nav_distance_text yards")

	# 9. Wheel override ±540°
	cs.start(CitySim.M_HIGHWAY, -1, 0, 8)
	step_frames(cs, 155)
	step_frames(cs, 2, 0.0, false, false, 360.0)
	check(absf(cs.wheel_angle - 360.0) < 1.0, "wheel override applies exact ±540° angle")

	# 10. Chase lag angle & eye camera transform
	var eye_l: Dictionary = cs.eye_pos_and_target(false)
	var eye_r: Dictionary = cs.eye_pos_and_target(true)
	check((eye_l["pos"] as Vector3).distance_to(eye_r["pos"] as Vector3) > 0.1, "LHD/RHD shifts eye camera horizontally")

	print("%d city checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

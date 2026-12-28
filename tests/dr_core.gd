extends SceneTree

# Full port of DrDriving-PC tests/core.rs + tests/bot.rs

const DrMath = preload("res://game/dr_math.gd")
const DrRandom = preload("res://game/dr_rng.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrTraffic = preload("res://game/dr_traffic.gd")
const DrWorld = preload("res://game/dr_world.gd")
const DrSession = preload("res://game/dr_session.gd")
const DrAutopilot = preload("res://game/dr_autopilot.gd")

var checks: int = 0
var failures: int = 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", msg)
		failures += 1

func _fresh_world(m: int, seed_v: int) -> Array:
	var save := DrSave.new()
	save.right_driver = false
	var w := DrWorld.new(0, seed_v)
	w.mission = m
	w.init_map(save)
	w.prepare_race(save)
	return [w, save]

func _new_session(m: int, seed_v: int, save: DrSave) -> DrSession:
	var w := DrWorld.new(0, seed_v)
	w.mission = m
	w.init_map(save)
	w.prepare_race(save)
	return DrSession.new(w)

func _run_autopilot(m: int, seed_v: int, traffic: bool, max_secs: float) -> Array:
	var save := DrSave.new()
	var w := DrWorld.new(0, seed_v)
	w.mission = m
	w.init_map(save)
	w.prepare_race(save)
	var s := DrSession.new(w)
	var dt := 1.0 / 60.0
	var steps := int(max_secs / dt)
	for _i in steps:
		if not traffic:
			for c in s.world.cars:
				c.visible = false
		var ap: Dictionary = DrAutopilot.drive(s.world, save.right_driver)
		if s.phase == DrSession.Phase.PLAYING:
			s.wheel_angle = float(ap["wheel"])
		var inp := DrSession.make_input()
		inp["accel"] = bool(ap["accel"])
		inp["brake"] = bool(ap["brake"])
		s.frame(dt, inp, save)
		if s.is_over():
			break
	return [s.phase, s, save]

func _initialize() -> void:
	# 1. java_random_matches_jdk
	var r := DrRandom.new(42)
	check(r.next_int() == -1170105035, "JavaRandom(42) #1 == -1170105035")
	check(r.next_int() == 234785527, "JavaRandom(42) #2 == 234785527")
	var ra := DrRandom.new(7)
	var rb := DrRandom.new(7)
	for bound in [2, 3, 4, 8, 9, 40, 1000]:
		var xa: int = ra.next_int_bound(bound)
		var xb: int = rb.next_int_bound(bound)
		check(xa >= 0 and xa < bound and xa == xb, "JavaRandom bound %d deterministic" % bound)
	check(DrRandom.new(0).next_int_bound(10) == 0, "JavaRandom(0).nextInt(10) == 0")

	# 2. car_table_matches_decompiled_values
	check(DrCars.CAR_COUNT == 30, "CAR_COUNT == 30")
	var k: Dictionary = DrCars.car(0)
	check(str(k["name"]) == "KOS" and int(k["repair_cost"]) == 100 and int(k["price"]) == 0, "KOS base fields")
	check(k["ability"] == [10, 10, 10, 40, 10, 20], "KOS abilities")
	check(DrCars.price_kind(1) == "coins" and DrCars.price_amount(1) == 2000, "AYH price 2000 coins")
	check(DrCars.price_kind(7) == "gold" and DrCars.price_amount(7) == 100, "JIO price 100 gold")
	check(DrCars.price_kind(15) == "gold" and DrCars.price_amount(15) == 500, "MANE price 500 gold")
	check(str(DrCars.car(29)["name"]) == "TRUCK", "car 29 is TRUCK")
	check(absf(float(DrCars.car(22)["half_length"]) - 2.9) < 1e-5, "JANGGI half_length == 2.9")
	for i in DrCars.CAR_COUNT:
		check(int(DrCars.car(i)["no"]) == i, "car no matches index %d" % i)

	# 3. save_roundtrip_and_quirks
	var s := DrSave.zero_for_country("GB")
	check(not s.right_driver and s.show_yard, "GB save defaults to left-side + yards")
	check(not DrSave.zero_for_country("kr").right_driver, "KR save defaults to left-side")
	s.coin = 1234
	s.gold = 56
	s.has_car[3] = true
	s.upgrade[3] = [1, 2, 3, 4, 5, 10]
	s.car_rent[17] = 12345
	s.record[8] = 777
	s.achievement[5] = true
	s.rating = -250
	var json_s: String = s.to_json_string()
	var parsed_res: Dictionary = DrSave.from_json_strict(json_s)
	check(bool(parsed_res["ok"]), "strict JSON parse ok")
	var back: DrSave = parsed_res["save"]
	check(back.coin == 1234 and back.gold == 56 and back.has_car[3] and back.upgrade[3] == [1, 2, 3, 4, 5, 10] and back.car_rent[17] == 12345 and back.record[8] == 777 and back.achievement[5] and back.rating == -250, "save roundtrip exact")
	var bad_ver: String = json_s.replace("\"version\":\"1.0\"", "\"version\":\"2.0\"")
	check(not bool(DrSave.from_json_strict(bad_ver)["ok"]), "rejects version 2.0")
	var tweaked: String = json_s.replace("\"iCarRent17\":12345", "\"iCarRent17\":99999").replace("\"iRecord0\":0", "\"iRecord0\":50000")
	var t_res: DrSave = DrSave.from_json_strict(tweaked)["save"]
	check(t_res.car_rent[17] == 0 and t_res.record[0] == 10000, "clamps rent and record0 on load")
	var broken: String = json_s.replace("\"iMB\"", "\"iXX\"")
	check(not bool(DrSave.from_json_strict(broken)["ok"]), "strict rejects missing iMB")
	check(DrSave.from_json_lenient(broken).coin == 1234, "lenient keeps partial loaded fields")
	check(DrSave.from_json_lenient("   ").has_car[0] and DrSave.from_json_lenient("   ").coin == 0, "blank string yields fresh save")

	# 4. levels_and_classes
	check(DrEconomy.base_exp_for_level(0) == 0, "base_exp(0) == 0")
	check(DrEconomy.base_exp_for_level(1) == 4096, "base_exp(1) == 4096")
	check(DrEconomy.base_exp_for_level(2) == 4096 + 5120, "base_exp(2) == 9216")
	check(DrEconomy.level_for_exp(0.0) == 0 and DrEconomy.level_for_exp(4095.0) == 0, "level 0 bounds")
	check(DrEconomy.level_for_exp(4096.0) == 1 and DrEconomy.level_for_exp(9215.0) == 1, "level 1 bounds")
	check(DrEconomy.level_for_exp(9216.0) == 2 and DrEconomy.level_for_exp(1e9) == 9, "level 2 & max 9")
	check(DrEconomy.class_for_rating(-1) == 0 and DrEconomy.class_for_rating(999) == 1 and DrEconomy.class_for_rating(5999) == 5 and DrEconomy.class_for_rating(6000) == 6, "class_for_rating thresholds")

	# 5. shop_rules + rental_and_repair + shop_extras
	var sh := DrSave.new()
	sh.coin = 2500
	check(DrEconomy.buy_car(sh, 0) == "InvalidCar", "cannot buy car 0")
	check(DrEconomy.buy_car(sh, 5) == "NotEnough", "cannot afford car 5")
	check(DrEconomy.buy_car(sh, 1) == "" and sh.coin == 500 and sh.has_car[1], "buy car 1")
	check(DrEconomy.buy_car(sh, 1) == "AlreadyOwned", "cannot re-buy car 1")
	check(DrEconomy.buy_car(sh, 7) == "NotEnough", "cannot buy gold car 7 without gold")
	sh.gold = 150
	check(DrEconomy.buy_car(sh, 7) == "" and sh.gold == 50, "buy gold car 7")
	sh.coin = 100000
	sh.driver_level = 9
	sh.car_damage[0] = 5000
	check(DrEconomy.upgrade_cost(sh, 0, 3) == 350, "KOS fuel upgrade cost == 350")
	check(DrEconomy.upgrade_cost(sh, 0, 0) == 50, "KOS engine upgrade cost floor == 50")
	check(DrEconomy.upgrade_car(sh, 0, 0) == "" and sh.car_damage[0] == 0, "upgrade resets damage")
	check(DrEconomy.upgrade_cost(sh, 0, 0) == 100, "second upgrade costs 100")
	for _i in 9:
		check(DrEconomy.upgrade_car(sh, 0, 0) == "", "upgrade to +10")
	check(sh.upgrade[0][0] == 10 and DrEconomy.upgrade_car(sh, 0, 0) == "MaxUpgrade", "cap at +10")
	check(DrEconomy.upgrade_cost(sh, 20, 0) == -1, "unrented car not upgradable")
	sh.gold = 5
	check(DrEconomy.rent_car(sh, 16) == "NotEnough", "KYUBIN needs 10 gold to rent")
	sh.gold = 10
	check(DrEconomy.rent_car(sh, 16) == "" and sh.gold == 0 and sh.car_rent[16] == DrEconomy.RENT_DISTANCE, "rent KYUBIN 30km")
	check(DrEconomy.repair_cost(3, 0) == 0, "repair_cost 0 == 0")
	check(DrEconomy.repair_cost(3, 500) == int(240 * 1000 / 40000), "repair_cost clamps floor 1000")
	check(DrEconomy.repair_cost(3, 20000) == int(240 * 9000 / 40000), "repair_cost clamps ceil 9000")
	check(DrEconomy.apply_purchase(sh, "drdriving.gold600") and sh.gold == 600 and sh.bought_gold == 600, "SKU purchase")
	check(not DrEconomy.apply_purchase(sh, "nope"), "invalid SKU rejected")

	var sx := DrSave.new()
	sx.coin = 10000; sx.driver_level = 0; sx.car_damage[0] = 3000
	check(DrEconomy.upgrade_car(sx, 0, 0) == "", "lv0 upgrade allowed at driver_level 0")
	check(DrEconomy.upgrade_car(sx, 0, 0) == "LowDriverLevel", "lv1 requires driver_level >= 1")
	sx.driver_level = 1
	check(DrEconomy.upgrade_car(sx, 0, 0) == "", "lv1 allowed at driver_level 1")
	sx.car_damage[2] = 5000; sx.has_car[2] = true
	var rc_exp := DrEconomy.repair_cost(2, 5000)
	var before_c := sx.coin
	var rep_d: Dictionary = DrEconomy.repair_car(sx, 2)
	check(bool(rep_d["ok"]) and int(rep_d["cost"]) == rc_exp and sx.coin == before_c - rc_exp, "repair_car deducts exact cost")
	check(not bool(DrEconomy.repair_car(sx, 2)["ok"]) and str(DrEconomy.repair_car(sx, 2)["error"]) == "NothingToRepair", "repair_car rejects 0 damage")
	sx.gold = 5
	check(DrEconomy.buy_coin(sx, DrEconomy.EXCHANGE_RATES[1][0], DrEconomy.EXCHANGE_RATES[1][1]) == "" and sx.gold == 0, "gold to coin exchange")

	# 6. mission_results_and_damage + rating_math
	var ms := DrSave.new()
	var m_run := {"mission": DrMission.SPEED, "car": 0, "travel_distance": 1000.0, "drift_distance": 50.0, "travel_time": 60.0, "score": 80.0, "speed_max": 30.0}
	var mr: Dictionary = DrEconomy.complete_mission_success(ms, m_run)
	check(int(mr["record"]) == 8000 and bool(mr["new_record"]), "mission record == 8000")
	check(int(mr["reward_coins"]) == int(80.0 * 0.3 + 10.0 + 7.0), "reward == 41")
	check(ms.mission_clear[0] == 1 and ms.driver_exp == int(mr["reward_coins"]) * 15, "exp & clear count")
	check(ms.car_damage[0] == 100 and ms.max_speed == 30000, "damage & max_speed")
	var ms2 := DrSave.new()
	check(int(DrEconomy.complete_mission_success(ms2, {"mission": DrMission.SPEED, "score": 1.0})["reward_coins"]) == 25, "min reward 25")
	var ms3 := DrSave.new()
	DrEconomy.finish_mission(ms3, {"mission": DrMission.TRUCK, "car": 29, "travel_distance": 5000.0}, DrEconomy.Outcome.SUCCESS)
	check(ms3.car_damage[29] == 0, "truck takes zero damage")
	DrEconomy.finish_mission(ms3, {"mission": DrMission.SPEED, "car": 0, "speed": 0.0}, DrEconomy.Outcome.ACCIDENT)
	check(ms3.car_damage[0] == 321, "accident damage floor 321")
	var ms4 := DrSave.new()
	var unl := DrEconomy.finish_mission(ms4, {"mission": DrMission.SPEED, "travel_distance": 10000.0}, DrEconomy.Outcome.SUCCESS)
	check(unl.has(0) and ms4.achievement[0] and ms4.coin == 200, "10km unlocks achievement #0 (+200)")

	check(absf(DrMath.expected_score(1000.0, 1000.0) - 0.5) < 1e-5, "expected_score equal == 0.5")
	check(DrMath.expected_score(2000.0, 0.0) > 0.7, "expected_score higher > 0.7")
	var mp := DrSave.new()
	var mp_res: Dictionary = DrEconomy.finish_multiplayer(mp, {"mission": DrMission.SPEED, "travel_distance": 0.0}, DrEconomy.Outcome.SUCCESS, 0, false)
	check(bool(mp_res["won"]) and mp.rating == 130 and int(mp_res["opponent_rating"]) == -100 and mp.win == 1 and bool(mp_res["gold_bonus"]) and mp.gold == 1 and mp.coin == 205 and mp.achievement[18], "MP win Elo + first win ach")
	var mp2 := DrSave.new()
	var mp2_res: Dictionary = DrEconomy.finish_multiplayer(mp2, {"mission": DrMission.SPEED, "travel_distance": 0.0}, DrEconomy.Outcome.OPP_WIN, 0, false)
	check(not bool(mp2_res["won"]) and mp2.rating == -100 and int(mp2_res["opponent_rating"]) == 130, "MP loss Elo")
	var mp3 := DrSave.new()
	DrEconomy.finish_multiplayer(mp3, {"mission": DrMission.SPEED, "travel_distance": 0.0}, DrEconomy.Outcome.SUCCESS, 0, true)
	check(mp3.rating == 0 and mp3.win == 0, "friendly MP does not touch rating")
	check(DrEconomy.matchmaking_channel(0) == 100 and DrEconomy.matchmaking_channel(-10000) == 0, "matchmaking_channel")

	# 7. route_generation_rules
	for seed_r in 50:
		var rng_r := DrRandom.new(seed_r)
		for m_i in 9:
			var info := DrMission.MissionInfo.new(m_i)
			info.generate_directions(rng_r)
			if m_i == DrMission.HIGHWAY or m_i == DrMission.LANE:
				check(info.directions.all(func(d): return d == 0), "straight mission dirs")
			elif m_i == DrMission.PARKING:
				check(info.directions.all(func(d): return d == 1 or d == 3), "parking dirs only L/R")
			else:
				for j in 19:
					if info.directions[j] == info.directions[j + 1]:
						check(false, "repeated turn %d seed %d m %d" % [info.directions[j], seed_r, m_i])
				check(info.directions[0] != 0, "first dir never straight for m=%d seed=%d" % [m_i, seed_r])
		var gi := DrMission.MissionInfo.new(DrMission.SPEED)
		for _t in 30:
			var prev_m := gi.mission
			gi.generate(prev_m, rng_r)
			check(gi.mission != prev_m and gi.mission != DrMission.FUEL and gi.mission != DrMission.VIP, "generate skips current/Fuel/VIP")

	# 8. grid_dir_and_geometry
	for i in 4:
		var d_v := DrMath.grid_dir_from_index(i)
		check(DrMath.grid_dir_index(d_v) == i, "GridDir roundtrip %d" % i)
	check(DrMath.grid_dir_turned_index(DrMath.grid_dir_from_index(1), 1) == 2, "turn right from E -> S")
	check(DrMath.grid_dir_turned_index(DrMath.grid_dir_from_index(1), 3) == 0, "turn left from E -> N")
	check(DrMath.java_round(2.5) == 3 and DrMath.java_round(-2.5) == -2 and DrMath.java_round(-0.4) == 0, "java_round half-up")
	var r0 := DrMath.make_rect(0.0, 0.0, 1.0, 1.0)
	check(DrMath.circle_rect(DrMath.make_circle(1.5, 0.0, 1.0), r0), "circle_rect hit")
	check(not DrMath.circle_rect(DrMath.make_circle(3.0, 0.0, 1.0), r0), "circle_rect miss")
	check(DrMath.circle_rect(DrMath.make_circle(1.2, 1.2, 0.5), r0), "circle_rect corner hit")
	check(not DrMath.circle_rect(DrMath.make_circle(1.2, 1.2, 0.28), r0), "circle_rect corner miss")
	check(DrMath.rect_rect(r0, DrMath.make_rect(1.9, 0.0, 1.0, 1.0)), "rect_rect hit")
	check(not DrMath.rect_rect(r0, DrMath.make_rect(2.5, 0.0, 1.0, 1.0)), "rect_rect miss")

	# 9. world_setup_values & damage_weakens_the_car
	var pair_w: Array = _fresh_world(DrMission.SPEED, 1)
	var w0: DrWorld = pair_w[0]
	check(absf(w0.engine_power - (10.0 * 0.029 + 2.9)) < 1e-4, "engine_power KOS")
	check(absf(w0.brake_power - (10.0 * 0.08 + 7.0)) < 1e-4, "brake_power KOS")
	check(absf(w0.tire_power - (10.0 * 0.12 + 15.5)) < 1e-4, "tire_power KOS")
	check(absf(w0.fuel_consume - 1.0) < 1e-4, "fuel_consume KOS")
	check(w0.gas_left == 500.0 and w0.blocks_for_mission == 6, "gas & blocks")
	check(absf(w0.player.cx - (14.0 * 140.0 - 4.8)) < 1e-2 and absf(w0.player.cy - (20.0 * 140.0 + 30.0)) < 1e-2 and w0.player.angle == 180.0, "start spawn")
	check(w0.dst == Vector2i(14, 21), "initial dst (14,21)")
	check(_fresh_world(DrMission.FUEL, 1)[0].gas_left == 100.0, "fuel mission starts at 100")
	check(_fresh_world(DrMission.TRUCK, 1)[0].car_mode == 29, "truck forces car 29")

	var dmg_s := DrSave.new(); dmg_s.car_damage[0] = 9000
	var wd := DrWorld.new(0, 3); wd.mission = DrMission.SPEED; wd.prepare_race(dmg_s)
	check(absf(wd.engine_power - (10.0 * 0.2 * 0.029 + 2.9)) < 1e-4, "damage 9000 weakens engine_power")
	var ok_s := DrSave.new(); ok_s.car_damage[0] = 1000
	var w_ok := DrWorld.new(0, 3); w_ok.prepare_race(ok_s)
	check(absf(w_ok.engine_power - (10.0 * 0.029 + 2.9)) < 1e-4, "damage 1000 has no penalty")

	# 10. driving_straight_accelerates_and_advances_blocks
	var p_drv: Array = _fresh_world(DrMission.SPEED, 5)
	var ws: DrWorld = p_drv[0]; var sv_drv: DrSave = p_drv[1]
	var adv := false
	for _i in 60 * 12:
		ws.update(1.0 / 60.0, DrWorld.MODE_PLAYING, true, false, 0.0)
		check(not ws.check_collision(), "no off-road driving straight")
		if ws.advance_block(sv_drv):
			adv = true
			ws.find_next_mission(sv_drv)
			break
	check(ws.speed > 5.0 and ws.travel_distance > 80.0 and adv and ws.blocks_passed == 1 and ws.cur == Vector2i(14, 21) and ws.gas_left < 500.0 and ws.score < 135.0, "straight drive advances block")

	# 11. braking_stops_and_steering_off_road_crashes
	var p_brk: Array = _fresh_world(DrMission.SPEED, 5)
	var wb: DrWorld = p_brk[0]
	for _i in 120: wb.update(1.0 / 60.0, DrWorld.MODE_PLAYING, true, false, 0.0)
	var fast_v := wb.speed
	for _i in 600: wb.update(1.0 / 60.0, DrWorld.MODE_PLAYING, false, true, 0.0)
	check(fast_v > 3.0 and wb.speed < 0.5, "braking stops car")
	var wc: DrWorld = _fresh_world(DrMission.SPEED, 5)[0]
	var crashed := false
	for i in 600:
		wc.update(1.0 / 60.0, DrWorld.MODE_PLAYING, true, false, 1.0 if i > 60 else 0.0)
		if wc.check_accident():
			crashed = true
			break
	check(crashed and bool(wc.driver["active"]), "steering off-road crashes & activates driver")

	# 12. out_of_fuel & broken brake
	var wf: DrWorld = _fresh_world(DrMission.FUEL, 2)[0]
	for _i in 60 * 150:
		wf.update(1.0 / 60.0, DrWorld.MODE_PLAYING, true, false, 0.0)
		if wf.gas_left < 0.0: break
	check(wf.gas_left < 0.0, "fuel mission runs out before 180s")
	var wbb: DrWorld = _fresh_world(DrMission.BROKEN_BRAKE, 2)[0]
	for _i in 120: wbb.update(1.0 / 60.0, DrWorld.MODE_PLAYING, true, false, 0.0)
	var vb := wbb.speed
	for _i in 30: wbb.update(1.0 / 60.0, DrWorld.MODE_PLAYING, false, true, 0.0)
	check(wbb.speed > vb * 0.5, "broken brake ignores foot brake")

	# 13. traffic_spawns_and_cars_move & traffic_brakes_for_obstacles
	var ts := DrSave.new()
	var s_hw := _new_session(DrMission.HIGHWAY, 11, ts)
	var max_cars := 0
	var hold_g := DrSession.make_input(); hold_g["accel"] = true
	for _i in 60 * 20:
		s_hw.frame(1.0 / 60.0, hold_g, ts)
		var vis_n := 0
		for c in s_hw.world.cars:
			if c.visible: vis_n += 1
		max_cars = maxi(max_cars, vis_n)
		if s_hw.is_over(): break
	check(max_cars >= 6, "highway spawns >= 6 traffic cars (saw %d)" % max_cars)
	for c in s_hw.world.cars:
		if c.visible:
			check(c.kind != s_hw.world.car_mode and c.lane >= 0 and c.lane < 3 and c.angle in [0, 90, 180, 270] and c.v.length() <= c.v_max + 1e-2, "traffic invariants hold")

	var wt := DrWorld.new(0, 1); wt.init_map(DrSave.new())
	var dir_s := DrMath.grid_dir_from_index(2)
	var ta := DrTraffic.new(); ta.setup(0, 5, 14, 20, dir_s, 0.0, 0, 4, 36, 36, false)
	var tb := DrTraffic.new(); tb.setup(1, 6, 14, 20, dir_s, 6.0, 0, 4, 0, 0, false); tb.v_max = 0.0
	var y0 := float(ta.rec["c"].y)
	for _i in 120:
		ta.update(1.0 / 60.0, wt.player.circle_cur, wt.barricades, [ta, tb])
	check(float(ta.rec["c"].y) - y0 < 8.0 and ta.v.length() < 1.0, "traffic brakes behind stopped car")

	# 14. session_start_sequence_and_crash, pause_blinkers_gears_and_wheel, angle_history
	var ss := DrSave.new()
	var sess := _new_session(DrMission.SPEED, 3, ss)
	check(sess.phase == DrSession.Phase.STARTING, "starts in STARTING")
	var got_go := false
	for _i in 200:
		var evs := sess.frame(1.0 / 60.0, DrSession.make_input(), ss)
		for e in evs:
			if str(e.get("type", "")) == "go": got_go = true
		if got_go: break
	check(got_go and sess.phase == DrSession.Phase.PLAYING, "transitions to PLAYING")
	var s_cr := false
	for _i in 60 * 15:
		var ci := DrSession.make_input(); ci["accel"] = true; ci["steer"] = 1
		var evs := sess.frame(1.0 / 60.0, ci, ss)
		for e in evs:
			if str(e.get("type", "")) == "crash": s_cr = true
		if s_cr: break
	check(s_cr and sess.phase == DrSession.Phase.ENDING and ss.accident_no == 1 and ss.car_damage[0] >= 321, "session crash records stats & damage")
	check(not sess.can_continue(), "ending input delay active")
	sess.frame(2.0, DrSession.make_input(), ss)
	check(sess.can_continue(), "ending can_continue after 1.5s")

	var ps := DrSave.new(); var psess := _new_session(DrMission.SPEED, 4, ps)
	var p_in := DrSession.make_input(); p_in["pause"] = true
	psess.frame(0.016, p_in, ps)
	check(psess.phase == DrSession.Phase.PAUSED, "pause toggles PAUSED")
	var t_frz := psess.world.travel_time
	psess.frame(1.0, DrSession.make_input(), ps)
	check(psess.world.travel_time == t_frz, "paused freezes world")
	psess.frame(0.016, p_in, ps)
	check(psess.phase == DrSession.Phase.PLAYING, "unpause resumes PLAYING")
	var b_in := DrSession.make_input(); b_in["blinker_left"] = true
	psess.frame(0.016, b_in, ps)
	check(psess.world.blinker == -1, "blinker left on")
	psess.frame(0.016, b_in, ps)
	check(psess.world.blinker == 0, "blinker left off")
	var g_in := DrSession.make_input(); g_in["gear"] = DrWorld.GEAR_R
	psess.frame(0.016, g_in, ps)
	check(psess.world.gear == DrWorld.GEAR_R, "gear shift to R below 5 m/s")
	check(DrSession.steer_from_wheel(540.0, 0) > 0.99 and DrSession.steer_from_wheel(0.1, 0) == 0.0, "steer_from_wheel bounds")
	check(absf(DrSession.steer_from_wheel(-200.0, 0) + DrSession.steer_from_wheel(200.0, 0)) < 1e-5, "steer_from_wheel symmetric")
	check(DrSession.steer_from_wheel(200.0, 4) > DrSession.steer_from_wheel(200.0, 0), "steer sensitivity scales response")

	var hist := DrWorld.AngleHistory.new()
	for i in 20: hist.insert(0.016, 180.0 + float(i))
	var lagged := hist.last_angle(0.09)
	check(lagged < 199.0 and lagged > 190.0, "AngleHistory lags behind car (%.2f)" % lagged)

	# 15. parking_spot_accepts_aligned_car_in_park_only
	var pk_s := DrSave.new(); var pw := DrWorld.new(0, 9); pw.mission = DrMission.PARKING
	pw.init_map(pk_s); pw.prepare_race(pk_s)
	pw.blocks_passed = pw.blocks_for_mission + 1
	pw.find_next_mission(pk_s)
	check(bool(pw.parking["active"]), "parking zone spawns after required blocks")
	var spot: Vector2 = pw.parking["rect"]["c"]
	var along_y: bool = pw.curr_dir.x == 0
	var good_a := 180.0 if along_y else 90.0
	pw.player.cx = spot.x; pw.player.cy = spot.y; pw.player.angle = good_a; pw.gear = DrWorld.GEAR_D
	check(not pw.pass_check_point() and pw.in_parking_lot, "must be in P to finish parking")
	pw.gear = DrWorld.GEAR_P
	check(pw.pass_check_point(), "aligned & in P finishes parking")
	pw.player.angle = 90.0 if along_y else 180.0
	check(not pw.pass_check_point(), "sideways rejected")
	pw.player.angle = good_a; pw.player.cx = spot.x + 1.5
	check(not pw.pass_check_point(), "off-center rejected")

	# 16. Bot tests (autopilot completes Speed, Highway, Fuel, BrokenBrake; Drift stays closed)
	var wins := 0
	for k_i in 10:
		var seed_k := 1000 + k_i * 7919
		var res_a := _run_autopilot(DrMission.SPEED, seed_k, false, 170.0)
		if int(res_a[0]) == DrSession.Phase.SUCCESS:
			wins += 1
	check(wins >= 8, "autopilot wins >= 8/10 Speed runs (got %d/10)" % wins)
	for pair_m in [[DrMission.HIGHWAY, 3], [DrMission.FUEL, 5], [DrMission.BROKEN_BRAKE, 6]]:
		var ra_m := _run_autopilot(int(pair_m[0]), int(pair_m[1]), false, 175.0)
		check(int(ra_m[0]) == DrSession.Phase.SUCCESS, "autopilot wins %s" % DrMission.mission_name(int(pair_m[0])))
	var drift_a := _run_autopilot(DrMission.DRIFT, 4, false, 175.0)
	var dw_d: DrWorld = drift_a[1].world
	check((not bool(dw_d.checkpoint["active"])) or dw_d.drift_distance > 40.0, "drift checkpoint stays closed without drifting")

	print("%d dr_core checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

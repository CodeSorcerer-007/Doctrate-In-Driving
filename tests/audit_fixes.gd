extends SceneTree

const CitySim = preload("res://game/city_sim.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrWorld = preload("res://game/dr_world.gd")
const DrMission = preload("res://game/dr_mission.gd")

var checks := 0
var failures := 0

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", msg)
		failures += 1

func _initialize() -> void:
	# 1. dr_save caps records 7 and 8
	var s := DrSave.new()
	s.record[7] = 99999
	s.record[8] = 99999
	var r := DrSave.from_json_strict(s.to_json_string())
	check(bool(r["ok"]), "save roundtrip ok")
	var loaded: DrSave = r["save"]
	check(loaded.record[7] == 12000 and loaded.record[8] == 10000, "record[7..8] capped on load")

	# 2. offline gold helper + MP achievement unlock via ranked finish_multiplayer
	var es := DrSave.new()
	DrEconomy.award_offline_gold(es, 2)
	check(es.gold == 2, "award_offline_gold adds gold")
	DrEconomy.finish_multiplayer(es, {"mission": DrMission.SPEED, "travel_distance": 600.0}, DrEconomy.Outcome.SUCCESS, 0, false)
	check(es.win == 1 and es.rating > 0 and es.achievement[18] and es.gold == 3, "ranked duel win increments win, rating, gold & unlocks #19")

	# 3. difficulty & traffic_density & weather_wet take measurable effect in DrWorld
	var w_easy := DrWorld.new(0, 42); w_easy.difficulty = 0; w_easy.traffic_density = 0; w_easy.mission = DrMission.HIGHWAY; w_easy.init_map(DrSave.new()); w_easy.prepare_race(DrSave.new())
	var w_hard := DrWorld.new(0, 42); w_hard.difficulty = 2; w_hard.traffic_density = 2; w_hard.weather_wet = true; w_hard.mission = DrMission.HIGHWAY; w_hard.init_map(DrSave.new()); w_hard.prepare_race(DrSave.new())
	check(w_easy.fuel_consume < w_hard.fuel_consume, "difficulty scales fuel_consume")
	check(w_hard.tire_power < w_easy.tire_power, "wet weather lowers tire_power")
	var cnt_easy := 0; var cnt_hard := 0
	for c in w_easy.cars: if c.visible: cnt_easy += 1
	for c in w_hard.cars: if c.visible: cnt_hard += 1
	check(cnt_hard > cnt_easy, "traffic_density scales spawned cars (%d > %d)" % [cnt_hard, cnt_easy])

	# 4. manual_gear actually holds gear and caps gear-1 speed
	var cs := CitySim.new()
	cs.manual_gear = true
	cs.start(CitySim.M_FREE_CITY, -1, 0, 5)
	for _i in 155: cs.step(1.0 / 60.0, 0.0, false, false)
	for _i in 240: cs.step(1.0 / 60.0, 0.0, true, false)
	check(cs.gear == 1 and cs.speed <= 9.6, "manual gear 1 holds gear & caps speed (g=%d v=%.2f)" % [cs.gear, cs.speed])
	cs.shift_up()
	for _i in 180: cs.step(1.0 / 60.0, 0.0, true, false)
	check(cs.gear == 2 and cs.speed > 10.0, "manual gear 2 accelerates past gear 1 cap (g=%d v=%.2f)" % [cs.gear, cs.speed])

	# 5. Heavy Haul drains live cargo_hp on drifting/hard cornering
	var hw := CitySim.new()
	hw.start(CitySim.M_HEAVY, -1, 0, 10)
	for _i in 155: hw.step(1.0 / 60.0, 0.0, false, false)
	for _i in 120: hw.step(1.0 / 60.0, 0.0, true, false)
	for _i in 60: hw.step(1.0 / 60.0, 1.0, false, true)
	check(hw.cargo_hp < 100.0, "Heavy Haul cargo_hp drains under hard brake/steer (%.1f)" % hw.cargo_hp)

	# 6. park_stage=1 enforces Reverse [R] before win
	var pk := CitySim.new()
	pk.start(CitySim.M_PARK, -1, 1, 9)
	for _i in 155: pk.step(1.0 / 60.0, 0.0, false, false)
	pk.dr_world.blocks_passed = pk.dr_world.blocks_for_mission + 1
	pk.dr_world.find_next_mission(pk.dr_save)
	for tc in pk.dr_world.cars: tc.visible = false
	for b in pk.dr_world.barricades: b["active"] = false
	var spot: Vector2 = pk.dr_world.parking["rect"]["c"]
	var along_y: bool = pk.dr_world.curr_dir.x == 0
	pk.dr_world.player.set_car(pk.dr_world.car_mode, spot.x, spot.y, 180.0 if along_y else 90.0)
	pk.dr_world.player.v = Vector2.ZERO
	pk.dr_world.speed = 0.0
	pk.set_gear(CitySim.GEAR_P)
	pk.step(1.0 / 60.0, 0.0, false, false)
	check(not pk.won and pk.dr_world.gear == CitySim.GEAR_P, "park_stage=1 rejects forward-only P without reversing")
	pk.dr_world.park_reversed = true
	pk.step(1.0 / 60.0, 0.0, false, false)
	check(pk.won, "park_stage=1 accepts P after reversing into bay")

	# 7. Corrupt primary save JSON fails strict parse so .bak fallback triggers
	var good_s := DrSave.new()
	good_s.coin = 777
	var good_json := good_s.to_json_string()
	var bad_res := DrSave.from_json_strict("{corrupt")
	check(not bool(bad_res["ok"]), "corrupt primary JSON rejected by strict parser")
	var fb_res := DrSave.from_json_strict(good_json)
	check(bool(fb_res["ok"]) and (fb_res["save"] as DrSave).coin == 777, "valid backup JSON restores cleanly")

	print("%d audit_fixes checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

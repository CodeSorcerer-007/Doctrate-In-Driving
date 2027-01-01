extends SceneTree

const DrCars = preload("res://game/dr_cars.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrSession = preload("res://game/dr_session.gd")
const CitySim = preload("res://game/city_sim.gd")

var game
var hud
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ", message)
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func touch(id: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = pressed
	root.push_input(event, true)

func key_tap(keycode: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	root.push_input(ev, true)

func tap(id: String) -> void:
	await process_frame
	await process_frame
	check(hud.actions.has(id), "button exists: " + id)
	if hud.actions.has(id):
		var at: Vector2 = hud.actions[id].get_center()
		touch(5, at, true)
		touch(5, at, false)

func advance(n: int) -> void:
	for _i in n:
		game._physics_process(1.0 / 60.0)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--test") or DisplayServer.get_name() == "headless":
		printerr("Use a graphical display and pass -- --test to isolate the save file")
		quit(2)
		return
	game = load("res://game/main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	hud = game.hud
	await process_frame
	await process_frame

	# Title screen & Profile/24 Achievements
	check(hud.page == "title", "starts on title screen")
	check(hud.actions.has("daily") and hud.actions.has("badges") and hud.actions.has("route11"), "title buttons present")
	var prev_cam: int = game.cam_mode
	key_tap(KEY_C)
	check(game.cam_mode == prev_cam, "driving hotkeys ignored on title screen")
	await tap("badges")
	check(hud.page == "badges", "profile/24 achievements screen opens")
	await tap("back")
	check(hud.page == "title", "returns to title")
	await tap("routes")
	await tap("badges")
	check(hud.page == "badges", "profile opens from missions")
	await tap("back")
	check(hud.page == "routes", "profile back returns to missions (not title)")
	await tap("back")
	check(hud.page == "title", "missions back returns to title")

	# Play -> wait out 2.4s Dr. Driving STARTING sequence
	await tap("play")
	check(hud.page == "" and game.in_city, "play enters Dr. Driving city world")
	advance(160)
	check(game.city_sim.phase == DrSession.Phase.PLAYING, "countdown finishes into PLAYING")

	# Multi-touch ±540° wheel drag + gas
	touch(0, hud.pedal_a.get_center(), true)
	touch(1, hud.wheel + Vector2(0, -100), true)
	var drag1 := InputEventScreenDrag.new()
	drag1.index = 1
	drag1.position = hud.wheel + Vector2(45, -89)
	root.push_input(drag1, true)
	var drag2 := InputEventScreenDrag.new()
	drag2.index = 1
	drag2.position = hud.wheel + Vector2(82, -57)
	root.push_input(drag2, true)
	advance(10)
	check(hud.wheel_held and hud.wheel_angle_deg > 10.0, "angular wheel drag turns ±540° wheel (%.1f)" % hud.wheel_angle_deg)
	touch(1, drag2.position, false)
	check(not hud.wheel_held and hud.gas, "wheel release independent of gas")
	touch(0, hud.pedal_a.get_center(), false)

	# Blinkers, Hazard, Horn (via button & wheel center), Lights, Camera & Mirrors (B/Z/X)
	await tap("lights")
	check(game.city_sim.headlights, "headlights toggle on")
	await tap("sig_l")
	advance(2)
	check(game.city_sim.signal_dir == -1, "left signal toggle")
	await tap("hazard")
	advance(2)
	check(game.city_sim.emergency, "hazard toggle")
	game.sound_cue = ""
	await tap("horn")
	advance(2)
	check(game.sound_cue == "HONK!", "horn button emits HONK!")
	game.sound_cue = ""
	touch(2, hud.wheel, true)
	touch(2, hud.wheel, false)
	advance(2)
	check(game.sound_cue == "HONK!", "wheel center tap honks")

	await tap("camera")
	check(game.cam_mode == 1 and game.cockpit, "driver's seat cockpit view")
	key_tap(KEY_B); key_tap(KEY_Z); key_tap(KEY_X)
	advance(2)
	check(game.city_sim.dr_session.mirror_back and game.city_sim.dr_session.mirror_left and game.city_sim.dr_session.mirror_right, "B/Z/X toggle mirrors")
	await tap("camera")
	check(game.cam_mode == 2, "far chase camera")
	await tap("camera")
	check(game.cam_mode == 0, "near chase camera")

	# Pause freezes world + Settings (all Dr. Driving controls)
	await tap("pause")
	var t_before: float = game.city_sim.elapsed
	advance(30)
	check(game.city_sim.elapsed == t_before and not hud.gas, "pause freezes sim & cancels pedal")
	await tap("settings")
	check(hud.page == "settings", "settings opens")
	await tap("stab1")
	await tap("left_handed")
	check(game.city_sim.dr_save.left_wheel and game.left_handed, "wheel side toggles left")
	await tap("wheel_sens")
	check(game.city_sim.dr_save.wheel_sensitivity == 1, "wheel sensitivity increments")
	await tap("right_driver")
	check(game.city_sim.dr_save.right_driver, "RHD toggles on")
	await tap("show_yard")
	check(game.city_sim.dr_save.show_yard, "units toggle to Mile/Yard")
	await tap("gui_size")
	check(game.city_sim.dr_save.gui_size == 0, "gui_size cycles")
	await tap("stab2")
	var orig_mvol: float = game.sound.music_vol
	await tap("music_toggle")
	check(game.city_sim.dr_save.music_disabled and game.sound.music_muted and game.sound.music_vol == orig_mvol, "music mute preserves music_vol")
	await tap("music_toggle")
	check(not game.city_sim.dr_save.music_disabled and not game.sound.music_muted, "music unmutes cleanly")
	await tap("sound_toggle")
	check(game.city_sim.dr_save.sound_disabled and game.sound.sfx_muted, "sfx mutes independently")
	await tap("sound_toggle")
	await tap("stab1")
	await tap("left_handed"); await tap("right_driver"); await tap("show_yard")
	await tap("back")
	await tap("resume")
	check(game.countdown > 0.0, "resume countdown starts")
	advance(120)
	check(game.countdown == 0.0, "resume countdown completes")

	# Missions (14 modes) & PRND
	await tap("routes")
	await process_frame
	check(hud.page == "routes" and hud.actions.has("route0") and hud.actions.has("route12") and hud.actions.has("route13"), "14-mode missions grid opens")
	await tap("route3")
	check(game.in_city and game.city_sim.mode == CitySim.M_PARK, "parking mission loads")
	await tap("prnd_2")
	advance(2)
	check(game.city_sim.gear_mode == CitySim.GEAR_N, "tap N shifts to Neutral")
	await tap("prnd_3")
	advance(2)
	check(game.city_sim.gear_mode == CitySim.GEAR_D, "tap D shifts to Drive")
	await tap("routes")
	await tap("route12")
	check(game.city_sim.brake_failed, "broken brake mission loads")
	await tap("routes")
	await tap("route13")
	check(game.city_sim.mode == CitySim.M_DRIFT, "drift mission loads")

	# Garage: 28 cars, buy/rent/repair, style, 6x10 upgrades, Gold->Coin store
	await tap("pause")
	await tap("garage")
	await process_frame
	check(hud.page == "garage" and hud.actions.has("car_next") and hud.actions.has("car_prev"), "28-car garage opens")
	await tap("car_next")
	check(game.garage_car == 1, "browses to car #1 (AYH)")
	game.city_sim.dr_save.coin = 3000
	await tap("buy_car")
	check(game.city_sim.dr_save.has_car[1] and game.city_sim.car_id == 1, "buys & equips AYH")
	game.city_sim.dr_save.car_damage[1] = 4000
	await tap("repair_car")
	check(game.city_sim.dr_save.car_damage[1] == 0, "repairs AYH")
	await tap("gtab2")
	game.city_sim.dr_save.coin = 1000
	await tap("upg_0")
	check(int(game.city_sim.dr_save.upgrade[1][0]) == 1, "upgrades engine track +1")
	await tap("gtab3")
	game.city_sim.dr_save.gold = 5
	var coins_b: int = game.city_sim.dr_save.coin
	await tap("store_ex_1")
	check(game.city_sim.dr_save.gold == 0 and game.city_sim.dr_save.coin == coins_b + 600, "Gold->Coin exchange works")
	await tap("gtab1")
	await tap("paint2")
	await tap("stripe")
	await tap("uglow2")
	await tap("plate_cycle")
	check(game.paint == 2 and game.stripe and game.underglow == 2 and game.plate_idx == 1, "style customization applies")
	await tap("back")

	# 2P Duel handoff check (simulate immediate win for P1, then P2)
	await tap("routes")
	await tap("route11")
	check(game.active_slot == 11 and game.city_sim.dr_world.online, "2P Duel starts online mode")
	advance(160)
	for tc in game.city_sim.dr_world.cars: tc.visible = false
	for b in game.city_sim.dr_world.barricades: b["active"] = false
	game.city_sim.dr_world.checkpoint["active"] = true
	var cp: Vector2 = game.city_sim.dr_world.checkpoint["rect"]["c"]
	var dw1 = game.city_sim.dr_world
	dw1.player.set_car(dw1.car_mode, cp.x, cp.y, float(dw1.curr_dir.x * 90 + (180 if dw1.curr_dir.y > 0 else 0)))
	dw1.player.v = Vector2.ZERO
	advance(200)
	check(hud.page == "handoff", "duel transitions to handoff after P1 finish")
	await tap("handoff")
	check(game.active_slot == 11 and game.city_sim.is_duel_second, "duel run 2 starts with P1 ghost")
	advance(160)
	for tc in game.city_sim.dr_world.cars: tc.visible = false
	for b in game.city_sim.dr_world.barricades: b["active"] = false
	game.city_sim.dr_world.checkpoint["active"] = true
	var cp2: Vector2 = game.city_sim.dr_world.checkpoint["rect"]["c"]
	var dw2 = game.city_sim.dr_world
	dw2.player.set_car(dw2.car_mode, cp2.x, cp2.y, float(dw2.curr_dir.x * 90 + (180 if dw2.curr_dir.y > 0 else 0)))
	dw2.player.v = Vector2.ZERO
	advance(200)
	check(hud.page == "duel_result", "duel transitions to duel_result after P2 finish")

	game.queue_free()
	await process_frame
	await process_frame
	print("%d interface checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

extends SceneTree

const Drive = preload("res://game/drive.gd")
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

func tap(id: String) -> void:
	await process_frame
	await process_frame
	check(hud.actions.has(id), "button exists: " + id)
	if hud.actions.has(id):
		var at: Vector2 = hud.actions[id].get_center()
		touch(5, at, true)
		touch(5, at, false)

func advance(n: int) -> void:
	for i in n:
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

	# Title screen
	check(hud.page == "title", "starts on title screen")
	check(hud.actions.has("daily") and hud.actions.has("badges") and hud.actions.has("route11"), "title v2 buttons present")
	check(game.daily_mode() not in [10, 11], "daily_mode picks a scored solo mission")
	# Driving-only hotkeys must NOT fire on Title screen
	var prev_cam: int = game.cam_mode
	var key_c := InputEventKey.new(); key_c.keycode = KEY_C; key_c.pressed = true
	root.push_input(key_c, true)
	var key_l := InputEventKey.new(); key_l.keycode = KEY_L; key_l.pressed = true
	root.push_input(key_l, true)
	check(game.cam_mode == prev_cam and not game.sim.headlights, "driving hotkeys ignored on title screen")
	await tap("badges")
	check(hud.page == "badges", "badges modal opens")
	await tap("back")
	check(hud.page == "title", "badges returns to title")

	await tap("play")
	check(hud.page == "", "play enters driving")

	# Multi-touch wheel + throttle
	var pedal: Vector2 = hud.pedal_a.get_center()
	touch(0, pedal, true)
	touch(1, hud.wheel + Vector2(0, -102), true)
	var drag_ev := InputEventScreenDrag.new()
	drag_ev.index = 1
	drag_ev.position = hud.wheel + Vector2(68, -68)
	root.push_input(drag_ev, true)
	advance(45)
	check(game.sim.speed > 3.0 and game.sim.x > 0.25, "multi-touch steering and throttle")
	touch(1, drag_ev.position, false)
	check(hud.steer == 0.0 and hud.gas, "wheel release independent of gas")

	# Headlights, signals, camera cycle (Chase -> Cockpit w/ GPS -> Hood -> Chase)
	await tap("lights")
	check(game.sim.headlights, "headlights toggle on")
	await tap("sig_l")
	check(game.sim.signal_dir == -1, "left signal toggle")
	await tap("camera")
	check(game.cam_mode == 1 and game.cockpit, "cockpit toggle")
	await tap("camera")
	check(game.cam_mode == 2, "hood camera toggle")
	await tap("camera")
	check(game.cam_mode == 0, "back to chase camera")

	# Pause cancels held pedal + Tabbed Settings (4 tabs)
	await tap("pause")
	var before: float = game.sim.s
	advance(40)
	check(game.sim.s == before and not hud.gas, "pause cancels held pedal")
	await tap("settings")
	check(hud.page == "settings", "open settings")
	await tap("weather")
	check(game.sim.weather == 1, "toggle dynamic rain")
	await tap("show_fps")
	check(game.show_fps, "toggle fps counter")
	await tap("fps_cap")
	check(game.fps_cap == 60 and Engine.max_fps == 60, "fps cap cycles to 60")
	await tap("fps_cap")
	await tap("fps_cap")
	check(game.fps_cap == 120 and Engine.max_fps == 120, "fps cap reaches 120")
	await tap("fps_cap")
	check(game.fps_cap == 144 and Engine.max_fps == 144, "fps cap reaches 144")
	await tap("fps_cap")
	await tap("fps_cap")
	check(game.fps_cap == 0 and Engine.max_fps == 0, "fps cap returns to AUTO/uncapped")
	await tap("vsync")
	check(not game.vsync_enabled, "vsync toggles off")
	await tap("vsync")
	check(game.vsync_enabled, "vsync toggles back on")
	await tap("stab1")
	await tap("control_mode")
	check(game.control_mode == 1, "switch to button steering")
	await tap("control_mode")
	await tap("control_mode")
	check(game.control_mode == 0, "cycle back to wheel steering")
	await tap("left_handed")
	check(game.left_handed, "toggle left-handed layout")
	await tap("left_handed")
	await tap("manual_gear")
	check(game.sim.manual_gear, "toggle manual gear")
	await tap("manual_gear")
	await tap("stab2")
	await tap("vol_music")
	await tap("stab3")
	await tap("difficulty")
	check(game.sim.difficulty == 2, "cycle difficulty to master")
	await tap("shake_scale")
	await tap("reduce_flash")
	await tap("back")
	await tap("resume")
	check(game.countdown > 0.0, "resume countdown starts")
	advance(120)
	check(game.countdown == 0.0, "countdown completes")

	# Brake + Reverse shift
	touch(2, hud.pedal_b.get_center(), true)
	advance(60)
	touch(2, hud.pedal_b.get_center(), false)
	check(game.sim.speed == 0.0, "brake pedal stops car")
	await tap("shift")
	check(game.sim.reverse, "select reverse")

	# Missions (14 modes incl. 2D City Grid, Broken Brake, Drift King) -> Garage 2.0
	await tap("routes")
	await process_frame
	check(hud.page == "routes" and hud.actions.has("route9") and hud.actions.has("route11") and hud.actions.has("route12") and hud.actions.has("route13"), "14-mode missions grid opens")
	# Verify stale highway run state is cleared when entering city mode
	game.sim.draft_count = 3; game.sim.slipstream = 0.9; game.sim.traps_hit = 2
	await tap("route1")
	await process_frame
	check(game.in_city and game.city_sim.mode == 1, "city turn loads 2D city grid")
	check(game.sim.draft_count == 0 and game.sim.slipstream == 0.0 and game.sim.traps_hit == 0, "stale highway run state reset in city")
	check(hud.actions.has("prnd_0") and hud.actions.has("prnd_1") and hud.actions.has("prnd_2") and hud.actions.has("prnd_3"), "PRND shifter buttons visible in city")
	# Verify horn uses city_sim
	game.sound_cue = ""
	await tap("horn")
	advance(1)
	check(game.sound_cue == "HONK!", "city horn button emits HONK!")
	await tap("prnd_2")
	check(game.city_sim.gear_mode == 2, "tap N shifts city car to Neutral")
	await tap("prnd_3")
	check(game.city_sim.gear_mode == 3, "tap D shifts city car to Drive")
	# Verify manual gear +/- buttons do not overlap PRND shifter in city mode
	game.sim.manual_gear = true
	await process_frame
	await process_frame
	check(hud.actions.has("gear_up") and hud.actions.has("gear_down") and not hud.actions["gear_down"].intersects(hud.actions["prnd_0"]), "manual gear buttons clear PRND shifter")
	game.sim.manual_gear = false
	# Verify garage repair while paused in city syncs back to city_sim
	game.city_sim.body_hp = 50; game.sim.body_hp = 50; game.sim.sync_condition(); game.city_sim.sync_condition()
	game.credits = 500
	await tap("pause")
	await tap("garage")
	await tap("gtab3")
	await tap("service_all")
	check(game.sim.body_hp == 100 and game.city_sim.body_hp == 100, "city garage repair syncs to city_sim")
	await tap("gtab0")
	await tap("back")
	await tap("routes")
	await tap("route12")
	check(game.in_city and game.city_sim.brake_failed, "broken brake mission loads")
	# Verify Broken Brake (slot 12) awards solo mission badges
	game.badges.clear()
	game.city_sim.won = true; game.city_sim.collisions = 0; game.city_sim.stars = 3; game.city_sim.weather = 1
	game.check_badges(true)
	check(game.badges.has("first_win") and game.badges.has("clean_run") and game.badges.has("three_star") and game.badges.has("rain_pro"), "Broken Brake awards solo mission badges")
	# Verify next_mode from slot 9 skips Free Drive (10) & Duel (11) to slot 12
	game.active_slot = 9
	hud.act("next_mode")
	check(game.active_slot == 12, "next_mode skips Free Drive & Duel from slot 9 to 12")
	await tap("routes")
	await tap("route13")
	check(game.in_city and game.city_sim.mode == 7, "drift king mission loads")
	await tap("routes")
	await tap("route9")
	check(game.sim.mode == Drive.TAXI and game.sim.biome == Drive.BIOME_METRO, "vip escort downtown loads")
	await tap("pause")
	await tap("garage")
	await process_frame
	check(hud.page == "garage", "garage showroom opens")
	for cid in 6:
		check(hud.actions.has("car" + str(cid)), "garage shows car" + str(cid))
	await tap("showroom_env")
	check(game.showroom_env == 1, "showroom lighting switches")
	await tap("gtab1")
	await tap("paint2")
	await tap("stripe")
	await tap("uglow2")
	await tap("plate_cycle")
	check(game.paint == 2 and game.stripe and game.underglow == 2 and game.plate_idx == 1, "paint, stripe, underglow, plate applied")
	await tap("gtab2")
	await tap("gtab3")
	await tap("gtab0")
	await tap("back")

	# 2P Duel handoff & ghost recording
	await tap("routes")
	await tap("route11")
	touch(0, pedal, true)
	advance(3600)
	check(hud.page == "handoff" and game.first_ghost.size() > 10, "duel handoff screen + P1 ghost recorded")
	await tap("handoff")
	touch(0, pedal, true)
	advance(3600)
	check(hud.page == "duel_result" and game.first_time > 0.0, "duel result screen")

	# Clean teardown
	game.queue_free()
	await process_frame
	await process_frame
	print("%d interface checks, %d failed" % [checks, failures])
	quit(1 if failures > 0 else 0)

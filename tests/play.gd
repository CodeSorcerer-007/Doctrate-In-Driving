extends SceneTree

# Run on a display so that the HUD's actual hit regions are used.
const Drive = preload("res://game/drive.gd")
var game
var hud
var checks := 0
var failures := 0

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		printerr("FAIL ",message)
		failures += 1

func _initialize() -> void:
	call_deferred("run")

func touch(id: int, at: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = at
	event.pressed = pressed
	root.push_input(event,true)

func tap(id: String) -> void:
	await process_frame
	await process_frame
	check(hud.actions.has(id),"button exists: "+id)
	if hud.actions.has(id):
		var at: Vector2 = hud.actions[id].get_center()
		touch(5,at,true)
		touch(5,at,false)

func advance(n: int) -> void:
	for i in n:
		game._physics_process(1.0/60)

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
	var pedal: Vector2 = hud.pedal_a.get_center()
	touch(0,pedal,true)
	touch(1,hud.wheel+Vector2(0,-104),true)
	var event := InputEventScreenDrag.new()
	event.index = 1
	event.position = hud.wheel+Vector2(67,-68)
	root.push_input(event,true)
	advance(45)
	check(game.sim.speed>3 and game.sim.x>0.25,"multi-touch steering and throttle")
	touch(1,event.position,false)
	check(hud.steer==0 and hud.gas,"wheel release independent of gas")
	await tap("camera")
	check(game.cockpit,"cockpit toggle")
	await tap("pause")
	var before: float = game.sim.s
	advance(50)
	check(game.sim.s==before and not hud.gas,"pause cancels held pedal")
	await tap("quality")
	check(game.quality==0,"cycle to mobile preset")
	await tap("resume")
	touch(2,hud.pedal_b.get_center(),true)
	advance(50)
	touch(2,hud.pedal_b.get_center(),false)
	check(game.sim.speed==0,"brake pedal")
	await tap("shift")
	check(game.sim.reverse,"select reverse")
	await tap("routes")
	await tap("route0")
	touch(0,pedal,true)
	advance(4000)
	check(hud.page=="result" and game.credits>=120,"finish and award credits")
	var balance: int = game.credits
	await tap("garage")
	await tap("paint2")
	await tap("service")
	check(game.credits==balance-50 and game.paint==2 and game.sim.condition==100,"garage transaction")
	await tap("back")
	await tap("routes")
	await tap("route9")
	touch(0,pedal,true)
	advance(3600)
	check(hud.page=="handoff","hand phone to second driver")
	await tap("handoff")
	touch(0,pedal,true)
	advance(3600)
	check(hud.page=="duel_result" and game.sim.elapsed==game.first_time,"equal conditions for both drivers")
	check(game.sim.condition==100 and game.credits==balance-50,"duel isolated from career")
	await tap("routes")
	await tap("route8")
	check(game.sim.mode==Drive.FREE and not game.sim.started,"return to solo play")
	print("%d interface checks, %d failed" % [checks,failures])
	quit(1 if failures else 0)

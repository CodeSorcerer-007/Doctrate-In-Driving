extends Node3D

const Drive = preload("res://game/drive.gd")
const Coast = preload("res://game/coast.gd")
const Vehicle = preload("res://game/vehicle.gd")
const Hud = preload("res://game/hud.gd")
const PROFILE := "user://driver.cfg"
var road := Coast.new()
var sim := Drive.new()
var camera := Camera3D.new()
var mirror := SubViewport.new()
var rear := Camera3D.new()
var hud := Hud.new()
var sound := preload("res://game/motor.gd").new()
var player: Vehicle
var patrol: Vehicle
var cars := []
var cockpit := false
var quality := 0 if OS.has_feature("mobile") else 2
var credits := 0
var paint := 0
var best := {}
var far := 215.0
var visual_yaw := 0.0
var frame := 0
var practice := false
var first_time := 0.0
var previous_layer := {}

func _ready() -> void:
	load_profile()
	add_child(sound)
	add_child(road)
	road.create()
	add_child(camera)
	camera.current = true
	camera.cull_mask = 1
	mirror.disable_3d = false
	mirror.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(mirror)
	mirror.add_child(rear)
	rear.current = true
	rear.fov = 24
	rear.far = 185
	set_quality(quality)
	for i in 9:
		var car := Vehicle.new()
		add_child(car)
		car.make(Vehicle.PALETTE[[3,5,1,4,0,3,5,2][i%8]])
		cars.append(car)
	patrol = Vehicle.new()
	add_child(patrol)
	patrol.make(Color("203050"),false,true)
	for part in patrol.get_children():
		part.layers = 2
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.setup(self)
	begin(Drive.HIGHWAY)

func set_quality(value: int) -> void:
	quality = value
	get_viewport().scaling_3d_scale = [0.60,0.78,1.0][quality]
	get_viewport().msaa_3d = Viewport.MSAA_2X if quality == 2 else Viewport.MSAA_DISABLED
	Engine.max_fps = [30,45,60][quality]
	far = [140.0,185.0,240.0][quality]
	camera.far = 470
	mirror.size = [Vector2i(384,52),Vector2i(512,70),Vector2i(704,96)][quality]

func begin(mode: int, second := false) -> void:
	if not second:
		first_time = 0.0
	if player:
		player.free()
	player = Vehicle.new()
	add_child(player)
	player.make(Vehicle.PALETTE[paint],mode == Drive.TRUCK,false,true)
	sim.start(mode)
	visual_yaw = 0
	hud.page = ""
	hud.actions.clear()
	hud.release()
	update_view(0.0)

func save_profile() -> void:
	if practice:
		return
	var cfg := ConfigFile.new()
	for pair in [["credits",credits],["paint",paint],["upgrade",sim.upgrade],
			["condition",sim.condition],["quality",quality],["best",best]]:
		cfg.set_value("driver",pair[0],pair[1])
	cfg.save(PROFILE)

func load_profile() -> void:
	if OS.get_cmdline_user_args().has("--test"):
		practice = true
		return
	var cfg := ConfigFile.new()
	if cfg.load(PROFILE) == OK:
		credits = maxi(0,cfg.get_value("driver","credits",0))
		paint = clampi(cfg.get_value("driver","paint",0),0,Vehicle.PALETTE.size()-1)
		sim.upgrade = clampi(cfg.get_value("driver","upgrade",0),0,3)
		sim.condition = clampi(cfg.get_value("driver","condition",100),0,100)
		quality = clampi(cfg.get_value("driver","quality",quality),0,2)
		best = cfg.get_value("driver","best",{})

func _notification(what: int) -> void:
	if is_node_ready() and what in [NOTIFICATION_WM_GO_BACK_REQUEST, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		if what == NOTIFICATION_WM_GO_BACK_REQUEST:
			hud.back()
		elif hud.page == "":
			hud.open("pause")
		save_profile()

func _physics_process(dt: float) -> void:
	if hud.page != "":
		return
	var steer: float = hud.steer
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		steer = -1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		steer = 1
	var gas: bool = hud.gas or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var brake: bool = hud.brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_SPACE)
	sim.step(dt,steer,gas,brake)
	visual_yaw = lerpf(visual_yaw,sim.yaw,1.0-exp(-dt*7))
	if sim.result:
		if sim.mode == Drive.DUEL:
			if not first_time:
				first_time = sim.elapsed
				hud.open("handoff")
			else:
				hud.open("duel_result")
			return
		credits += sim.reward
		if sim.won:
			best[sim.mode] = minf(best.get(sim.mode,INF),sim.elapsed)
		hud.open("result")

func _process(dt: float) -> void:
	sound.update(sim.rpm(),sim.impact,hud.page != "" or not sim.started,dt)
	if hud.page == "" or hud.page == "garage":
		update_view(dt if hud.page == "" else 0.0)
	hud.queue_redraw()

func update_view(dt: float) -> void:
	frame += 1
	var s := sim.s
	var truck := sim.mode == Drive.TRUCK
	var angle := Drive.heading(s)
	var pos := Vector3(Drive.bend(s)+sim.x,0,-s)
	road.update_road(s,sim.mode == Drive.PARK,far)
	player.visible = not cockpit
	player.position = pos
	player.rotation.y = -angle-sim.yaw
	player.animate(sim.speed*dt,sim.steering*0.42,sim.braking)
	for i in cars.size():
		var car: Vehicle = cars[i]
		car.visible = i < sim.traffic.size() and absf(sim.traffic[i].s-s)<far
		if car.visible:
			var t: Dictionary = sim.traffic[i]
			car.position = Vector3(Drive.bend(t.s)+t.x,0,-t.s)
			car.rotation.y = -Drive.heading(t.s)
			# Keep cars behind the bumper in the mirror, outside the chase camera.
			var layer := 2 if t.s < s - 3.3 else 1
			if previous_layer.get(i) != layer:
				previous_layer[i] = layer
				car.get_child(0).layers = layer
	patrol.visible = sim.mode == Drive.PURSUIT and sim.police_gap < 135
	if patrol.visible:
		var d := s - sim.police_gap
		patrol.position = Vector3(Drive.bend(d)+sim.x*0.84,0,-d)
		patrol.rotation.y = -Drive.heading(d)
		patrol.enamel.set_shader_parameter("beacon",sin(sim.elapsed*19.0))
	var follow := angle + visual_yaw * (0.84 if cockpit else 0.28)
	var offset := Vector3(0,2.31,6.8)
	if truck:
		offset = Vector3(0,5.18,11.0)
	if cockpit:
		offset = Vector3(-0.29,2.12 if truck else 1.44,-2.82 if truck else -0.62)
	camera.position = pos + offset.rotated(Vector3.UP,-follow)
	camera.rotation = Vector3(-0.085 if cockpit else (-0.24 if truck else -0.14),-follow,0)
	camera.fov = (62 if cockpit else 54) + absf(sim.speed)*0.105
	rear.position = pos + Vector3(0,1.72,3.4 if truck else 2.5).rotated(Vector3.UP,-angle-sim.yaw)
	rear.rotation = Vector3(-0.052,PI-angle-sim.yaw,0)
	if frame % (3-quality) == 0 or dt == 0:
		mirror.render_target_update_mode = SubViewport.UPDATE_ONCE

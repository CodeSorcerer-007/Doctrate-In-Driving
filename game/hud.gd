extends Control

const Drive = preload("res://game/drive.gd")
const Vehicle = preload("res://game/vehicle.gd")
const TITLE = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
const TYPE = preload("res://assets/Barlow-SemiBold.ttf")
const LIME := Color("c2ff49")
const INK := Color("0c1119")
const GLASS := Color("0b101ae9")
const MUTED := Color("b1c0cc")
const ALERT := Color("ff6241")
const WHITE := Color.WHITE
const RIM := Color("ffffff42")
const PAD := 28.0
var game
var sim: Drive
var page := ""
var previous_result := "result"
var gas := false
var brake := false
var steer := 0.0
var fingers := {}
var actions := {}
var styles := {}
var w := 1280.0
var h := 720.0
var wheel := Vector2.ZERO
var last_touch := Vector2.ZERO
var wheel_drag := 0.0
var pedal_a: Rect2
var pedal_b: Rect2
var toast := ""
var until := 0

func setup(owner_game) -> void:
	game = owner_game
	sim = game.sim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)
	layout()

func layout() -> void:
	w = size.x
	h = size.y
	wheel = Vector2(163,h-152)
	pedal_a = Rect2(w-136,h-222,112,200)
	pedal_b = Rect2(w-267,h-174,115,152)

func release() -> void:
	fingers.clear()
	gas = false
	brake = false
	steer = 0
	wheel_drag = 0

func open(next: String) -> void:
	release()
	page = next
	if page in ["handoff","duel_result","result"]:
		previous_result = next
	actions.clear()
	game.save_profile()
	queue_redraw()

func back() -> void:
	match page:
		"": open("pause")
		"pause": open("")
		"result","handoff","duel_result": open("routes")
		_: open("pause" if not sim.result else previous_result)

func tell(message: String) -> void:
	toast = message
	until = Time.get_ticks_msec()+1700

func act(id: String) -> void:
	match id:
		"resume": open("")
		"back": back()
		"routes","garage","pause": open(id)
		"again": game.begin(sim.mode)
		"handoff": game.begin(Drive.DUEL,true)
		"camera": game.cockpit = not game.cockpit
		"shift":
			if absf(sim.speed) >= 0.8:
				tell("Stop to change gear")
			else:
				sim.shift()
		"quality":
			game.set_quality((game.quality+1)%3)
			game.save_profile()
		"service":
			if sim.condition == 100:
				tell("Already in good condition")
			elif game.credits < 50:
				tell("Finish a route to earn credits")
			else:
				game.credits -= 50
				sim.condition = 100
				game.save_profile()
		"upgrade":
			if sim.upgrade == 3:
				tell("Maximum engine level")
			elif game.credits < 200:
				tell("Earn 200 credits to upgrade")
			else:
				sim.upgrade += 1
				game.credits -= 200
				game.save_profile()
		_:
			if id.begins_with("route"):
				game.begin(id.trim_prefix("route").to_int())
			elif id.begins_with("paint"):
				game.paint = id.trim_prefix("paint").to_int()
				game.player.enamel.set_shader_parameter("paint",Vehicle.PALETTE[game.paint])
				game.save_profile()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE,KEY_P: back()
			KEY_R: act("again")
			KEY_C: act("camera")
			KEY_M: open("routes")
			KEY_G:
				if not page: act("shift")
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		pointer(event.index,event.position,event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		drag(event.index,event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer(-1,event.position,event.pressed)
	elif event is InputEventMouseMotion:
		drag(-1,event.position)

func pointer(id: int, p: Vector2, down: bool) -> void:
	if not down:
		if fingers.get(id,"") == "wheel":
			steer = 0
			wheel_drag = 0
		fingers.erase(id)
		gas = fingers.values().has("gas")
		brake = fingers.values().has("brake")
		return
	for key in actions:
		if actions[key].has_point(p):
			act(key)
			return
	if page:
		return
	if wheel.distance_to(p) < 154 and not fingers.values().has("wheel"):
		fingers[id] = "wheel"
		last_touch = p-wheel
	elif pedal_a.has_point(p):
		fingers[id] = "gas"
		gas = true
	elif pedal_b.has_point(p):
		fingers[id] = "brake"
		brake = true

func drag(id: int, p: Vector2) -> void:
	if fingers.get(id,"") == "wheel":
		var current := p-wheel
		if last_touch.length() < 48 or current.length() < 48:
			wheel_drag += (current.x-last_touch.x)/74.0
		else:
			wheel_drag += last_touch.angle_to(current)
		last_touch = current
		wheel_drag = clampf(wheel_drag,-1.22,1.22)
		steer = wheel_drag/1.22

func panel(box: Rect2, bg: Color, radius := 12, border := Color.TRANSPARENT) -> void:
	var key := str(bg,radius,border)
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = bg
		style.set_corner_radius_all(radius)
		style.border_color = border
		style.set_border_width_all(1 if border.a > 0 else 0)
		styles[key] = style
	draw_style_box(styles[key],box)

func label(msg: String, x: float, y: float, sz: int, col := WHITE, bold := false, align := 0.0) -> void:
	var font: Font = TITLE if bold else TYPE
	var px := x - align*font.get_string_size(msg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	draw_string(font,Vector2(px,y),msg,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,col)

func line(a: Vector2,b: Vector2,col: Color,thickness := 2.0) -> void:
	draw_line(a,b,col,thickness,true)

func poly(vertices: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(vertices,col)

func _draw() -> void:
	if not game:
		return
	actions.clear()
	if game.cockpit:
		dash()
	if page:
		menu()
	else:
		driving()
	if Time.get_ticks_msec() < until:
		panel(Rect2(w/2-176,h-161,352,46),INK,23,RIM)
		label(toast,w/2,h-131,19,LIME,false,0.5)

func driving() -> void:
	if sim.impact > 0.85:
		draw_rect(Rect2(0,0,w,h),Color(1.0,0.12,0.0,(sim.impact-0.85)*0.63))
	var goal: int = Drive.MODES[sim.mode][2]
	var title: String = Drive.MODES[sim.mode][0].to_upper()
	var sub: String = Drive.MODES[sim.mode][1]
	var remaining := "%d M" % maxi(0,ceili(goal-sim.s))
	match sim.mode:
		Drive.CLOCK: sub = "%.1f seconds left" % maxf(0,32-sim.elapsed)
		Drive.ECO: sub = "%d%% fuel left   •   Coast to save" % int(sim.fuel*100)
		Drive.SPEED: sub = "Hold 120 km/h    %.1f / 8 s" % sim.streak
		Drive.PURSUIT: sub = "Patrol   •   %d m behind" % int(sim.police_gap)
		Drive.PARK:
			if sim.s > 115:
				parking_guide()
				if absf(sim.s-goal) < 1.36 and absf(sim.x-6.22)<0.53:
					sub = "Straighten and stop"
				elif sim.s > goal+1.36:
					sub = "Stop and shift into reverse"
				else:
					sub = "Line up and brake in the bay"
				remaining = "%+.1f M" % (goal-sim.s)
		Drive.FREE: remaining = ""
		Drive.DUEL: sub = "Driver %d    /    %.2f s" % [2 if game.first_time else 1,sim.elapsed]
	if sim.impact>0:
		sub = "Impact   •   Speed reduced" if sim.mode == Drive.DUEL else "Impact   •   Condition %d%%" % sim.condition
	var route := Rect2(PAD,24,324,86)
	actions["routes"] = route
	panel(route,GLASS,14,RIM)
	panel(Rect2(PAD+13,38,50,50),LIME,10)
	var flag := Vector2(PAD+27,51)
	line(flag,flag+Vector2(0,26),INK,2.5)
	for i in 4:
		for j in 3:
			if (i+j)%2==0:
				draw_rect(Rect2(flag.x+i*5,flag.y+j*5,5,5),INK)
	label(title,PAD+78,61,29,WHITE,true)
	label(remaining,PAD+305,59,20,LIME,true,1)
	label(sub,PAD+78,85,16,MUTED)
	panel(Rect2(PAD+14,98,296,4),Color("394450"),2)
	panel(Rect2(PAD+14,98,maxf(12,296.0*minf(1.0,sim.s/maxi(1,goal))) if goal else 296,4),LIME,2)
	# Mirror is a separate live camera. Flip only the displayed image.
	var mirror_box := Rect2(w/2-165,26,330,76)
	panel(mirror_box.grow(6),INK,12,Color("656b73"))
	mirror_region(mirror_box,0.20,0.60)
	if game.cockpit:
		for k in [-1,1]:
			var wing := Rect2(24 if k<0 else w-174,h*0.645-126,150,78)
			panel(wing.grow(7),INK,15,RIM)
			mirror_region(wing,0.73 if k<0 else 0.0,0.27)
	for i in 2:
		var p := Vector2(w-PAD-32-i*80,58)
		actions["pause" if i==0 else "camera"] = Rect2(p-Vector2(34,34),Vector2(68,68))
		draw_circle(p,32,GLASS,true,-1,true)
		draw_circle(p,32,RIM,false,1.5,true)
		if i==0:
			for j in [-1,1]:
				panel(Rect2(p.x+6*j-3.5,p.y-11,7,22),WHITE,2)
		else:
			panel(Rect2(p.x-14,p.y-8,28,19),WHITE,4)
			panel(Rect2(p.x-7,p.y-12,14,7),WHITE,2)
			draw_circle(p+Vector2.DOWN,7,INK,true,-1,true)
			draw_circle(p+Vector2.DOWN,4.5,WHITE,true,-1,true)
	steering_wheel()
	pedal(pedal_b,brake,false)
	pedal(pedal_a,gas,true)
	var shift := Rect2(w-353,h-128,68,92)
	actions["shift"] = shift
	panel(shift,GLASS,22,RIM)
	for j in 2:
		var active := sim.reverse == (j==1)
		if active:
			panel(Rect2(shift.position+Vector2(7,6+j*40),Vector2(54,40)),LIME,16)
		label("D" if j==0 else "R",shift.get_center().x,h-94+j*40,25,INK if active else MUTED,true,0.5)
	speed_panel()

# The three pieces of glass sample one panoramic rear view, so the
# side mirrors can include adjacent lanes without two extra render passes.
func mirror_region(box: Rect2, start: float, fraction: float) -> void:
	var tex: Texture2D = game.mirror.get_texture()
	var src := Rect2(start*tex.get_width(),0,fraction*tex.get_width(),tex.get_height())
	draw_texture_rect_region(tex,Rect2(box.position,Vector2(-box.size.x,box.size.y)),src)

func parking_guide() -> void:
	# Fixed scale, follows the car longitudinally. The aim point is the
	# middle of the parking rectangle, including while backing into it.
	var box := Rect2(PAD,125,168,183)
	var center := box.get_center()
	panel(box,GLASS,16,RIM)
	var delta := clampf(sim.s-135,-4.4,4.4)
	var spot := center+Vector2(52,delta*10)
	panel(Rect2(spot-Vector2(17,40),Vector2(34,80)),Color("c2ff4933"),3,LIME)
	line(spot-Vector2(14,0),spot+Vector2(14,0),LIME,1.0)
	draw_set_transform(center+Vector2(52+(sim.x-6.22)*10,0),sim.yaw)
	panel(Rect2(-10,-22,20,44),WHITE,5)
	panel(Rect2(-8,-14,16,8),INK,2)
	panel(Rect2(-7,7,14,6),INK,2)
	draw_set_transform(Vector2.ZERO)

func steering_wheel() -> void:
	draw_set_transform(wheel,sim.steering*1.22)
	var o := Vector2.ZERO
	draw_circle(o,122,Color("0309123c"),true,-1,true)
	for pair in [[111,34,Color("090c11")],[111,28,Color("343d48")],[110,22,Color("171e27")]]:
		draw_circle(o,pair[0],pair[2],false,pair[1],true)
	draw_arc(o,119,3.5,5.9,64,Color("79818b"),2.5,true)
	draw_arc(o,110,-PI/2-0.058,-PI/2+0.058,8,LIME,28,true)
	for k in [-1,1]:
		var a := Vector2(k*110,-17)
		line(Vector2(k*26,12),a,Color("080b0f"),44)
		line(Vector2(k*26,12),a,Color("65707f"),32)
		line(Vector2(k*26,10),a,Color("1c222c"),25)
		line(Vector2(k*61,2),Vector2(k*84,-6),Color("0b1015"),8)
		draw_arc(o,109,-0.34 if k>0 else PI-0.34,0.34 if k>0 else PI+0.34,12,Color("0b1017"),31,true)
		for j in 7:
			var v := Vector2(k,0).rotated((j-3)*0.07)
			line(v*102,v*116,Color("252b35"),1.4)
	line(Vector2(0,26),Vector2(0,110),Color("070b10"),36)
	line(Vector2(0,28),Vector2(0,105),Color("79828d"),25)
	line(Vector2(0,27),Vector2(0,103),Color("1a2028"),16)
	draw_circle(o,50,Color("070b0f"),true,-1,true)
	draw_circle(o,45,Color("252d36"),true,-1,true)
	draw_circle(o,43,Color("171c23"),true,-1,true)
	for k in [-1,1]:
		line(Vector2(k*18,-6),Vector2(0,8),LIME,5)
	draw_set_transform(Vector2.ZERO)

func pedal(rect: Rect2, held: bool, throttle: bool) -> void:
	var center := rect.get_center()+Vector2(0,5 if held else 0)
	draw_set_transform(center,0.105 if throttle else -0.08)
	var sz := Vector2(90,170) if throttle else Vector2(98,110)
	var box := Rect2(-sz/2,sz)
	var metal := LIME if throttle else Color("ccd3d8")
	if held:
		metal = WHITE if throttle else ALERT
	panel(box.grow(6),Color("080c12ca"),24,RIM)
	panel(box,metal.darkened(0.43),18)
	box.size.y -= 5 if not held else 1
	panel(box,metal,18,Color("ffffff8a"))
	if throttle:
		for i in 4:
			panel(Rect2(-28+i*16,-38,8,98),INK,4)
		for j in 2:
			for k in [-1,1]:
				line(Vector2(0,-65+j*10),Vector2(12*k,-57+j*10),INK,3)
	else:
		for i in 5:
			panel(Rect2(-35,-35+i*15,70,8),INK,4)
	draw_set_transform(Vector2.ZERO)

func speed_panel() -> void:
	var x := w/2
	var y := h-21
	panel(Rect2(x-119,y-78,238,78),GLASS,19,RIM)
	var km := roundi(absf(sim.speed)*3.6)
	label("%03d" % km,x+11,y-22,58,WHITE,true,1)
	label("KM/H",x+25,y-25,19,LIME,true)
	for i in 18:
		var tint := Color("475360")
		if i <= sim.rpm()*17:
			tint = LIME if i<15 else ALERT
		draw_rect(Rect2(x-97+i*11,y-13,8,4),tint)

func dash() -> void:
	var mid := w/2
	var y := h*0.645
	for k in [-1,1]:
		var edge: float = mid+k*mid
		poly([Vector2(edge,0),Vector2(edge-k*108,0),Vector2(edge-k*20,y),Vector2(edge,y)],INK)
		line(Vector2(edge-k*108,0),Vector2(edge-k*20,y),Color("535766"),8)
	# Bonnet and cockpit coaming
	poly([Vector2(0,y),Vector2(w*0.21,y-40),Vector2(w*0.8,y-40),Vector2(w,y),
		Vector2(w,h),Vector2(0,h)],Vehicle.PALETTE[game.paint])
	panel(Rect2(-12,y-20,w+24,h),Color("34373e"),52)
	panel(Rect2(-12,y+12,w+24,h),Color("191d22"),38)
	for i in 21:
		line(Vector2(60+i*20,y-7),Vector2(60+i*20+10,y-7),Color("696568"),1)
	for k in [-1,1]:
		var vx: float = mid+k*w*0.32
		panel(Rect2(vx-94,y+34,188,75),INK,20,Color("93979b"))
		for j in 4:
			line(Vector2(vx-78,y+50+13*j),Vector2(vx+78,y+50+13*j),Color("515969"),4)
	panel(Rect2(mid-261,y-43,522,245),Color("41454a"),86)
	panel(Rect2(mid-254,y-37,508,240),INK,82)
	for k in [-1,1]:
		var center := Vector2(mid+k*127,y+64)
		draw_circle(center,87,Color("1b222b"),true,-1,true)
		draw_circle(center,85,Color("525965"),false,2,true)
		var value := absf(sim.speed)*3.6/200 if k<0 else sim.rpm()
		for i in 41:
			var v := Vector2.RIGHT.rotated(2.32+i*4.78/40)
			var col := ALERT if i>=34 and k>0 else WHITE
			line(center+v*76,center+v*(65 if i%5==0 else 72),col,2 if i%5==0 else 1)
			if i%5==0:
				var at := center+v*52
				label(str(i*5 if k<0 else int(i/5.0)),at.x,at.y+5,12,col,false,0.5)
		line(center,center+Vector2.RIGHT.rotated(2.32+value*4.78)*71,LIME,3.5)
		draw_circle(center,8,Color("05080c"))
		label("KM/H" if k<0 else "RPM × 1K",center.x,center.y+36,12,MUTED,false,0.5)
	label("R" if sim.reverse else "D",mid,y+57,32,LIME,true,0.5)
	label("%d%%" % int(sim.fuel*100),mid,y+81,14,WHITE,false,0.5)

func button(id: String, box: Rect2, caption: String, active := false) -> void:
	actions[id] = box
	panel(box,LIME if active else Color("232e3b"),12,RIM)
	label(caption,box.get_center().x,box.get_center().y+9,26,INK if active else WHITE,true,0.5)

func menu() -> void:
	draw_rect(Rect2(0,0,w,h),Color("070d17ad"))
	var x := w/2
	var y := h/2
	if page == "routes":
		panel(Rect2(x-505,y-300,1010,600),GLASS,24,RIM)
		label("CHOOSE YOUR DRIVE",x-465,y-224,48,WHITE,true)
		button("back",Rect2(x+353,y-264,112,48),"BACK")
		button("route9",Rect2(x+128,y-264,212,48),"2P   /   PASS & PLAY",true)
		for i in Drive.DUEL:
			var row: Array = Drive.MODES[i]
			var box := Rect2(x-465+i%3*316,y-182+int(i/3.0)*150,298,134)
			var p := box.position
			var selected := sim.mode == i
			actions["route"+str(i)] = box
			panel(box,Color("243638") if selected else Color("1c2531"),14,LIME if selected else RIM)
			label("%02d" % (i+1),p.x+18,p.y+29,19,LIME,true)
			var dist := str(row[2])+" M" if row[2] else "∞"
			if game.best.has(i):
				dist = "BEST   %.1f S" % game.best[i]
			label(dist,p.x+279,p.y+29,16,MUTED,false,1)
			label(row[0].to_upper(),p.x+18,p.y+75,34,WHITE,true)
			label(row[1],p.x+18,p.y+110,17,MUTED)
	elif page in ["handoff","duel_result"]:
		var swap := page == "handoff"
		var title := "DRIVER 1 WINS" if game.first_time < sim.elapsed else "DRIVER 2 WINS"
		if is_equal_approx(game.first_time,sim.elapsed):
			title = "DEAD HEAT"
		panel(Rect2(x-310,y-202,620,404),GLASS,24,RIM)
		label("800 M    /    PASS & PLAY",x,y-142,20,LIME,true,0.5)
		label("PASS TO DRIVER 2" if swap else title,x,y-69,50,WHITE,true,0.5)
		var times := "Driver 1    %.2f s" % game.first_time
		if not swap:
			times += "        Driver 2    %.2f s" % sim.elapsed
		label(times,x,y-24,24,MUTED,false,0.5)
		button("handoff" if swap else "again",Rect2(x-240,y+14,480,62),"START SECOND RUN" if swap else "REMATCH",true)
		button("routes",Rect2(x-240,y+90,480,62),"MISSIONS")
	elif page == "garage":
		panel(Rect2(x-343,y-265,686,530),GLASS,25,RIM)
		label("GARAGE",x-300,y-187,46,WHITE,true)
		label("%d CR" % game.credits,x+300,y-188,32,LIME,true,1)
		label("PAINT",x-300,y-131,17,MUTED)
		for i in Vehicle.PALETTE.size():
			var box := Rect2(x-300+102*i,y-113,87,57)
			actions["paint"+str(i)] = box
			if i == game.paint:
				panel(box.grow(4),WHITE,14)
			panel(box,Vehicle.PALETTE[i],12)
		label("Condition   %d%%" % sim.condition,x-299,y+11,24)
		button("service",Rect2(x+26,y-27,274,55),"SERVICE   /   50 CR")
		label("Engine   %d / 3" % sim.upgrade,x-299,y+90,24)
		button("upgrade",Rect2(x+26,y+53,274,55),"UPGRADE   /   200 CR" if sim.upgrade<3 else "MAX LEVEL")
		button("back",Rect2(x-300,y+159,600,63),"DONE",true)
	else:
		var result := page == "result"
		panel(Rect2(x-286,y-278,572,556),GLASS,24,RIM)
		label("DOCTRATE   /   DRIVING",x,y-219,20,LIME,true,0.5)
		label(sim.result.to_upper() if result else "PAUSED",x,y-149,53,ALERT if result and not sim.won else WHITE,true,0.5)
		var text := "%s    •    %d CR" % [Drive.MODES[sim.mode][0],game.credits]
		if result:
			text = "%.1f s     /     +%d CR     /     %d%% condition" % [sim.elapsed,sim.reward,sim.condition]
		label(text,x,y-106,20,MUTED,false,0.5)
		button("again" if result else "resume",Rect2(x-234,y-75,468,64),"DRIVE AGAIN" if result else "RESUME",true)
		button("routes",Rect2(x-234,y+5,468,60),"MISSIONS")
		button("garage",Rect2(x-234,y+81,226,60),"GARAGE")
		button("quality" if result else "again",Rect2(x+8,y+81,226,60),("VIDEO   /   "+["LOW","MID","HIGH"][game.quality]) if result else "RESTART")
		if not result:
			button("quality",Rect2(x-234,y+157,468,60),"GRAPHICS   /   "+["LOW","MEDIUM","HIGH"][game.quality])
		else:
			label("Credits and best times saved on this device",x,y+203,17,MUTED,false,0.5)

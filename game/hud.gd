extends Control

const Drive = preload("res://game/drive.gd")
const DeviceTier = preload("res://game/device_tier.gd")
const CitySim = preload("res://game/city_sim.gd")
const DrCars = preload("res://game/dr_cars.gd")
const DrEconomy = preload("res://game/dr_economy.gd")
const DrSave = preload("res://game/dr_save.gd")
const DrMission = preload("res://game/dr_mission.gd")
const DrSession = preload("res://game/dr_session.gd")
const Vehicle = preload("res://game/vehicle.gd")

const MISSION_CATALOG := [
	["Highway",      "Dr. Driving straight run",    "CITY GRID",    true],
	["City Turn",    "4-way junctions & signals",   "CITY GRID",    true],
	["Lane Drive",   "Lane sub-missions (12×)",     "CITY GRID",    true],
	["Parking",      "Yellow bay • Shift to P",     "CITY GRID",    true],
	["Fuel Saver",   "Limited 100 fuel • Coast",    "CANYON GRID",  true],
	["Speed Rush",   "Fast junction sprint",        "NIGHT GRID",   true],
	["Time Trial",   "Beat 45s ghost sprint",       "CANYON GRID",  true],
	["Heavy Haul",   "Heavy truck wide turns",      "CANYON GRID",  true],
	["Hot Pursuit",  "Shake patrol on turns",       "NIGHT GRID",   true],
	["VIP Escort",   "Smooth turns & comfort",      "CITY GRID",    true],
	["Free Drive",   "Endless 2D city grid",        "CITY GRID",    true],
	["2P Duel",      "Pass & play ghost duel",      "CITY GRID",    true],
	["Broken Brake", "No foot brake! Shift N",      "CITY GRID",    true],
	["Drift King",   "Drift > 40 m then finish",    "NIGHT GRID",   true],
]

const RATING_CLASS_NAMES := ["ROOKIE", "BRONZE", "SILVER", "GOLD", "PLATINUM", "DIAMOND", "MASTER"]
const TITLE = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
const TYPE = preload("res://assets/Barlow-SemiBold.ttf")

const LIME := Color("c2ff49")
const CYAN := Color("38bdf8")
const AMBER := Color("fbbf24")
const INK := Color("080d14")
const GLASS := Color("0a111ce6")
const PANEL := Color("141e2ce8")
const MUTED := Color("a9bbd0")
const ALERT := Color("ff5238")
const WHITE := Color.WHITE
const RIM := Color("ffffff3c")
const SPECULAR := Color("ffffff26")
const PAD := 26.0

var game
var sim: Drive
var page := "title"
var parent_page := "title"
var page_stack: Array[String] = []
var previous_result := "result"
var garage_tab := 0 # 0 Cars (28), 1 Style, 2 Upgrade (6×10), 3 Store & Repair
var settings_tab := 0 # 0 Display, 1 Controls, 2 Audio, 3 Gameplay
var confirm_reset := false

# Touch / wheel controls state (±540° lock-to-lock like Dr. Driving)
var gas := false
var brake := false
var hbrake := false
var nitro_held := false
var steer := 0.0
var wheel_angle_deg := 0.0
var wheel_held := false
var _wheel_last_deg := 0.0
var _wheel_center_tap := false
var fingers := {}
var actions := {}
var sliders := {}
var active_slider := ""
var active_slider_id := -999
var styles := {}
var w := 1280.0
var h := 720.0

var wheel := Vector2.ZERO
var garage_drag_id := -999
var garage_drag_x := 0.0

var pedal_a: Rect2
var pedal_b: Rect2
var btn_left: Rect2
var btn_right: Rect2

var toast := ""
var toast_until := 0
var pop_msg := ""
var pop_col := LIME
var pop_until := 0

var _rain_drops := []

func setup(owner_game) -> void:
	game = owner_game
	sim = game.sim
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	_rain_drops.clear()
	for _i in 30:
		_rain_drops.append(Vector3(rng.randf(), rng.randf(), rng.randf_range(0.35, 0.95)))
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(layout)
	layout()

func _cb(col: Color) -> Color:
	var cb: int = int(game.colorblind) if game else 0
	if cb == 0:
		return col
	if col.is_equal_approx(ALERT):
		return Color("e66101") if cb in [1, 2] else Color("dc267f")
	if col.is_equal_approx(LIME):
		return Color("60a5fa") if cb in [1, 2] else Color("38bdf8")
	if col.is_equal_approx(Color("22c55e")):
		return Color("38bdf8") if cb in [1, 2] else Color("2dd4bf")
	return col

func _device_tag() -> String:
	if not OS.has_feature("mobile"):
		return "DESKTOP • GLES3"
	var m := OS.get_model_name().strip_edges().to_upper()
	if m.is_empty():
		return "ANDROID • GLES3"
	return m.substr(0, 18)

func _gui_zoom() -> float:
	if not game or game.city_sim == null:
		return 1.0
	return [1.08, 1.0, 0.92][clampi(int(game.city_sim.dr_save.gui_size), 0, 2)]

func layout() -> void:
	w = size.x
	h = size.y
	var lh: bool = bool(game.left_handed) if game else false
	if game and game.city_sim != null:
		lh = game.city_sim.dr_save.left_wheel
	if not lh:
		wheel = Vector2(158.0, h - 144.0)
		btn_left = Rect2(PAD, h - 186.0, 114.0, 126.0)
		btn_right = Rect2(PAD + 132.0, h - 186.0, 114.0, 126.0)
		pedal_a = Rect2(w - 128.0, h - 216.0, 106.0, 194.0)
		pedal_b = Rect2(w - 252.0, h - 168.0, 108.0, 146.0)
	else:
		wheel = Vector2(w - 158.0, h - 144.0)
		btn_left = Rect2(w - PAD - 246.0, h - 186.0, 114.0, 126.0)
		btn_right = Rect2(w - PAD - 114.0, h - 186.0, 114.0, 126.0)
		pedal_a = Rect2(22.0, h - 216.0, 106.0, 194.0)
		pedal_b = Rect2(144.0, h - 168.0, 108.0, 146.0)

func release() -> void:
	fingers.clear()
	gas = false
	brake = false
	hbrake = false
	nitro_held = false
	steer = 0.0
	wheel_held = false
	wheel_angle_deg = 0.0
	_wheel_center_tap = false
	garage_drag_id = -999
	active_slider = ""
	active_slider_id = -999

func open(next: String) -> void:
	var was_garage := page == "garage"
	if next in ["routes", "garage", "settings", "badges"] and page != next:
		if page in ["title", "pause", "result", "handoff", "duel_result", "routes", "garage", "settings", "badges"]:
			if page_stack.is_empty() or page_stack[page_stack.size() - 1] != page:
				page_stack.append(page)
			parent_page = page
	elif next in ["title", ""]:
		page_stack.clear()
	release()
	page = next
	if page in ["handoff", "duel_result", "result"]:
		previous_result = next
	if page != "settings":
		confirm_reset = false
	if page == "garage":
		game.garage_car = clampi(int(game.city_sim.car_id), 0, DrCars.PLAYER_CARS - 1)
	if page == "badges":
		game.backfill_badges()
	actions.clear()
	sliders.clear()
	layout()
	if was_garage or page == "garage":
		game.apply_showroom_env()
		game.rebuild_player_mesh()
	game.save_profile()
	queue_redraw()

func back() -> void:
	match page:
		"title": pass
		"": open("pause")
		"pause":
			open("")
			if game.city_sim.result.is_empty() and game.city_sim.started:
				game.start_countdown(1.55)
		"result", "handoff", "duel_result": open("routes")
		"garage", "settings", "routes", "badges":
			var target := ""
			while not page_stack.is_empty():
				var popped: String = page_stack.pop_back()
				if popped != page:
					target = popped
					break
			if target.is_empty():
				target = parent_page if parent_page != page else ("title" if not game.city_sim.started else "pause")
			var was_g := (page == "garage")
			release()
			page = target
			if page != "settings":
				confirm_reset = false
			actions.clear()
			sliders.clear()
			layout()
			if was_g or page == "garage":
				game.apply_showroom_env()
				game.rebuild_player_mesh()
			game.save_profile()
			queue_redraw()
		_: open("pause" if game.city_sim.result.is_empty() else previous_result)

func tell(message: String) -> void:
	toast = message
	toast_until = Time.get_ticks_msec() + 1850

func popup(message: String, col := LIME) -> void:
	pop_msg = message
	pop_col = _cb(col)
	pop_until = Time.get_ticks_msec() + 1450

func _ca(col: Color) -> Color:
	var a: float = clampf(float(game.control_opacity), 0.55, 1.0) if game else 1.0
	return Color(col.r, col.g, col.b, col.a * a)

func _apply_slider(sid: String, px: float) -> void:
	if not sliders.has(sid):
		return
	var sdef: Dictionary = sliders[sid]
	var r: Rect2 = sdef.rect
	var frac := clampf((px - r.position.x) / maxf(1.0, r.size.x), 0.0, 1.0)
	var v: float = lerpf(float(sdef.min), float(sdef.max), frac)
	match sid:
		"sld_opacity":
			game.control_opacity = v
		"sld_master":
			game.sound.master_vol = v
			game.sound.apply_volumes()
		"sld_music":
			game.sound.music_vol = v
			game.sound.apply_volumes()
		"sld_engine":
			game.sound.engine_vol = v
			game.sound.apply_volumes()
		"sld_sfx":
			game.sound.sfx_vol = v
			game.sound.apply_volumes()
		"sld_ambience":
			game.sound.ambience_vol = v
			game.sound.apply_volumes()
		"sld_ui":
			game.sound.ui_vol = v
			game.sound.apply_volumes()

func _browse_garage_car(delta: int) -> void:
	game.garage_car = posmod(int(game.garage_car) + delta, DrCars.PLAYER_CARS)
	game.rebuild_player_mesh(game.garage_car)

func _garage_select_or_act(cid: int) -> void:
	var ds: DrSave = game.city_sim.dr_save
	if DrEconomy.owns_or_rents(ds, cid):
		game.city_sim.car_id = cid
		game.sync_career_to_city()
		game.rebuild_player_mesh(cid)
		game.save_profile()
		tell("EQUIPPED %s" % str(DrCars.car(cid)["name"]))
	elif cid < DrCars.PURCHASABLE_CARS:
		var err: String = DrEconomy.buy_car(ds, cid)
		if err.is_empty():
			game.city_sim.car_id = cid
			game.sync_career_to_city()
			game.rebuild_player_mesh(cid)
			game.save_profile()
			tell("PURCHASED %s!" % str(DrCars.car(cid)["name"]))
		else:
			var kind: String = DrCars.price_kind(cid)
			tell("NEED %d %s" % [DrCars.price_amount(cid), "GOLD" if kind == "gold" else "COINS"])
	else:
		var err_r: String = DrEconomy.rent_car(ds, cid)
		if err_r.is_empty():
			game.city_sim.car_id = cid
			game.sync_career_to_city()
			game.rebuild_player_mesh(cid)
			game.save_profile()
			tell("RENTED %s (30 KM)!" % str(DrCars.car(cid)["name"]))
		else:
			tell("NEED %d GOLD TO RENT" % DrCars.price_amount(cid))

func act(id: String) -> void:
	game.sound.ui_click()
	var cs: CitySim = game.city_sim
	var ds: DrSave = cs.dr_save
	match id:
		"play":
			game.begin(game.active_slot if game.active_slot >= 0 else 0)
		"daily":
			game.begin(game.daily_mode())
		"resume":
			open("")
			if cs.result.is_empty() and cs.started:
				game.start_countdown(1.55)
		"back": back()
		"title": open("title")
		"routes", "garage", "pause", "settings", "badges": open(id)
		"again": game.begin(game.active_slot)
		"next_mode":
			var nxt: int = int(game.active_slot) + 1
			while nxt in [10, 11]:
				nxt += 1
			if nxt >= MISSION_CATALOG.size():
				nxt = 0
			game.begin(nxt)
		"handoff": game.begin(11, true)
		"camera":
			game.set_cam_mode(game.cam_mode + 1)
			game.hints_done["cam"] = true
			tell(["NEAR CHASE", "DRIVER'S SEAT", "FAR CHASE"][game.cam_mode])
		"lights":
			cs.headlights = not cs.headlights
			sim.headlights = cs.headlights
			tell("HEADLIGHTS ON" if cs.headlights else "HEADLIGHTS OFF")
		"sig_l":
			cs.toggle_signal(-1)
		"sig_r":
			cs.toggle_signal(1)
		"hazard":
			cs.toggle_hazard()
			tell("HAZARDS ON" if not cs.emergency else "HAZARDS OFF")
		"horn":
			cs.honk()
		"mirror_b":
			cs.toggle_mirror("back")
		"mirror_l":
			cs.toggle_mirror("left")
		"mirror_r":
			cs.toggle_mirror("right")
		"shift":
			cs.cycle_prnd()
		"gear_up":
			cs.shift_up()
		"gear_down":
			cs.shift_down()
		"car_prev":
			_browse_garage_car(-1)
		"car_next":
			_browse_garage_car(1)
		"buy_car", "rent_car", "select_car":
			_garage_select_or_act(int(game.garage_car))
		"repair_car":
			var rc_res: Dictionary = DrEconomy.repair_car(ds, int(game.garage_car))
			if bool(rc_res["ok"]):
				game.sync_career_to_city()
				game.apply_player_style()
				game.save_profile()
				tell("REPAIRED (-%d COIN)" % int(rc_res["cost"]))
			else:
				var e_str: String = str(rc_res["error"])
				if e_str == "NothingToRepair":
					tell("NO NEED TO REPAIR")
				else:
					tell("NEED %d COIN" % int(rc_res["cost"]))
		"quality":
			game.cycle_quality()
		"fps_cap":
			game.cycle_fps_cap()
		"vsync":
			game.vsync_enabled = not game.vsync_enabled
			game.apply_display_pacing()
			game.save_profile()
		"control_mode":
			game.control_mode = (game.control_mode + 1) % 3
			ds.accel_disabled = (game.control_mode != 2)
			release()
			game.save_profile()
		"left_handed":
			ds.left_wheel = not ds.left_wheel
			game.left_handed = ds.left_wheel
			layout()
			game.save_profile()
		"wheel_sens":
			ds.wheel_sensitivity += 1
			if ds.wheel_sensitivity > 4:
				ds.wheel_sensitivity = -4
			game.save_profile()
		"right_driver":
			ds.right_driver = not ds.right_driver
			game.save_profile()
		"show_yard":
			ds.show_yard = not ds.show_yard
			game.save_profile()
		"gui_size":
			ds.gui_size = (ds.gui_size + 1) % 3
			layout()
			game.save_profile()
		"music_toggle":
			ds.music_disabled = not ds.music_disabled
			game.sound.music_muted = ds.music_disabled
			game.sound.apply_volumes()
			game.save_profile()
		"sound_toggle":
			ds.sound_disabled = not ds.sound_disabled
			game.sound.sfx_muted = ds.sound_disabled
			game.sound.apply_volumes()
			game.save_profile()
		"control_opacity":
			var steps := [0.60, 0.75, 0.90, 1.0]
			var next_o := 0.60
			for st_v in steps:
				if float(st_v) > float(game.control_opacity) + 0.04:
					next_o = float(st_v)
					break
			game.control_opacity = next_o
			game.save_profile()
		"manual_gear":
			sim.manual_gear = not sim.manual_gear
			game.sync_career_to_city()
			game.save_profile()
		"park_stage":
			sim.park_stage = (sim.park_stage + 1) % 3
			game.city_sim.park_stage = sim.park_stage
			tell("PARKING: " + ["PULL-IN", "REVERSE IN [R]", "PARALLEL"][sim.park_stage])
			game.save_profile()
		"difficulty":
			sim.difficulty = (sim.difficulty + 1) % 3
			game.sync_career_to_city()
			game.save_profile()
		"weather":
			sim.weather = (sim.weather + 1) % 2
			game.sync_career_to_city()
			game.rain_amt = 1.0 if sim.weather == 1 else 0.0
			game.save_profile()
		"show_fps":
			game.show_fps = not game.show_fps
			game.save_profile()
		"shake_scale":
			var s_steps := [0.0, 0.5, 1.0]
			var next_s := 0.0
			for sv in s_steps:
				if float(sv) > float(game.shake_scale) + 0.1:
					next_s = float(sv)
					break
			game.shake_scale = next_s
			game.save_profile()
		"reduce_flash":
			game.reduce_flash = not game.reduce_flash
			game.save_profile()
		"colorblind":
			game.colorblind = (game.colorblind + 1) % 4
			game.save_profile()
		"mute_all":
			game.sound.muted = not game.sound.muted
			game.sound.apply_volumes()
			game.save_profile()
		"showroom_env":
			game.showroom_env = (game.showroom_env + 1) % 4
			game.apply_showroom_env()
			game.save_profile()
		"calibrate_tilt":
			if OS.has_feature("mobile"):
				game.tilt_offset = Input.get_accelerometer().y
				game.save_profile()
				tell("TILT CENTERED")
		"traffic_density":
			sim.traffic_density = (sim.traffic_density + 1) % 3
			game.sync_career_to_city()
			game.save_profile()
		"free_biome":
			game.free_biome = (game.free_biome + 1) % Drive.BIOMES.size()
			game.save_profile()
		"haptics":
			game.haptics = not game.haptics
			game.save_profile()
		"reset_profile":
			if not confirm_reset:
				confirm_reset = true
				tell("TAP AGAIN TO RESET SAVE")
			else:
				game.reset_profile()
				confirm_reset = false
				tell("PROFILE RESET")
		"stripe":
			game.stripe = not game.stripe
			game.apply_player_style()
			game.save_profile()
		"plate_cycle":
			game.plate_idx = (game.plate_idx + 1) % Vehicle.PLATE_PRESETS.size()
			game.apply_player_style()
			game.save_profile()
		_:
			if id.begins_with("gtab"):
				garage_tab = id.trim_prefix("gtab").to_int()
			elif id.begins_with("stab"):
				settings_tab = id.trim_prefix("stab").to_int()
			elif id.begins_with("route"):
				var mid := id.trim_prefix("route").to_int()
				game.begin(mid)
			elif id.begins_with("prnd_"):
				cs.set_gear(id.trim_prefix("prnd_").to_int())
			elif id.begins_with("paint"):
				game.paint = clampi(id.trim_prefix("paint").to_int(), 0, Vehicle.PALETTE.size() - 1)
				game.apply_player_style()
				game.save_profile()
			elif id.begins_with("rim"):
				game.rim = clampi(id.trim_prefix("rim").to_int(), 0, Vehicle.RIM_PALETTE.size() - 1)
				game.rebuild_player_mesh()
				game.save_profile()
			elif id.begins_with("uglow"):
				game.underglow = clampi(id.trim_prefix("uglow").to_int(), 0, Vehicle.UNDERGLOW_PALETTE.size() - 1)
				game.apply_player_style()
				game.save_profile()
			elif id.begins_with("upg_"):
				var ab := id.trim_prefix("upg_").to_int()
				var gc := int(game.garage_car)
				var uerr: String = DrEconomy.upgrade_car(ds, gc, ab)
				if uerr.is_empty():
					game.sync_career_to_city()
					game.apply_player_style()
					game.save_profile()
					tell("%s +%d! (REPAIRED)" % [DrCars.ABILITY_NAMES[ab].to_upper(), int(ds.upgrade[gc][ab])])
				elif uerr == "LowDriverLevel":
					tell("NEED DRIVER LV %d" % (int(ds.upgrade[gc][ab]) + 1))
				elif uerr == "MaxUpgrade":
					tell("MAX LEVEL (10)")
				elif uerr == "NotEnough":
					var cost_u: int = DrEconomy.upgrade_cost(ds, gc, ab)
					tell("NEED %d COIN" % cost_u)
				else:
					tell("BUY OR RENT CAR FIRST")
			elif id.begins_with("store_ex_"):
				var ei := clampi(id.trim_prefix("store_ex_").to_int(), 0, DrEconomy.EXCHANGE_RATES.size() - 1)
				var pair: Array = DrEconomy.EXCHANGE_RATES[ei]
				var ex_err: String = DrEconomy.buy_coin(ds, int(pair[0]), int(pair[1]))
				if ex_err.is_empty():
					game.sync_career_to_city()
					game.save_profile()
					tell("+%d COINS!" % int(pair[0]))
				else:
					tell("NEED %d GOLD" % int(pair[1]))
			elif id.begins_with("vol_"):
				_cycle_vol(id.trim_prefix("vol_"))

func _cycle_vol(bus: String) -> void:
	var steps := [0.0, 0.35, 0.70, 1.0]
	var cur: float = game.sound.master_vol
	if bus == "music": cur = game.sound.music_vol
	elif bus == "engine": cur = game.sound.engine_vol
	elif bus == "sfx": cur = game.sound.sfx_vol
	elif bus == "ambience": cur = game.sound.ambience_vol
	elif bus == "ui": cur = game.sound.ui_vol
	var next_v := 0.0
	for sv in steps:
		if float(sv) > cur + 0.05:
			next_v = float(sv)
			break
	if bus == "master": game.sound.master_vol = next_v
	elif bus == "music": game.sound.music_vol = next_v
	elif bus == "engine": game.sound.engine_vol = next_v
	elif bus == "sfx": game.sound.sfx_vol = next_v
	elif bus == "ambience": game.sound.ambience_vol = next_v
	else: game.sound.ui_vol = next_v
	game.sound.apply_volumes()
	game.save_profile()

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE, KEY_P: back()
			KEY_SPACE:
				if page == "": act("horn")
				elif page == "title": act("play")
			KEY_H:
				if page == "": act("hazard")
			KEY_R:
				if page in ["", "pause", "result", "duel_result"]: act("again")
			KEY_M:
				if page != "routes": open("routes")
				else: back()
			KEY_C:
				if page == "": act("camera")
			KEY_L:
				if page == "": act("lights")
			KEY_Q:
				if page == "": act("sig_l")
			KEY_E:
				if page == "": act("sig_r")
			KEY_B:
				if page == "": act("mirror_b")
			KEY_Z:
				if page == "": act("mirror_l")
			KEY_X:
				if page == "": act("mirror_r")
			KEY_G:
				if page == "": act("shift")
			KEY_1:
				if page == "": game.city_sim.set_gear(CitySim.GEAR_P)
			KEY_2:
				if page == "": game.city_sim.set_gear(CitySim.GEAR_R)
			KEY_3:
				if page == "": game.city_sim.set_gear(CitySim.GEAR_N)
			KEY_4:
				if page == "": game.city_sim.set_gear(CitySim.GEAR_D)
			KEY_LEFT:
				if page == "garage" and garage_tab == 0: act("car_prev")
			KEY_RIGHT:
				if page == "garage" and garage_tab == 0: act("car_next")
			KEY_BRACKETRIGHT:
				if page == "" and sim.manual_gear: act("gear_up")
			KEY_BRACKETLEFT:
				if page == "" and sim.manual_gear: act("gear_down")
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		pointer(event.index, event.position, event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer(-1, event.position, event.pressed)
	elif event is InputEventMouseMotion:
		drag(-1, event.position)

func pointer(id: int, p: Vector2, down: bool) -> void:
	if not down:
		if id == active_slider_id:
			active_slider = ""
			active_slider_id = -999
			game.save_profile()
		if id == garage_drag_id:
			garage_drag_id = -999
		if fingers.get(id, "") == "wheel":
			wheel_held = false
			steer = 0.0
			_wheel_center_tap = false
		elif fingers.get(id, "") in ["left", "right"]:
			steer = 0.0
		fingers.erase(id)
		var vals := fingers.values()
		gas = vals.has("gas")
		brake = vals.has("brake")
		if vals.has("left"): steer = -1.0
		elif vals.has("right"): steer = 1.0
		return

	for sid in sliders:
		var sr: Rect2 = sliders[sid].rect
		if sr.grow(10.0).has_point(p):
			active_slider = sid
			active_slider_id = id
			_apply_slider(sid, p.x)
			return

	for key in actions:
		if actions[key].has_point(p):
			act(key)
			return

	if page == "garage" and p.y < h * 0.62:
		garage_drag_id = id
		garage_drag_x = p.x
		return
	if page != "":
		return

	var wrad := 136.0 * _gui_zoom()
	if game.control_mode == 0 and wheel.distance_to(p) < wrad and not fingers.values().has("wheel"):
		if wheel.distance_to(p) < 28.0 * _gui_zoom():
			_wheel_center_tap = true
			act("horn")
			return
		fingers[id] = "wheel"
		wheel_held = true
		_wheel_last_deg = fposmod(rad_to_deg(atan2(p.y - wheel.y, p.x - wheel.x)), 360.0)
	elif game.control_mode == 1 and btn_left.has_point(p):
		fingers[id] = "left"
		steer = -1.0
	elif game.control_mode == 1 and btn_right.has_point(p):
		fingers[id] = "right"
		steer = 1.0
	elif pedal_a.has_point(p):
		fingers[id] = "gas"
		gas = true
	elif pedal_b.has_point(p):
		fingers[id] = "brake"
		brake = true

func drag(id: int, p: Vector2) -> void:
	if id == active_slider_id and not active_slider.is_empty():
		_apply_slider(active_slider, p.x)
		return
	if id == garage_drag_id and page == "garage":
		game.orbit_angle -= (p.x - garage_drag_x) * 0.0085
		garage_drag_x = p.x
		return
	if fingers.get(id, "") == "wheel":
		var dist_w: float = wheel.distance_to(p)
		if dist_w > 6.0 and dist_w < 210.0 * _gui_zoom():
			var fa: float = fposmod(rad_to_deg(atan2(p.y - wheel.y, p.x - wheel.x)), 360.0)
			var d: float = wrapf(fa - _wheel_last_deg, -180.0, 180.0)
			d = clampf(d, -50.0, 50.0)
			wheel_angle_deg = clampf(wheel_angle_deg + d, -DrSession.WHEEL_MAX, DrSession.WHEEL_MAX)
			_wheel_last_deg = fa
			steer = DrSession.steer_from_wheel(wheel_angle_deg, int(game.city_sim.dr_save.wheel_sensitivity))

func panel(box: Rect2, bg: Color, radius := 12, border := Color.TRANSPARENT, gloss := false) -> void:
	var key := "%s|%d|%s" % [bg, radius, border]
	if styles.size() > 160:
		styles.clear()
	if not styles.has(key):
		var st := StyleBoxFlat.new()
		st.bg_color = bg
		st.set_corner_radius_all(radius)
		st.border_color = border
		st.set_border_width_all(1 if border.a > 0.0 else 0)
		styles[key] = st
	draw_style_box(styles[key], box)
	if gloss and box.size.x > 40.0 and box.size.y > 26.0:
		line(Vector2(box.position.x + radius, box.position.y + 1.5), Vector2(box.end.x - radius, box.position.y + 1.5), SPECULAR, 1.0)

func label(msg: String, x: float, y: float, sz: int, col := WHITE, bold := false, align := 0.0) -> void:
	var font: Font = TITLE if bold else TYPE
	var px := x - align * font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	draw_string(font, Vector2(px, y), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)

func line(a: Vector2, b: Vector2, col: Color, thickness := 2.0) -> void:
	draw_line(a, b, col, thickness, true)

func poly(verts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(verts, col)

func star_shape(center: Vector2, r: float, filled: bool, fill_col := LIME) -> void:
	var fc := _cb(fill_col)
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + float(i) * TAU / 10.0
		var rr := r if i % 2 == 0 else r * 0.44
		pts.append(center + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, fc if filled else Color("3a4756"))

func _format_dist(m: int, mile_lim: int) -> String:
	var ds: DrSave = game.city_sim.dr_save
	if ds.show_yard:
		var y_v := int(float(m) * 1.093613)
		if y_v < mile_lim:
			return "%d yd" % y_v
		return "%d mi" % int(float(y_v) * 5.68e-4)
	if m < 10000:
		return "%d m" % m
	return "%d km" % int(float(m) * 0.001)

func _speed_unit_and_val(mps: float) -> Array:
	var yard: bool = game.city_sim.dr_save.show_yard
	if yard:
		return [roundi(absf(mps) * 2.236936), "MPH"]
	return [roundi(absf(mps) * 3.6), "KM/H"]

func _draw() -> void:
	if not game:
		return
	actions.clear()
	sliders.clear()
	if page == "" and game.cam_mode == 1:
		dash()
	if page != "":
		menu()
	else:
		driving()
	if page == "" and game.cam_flash > 0.02 and not game.reduce_flash:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.99, 0.92, game.cam_flash * 0.52))
	if Time.get_ticks_msec() < pop_until and page == "":
		var frac := clampf(float(pop_until - Time.get_ticks_msec()) / 1450.0, 0.0, 1.0)
		var py := h * 0.27 - (1.0 - frac) * 18.0
		panel(Rect2(w * 0.5 - 180, py - 24, 360, 44), Color(INK.r, INK.g, INK.b, 0.90 * frac), 22, Color(pop_col.r, pop_col.g, pop_col.b, frac), true)
		label(pop_msg, w * 0.5, py + 6, 19, Color(pop_col.r, pop_col.g, pop_col.b, frac), true, 0.5)
	if Time.get_ticks_msec() < toast_until:
		var ty := 198.0 if page == "" else 112.0
		panel(Rect2(w * 0.5 - 175, ty, 350, 38), Color(INK.r, INK.g, INK.b, 0.92), 19, RIM, true)
		label(toast, w * 0.5, ty + 26, 16, _cb(LIME), true, 0.5)

func driving() -> void:
	var cs: CitySim = game.city_sim
	var ds: DrSave = cs.dr_save
	var dw = cs.dr_world
	var sess: DrSession = cs.dr_session
	var lh: bool = ds.left_wheel
	var yard: bool = ds.show_yard
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)
	var kmh := absf(cs.speed) * 3.6

	# Subtle speed vignette & streaks
	if kmh > 95.0:
		var va := clampf((kmh - 95.0) / 80.0, 0.0, 1.0) * 0.22
		draw_rect(Rect2(0, 0, 34, h), Color(0, 0, 0, va))
		draw_rect(Rect2(w - 34, 0, 34, h), Color(0, 0, 0, va))
	if cs.mode == CitySim.M_PURSUIT:
		var prox := clampf(1.0 - cs.police_gap / 36.0, 0.0, 1.0)
		if prox > 0.08:
			var flash := sin(game.time_sec * 14.0)
			var pcol := Color(alert_c.r, alert_c.g, alert_c.b, prox * 0.24) if flash > 0.0 else Color(0.12, 0.45, 1.0, prox * 0.24)
			draw_rect(Rect2(0, 0, 22, h), pcol)
			draw_rect(Rect2(w - 22, 0, 22, h), pcol)
	if cs.impact > 0.55:
		draw_rect(Rect2(0, 0, w, h), Color(1.0, 0.14, 0.04, (cs.impact - 0.55) * 0.46))

	# Top-left mission card
	var slot_i := clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)
	var title: String = str(MISSION_CATALOG[slot_i][0]).to_upper()
	var sub: String = str(MISSION_CATALOG[slot_i][1])
	var remaining := "%d / %d" % [cs.blocks_passed, cs.blocks_for_mission]
	var prog := clampf(float(cs.blocks_passed) / maxf(1.0, float(cs.blocks_for_mission)), 0.04, 1.0)
	if cs.mode == CitySim.M_PARK:
		var d_p: float = Vector2(cs.wx, cs.wz).distance_to(cs.park_pos)
		remaining = _format_dist(int(d_p), 99999) if cs.parking_active else remaining
		var p_hint: String = ["Pull-in", "Reverse into bay", "Tight parallel"][clampi(cs.park_stage, 0, 2)]
		sub = "Change gear to P!" if cs.in_parking_lot else (("Bay: %s" % p_hint) if cs.parking_active else ("Follow turns • %s" % p_hint))
	elif cs.mode == CitySim.M_DRIFT:
		remaining = "%d / 40 m" % roundi(cs.drift_total)
		prog = clampf(cs.drift_total / 40.0, 0.04, 1.0)
		sub = "Drift chain: %d m" % roundi(cs.drift_chain) if cs.drift_active else "Drift 40m to open finish"
	elif cs.mode == CitySim.M_LANE:
		remaining = "%d / 12" % cs.sub_mission_count
		prog = clampf(float(cs.sub_mission_count) / 12.0, 0.04, 1.0)
		sub = "Follow highlighted lane"
	elif cs.mode == CitySim.M_FREE_CITY:
		remaining = Drive.BIOMES[cs.biome].name.to_upper().split(" ")[0]
		prog = 1.0
		sub = "Endless 2D city grid"
	elif cs.mode == CitySim.M_BROKEN_BRAKE:
		sub = "NO BRAKES! Shift N & steer"
	elif cs.mode == CitySim.M_FUEL:
		sub = "Fuel %d%% • %d%% cond." % [int(cs.fuel * 100), cs.condition]
	elif cs.mode == CitySim.M_VIP:
		sub = "Comfort %d%% • Smooth turns" % int(cs.comfort)
	elif cs.mode == CitySim.M_HEAVY:
		sub = "Cargo %d%% • Wide turns" % int(cs.cargo_hp)
	elif cs.mode == CitySim.M_PURSUIT:
		sub = "Patrol %d m • Shake them!" % int(cs.police_gap)
	elif cs.mode == CitySim.M_TIME_TRIAL:
		sub = "%.1fs / 45.0s sprint" % cs.elapsed
	else:
		sub = "%d Perfect • Cond %d%%" % [cs.perfect_turns, cs.condition]

	var route := Rect2(PAD, 22, 344, 86)
	actions["routes"] = route
	panel(route, GLASS, 14, RIM, true)
	panel(Rect2(PAD + 12, 36, 48, 48), accent, 10)
	var flag := Vector2(PAD + 26, 49)
	line(flag, flag + Vector2(0, 24), INK, 2.5)
	for i in 4:
		for j in 3:
			if (i + j) % 2 == 0:
				draw_rect(Rect2(flag.x + i * 5, flag.y + j * 5, 5, 5), INK)
	label(title, PAD + 74, 58, 26, WHITE, true)
	label(remaining, PAD + 326, 56, 17, accent, true, 1.0)
	label(sub, PAD + 74, 83, 13, MUTED)
	panel(Rect2(PAD + 12, 96, 318, 4), Color("334155"), 2)
	panel(Rect2(PAD + 12, 96, maxf(12.0, 318.0 * prog), 4), accent, 2)

	# Dr. Driving 3:00.00 countdown timer pill under top-left card
	var t_centi: int = maxi(0, int(18000.0 - cs.elapsed * 100.0))
	var t_min: int = int(t_centi / 6000)
	var t_rest: int = t_centi % 6000
	var t_box := Rect2(PAD, 116, 146, 32)
	panel(t_box, GLASS, 14, alert_c if t_centi < 2500 else RIM, true)
	label("%d:%02d.%02d" % [t_min, int(t_rest / 100), t_rest % 100], t_box.get_center().x, t_box.position.y + 22, 18, alert_c if t_centi < 2500 else WHITE, true, 0.5)

	# Top-left Coin/Gold compact counters
	var cg_box := Rect2(PAD + 154, 116, 190, 32)
	panel(cg_box, GLASS, 14, RIM, true)
	label("%d G" % ds.gold, cg_box.position.x + 14, cg_box.position.y + 22, 14, AMBER, true)
	label("%d CR" % ds.coin, cg_box.end.x - 14, cg_box.position.y + 22, 14, accent, true, 1.0)

	# 2P Duel distance gap readout
	if cs.mode == CitySim.M_DUEL and dw != null and dw.online:
		var gap_m: int = int((dw.player.mission_distance - dw.opponent.mission_distance) * 0.2) * 5
		if dw.travel_distance < 10.0:
			gap_m = 0
		var gap_u := "yd" if yard else "m"
		var gap_side := "AHEAD" if dw.player.mission_distance >= dw.opponent.mission_distance else "BEHIND"
		var gb := Rect2(PAD, 156, 196, 30)
		panel(gb, GLASS, 12, CYAN, true)
		label("%d %s %s" % [absi(gap_m), gap_u, gap_side], gb.get_center().x, gb.position.y + 21, 14, CYAN, true, 0.5)

	# Mirrors (touch-friendly labels on mobile; keyboard hints on desktop!)
	var is_mob := OS.has_feature("mobile")
	var in_rev: bool = (cs.gear_mode == CitySim.GEAR_R)
	var show_back: bool = (game.cam_mode != 1) or in_rev or sess.mirror_back
	var show_left: bool = (game.cam_mode == 1) and (in_rev or sess.mirror_left)
	var show_right: bool = (game.cam_mode == 1) and (in_rev or sess.mirror_right)
	if show_back:
		var mirror_box := Rect2(w * 0.5 - 168, 20, 336, 68)
		actions["mirror_b"] = mirror_box
		panel(mirror_box.grow(4), INK, 12, Color("64748b"))
		mirror_region(mirror_box, 0.20, 0.60)
	elif game.cam_mode == 1:
		var mt := Rect2(w * 0.5 - 56, 20, 112, 24)
		actions["mirror_b"] = mt
		panel(mt, GLASS, 10, RIM)
		label("REAR" if is_mob else "REAR [B]", mt.get_center().x, mt.position.y + 17, 11, MUTED, true, 0.5)
	if game.cam_mode == 1:
		for pair in [[-1, show_left, "mirror_l", "L" if is_mob else "L [Z]", 0.72], [1, show_right, "mirror_r", "R" if is_mob else "R [X]", 0.0]]:
			var k: int = int(pair[0])
			var wx := 28.0 if k < 0 else w - 188.0
			var wing := Rect2(wx, h * 0.61 - 122, 160, 78)
			if bool(pair[1]):
				actions[str(pair[2])] = wing
				var sx := wing.position.x - 16.0 if k < 0 else wing.end.x + 16.0
				line(Vector2(wing.get_center().x + k * 76.0, wing.end.y - 10.0), Vector2(sx, wing.end.y + 8.0), Color("161c24"), 10.0)
				panel(wing.grow(5), Color("161c24"), 14, Color("475569"))
				mirror_region(wing, float(pair[4]), 0.28)
			else:
				var tab_m := Rect2(wx + (0.0 if k < 0 else 86.0), h * 0.61 - 80, 74, 24)
				actions[str(pair[2])] = tab_m
				panel(tab_m, GLASS, 10, RIM)
				label(str(pair[3]), tab_m.get_center().x, tab_m.position.y + 17, 10, MUTED, true, 0.5)

	# Non-overlapping dynamic top-center stack: Mirror -> Turn Navigator -> Lane 1/2/3 Bar
	var top_stack_y := 98.0 if show_back else (52.0 if game.cam_mode == 1 else 22.0)
	var dist_txt: String = cs.nav_distance_text(yard)
	var ahead_dir: int = cs.rel_dir_next
	if not cs.parking_active and ahead_dir > 0 and not dist_txt.is_empty() and dw.g_dx < 90.0 and dw.g_dy < 90.0 and (dw.g_cx + dw.g_cy) > 20.0:
		var tb := Rect2(w * 0.5 - 118, top_stack_y, 236, 48)
		var nav_lbl := "↱ RIGHT" if ahead_dir == 1 else ("↺ U-TURN" if ahead_dir == 2 else "↰ LEFT")
		var sig_ok: bool = (ahead_dir == 1 and cs.signal_dir > 0) or (ahead_dir == 3 and cs.signal_dir < 0) or (ahead_dir == 2 and cs.signal_dir != 0)
		panel(tb, Color(INK.r, INK.g, INK.b, 0.90), 14, accent if sig_ok else AMBER, true)
		label("%s   %s" % [nav_lbl, dist_txt], tb.get_center().x, tb.position.y + 25, 21, accent if sig_ok else AMBER, true, 0.5)
		label("BLINKER ON ✓" if sig_ok else ("SIGNAL TO TURN" if is_mob else "USE Q/E BLINKER"), tb.get_center().x, tb.position.y + 42, 10, accent if sig_ok else MUTED, true, 0.5)
		top_stack_y += 56.0

	# Lane Sub-Mission 3-lane bar (flipped for RHD like Dr. Driving)
	if cs.sub_mission_lane >= 0 and not cs.parking_active:
		var lb_box := Rect2(w * 0.5 - 92, top_stack_y, 184, 30)
		panel(lb_box, GLASS, 10, CYAN, true)
		var active_l: int = cs.sub_mission_lane
		var disp_l: int = (2 - active_l) if ds.right_driver else active_l
		for li in 3:
			var lr := Rect2(lb_box.position.x + 8 + li * 58, lb_box.position.y + 6, 52, 18)
			panel(lr, accent if li == disp_l else Color("1e293b"), 5)
			label(["1", "2", "3"][li], lr.get_center().x, lr.position.y + 13, 11, INK if li == disp_l else MUTED, true, 0.5)

	# Left-hand (or right-hand for left_wheel) vertical Mission Gauge!
	# Offset inward in cockpit view so it clears side wing mirrors cleanly.
	var gx := ((w - 224.0) if lh else 200.0) if game.cam_mode == 1 else ((w - 58.0) if lh else 26.0)
	var gy := (h * 0.61 - 122.0) if game.cam_mode == 1 else (h * 0.5 - 78.0)
	var g_h := 78.0 if game.cam_mode == 1 else 136.0
	var dm: int = dw.mission
	var mi: int = clampi(dm, 0, DrSave.MISSION_TYPES - 1)
	var gauge_hidden: bool = (dm == DrMission.DRIFT and cs.drift_total < 40.0) or (dm == DrMission.LANE and cs.sub_mission_count < 12)
	if not gauge_hidden:
		var full_s: float = 135.0 if mi in [0, 1, 2, 5, 8] else 150.0
		var frac_s: float = clampf(cs.score / full_s, 0.0, 1.0)
		panel(Rect2(gx, gy, 24, g_h), GLASS, 8, RIM)
		var fill_h: float = g_h * frac_s
		var gcol := accent if frac_s > 0.35 else (AMBER if frac_s > 0.15 else alert_c)
		if fill_h > 2.0:
			panel(Rect2(gx + 3, gy + g_h - fill_h, 18, fill_h), gcol, 6)
		if ds.record[mi] > 0:
			var mark_f: float = clampf((cs.score_last * 2.0) / full_s, 0.0, 1.0)
			var my := gy + g_h * (1.0 - mark_f)
			line(Vector2(gx - 3, my), Vector2(gx + 27, my), WHITE, 2.5)
		var glbl := "FUEL" if dm == DrMission.FUEL else ("COMF" if dm == DrMission.VIP else "TIME")
		label(glbl, gx + 12, gy - 8, 11, WHITE, true, 0.5)
	if dm == DrMission.DRIFT or dm == DrMission.LANE:
		var prog_d: float = clampf((cs.drift_total * 3.0) / 100.0 if dm == DrMission.DRIFT else float(cs.sub_mission_count * 10) / 100.0, 0.0, 1.0)
		panel(Rect2(gx, gy, 24, g_h), GLASS, 8, RIM)
		var fh2: float = g_h * prog_d
		if fh2 > 2.0:
			panel(Rect2(gx + 3, gy + g_h - fh2, 18, fh2), CYAN, 6)
		label("DRIFT" if dm == DrMission.DRIFT else "LANE", gx + 12, gy - 8, 11, CYAN, true, 0.5)

	# Stacked coins acquired on the run
	if cs.coins_acquired > 0:
		var stack_x := 46.0 if lh else (w - 38.0)
		var base_y := h * 0.56
		var draw_n: int = mini(cs.coins_acquired, 18)
		for ci in draw_n:
			var cy_c := base_y - float(ci) * 6.0
			draw_circle(Vector2(stack_x, cy_c), 9.0, AMBER.darkened(0.35), true, -1, true)
			draw_circle(Vector2(stack_x, cy_c - 1.5), 7.5, AMBER, true, -1, true)
		label("+%d" % cs.coins_acquired, stack_x, base_y - float(draw_n) * 6.0 - 12.0, 12, AMBER, true, 0.5)

	# FPS readout tucked cleanly below CITY GPS minimap (zero top-center overlap!)
	if game.show_fps:
		var fps_r := Rect2(w - PAD - 144, 256, 144, 22)
		panel(fps_r, Color(INK.r, INK.g, INK.b, 0.84), 10, RIM)
		label("%d FPS • %.1fms" % [roundi(game.fps_smooth), game.frame_ms_smooth], fps_r.get_center().x, fps_r.position.y + 15, 11, accent, true, 0.5)

	# Top-right circular buttons
	for pair in [["pause", 0], ["camera", 1], ["lights", 2]]:
		var p := Vector2(w - PAD - 30 - pair[1] * 72, 54)
		actions[pair[0]] = Rect2(p - Vector2(32, 32), Vector2(64, 64))
		draw_circle(p, 29, GLASS, true, -1, true)
		draw_circle(p, 29, accent if (pair[0] == "lights" and cs.headlights) else RIM, false, 1.5, true)
		if pair[0] == "pause":
			for j in [-1, 1]:
				panel(Rect2(p.x + 6 * j - 3.2, p.y - 10, 6.4, 20), WHITE, 2)
		elif pair[0] == "camera":
			panel(Rect2(p.x - 13, p.y - 8, 26, 17), WHITE, 4)
			panel(Rect2(p.x - 6, p.y - 12, 12, 6), WHITE, 2)
			draw_circle(p + Vector2(0, 1), 6, INK, true, -1, true)
			draw_circle(p + Vector2(0, 1), 3.6, accent if game.cam_mode == 1 else WHITE, true, -1, true)
		else:
			draw_circle(p + Vector2(-4, 0), 8, accent if cs.headlights else MUTED, true, -1, true)
			for j in [-1, 0, 1]:
				line(p + Vector2(6, j * 5), p + Vector2(14, j * 6), accent if cs.headlights else MUTED, 2.0)

	draw_city_minimap(Rect2(w - PAD - 144, 98, 144, 152))

	if game.control_mode == 0:
		steering_wheel()
	elif game.control_mode == 1:
		steer_arrows()
	else:
		tilt_badge()

	# Blinkers, Hazard (▲), Horn
	var util_y := h - 78.0
	var util_x := (w - 520.0) if lh else (284.0 if game.control_mode == 0 else 280.0)
	var blink_on: bool = fmod(cs.elapsed, 0.84) < 0.42
	for pair in [
		["sig_l", "◄", (cs.signal_dir < 0 or cs.emergency) and blink_on, AMBER],
		["hazard", "▲", cs.emergency, alert_c],
		["horn", "H", false, CYAN],
		["sig_r", "►", (cs.signal_dir > 0 or cs.emergency) and blink_on, AMBER],
	]:
		var ub := Rect2(util_x, util_y, 50, 48)
		actions[str(pair[0])] = ub
		var is_on: bool = bool(pair[2])
		var hi_c: Color = pair[3]
		panel(ub, _ca(hi_c if is_on else GLASS), 14, _ca(hi_c if is_on else RIM), true)
		label(str(pair[1]), ub.get_center().x, ub.get_center().y + 7, 19, _ca(INK if is_on else WHITE), true, 0.5)
		util_x += 56.0

	pedal(pedal_b, brake, false)
	pedal(pedal_a, gas, true)

	# Vertical P / R / N / D shifter
	var shift_x := 268.0 if lh else (w - 332.0)
	var p_box := Rect2(shift_x, h - 194, 62, 168)
	var gear_locked: bool = absf(cs.speed) >= 5.0
	panel(p_box, _ca(GLASS), 18, _ca(AMBER if cs.in_parking_lot else (RIM if not gear_locked else Color("47556980"))), true)
	var labels_prnd := ["P", "R", "N", "D"]
	for j in 4:
		var g_rect := Rect2(p_box.position + Vector2(6, 6 + j * 39), Vector2(50, 36))
		actions["prnd_" + str(j)] = g_rect
		var active: bool = cs.gear_mode == j
		var hi := AMBER if (j == 0 and cs.in_parking_lot) else (accent if active else Color.TRANSPARENT)
		if active or (j == 0 and cs.in_parking_lot):
			panel(g_rect, _ca(hi), 11)
		label(labels_prnd[j], g_rect.get_center().x, g_rect.get_center().y + 7, 19, _ca(INK if (active or (j == 0 and cs.in_parking_lot)) else (Color("64748b") if gear_locked else MUTED)), true, 0.5)
	# Compact Manual Gear +/- pills when Manual Gear is enabled and in Drive
	if sim.manual_gear and cs.gear_mode == CitySim.GEAR_D:
		var mx := p_box.end.x + 8.0 if lh else p_box.position.x - 48.0
		button("gear_up", Rect2(mx, p_box.position.y + 20, 40, 52), "+", false, 22)
		button("gear_down", Rect2(mx, p_box.position.y + 84, 40, 52), "−", false, 22)

	if game.cam_mode != 1:
		speed_panel()

	# Turn rating feedback badge
	if cs.turn_rating_timer > 0.0 and cs.turn_rating_last >= 0:
		var r_txt: String = str(["OK", "GOOD TURN", "PERFECT TURN!"][clampi(cs.turn_rating_last, 0, 2)])
		var r_col: Color = [MUTED, CYAN, accent][clampi(cs.turn_rating_last, 0, 2)]
		var r_y := h - 146.0 if game.cam_mode == 1 else h - 118.0
		label(r_txt, w * 0.5, r_y, 24, r_col, true, 0.5)

	# Parking prompt
	if cs.parking_active:
		var pmsg := "Change gear to P" if cs.in_parking_lot else "Park at the yellow zone"
		panel(Rect2(w * 0.5 - 165, h - 142, 330, 36), Color(INK.r, INK.g, INK.b, 0.88), 16, accent if cs.in_parking_lot else AMBER, true)
		label(pmsg, w * 0.5, h - 118, 17, accent if cs.in_parking_lot else AMBER, true, 0.5)

	# Broken brake alert pill
	if cs.brake_failed and brake:
		panel(Rect2(w * 0.5 - 135, 160, 270, 30), Color("dc2626ea"), 14, AMBER, true)
		label("BRAKES FAILED! SHIFT N", w * 0.5, 181, 13, WHITE, true, 0.5)

	# Dr. Driving start sequence (2.4s: 3 / 2 / 1 after 0.6s)
	if cs.phase == DrSession.Phase.STARTING and cs.mode_time > 0.6:
		var cd_i := clampi(int(4.0 - (cs.mode_time * 5.0) / 3.0), 1, 3)
		panel(Rect2(w * 0.5 - 98, h * 0.5 - 78, 196, 152), Color(INK.r, INK.g, INK.b, 0.88), 24, accent, true)
		label(str(cd_i), w * 0.5, h * 0.5 + 14, 72, accent, true, 0.5)
		label(title, w * 0.5, h * 0.5 + 52, 18, WHITE, true, 0.5)
	elif game.countdown > 0.0:
		var ci := int(ceilf(game.countdown / 0.55))
		var txt := "GO!" if ci <= 0 else str(ci)
		panel(Rect2(w * 0.5 - 88, h * 0.5 - 64, 176, 128), Color(INK.r, INK.g, INK.b, 0.88), 24, accent, true)
		label(txt, w * 0.5, h * 0.5 + 26, 72, accent, true, 0.5)

func draw_city_minimap(box: Rect2) -> void:
	panel(box, Color(INK.r, INK.g, INK.b, 0.86), 14, RIM, true)
	label("CITY GPS", box.position.x + 11, box.position.y + 18, 10, CYAN, true)
	var cs: CitySim = game.city_sim
	var center := Vector2(box.get_center().x, box.position.y + 86.0)
	var sc := 0.36 # 140m blocks -> fits ~2x2 grid nicely
	var accent := _cb(LIME)
	var cell_x := int(roundf(cs.wx / CitySim.GRID))
	var cell_z := int(roundf(cs.wz / CitySim.GRID))

	for g_off in range(-2, 3):
		var rx := center.x + (float(cell_x + g_off) * CitySim.GRID - cs.wx) * sc
		if rx > box.position.x + 6 and rx < box.end.x - 6:
			line(Vector2(rx, box.position.y + 22), Vector2(rx, box.end.y - 8), Color("334155"), 8.0)
		var rz := center.y + (float(cell_z + g_off) * CitySim.GRID - cs.wz) * sc
		if rz > box.position.y + 24 and rz < box.end.y - 8:
			line(Vector2(box.position.x + 6, rz), Vector2(box.end.x - 6, rz), Color("334155"), 8.0)

	if not cs.route_nodes.is_empty():
		var pts := [center]
		for k in mini(cs.route_nodes.size(), 4):
			var nd: Vector2i = cs.route_nodes[k]
			var px := clampf(center.x + (float(nd.x) * CitySim.GRID - cs.wx) * sc, box.position.x + 8, box.end.x - 8)
			var pz := clampf(center.y + (float(nd.y) * CitySim.GRID - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
			pts.append(Vector2(px, pz))
		for k in pts.size() - 1:
			line(pts[k], pts[k + 1], accent, 2.5)

	if cs.checkpoint_active:
		var cpx := clampf(center.x + (cs.checkpoint_pos.x - cs.wx) * sc, box.position.x + 10, box.end.x - 10)
		var cpz := clampf(center.y + (cs.checkpoint_pos.y - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
		draw_circle(Vector2(cpx, cpz), 5.0, accent, true, -1, true)
	if cs.parking_active:
		var pbx := clampf(center.x + (cs.park_pos.x - cs.wx) * sc, box.position.x + 10, box.end.x - 10)
		var pbz := clampf(center.y + (cs.park_pos.y - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
		draw_rect(Rect2(pbx - 5, pbz - 5, 10, 10), accent if cs.in_parking_lot else AMBER)

	for tc in cs.traffic:
		var tx := center.x + (float(tc.x) - cs.wx) * sc
		var tz := center.y + (float(tc.z) - cs.wz) * sc
		if box.grow(-8).has_point(Vector2(tx, tz)):
			draw_circle(Vector2(tx, tz), 2.2, Color("cbd5e1"), true, -1, true)

	if cs.mode == CitySim.M_PURSUIT:
		var ppx := clampf(center.x + (cs.police_pos.x - cs.wx) * sc, box.position.x + 10, box.end.x - 10)
		var ppz := clampf(center.y + (cs.police_pos.y - cs.wz) * sc, box.position.y + 24, box.end.y - 10)
		var pc := _cb(ALERT) if sin(game.time_sec * 16.0) > 0.0 else Color("3b82f6")
		line(Vector2(ppx - 4, ppz - 4), Vector2(ppx + 4, ppz + 4), pc, 2.2)
		line(Vector2(ppx + 4, ppz - 4), Vector2(ppx - 4, ppz + 4), pc, 2.2)

	draw_set_transform(center, cs.yaw)
	poly([Vector2(0, -7), Vector2(-4.5, 5.0), Vector2(0, 2.0), Vector2(4.5, 5.0)], accent)
	draw_set_transform(Vector2.ZERO)

func mirror_region(box: Rect2, start: float, fraction: float) -> void:
	var tex: Texture2D = game.mirror.get_texture()
	if not tex:
		return
	var src := Rect2(start * tex.get_width(), 0, fraction * tex.get_width(), tex.get_height())
	draw_texture_rect_region(tex, Rect2(box.position, Vector2(-box.size.x, box.size.y)), src)

func steering_wheel() -> void:
	var accent := _cb(LIME)
	var gz := _gui_zoom()
	draw_set_transform(wheel, deg_to_rad(wheel_angle_deg), Vector2(gz, gz))
	var o := Vector2.ZERO
	draw_circle(o, 118, _ca(Color("03091242")), true, -1, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("090c11")), 32, true)
	draw_arc(o, 107, 0, TAU, 48, _ca(Color("343d48")), 25, true)
	draw_arc(o, 106, 0, TAU, 48, _ca(Color("161d26")), 19, true)
	draw_arc(o, 106, -PI * 0.5 - 0.08, -PI * 0.5 + 0.08, 8, _ca(accent), 25, true)
	for k in [-1, 1]:
		var a := Vector2(k * 106, -15)
		line(Vector2(k * 24, 10), a, _ca(Color("080b0f")), 40)
		line(Vector2(k * 24, 10), a, _ca(Color("5a6676")), 28)
		line(Vector2(k * 24, 9), a, _ca(Color("1a212b")), 21)
		draw_arc(o, 105, -0.34 if k > 0 else PI - 0.34, 0.34 if k > 0 else PI + 0.34, 12, _ca(Color("0b1017")), 29, true)
	line(Vector2(0, 24), Vector2(0, 105), _ca(Color("070b10")), 32)
	line(Vector2(0, 25), Vector2(0, 101), _ca(Color("687382")), 22)
	line(Vector2(0, 25), Vector2(0, 99), _ca(Color("191f28")), 14)
	draw_circle(o, 46, _ca(Color("070b0f")), true, -1, true)
	draw_circle(o, 41, _ca(Color("2a333e")), true, -1, true)
	draw_circle(o, 39, _ca(Color("151b23")), true, -1, true)
	for k in [-1, 1]:
		line(Vector2(k * 16, -6), Vector2(0, 8), _ca(accent), 5)
	draw_set_transform(Vector2.ZERO)

func steer_arrows() -> void:
	var accent := _cb(LIME)
	for pair in [[btn_left, "◄", steer < -0.1], [btn_right, "►", steer > 0.1]]:
		var b: Rect2 = pair[0]
		panel(b, _ca(accent if pair[2] else GLASS), 22, _ca(accent if pair[2] else RIM), true)
		label(pair[1], b.get_center().x, b.get_center().y + 18, 52, _ca(INK if pair[2] else WHITE), true, 0.5)

func tilt_badge() -> void:
	var accent := _cb(LIME)
	var bx := w - PAD - 220.0 if bool(game.city_sim.dr_save.left_wheel) else PAD
	var b := Rect2(bx, h - 126, 220, 62)
	panel(b, _ca(GLASS), 20, _ca(RIM), true)
	label("TILT STEER", b.get_center().x, b.position.y + 23, 13, _ca(MUTED), true, 0.5)
	var mid := b.get_center().x
	panel(Rect2(mid - 80, b.position.y + 38, 160, 8), _ca(Color("334155")), 4)
	draw_circle(Vector2(mid + game.city_sim.steering * 72.0, b.position.y + 42), 9, _ca(accent), true, -1, true)

func pedal(rect: Rect2, held: bool, throttle: bool) -> void:
	var dead_brake: bool = (not throttle) and game != null and game.city_sim != null and game.city_sim.brake_failed
	var center := rect.get_center() + Vector2(0, 5 if held else 0)
	draw_set_transform(center, 0.10 if throttle else -0.08)
	var sz := Vector2(86, 166) if throttle else Vector2(92, 108)
	var box := Rect2(-sz * 0.5, sz)
	var metal := _cb(LIME) if throttle else (Color("3b1d20") if dead_brake else Color("ccd3d8"))
	if held:
		metal = WHITE if throttle else _cb(ALERT)
	panel(box.grow(6), _ca(Color("080c12ca")), 22, _ca(_cb(ALERT) if dead_brake else RIM))
	panel(box, _ca(metal.darkened(0.45)), 16)
	box.size.y -= 5 if not held else 1
	panel(box, _ca(metal), 16, _ca(_cb(ALERT) if dead_brake else Color("ffffff8a")))
	if throttle:
		for i in 4:
			panel(Rect2(-26 + i * 15, -36, 7, 94), _ca(INK), 3)
		for j in 2:
			for k in [-1, 1]:
				line(Vector2(0, -62 + j * 10), Vector2(11 * k, -55 + j * 10), _ca(INK), 3)
	elif dead_brake:
		line(Vector2(-24, -26), Vector2(24, 22), _ca(_cb(ALERT)), 6.0)
		line(Vector2(24, -26), Vector2(-24, 22), _ca(_cb(ALERT)), 6.0)
		label("OUT", 0, 44, 13, _ca(_cb(ALERT)), true, 0.5)
	else:
		for i in 5:
			panel(Rect2(-33, -34 + i * 14, 66, 7), _ca(INK), 3)
	draw_set_transform(Vector2.ZERO)

func _gear_label() -> String:
	var cs: CitySim = game.city_sim
	if cs.gear_mode == CitySim.GEAR_P: return "P"
	if cs.gear_mode == CitySim.GEAR_R: return "R"
	if cs.gear_mode == CitySim.GEAR_N: return "N"
	return "D%d" % cs.gear

func speed_panel() -> void:
	var x := w * 0.5
	var y := h - 20.0
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)
	var cs: CitySim = game.city_sim
	panel(Rect2(x - 134, y - 82, 268, 82), GLASS, 18, RIM, true)
	var sv := _speed_unit_and_val(cs.speed)
	var gtxt := _gear_label()
	label("%03d" % int(sv[0]), x + 22, y - 24, 56, WHITE, true, 1.0)
	label(str(sv[1]), x + 32, y - 40, 15, accent, true)
	label(gtxt, x + 32, y - 20, 16, CYAN if gtxt.begins_with("D") else AMBER, true)
	var rpm_v: float = cs.rpm()
	for i in 18:
		var tint := Color("3e4b59")
		if i <= rpm_v * 17:
			tint = accent if i < 14 else alert_c
		draw_rect(Rect2(x - 110 + i * 12, y - 13, 9, 4), tint)

func dash() -> void:
	var cs: CitySim = game.city_sim
	var mid := w * 0.5
	var y := h * 0.615
	var is_truck: bool = bool(cs.vspec().truck)
	var dash_col := Color("1f242b") if is_truck else Color("252a33")
	var accent := AMBER if is_truck else _cb(LIME)
	var alert_c := _cb(ALERT)

	if game.rain_amt > 0.12:
		var ra: float = float(game.rain_amt)
		for i in _rain_drops.size():
			var d: Vector3 = _rain_drops[i]
			var dx := d.x * w
			var dy := fmod(d.y * y + game.time_sec * (75.0 + d.z * 95.0 + absf(cs.speed) * 2.4), y)
			line(Vector2(dx, dy), Vector2(dx - 2.5, dy + 14.0 + d.z * 12.0), Color(0.84, 0.92, 1.0, 0.24 * ra), 1.4)
		var sweep := 0.5 - 0.5 * cos(game.time_sec * 3.8)
		for pivot_x in [w * 0.27, w * 0.63]:
			var pv := Vector2(pivot_x, y + 6.0)
			var ang := lerpf(-0.22, -1.62, sweep)
			var dir_w := Vector2(cos(ang), sin(ang))
			var arm_end := pv + dir_w * (y * 0.28)
			var blade_a := pv + dir_w * (y * 0.14)
			var blade_b := pv + dir_w * (y * 0.54)
			line(pv, arm_end, Color("0b1016"), 5.5)
			line(blade_a, blade_b, Color("111827"), 7.0)
			line(blade_a, blade_b, Color("475569"), 1.6)

	for k in [-1, 1]:
		var edge: float = mid + k * mid
		poly([Vector2(edge, 0), Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Vector2(edge, y)], INK)
		line(Vector2(edge - k * 84, 0), Vector2(edge - k * 16, y), Color("4f5866"), 7)

	# Sleek minimal dark cowl rim instead of flat 2D solid-color polygon hood
	panel(Rect2(-12, y - 16, w + 24, h), Color("0d1117"), 38, Color("334155"))
	panel(Rect2(-12, y + 12, w + 24, h), Color("11151b"), 30)
	var bw := 580.0
	panel(Rect2(mid - bw * 0.5, y - 40, bw, 260), Color("3c434d"), 78)
	panel(Rect2(mid - bw * 0.5 + 8, y - 32, bw - 16, 250), INK, 72)

	var yard: bool = cs.dr_save.show_yard
	for k in [-1, 1]:
		var center := Vector2(mid + k * 165, y + 72)
		draw_circle(center, 82, Color("171e27"), true, -1, true)
		draw_circle(center, 80, Color("4b5563"), false, 2, true)
		var max_spd := (110.0 if is_truck else 150.0) if yard else (180.0 if is_truck else 240.0)
		var value := clampf((absf(cs.speed) * (2.236936 if yard else 3.6)) / max_spd, 0.0, 1.0) if k < 0 else clampf(cs.fuel, 0.0, 1.0)
		for i in 37:
			var v := Vector2.RIGHT.rotated(2.32 + i * 4.78 / 36.0)
			var col := alert_c if (i <= 6 and k > 0) else WHITE
			line(center + v * 72, center + v * (61 if i % 6 == 0 else 68), col, 2.0 if i % 6 == 0 else 1.0)
			if i % 6 == 0 and k < 0:
				var at := center + v * 48
				label(str(int(roundf(i * max_spd / 36.0))), at.x, at.y + 4, 11, col, false, 0.5)
		if k > 0:
			label("E", center.x - 42, center.y + 40, 12, alert_c, true, 0.5)
			label("F", center.x + 42, center.y + 40, 12, accent, true, 0.5)
		line(center, center + Vector2.RIGHT.rotated(2.32 + value * 4.78) * 66, accent, 3.5)
		draw_circle(center, 7, Color("05080c"))
		label(("MPH" if yard else "KM/H") if k < 0 else "FUEL", center.x, center.y + 34, 11, MUTED, false, 0.5)

	var sv := _speed_unit_and_val(cs.speed)
	label(_gear_label(), mid, y + 40, 36, accent, true, 0.5)
	label("%03d %s" % [int(sv[0]), str(sv[1])], mid, y + 72, 22, WHITE, true, 0.5)
	label("FUEL %d%%" % int(cs.fuel * 100), mid, y + 102, 13, accent if cs.fuel > 0.2 else alert_c, true, 0.5)
	label("COND %d%%" % cs.condition, mid, y + 122, 13, CYAN if cs.condition > 55 else alert_c, true, 0.5)

	var blink := fmod(cs.elapsed, 0.84) < 0.42
	label("◄", mid - 58, y + 36, 20, AMBER if ((cs.signal_dir < 0 or cs.emergency) and blink) else Color("2a3441"), true, 0.5)
	label("►", mid + 58, y + 36, 20, AMBER if ((cs.signal_dir > 0 or cs.emergency) and blink) else Color("2a3441"), true, 0.5)
	label("HAZARD" if cs.emergency else ("BEAM" if cs.headlights else "DRL"), mid, y + 144, 11, alert_c if cs.emergency else (accent if cs.headlights else Color("475569")), true, 0.5)

func button(id: String, box: Rect2, caption: String, active := false, sz := 22, danger := false) -> void:
	actions[id] = box
	var accent := _cb(LIME)
	var bg := _cb(ALERT) if danger else (accent if active else Color("1d2938"))
	var fg := WHITE if danger else (INK if active else WHITE)
	panel(box, bg, 12, Color.TRANSPARENT if active else RIM, not active)
	label(caption, box.get_center().x, box.get_center().y + int(sz * 0.34), sz, fg, true, 0.5)

func _draw_slider(sid: String, box: Rect2, val: float, min_v := 0.0, max_v := 1.0, muted_flag := false) -> void:
	sliders[sid] = {"rect": box, "min": min_v, "max": max_v}
	var frac := clampf((val - min_v) / maxf(0.001, max_v - min_v), 0.0, 1.0)
	var accent := MUTED if muted_flag else _cb(LIME)
	panel(Rect2(box.position.x, box.get_center().y - 5, box.size.x, 10), Color("283445"), 5, RIM)
	panel(Rect2(box.position.x, box.get_center().y - 5, maxf(8.0, box.size.x * frac), 10), accent, 5)
	var kx := box.position.x + box.size.x * frac
	draw_circle(Vector2(kx, box.get_center().y), 13, INK, true, -1, true)
	draw_circle(Vector2(kx, box.get_center().y), 10, accent, true, -1, true)

func _draw_dr_ability_bar(x: float, y: float, bw: float, tag: String, base_v: int, upg_v: int) -> void:
	label(tag, x, y + 10, 11, MUTED, true)
	var bar_x := x + 78
	var bar_w := bw - 122
	panel(Rect2(bar_x, y + 2, bar_w, 8), Color("334155"), 4)
	var base_w: float = bar_w * clampf(float(base_v) / 80.5, 0.0, 1.0)
	var upg_w: float = bar_w * clampf(float(upg_v) / 80.5, 0.0, maxf(0.0, 1.0 - float(base_v) / 80.5))
	if base_w > 1.0:
		panel(Rect2(bar_x, y + 2, base_w, 8), CYAN, 4)
	if upg_w > 1.0:
		panel(Rect2(bar_x + base_w, y + 2, upg_w, 8), _cb(LIME), 4)
	label("%d+%d" % [base_v, upg_v], x + bw, y + 10, 11, WHITE, true, 1.0)

func menu() -> void:
	var x := w * 0.5
	var y := h * 0.5
	var accent := _cb(LIME)
	var alert_c := _cb(ALERT)
	var cs: CitySim = game.city_sim
	var ds: DrSave = cs.dr_save

	if page == "title":
		panel(Rect2(PAD, 24, 368, 88), GLASS, 16, RIM, true)
		label("DOCTRATE", PAD + 22, 68, 42, WHITE, true)
		label("DRIVING", PAD + 206, 68, 42, accent, true)
		label("DR. DRIVING CORE  •  OFFLINE", PAD + 24, 94, 14, MUTED, true)

		var dm_i: int = int(game.daily_mode())
		var d_done: bool = game.is_daily_complete()
		var daily_box := Rect2(PAD, 122, 316, 38)
		actions["daily"] = daily_box
		panel(daily_box, GLASS, 19, Color("334155") if d_done else AMBER, true)
		var d_txt := ("DAILY DONE  •  " if d_done else "DAILY: +120 CR  •  ") + str(MISSION_CATALOG[clampi(dm_i, 0, MISSION_CATALOG.size() - 1)][0]).to_upper()
		label(d_txt, daily_box.position.x + 14, daily_box.position.y + 24, 13, MUTED if d_done else AMBER, true)

		panel(Rect2(w - PAD - 384, 26, 384, 56), GLASS, 28, RIM, true)
		label("LV %d" % (ds.driver_level + 1), w - PAD - 356, 62, 18, CYAN, true)
		label("◆ %d/24" % game.unlocked_achievement_count(), w - PAD - 284, 62, 18, AMBER, true)
		label("%d G" % ds.gold, w - PAD - 172, 62, 19, AMBER, true)
		label("%d CR" % ds.coin, w - PAD - 26, 62, 20, WHITE, true, 1.0)

		var dock_w := minf(w - 52.0, 1080.0)
		var dock := Rect2(x - dock_w * 0.5, h - 104, dock_w, 80)
		panel(dock, GLASS, 22, RIM, true)
		var items := [["play", "PLAY", true], ["routes", "MISSIONS", false], ["garage", "GARAGE", false], ["badges", "PROFILE", false], ["route11", "2P DUEL", false], ["settings", "SETTINGS", false]]
		var bw := (dock_w - 74.0) / float(items.size())
		for i in items.size():
			var bx := dock.position.x + 12 + i * (bw + 10)
			button(items[i][0], Rect2(bx, dock.position.y + 12, bw, 56), items[i][1], items[i][2], 19)
		return

	if page == "garage":
		panel(Rect2(PAD, 22, 370, 62), GLASS, 16, RIM, true)
		label("GARAGE", PAD + 20, 64, 34, WHITE, true)
		label("%d G" % ds.gold, PAD + 216, 62, 21, AMBER, true, 1.0)
		label("%d CR" % ds.coin, PAD + 348, 62, 23, accent, true, 1.0)

		var env_name: String = ["SUNSET", "DAY", "NIGHT", "RAIN"][clampi(game.showroom_env, 0, 3)]
		button("showroom_env", Rect2(w - PAD - 304, 22, 168, 56), "ENV: " + env_name, false, 17)
		button("back", Rect2(w - PAD - 122, 22, 122, 56), "DONE", true, 21)
		panel(Rect2(x - 86, 26, 172, 32), GLASS, 16, RIM, true)
		label("DRAG TO ORBIT", x, 47, 13, WHITE, true, 0.5)

		var pan_w := minf(w - 44.0, 1140.0)
		var pan := Rect2(x - pan_w * 0.5, h - 278, pan_w, 256)
		panel(pan, GLASS, 22, RIM, true)
		var tabs := ["CARS (28)", "STYLE", "UPGRADE (6)", "EXCHANGE"]
		var tw := (pan_w - 40.0) / 4.0
		for i in 4:
			button("gtab" + str(i), Rect2(pan.position.x + 14 + i * (tw + 4), pan.position.y + 12, tw, 42), tabs[i], garage_tab == i, 17)

		var cy := pan.position.y + 66
		var gc: int = clampi(int(game.garage_car), 0, DrCars.PLAYER_CARS - 1)
		var info: Dictionary = DrCars.car(gc)
		if garage_tab == 0:
			button("car_prev", Rect2(pan.position.x + 16, cy + 56, 56, 62), "◀", false, 26)
			button("car_next", Rect2(pan.end.x - 72, cy + 56, 56, 62), "▶", false, 26)
			var mid_box := Rect2(pan.position.x + 84, cy + 4, pan_w - 168, 170)
			panel(mid_box, PANEL, 16, accent if cs.car_id == gc else RIM, true)
			label("#%02d  %s  •  %s" % [gc + 1, DrCars.CLASS_NAMES[gc % 4], str(info["name"])], mid_box.position.x + 18, mid_box.position.y + 30, 26, WHITE, true)

			var owned_car: bool = DrEconomy.owns_or_rents(ds, gc)
			var status_txt := "EQUIPPED" if cs.car_id == gc else ("OWNED" if ds.has_car[gc] else "")
			if not ds.has_car[gc] and ds.car_rent[gc] > 0:
				status_txt = "%d km LEFT" % maxi(1, int(ds.car_rent[gc] / 1000))
			elif not owned_car:
				var pk: String = DrCars.price_kind(gc)
				var pa: int = DrCars.price_amount(gc)
				status_txt = "%d %s" % [pa, "GOLD" if pk == "gold" else "COINS"]
			label(status_txt, mid_box.position.x + 18, mid_box.position.y + 54, 15, accent if owned_car else AMBER, true)

			var dmg: int = int(ds.car_damage[gc])
			var cond_pct: int = int((10000 - dmg) / 100)
			var r_cost: int = DrEconomy.repair_cost(gc, dmg)
			label("Condition %d%%" % cond_pct, mid_box.position.x + 18, mid_box.position.y + 88, 14, accent if cond_pct >= 90 else (AMBER if cond_pct >= 50 else alert_c), true)
			panel(Rect2(mid_box.position.x + 18, mid_box.position.y + 98, 220, 8), Color("334155"), 4)
			panel(Rect2(mid_box.position.x + 18, mid_box.position.y + 98, 220.0 * clampf(float(cond_pct) / 100.0, 0.0, 1.0), 8), accent if cond_pct >= 90 else alert_c, 4)

			if owned_car:
				button("select_car", Rect2(mid_box.position.x + 18, mid_box.end.y - 50, 152, 38), "EQUIPPED" if cs.car_id == gc else "SELECT", cs.car_id != gc, 16)
				button("repair_car", Rect2(mid_box.position.x + 180, mid_box.end.y - 50, 166, 38), "100%" if r_cost == 0 else "REPAIR %d CR" % r_cost, r_cost > 0, 14)
			elif gc < DrCars.PURCHASABLE_CARS:
				button("buy_car", Rect2(mid_box.position.x + 18, mid_box.end.y - 50, 220, 38), "BUY (%s)" % status_txt, true, 16)
			else:
				button("rent_car", Rect2(mid_box.position.x + 18, mid_box.end.y - 50, 240, 38), "RENT 30 KM (%d G)" % DrCars.price_amount(gc), true, 15)

			var bx_s := mid_box.position.x + 380.0
			var bw_s := mid_box.end.x - bx_s - 20.0
			for ab in 6:
				_draw_dr_ability_bar(bx_s, mid_box.position.y + 18 + ab * 24, bw_s, DrCars.ABILITY_NAMES[ab].to_upper(), int(info["ability"][ab]), int(ds.upgrade[gc][ab]))
		elif garage_tab == 1:
			label("PAINT: %s" % Vehicle.PALETTE_NAMES[clampi(game.paint, 0, Vehicle.PALETTE_NAMES.size() - 1)].to_upper(), pan.position.x + 22, cy + 16, 12, MUTED, true)
			for i in Vehicle.PALETTE.size():
				var sb := Rect2(pan.position.x + 22 + i * 74, cy + 24, 66, 40)
				actions["paint" + str(i)] = sb
				if i == game.paint:
					panel(sb.grow(4), WHITE, 12)
				panel(sb, Vehicle.PALETTE[i], 9, Color("ffffff44"))
				label(Vehicle.PALETTE_NAMES[i], sb.get_center().x, sb.end.y + 13, 10, WHITE if i == game.paint else MUTED, i == game.paint, 0.5)
			label("RIMS: %s" % Vehicle.RIM_NAMES[clampi(game.rim, 0, Vehicle.RIM_NAMES.size() - 1)].to_upper(), pan.position.x + 22, cy + 96, 12, MUTED, true)
			for i in Vehicle.RIM_PALETTE.size():
				var rb := Rect2(pan.position.x + 22 + i * 74, cy + 104, 66, 32)
				actions["rim" + str(i)] = rb
				if i == game.rim:
					panel(rb.grow(3), accent, 9)
				panel(rb, Vehicle.RIM_PALETTE[i], 8, RIM)
				label(Vehicle.RIM_NAMES[i], rb.get_center().x, rb.end.y + 13, 10, WHITE if i == game.rim else MUTED, i == game.rim, 0.5)
			label("UNDERGLOW: %s" % Vehicle.UNDERGLOW_NAMES[clampi(game.underglow, 0, Vehicle.UNDERGLOW_NAMES.size() - 1)].to_upper(), pan.position.x + 340, cy + 96, 12, MUTED, true)
			for i in Vehicle.UNDERGLOW_PALETTE.size():
				var ub := Rect2(pan.position.x + 340 + i * 62, cy + 104, 54, 32)
				actions["uglow" + str(i)] = ub
				if i == game.underglow:
					panel(ub.grow(3), WHITE, 9)
				panel(ub, Color("1e293b") if i == 0 else Vehicle.UNDERGLOW_PALETTE[i], 8, RIM)
				label(Vehicle.UNDERGLOW_NAMES[i], ub.get_center().x, ub.end.y + 13, 10, WHITE if i == game.underglow else MUTED, i == game.underglow, 0.5)
			button("stripe", Rect2(pan.end.x - 252, cy + 20, 230, 56), "STRIPE: " + ("ON" if game.stripe else "OFF"), game.stripe, 18)
			button("plate_cycle", Rect2(pan.end.x - 252, cy + 90, 230, 56), "PLATE: " + game.current_plate_text(), false, 16)
		elif garage_tab == 2:
			label("%s UPGRADES (MAX +10 • REQUIRES DRIVER LV • RESETS DAMAGE)" % str(info["name"]), pan.get_center().x, cy + 12, 12, CYAN, true, 0.5)
			var uw := (pan_w - 68.0) / 6.0
			for ab in 6:
				var ub := Rect2(pan.position.x + 14 + ab * (uw + 8), cy + 24, uw, 146)
				var lv: int = int(ds.upgrade[gc][ab])
				var cost_u: int = DrEconomy.upgrade_cost(ds, gc, ab)
				var maxed: bool = lv >= DrEconomy.MAX_UPGRADE
				panel(ub, PANEL, 14, accent if lv > 0 else RIM, true)
				label(DrCars.ABILITY_NAMES[ab].to_upper(), ub.get_center().x, ub.position.y + 28, 16, WHITE, true, 0.5)
				label("BASE %d" % int(info["ability"][ab]), ub.get_center().x, ub.position.y + 46, 11, MUTED, false, 0.5)
				label("+%d / 10" % lv, ub.get_center().x, ub.position.y + 74, 22, accent if lv > 0 else MUTED, true, 0.5)
				var btn_txt := "LOCKED" if cost_u < 0 else ("MAX" if maxed else "%d COIN" % cost_u)
				button("upg_" + str(ab), Rect2(ub.position.x + 10, ub.end.y - 50, uw - 20, 40), btn_txt, (cost_u > 0 and not maxed and lv <= ds.driver_level), 15)
		else:
			label("GOLD → COIN EXCHANGE  •  EARN GOLD: 3★ CLEARS, DAILY DRIVE, 2P DUEL WINS", pan.get_center().x, cy + 12, 11, AMBER, true, 0.5)
			var sw := (pan_w - 58.0) / 4.0
			for ei in 3:
				var pair: Array = DrEconomy.EXCHANGE_RATES[ei]
				var sb := Rect2(pan.position.x + 14 + ei * (sw + 10), cy + 24, sw, 146)
				panel(sb, PANEL, 14, AMBER, true)
				label("%d COINS" % int(pair[0]), sb.get_center().x, sb.position.y + 46, 26, accent, true, 0.5)
				label("Exchange rate", sb.get_center().x, sb.position.y + 68, 12, MUTED, false, 0.5)
				button("store_ex_" + str(ei), Rect2(sb.position.x + 14, sb.end.y - 52, sw - 28, 42), "%d GOLD" % int(pair[1]), ds.gold >= int(pair[1]), 17)
			var rb_card := Rect2(pan.position.x + 14 + 3 * (sw + 10), cy + 24, sw, 146)
			var dmg_c: int = int(ds.car_damage[gc])
			var r_cost_s: int = DrEconomy.repair_cost(gc, dmg_c)
			panel(rb_card, PANEL, 14, CYAN if r_cost_s > 0 else RIM, true)
			label("REPAIR %s" % str(info["name"]), rb_card.get_center().x, rb_card.position.y + 38, 17, WHITE, true, 0.5)
			label("Condition %d%%" % int((10000 - dmg_c) / 100), rb_card.get_center().x, rb_card.position.y + 64, 14, accent if dmg_c < 1000 else alert_c, true, 0.5)
			button("repair_car", Rect2(rb_card.position.x + 14, rb_card.end.y - 52, sw - 28, 42), "100%" if r_cost_s == 0 else "%d COIN" % r_cost_s, r_cost_s > 0, 16)
		return

	draw_rect(Rect2(0, 0, w, h), Color("050a12bc"))

	if page == "routes":
		var mw := minf(w - 40.0, 1180.0)
		var mh := 616.0
		panel(Rect2(x - mw * 0.5, y - mh * 0.5, mw, mh), GLASS, 24, RIM, true)
		label("SELECT DRIVE", x - mw * 0.5 + 30, y - mh * 0.5 + 56, 40, WHITE, true)
		label("★ %d / %d  •  LV %d" % [game.total_stars(), 36, ds.driver_level + 1], x - mw * 0.5 + 270, y - mh * 0.5 + 52, 20, accent, true)
		button("badges", Rect2(x + mw * 0.5 - 270, y - mh * 0.5 + 22, 130, 46), "PROFILE", false, 18)
		button("back", Rect2(x + mw * 0.5 - 128, y - mh * 0.5 + 22, 98, 46), "BACK", false, 18)

		var cols := 7
		var card_w := (mw - 60.0 - (cols - 1) * 8.0) / float(cols)
		var card_h := 204.0
		for i in MISSION_CATALOG.size():
			var row: Array = MISSION_CATALOG[i]
			var cx := x - mw * 0.5 + 30 + (i % cols) * (card_w + 8)
			var cy_r := y - mh * 0.5 + 88 + int(i / float(cols)) * (card_h + 14)
			var box := Rect2(cx, cy_r, card_w, card_h)
			var selected: bool = int(game.active_slot) == i
			actions["route" + str(i)] = box
			panel(box, Color("20343a") if selected else PANEL, 14, accent if selected else CYAN, true)
			label("%02d" % (i + 1), box.position.x + 10, box.position.y + 25, 14, CYAN, true)
			var card_tag: String = str(Drive.BIOMES[game.free_biome].name).split(" ")[0].to_upper() if i == 10 else str(row[2])
			label(card_tag, box.end.x - 10, box.position.y + 24, 9, AMBER, true, 1.0)
			label(str(row[0]).to_upper(), box.position.x + 10, box.position.y + 60, 16, WHITE, true)
			label(str(row[1]), box.position.x + 10, box.position.y + 84, 10, MUTED)
			var dmi: int = CitySim.dr_mission_for_slot(i)
			if ds.record[dmi] > 0 and i not in [10, 11]:
				label("REC %d" % ds.record[dmi], box.position.x + 10, box.end.y - 46, 11, AMBER, true)
			if i == 10:
				label("ENDLESS 2D", box.position.x + 10, box.end.y - 20, 11, accent, true)
			elif i == 11:
				label("PASS & PLAY", box.position.x + 10, box.end.y - 20, 11, CYAN, true)
			else:
				var st := int(game.stars_map.get(i, 0))
				for s_i in 3:
					star_shape(Vector2(box.position.x + 18 + s_i * 18, box.end.y - 25), 7.2, s_i < st)
			if game.best.has(i) and i not in [10, 11]:
				label("%.1fs" % float(game.best[i]), box.end.x - 10, box.end.y - 20, 12, WHITE, true, 1.0)

		var sy := y + mh * 0.5 - 78
		button("difficulty", Rect2(x - mw * 0.5 + 30, sy, 162, 44), "DIFF: " + ["ROOKIE", "PRO", "MASTER"][sim.difficulty], false, 13)
		button("weather", Rect2(x - mw * 0.5 + 200, sy, 146, 44), "WX: " + ["CLEAR", "RAIN"][sim.weather], sim.weather == 1, 13)
		button("park_stage", Rect2(x - mw * 0.5 + 354, sy, 164, 44), "BAY: " + ["PULL-IN", "REVERSE", "PARALLEL"][clampi(sim.park_stage, 0, 2)], false, 12)
		button("free_biome", Rect2(x - mw * 0.5 + 526, sy, 224, 44), "FREE: " + Drive.BIOMES[game.free_biome].name.to_upper(), false, 12)
		button("garage", Rect2(x + mw * 0.5 - 230, sy, 200, 44), "CAR: %s" % str(DrCars.car(cs.car_id)["name"]), true, 14)

	elif page == "badges":
		var bw := minf(w - 40.0, 1180.0)
		var bh := 640.0
		panel(Rect2(x - bw * 0.5, y - bh * 0.5, bw, bh), GLASS, 24, RIM, true)
		label("PROFILE & 24 ACHIEVEMENTS", x - bw * 0.5 + 28, y - bh * 0.5 + 50, 34, WHITE, true)
		label("◆ %d / 24 UNLOCKED" % game.unlocked_achievement_count(), x - bw * 0.5 + 462, y - bh * 0.5 + 46, 18, AMBER, true)
		button("back", Rect2(x + bw * 0.5 - 126, y - bh * 0.5 + 18, 98, 44), "DONE", true, 18)

		# Driver stats bar
		var sb_p := Rect2(x - bw * 0.5 + 28, y - bh * 0.5 + 72, bw - 56, 74)
		panel(sb_p, PANEL, 14, CYAN, true)
		var lvl: int = ds.driver_level
		var b_exp: int = DrEconomy.base_exp_for_level(lvl)
		var n_exp: int = DrEconomy.base_exp_for_level(lvl + 1)
		var xp_pct: float = 0.0 if lvl >= 9 else clampf((float(ds.driver_exp - b_exp) * 100.0) / maxf(1.0, float(n_exp - b_exp)), 0.0, 100.0)
		var cls_r: int = DrEconomy.class_for_rating(ds.rating)
		var max_s_txt := "%d mph" % int(float(ds.max_speed) * 0.002236936) if ds.show_yard else "%d km/h" % int(float(ds.max_speed) * 0.0036)
		var avg_s_txt := "0"
		if ds.travel_second > 0:
			avg_s_txt = "%d mph" % int((float(ds.travel_distance) * 2.236936) / float(ds.travel_second)) if ds.show_yard else "%d km/h" % int((float(ds.travel_distance) * 3.6) / float(ds.travel_second))
		label("LV %d  (%.1f%% XP)" % [lvl + 1, xp_pct], sb_p.position.x + 18, sb_p.position.y + 28, 17, accent, true)
		label("RATING %d  (%s)" % [ds.rating, RATING_CLASS_NAMES[cls_r]], sb_p.position.x + 228, sb_p.position.y + 28, 17, AMBER, true)
		label("CLEARS %d  •  W/L %d/%d  •  ACCIDENTS %d" % [ds.missions_clear_count, ds.win, ds.lose, ds.accident_no], sb_p.position.x + 510, sb_p.position.y + 28, 14, WHITE, true)
		label("TRAVEL %s  •  DRIFT %s  •  PERFECT %d  •  SUB %d  •  MAX %s  •  AVG %s" % [_format_dist(ds.travel_distance, 10000), _format_dist(ds.drift_distance, 1000), ds.perfect_turn, ds.sub_mission, max_s_txt, avg_s_txt], sb_p.position.x + 18, sb_p.position.y + 56, 13, MUTED)

		# 6×4 grid of all 24 Dr. Driving achievements
		var cols := 6
		var cw := (bw - 56.0 - (cols - 1) * 8.0) / float(cols)
		var ch := 102.0
		for i in DrEconomy.ACHIEVEMENTS.size():
			var a: Dictionary = DrEconomy.ACHIEVEMENTS[i]
			var bx := x - bw * 0.5 + 28 + (i % cols) * (cw + 8)
			var by := y - bh * 0.5 + 160 + int(i / float(cols)) * (ch + 10)
			var box := Rect2(bx, by, cw, ch)
			var unlocked: bool = ds.achievement[i]
			var stat_v: int = DrEconomy.achievement_stat(ds, int(a["kind"]))
			var req_v: int = int(a["required"])
			panel(box, Color("243023") if unlocked else PANEL, 12, AMBER if unlocked else RIM, true)
			label("#%02d" % (i + 1), box.position.x + 10, box.position.y + 20, 11, AMBER if unlocked else MUTED, true)
			label("+%d CR" % int(a["coin_reward"]), box.end.x - 10, box.position.y + 20, 11, accent if unlocked else AMBER, true, 1.0)
			label(str(a["description"]), box.position.x + 10, box.position.y + 48, 10, WHITE if unlocked else MUTED)
			var frac_a: float = clampf(float(stat_v) / maxf(1.0, float(req_v)), 0.0, 1.0)
			panel(Rect2(box.position.x + 10, box.end.y - 32, cw - 20, 6), Color("334155"), 3)
			if frac_a > 0.0:
				panel(Rect2(box.position.x + 10, box.end.y - 32, (cw - 20) * frac_a, 6), AMBER if unlocked else CYAN, 3)
			label("UNLOCKED" if unlocked else "%d / %d" % [stat_v, req_v], box.end.x - 10, box.end.y - 10, 10, AMBER if unlocked else MUTED, true, 1.0)

	elif page == "settings":
		panel(Rect2(x - 410, y - 294, 820, 588), GLASS, 24, RIM, true)
		label("SETTINGS", x - 368, y - 234, 40, WHITE, true)
		button("back", Rect2(x + 258, y - 270, 110, 46), "DONE", true, 20)

		var tabs := ["DISPLAY", "CONTROLS", "AUDIO", "GAMEPLAY"]
		var stw := (736.0 - 18.0) / 4.0
		for i in 4:
			button("stab" + str(i), Rect2(x - 368 + i * (stw + 6), y - 202, stw, 40), tabs[i], settings_tab == i, 16)

		if settings_tab == 2:
			button("music_toggle", Rect2(x - 368, y - 148, 360, 40), "MUSIC: " + ("OFF" if ds.music_disabled else "ON"), not ds.music_disabled, 16)
			button("sound_toggle", Rect2(x + 8, y - 148, 360, 40), "SFX: " + ("OFF" if ds.sound_disabled else "ON"), not ds.sound_disabled, 16)
			var a_rows := [
				["master", "MASTER AUDIO", game.sound.master_vol],
				["music", "MUSIC (OPTIONAL)", game.sound.music_vol],
				["engine", "REAL EXHAUST & ENGINE", game.sound.engine_vol],
				["sfx", "CRASH, HORN & SIRENS", game.sound.sfx_vol],
				["ambience", "RAIN & WIND", game.sound.ambience_vol],
				["ui", "UI CLICKS", game.sound.ui_vol],
			]
			for i in a_rows.size():
				var r: Array = a_rows[i]
				var ry := y - 96 + i * 48
				label(r[1], x - 368, ry + 26, 15, MUTED, true)
				_draw_slider("sld_" + str(r[0]), Rect2(x - 80, ry + 4, 348, 32), float(r[2]), 0.0, 1.0, game.sound.muted)
				button("vol_" + str(r[0]), Rect2(x + 286, ry + 2, 82, 36), "%d%%" % roundi(float(r[2]) * 100), false, 14)
			button("mute_all", Rect2(x + 130, y + 224, 238, 44), "UNMUTE AUDIO" if game.sound.muted else "MUTE ALL", game.sound.muted, 16, game.sound.muted)
		else:
			var rows := []
			match settings_tab:
				0:
					var q_prof: Dictionary = DeviceTier.profile(game.quality, OS.has_feature("mobile"))
					var q_tag := str(q_prof["label"])
					if game.max_quality < 3:
						q_tag += "  [MAX %s]" % DeviceTier.TIER_NAMES[game.max_quality]
					var fps_max_lbl: String = str(game.fps_cap_label())
					if game.allowed_fps.size() <= 2:
						fps_max_lbl += "  [LOCKED]"
					rows = [
						["quality", "GRAPHICS", q_tag],
						["fps_cap", "FPS LIMIT", fps_max_lbl],
						["vsync", "VSYNC", "ON  (TEAR-FREE)" if game.vsync_enabled else "OFF  (UNCAPPED)"],
						["weather", "WEATHER", ["CLEAR SKY", "DYNAMIC RAIN"][sim.weather]],
						["show_fps", "FPS COUNTER", "ON" if game.show_fps else "OFF"],
						["free_biome", "FREE DRIVE MAP", Drive.BIOMES[game.free_biome].name.to_upper()],
					]
				1:
					rows = [
						["control_mode", "STEERING", ["WHEEL (±540°)", "LEFT / RIGHT ARROWS", "TILT / ACCEL"][game.control_mode]],
						["left_handed", "WHEEL SIDE", "LEFT SIDE" if ds.left_wheel else "RIGHT SIDE"],
						["wheel_sens", "WHEEL SENSITIVITY", "%d / 9" % (ds.wheel_sensitivity + 5)],
						["right_driver", "DRIVER SIDE", "RIGHT-HAND (RHD)" if ds.right_driver else "LEFT-HAND (LHD)"],
						["show_yard", "UNITS", "MILE / YARD" if ds.show_yard else "KM / METER"],
						["gui_size", "GUI SIZE", ["LARGE", "MEDIUM", "SMALL"][clampi(ds.gui_size, 0, 2)]],
						["manual_gear", "GEARBOX", "MANUAL  (1–6)" if sim.manual_gear else "AUTO"],
						["control_opacity", "HUD OPACITY", "%d%%" % roundi(float(game.control_opacity) * 100.0)],
					]
				_:
					rows = [
						["difficulty", "DIFFICULTY", ["ROOKIE", "PRO", "MASTER"][sim.difficulty]],
						["traffic_density", "TRAFFIC", ["LIGHT", "NORMAL", "HEAVY"][sim.traffic_density]],
						["haptics", "HAPTICS", "ON" if game.haptics else "OFF"],
						["shake_scale", "CAMERA SHAKE", ["OFF", "LOW (50%)", "FULL (100%)"][0 if game.shake_scale < 0.1 else (1 if game.shake_scale < 0.8 else 2)]],
						["reduce_flash", "REDUCE FLASH", "ON" if game.reduce_flash else "OFF"],
						["colorblind", "COLORBLIND MODE", ["OFF", "PROTANOPIA", "DEUTERANOPIA", "TRITANOPIA"][clampi(game.colorblind, 0, 3)]],
					]
			var row_h := 43.0 if rows.size() > 6 else 54.0
			var btn_h := 36.0 if rows.size() > 6 else 42.0
			for i in rows.size():
				var r: Array = rows[i]
				var ry := y - 140 + i * row_h
				label(r[1], x - 368, ry + (23 if rows.size() > 6 else 26), 15 if rows.size() > 6 else 16, MUTED, true)
				button(r[0], Rect2(x - 10, ry, 378, btn_h), r[2], false, 14 if rows.size() > 6 else 15)

		button("reset_profile", Rect2(x - 368, y + 224, 290, 44), "CONFIRM RESET?" if confirm_reset else "RESET PROGRESS", false, 17, confirm_reset)
		if game.control_mode == 2 and settings_tab != 2:
			button("calibrate_tilt", Rect2(x + 30, y + 224, 338, 44), "CALIBRATE TILT", true, 17)
		elif settings_tab != 2:
			label("%s  •  ~%d FPS" % [game.device_tier_summary(), roundi(game.fps_smooth)], x + 368, y + 252, 12, accent, true, 1.0)

	elif page in ["handoff", "duel_result"]:
		var swap := page == "handoff"
		var diff: float = game.first_time - cs.elapsed
		var tie: bool = absf(diff) < 0.05 and game.first_collisions == cs.collisions
		var p1_win: bool = (diff <= -0.05) or (absf(diff) < 0.05 and game.first_collisions < cs.collisions)
		var title := "DEAD HEAT" if tie else ("DRIVER 1 WINS" if p1_win else "DRIVER 2 WINS")
		panel(Rect2(x - 320, y - 216, 640, 432), GLASS, 24, RIM, true)
		label("PASS & PLAY  •  SHARED DR. DRIVING SEED", x, y - 156, 16, CYAN, true, 0.5)
		label("PASS TO DRIVER 2" if swap else title, x, y - 82, 48, WHITE, true, 0.5)
		label("Driver 1   %.2f s  (%d hits)" % [game.first_time, game.first_collisions], x, y - 32, 21, MUTED, false, 0.5)
		if not swap:
			label("Driver 2   %.2f s  (%d hits)" % [cs.elapsed, cs.collisions], x, y + 4, 21, MUTED, false, 0.5)
			if game.last_gold_bonus > 0:
				label("+%d GOLD  •  RATING %d" % [game.last_gold_bonus, ds.rating], x, y + 28, 13, AMBER, true, 0.5)
		else:
			label("Race P1's holographic ghost!", x, y + 4, 16, accent, true, 0.5)
		button("handoff" if swap else "again", Rect2(x - 240, y + 42, 480, 58), "START RUN 2" if swap else "REMATCH", true, 23)
		button("routes", Rect2(x - 240, y + 114, 480, 54), "MISSIONS", false, 21)

	elif page == "result":
		panel(Rect2(x - 330, y - 304, 660, 608), GLASS, 24, RIM, true)
		label(str(MISSION_CATALOG[clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)][0]).to_upper(), x, y - 252, 18, accent, true, 0.5)
		var headline: String = ("NEW RECORD!" if game.result_new_record else "MISSION SUCCESS") if cs.won else cs.result.to_upper()
		label(headline, x, y - 196, 44, accent if cs.won else alert_c, true, 0.5)
		for s_i in 3:
			star_shape(Vector2(x - 58 + s_i * 58, y - 148), 20.0, s_i < cs.stars)

		# Dr. Driving result rows: Last Record, Mission Score, Reward, animated Driver Level XP%
		var ry_base := y - 108.0
		var exp_a: float = float(game.snap_exp)
		var exp_b: float = float(ds.driver_exp)
		var exp_cur: float = clampf(exp_a + clampf((cs.mode_time - 2.6) * 0.5, 0.0, 1.0) * (exp_b - exp_a), exp_a, maxf(exp_a, exp_b))
		var lvl_r: int = DrEconomy.level_for_exp(exp_cur)
		var xp_base := float(DrEconomy.base_exp_for_level(lvl_r))
		var xp_next := float(DrEconomy.base_exp_for_level(lvl_r + 1))
		var xp_p := 0 if lvl_r > 8 else int(((exp_cur - xp_base) * 10000.0) / maxf(1.0, xp_next - xp_base))
		var r_rows := [
			["Last Record", str(game.result_last_record), WHITE],
			["Mission Score", str(game.result_record if cs.won else int(cs.score * 100.0)), accent if game.result_new_record else WHITE],
			["Mission Reward", "%d Coin (+%d bonus)" % [int(game.result_reward), cs.coins_acquired], AMBER],
			["Driver Level %d" % (lvl_r + 1), "%d.%02d%%" % [int(xp_p / 100), xp_p % 100], CYAN],
		]
		for i in r_rows.size():
			var rr: Array = r_rows[i]
			var r_box := Rect2(x - 248, ry_base + i * 32, 496, 28)
			panel(r_box, PANEL, 8, RIM)
			label(str(rr[0]), r_box.position.x + 14, r_box.position.y + 20, 15, MUTED, true)
			label(str(rr[1]), r_box.end.x - 14, r_box.position.y + 20, 15, rr[2], true, 1.0)

		if game.last_daily_bonus > 0 or game.last_gold_bonus > 0:
			var b_parts: Array[String] = []
			if game.last_daily_bonus > 0:
				b_parts.append("+%d CR DAILY" % game.last_daily_bonus)
			if game.last_gold_bonus > 0:
				b_parts.append("+%d G" % game.last_gold_bonus)
			label("  •  ".join(b_parts), x, y + 32, 14, AMBER, true, 0.5)
		elif cs.new_badges.size() > 0:
			label("NEW ACHIEVEMENT UNLOCKED (+%d)" % cs.new_badges.size(), x, y + 32, 14, AMBER, true, 0.5)

		var has_next: bool = cs.won and int(game.active_slot) < MISSION_CATALOG.size() - 1 and int(game.active_slot) not in [10, 11]
		if has_next:
			button("next_mode", Rect2(x - 248, y + 48, 496, 54), "NEXT MISSION", true, 22)
			button("again", Rect2(x - 248, y + 112, 240, 50), "RETRY", false, 19)
			button("garage", Rect2(x + 8, y + 112, 240, 50), "GARAGE", false, 19)
			button("routes", Rect2(x - 248, y + 172, 240, 48), "MISSIONS", false, 19)
			button("title", Rect2(x + 8, y + 172, 240, 48), "TITLE", false, 19)
		else:
			button("again", Rect2(x - 248, y + 48, 496, 54), "DRIVE AGAIN", true, 22)
			button("garage", Rect2(x - 248, y + 112, 240, 50), "GARAGE", false, 19)
			button("routes", Rect2(x + 8, y + 112, 240, 50), "MISSIONS", false, 19)
			button("badges", Rect2(x - 248, y + 172, 240, 48), "PROFILE", false, 19)
			button("title", Rect2(x + 8, y + 172, 240, 48), "TITLE", false, 19)
		label("Saved to save.json  •  Condition %d%%  •  Perfect %d" % [cs.condition, cs.perfect_turns], x, y + 260, 13, MUTED, false, 0.5)

	else: # pause
		panel(Rect2(x - 290, y - 278, 580, 556), GLASS, 24, RIM, true)
		label("DOCTRATE  /  DR. DRIVING", x, y - 224, 17, accent, true, 0.5)
		label("PAUSED", x, y - 156, 52, WHITE, true, 0.5)
		label("%s   •   %d CR   •   %d G" % [str(MISSION_CATALOG[clampi(int(game.active_slot), 0, MISSION_CATALOG.size() - 1)][0]), ds.coin, ds.gold], x, y - 114, 18, MUTED, false, 0.5)
		button("resume", Rect2(x - 236, y - 82, 472, 60), "RESUME", true, 24)
		button("routes", Rect2(x - 236, y - 8, 228, 56), "MISSIONS", false, 20)
		button("garage", Rect2(x + 8, y - 8, 228, 56), "GARAGE", false, 20)
		button("settings", Rect2(x - 236, y + 62, 228, 56), "SETTINGS", false, 20)
		button("again", Rect2(x + 8, y + 62, 228, 56), "RESTART", false, 20)
		button("quality", Rect2(x - 236, y + 132, 472, 52), "GRAPHICS  /  " + DeviceTier.TIER_NAMES[clampi(game.quality, 0, 3)] + ("  [MAX]" if game.max_quality == 0 else ""), false, 19)
		button("title", Rect2(x - 236, y + 196, 472, 48), "MAIN MENU", false, 18)

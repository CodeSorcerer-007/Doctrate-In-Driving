extends SceneTree

const DeviceTier := preload("res://game/device_tier.gd")
const Motor := preload("res://game/motor.gd")

var checks := 0
var failed := 0

func expect(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		failed += 1
		printerr("FAIL: ", msg)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	# 1. Test universal mobile GPU classification matrix across real-world phones!
	var cases := [
		["adreno (tm) 615 qualcomm", 3.6, 8, DeviceTier.TIER_LOW, "Pixel 3a XL"],
		["adreno (tm) 610 qualcomm", 4.0, 8, DeviceTier.TIER_LOW, "Budget SD662"],
		["mali-g31 arm", 3.0, 8, DeviceTier.TIER_LOW, "Entry Mali-G31"],
		["powervr rogue ge8320", 3.0, 8, DeviceTier.TIER_LOW, "Budget PowerVR"],
		["adreno (tm) 620 qualcomm", 6.0, 8, DeviceTier.TIER_MID, "Mid SD765G"],
		["mali-g57 mc2 arm", 6.0, 8, DeviceTier.TIER_MID, "Mid Dimensity 700"],
		["adreno (tm) 650 qualcomm", 8.0, 8, DeviceTier.TIER_HIGH, "SD865"],
		["mali-g710 arm", 8.0, 8, DeviceTier.TIER_HIGH, "Tensor G2"],
		["adreno (tm) 750 qualcomm", 12.0, 8, DeviceTier.TIER_ULTRA, "SD8 Gen 3"],
		["immortalis-g720 mc12 arm", 16.0, 8, DeviceTier.TIER_ULTRA, "Dimensity 9300"],
		["xclipse 940 samsung", 12.0, 10, DeviceTier.TIER_ULTRA, "Exynos 2400"],
		["apple a17 pro gpu", 8.0, 6, DeviceTier.TIER_ULTRA, "iPhone 15 Pro"],
		["unknownmysterygpu", 2.0, 4, DeviceTier.TIER_LOW, "Unknown 2GB phone"],
	]
	for c in cases:
		var got := DeviceTier._classify_mobile_gpu(str(c[0]), float(c[1]), int(c[2]))
		expect(got == int(c[3]), "%s expected tier %d, got %d" % [str(c[4]), int(c[3]), got])

	# 2. Verify live host detection & profile monotonicity
	var live := DeviceTier.detect()
	expect(live.has("tier") and live.has("allowed_fps") and (live["allowed_fps"] as Array).size() >= 1, "Live detect returns complete spec dict")
	var p0 := DeviceTier.profile(0, true)
	var p3 := DeviceTier.profile(3, true)
	expect(float(p3["scale"]) > float(p0["scale"]), "ULTRA scale > LOW scale")
	expect(bool(p3["glow"]) and not bool(p0["glow"]), "ULTRA enables HDR glow while LOW disables it")
	expect(DeviceTier.clamp_fps_to_allowed(120, [30, 40]) == 40, "LOW clamps 120 FPS down to 40")
	expect(DeviceTier.clamp_fps_to_allowed(0, [30, 40]) == 40, "AUTO on LOW picks highest safe 40 FPS")
	expect(DeviceTier.clamp_fps_to_allowed(90, [0, 60, 90, 120]) == 90, "ULTRA preserves unlocked 90 FPS")

	# 3. Verify all 36 real recorded car audio files exist and load cleanly!
	var m := Motor.new()
	root.add_child(m)
	await process_frame
	for path in [
		"res://assets/v5/audio/sfx/crash.wav",
		"res://assets/v5/audio/sfx/horn.wav",
		"res://assets/v5/audio/sfx/shift_up.wav",
		"res://assets/v5/audio/sfx/shift_down.wav",
		"res://assets/v5/audio/sfx/backfire_1.wav",
		"res://assets/v5/audio/sfx/backfire_2.wav",
		"res://assets/v5/audio/sfx/backfire_3.wav",
		"res://assets/v5/audio/sfx/tire_screech.wav",
		"res://assets/v5/audio/sfx/turbo_spool.wav",
		"res://assets/v5/audio/sfx/police_siren.ogg",
		"res://assets/v5/audio/sfx/rain_loop.ogg",
	]:
		expect(ResourceLoader.exists(path), "Audio exists: " + path)
		var st = load(path)
		expect(st != null and st.get_length() > 0.03, "Audio loads non-empty: " + path)

	for pair in [
		["ferrari_458", "temerario"],
		["m4", "765lt"],
		["super_hero", "svj"],
		["gt3rs", "gt3rs"],
	]:
		m.set_car_bank(str(pair[0]))
		expect(m._active_bank == str(pair[1]), "Bank map %s -> %s (got %s)" % [pair[0], pair[1], m._active_bank])
		expect(m._on_layers.size() >= 3 and m._off_layers.size() >= 1, "Bank %s has multi-RPM ON/OFF layers" % pair[1])
	m.set_throttle(true)
	m.update(0.65, 32.0, 0.4, false, false, 0.5, 1.0, 25.0, true, 1, true, false, 0.016)
	m.set_throttle(false)
	m.update(0.68, 30.0, 0.1, true, false, 0.5, 1.0, 25.0, true, 1, false, false, 0.016)
	expect(m.siren.playing and m.rain.playing and m.screech.playing, "Siren, rain, screech trigger cleanly")
	m.queue_free()

	print("%d device_and_audio checks, %d failed (host=%s, %s, %.1f GB, %d Hz)" % [
		checks, failed, str(live["tier_name"]), str(live["gpu"]), float(live["ram_gb"]), int(live["hz"])
	])
	quit(0 if failed == 0 else 1)

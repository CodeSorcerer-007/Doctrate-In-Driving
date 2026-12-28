extends Node

# Original 6-bus procedural audio & 16-second 4-section synthwave cruise soundtrack (zero external assets).
const RATE := 22050

var music := AudioStreamPlayer.new()
var motor := AudioStreamPlayer.new()
var screech := AudioStreamPlayer.new()
var wind := AudioStreamPlayer.new()
var siren := AudioStreamPlayer.new()
var rain := AudioStreamPlayer.new()
var rumble := AudioStreamPlayer.new()
var ambience := AudioStreamPlayer.new()

var sfx_impact := AudioStreamPlayer.new()
var sfx_ui := AudioStreamPlayer.new()
var sfx_horn := AudioStreamPlayer.new()
var sfx_shift := AudioStreamPlayer.new()
var sfx_tick := AudioStreamPlayer.new()
var sfx_chime := AudioStreamPlayer.new()
var sfx_win := AudioStreamPlayer.new()
var sfx_fail := AudioStreamPlayer.new()
var sfx_beep := AudioStreamPlayer.new()
var sfx_alert := AudioStreamPlayer.new()
var sfx_cam := AudioStreamPlayer.new()
var sfx_cone := AudioStreamPlayer.new()
var sfx_blowoff := AudioStreamPlayer.new()
var sfx_badge := AudioStreamPlayer.new()

var master_vol := 0.85
var music_vol := 0.45
var engine_vol := 0.78
var sfx_vol := 0.85
var ambience_vol := 0.72
var ui_vol := 0.85
var muted := false
var music_muted := false
var sfx_muted := false
var _bg_muted := false
var last_pitch_base := 1.0
var _duck := 1.0
var _last_music_out := -1.0
var _prev_signal_blink := false

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026

	music.bus = &"Music"
	motor.bus = &"Engine"
	screech.bus = &"SFX"
	wind.bus = &"Ambience"
	siren.bus = &"SFX"
	rain.bus = &"Ambience"
	rumble.bus = &"SFX"
	ambience.bus = &"Ambience"
	sfx_ui.bus = &"UI"
	for p in [sfx_impact, sfx_horn, sfx_shift, sfx_tick, sfx_chime, sfx_win, sfx_fail, sfx_beep, sfx_alert, sfx_cam, sfx_cone, sfx_blowoff, sfx_badge]:
		p.bus = &"SFX"
		p.max_polyphony = 3

	music.stream = _make_cruise_music(RATE * 16)
	motor.stream = _make_engine_loop(RATE)
	screech.stream = _make_screech_loop(RATE, rng)
	wind.stream = _make_wind_loop(RATE, rng)
	siren.stream = _make_siren_loop(RATE * 2)
	rain.stream = _make_rain_loop(RATE * 2, rng)
	rumble.stream = _make_rumble_loop(RATE)
	ambience.stream = _make_ambience_loop(RATE * 2, rng)

	sfx_impact.stream = _make_impact(int(RATE * 0.44), rng)
	sfx_ui.stream = _make_tone_burst(int(RATE * 0.052), 780.0, 1080.0, 42.0)
	sfx_horn.stream = _make_horn(int(RATE * 0.34))
	sfx_shift.stream = _make_shift(int(RATE * 0.11), rng)
	sfx_tick.stream = _make_tone_burst(int(RATE * 0.032), 1180.0, 620.0, 75.0)
	sfx_chime.stream = _make_chime(int(RATE * 0.28), [587.3, 880.0, 1174.6])
	sfx_win.stream = _make_chime(int(RATE * 0.72), [523.25, 659.25, 783.99, 1046.5])
	sfx_badge.stream = _make_chime(int(RATE * 0.60), [659.25, 830.61, 987.77, 1318.5])
	sfx_fail.stream = _make_fail(int(RATE * 0.45))
	sfx_beep.stream = _make_tone_burst(int(RATE * 0.09), 920.0, 920.0, 18.0)
	sfx_alert.stream = _make_alert(int(RATE * 0.28))
	sfx_cam.stream = _make_shutter(int(RATE * 0.16), rng)
	sfx_cone.stream = _make_tone_burst(int(RATE * 0.11), 240.0, 110.0, 26.0)
	sfx_blowoff.stream = _make_blowoff(int(RATE * 0.28), rng)

	for p in [music, motor, screech, wind, siren, rain, rumble, ambience, sfx_impact, sfx_ui, sfx_horn, sfx_shift, sfx_tick, sfx_chime, sfx_win, sfx_fail, sfx_beep, sfx_alert, sfx_cam, sfx_cone, sfx_blowoff, sfx_badge]:
		add_child(p)
	apply_volumes()

func pause_for_bg(bg: bool) -> void:
	_bg_muted = bg
	apply_volumes()

func apply_volumes() -> void:
	var eff_master := 0.0 if (muted or _bg_muted) else master_vol
	_set_bus(&"Master", eff_master)
	_last_music_out = 0.0 if music_muted else (music_vol * _duck)
	_set_bus(&"Music", _last_music_out)
	_set_bus(&"Engine", 0.0 if sfx_muted else engine_vol)
	_set_bus(&"SFX", 0.0 if sfx_muted else sfx_vol)
	_set_bus(&"UI", 0.0 if sfx_muted else ui_vol)
	_set_bus(&"Ambience", 0.0 if sfx_muted else ambience_vol)

func _set_bus(bus_name: StringName, val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var v := clampf(val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, v <= 0.005)
	if v > 0.005:
		AudioServer.set_bus_volume_linear(idx, v * v)

func _pcm(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var s := AudioStreamWAV.new()
	var n := samples.size()
	var pad := 4 if looped else 0
	var data := PackedByteArray()
	data.resize((n + pad) * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(samples[i], -0.99, 0.99) * 32766.0))
	for i in pad:
		data.encode_s16((n + i) * 2, int(clampf(samples[i % maxi(1, n)], -0.99, 0.99) * 32766.0))
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if looped and n > 1:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = n - 1
	return s

func _make_cruise_music(n: int) -> AudioStreamWAV:
	# Rich 16-second 4-section coastal synthwave loop (Fmaj7 - Dm7 - Bbmaj7 - Csus4 with arp & groove)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var chords := [
		[174.61, 220.00, 261.63, 329.63], # Fmaj7
		[146.83, 174.61, 220.00, 261.63], # Dm7
		[116.54, 146.83, 174.61, 220.00], # Bbmaj7
		[130.81, 174.61, 196.00, 261.63], # Csus4
		[174.61, 220.00, 261.63, 349.23], # F6/9
		[164.81, 196.00, 246.94, 293.66], # Em7
		[146.83, 174.61, 220.00, 261.63], # Dm7
		[130.81, 164.81, 196.00, 246.94], # Cmaj7
	]
	for i in n:
		var t := float(i) / float(RATE)
		var bar := int(floor(t * 0.5)) % 8 # 2s per chord = 16s full progression
		var sec := int(floor(t / 4.0)) % 4 # 4 sections!
		var ch: Array = chords[bar]
		var beat := fmod(t * 2.0, 1.0)
		var eighth := fmod(t * 4.0, 1.0)
		var arp_idx := int(floor(t * 4.0)) % 4
		var pad := 0.0
		for f in ch:
			pad += (sin(TAU * float(f) * t) + 0.25 * sin(TAU * float(f) * 1.003 * t)) * 0.036
		var bass_env := exp(-beat * (3.6 if sec != 2 else 2.8))
		var bass_oct := 0.5 if (sec != 2 or int(floor(t * 2.0)) % 2 == 0) else 1.0
		var bass := (sin(TAU * float(ch[0]) * bass_oct * t) + 0.35 * sin(TAU * float(ch[0]) * bass_oct * 2.0 * t)) * (0.11 if sec > 0 else 0.08) * bass_env
		var arp := 0.0
		if sec == 1 or sec == 2:
			arp = sin(TAU * float(ch[arp_idx]) * 2.0 * t) * 0.038 * exp(-eighth * 11.0)
		elif sec == 3:
			arp = sin(TAU * float(ch[3 - arp_idx]) * 2.0 * t) * 0.025 * exp(-eighth * 7.5)
		var shimmer := sin(TAU * float(ch[3]) * 2.0 * t) * 0.018 * (0.5 + 0.5 * sin(t * 1.2))
		buf[i] = (pad + bass + arp + shimmer) * 0.88
	return _pcm(buf, true)

func _make_engine_loop(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var ph := TAU * 44.0 * t + 0.08 * sin(TAU * 11.0 * t)
		var v := sin(ph) * 0.34 + sin(ph * 2.0) * 0.28 + sin(ph * 3.0) * 0.14 + sin(ph * 4.0) * 0.08 + sin(ph * 6.0) * 0.045
		buf[i] = v * (0.88 + 0.12 * sin(ph * 0.5))
	return _pcm(buf, true)

func _make_screech_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var raw := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.25)
		buf[i] = ((raw - lp) * 0.48 + sin(TAU * 1380.0 * t + 2.1 * sin(TAU * 19.0 * t)) * 0.24) * 0.65
	return _pcm(buf, true)

func _make_wind_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.08)
		buf[i] = lp * (0.7 + 0.3 * sin(TAU * 2.0 * t))
	return _pcm(buf, true)

func _make_rain_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var raw := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, raw, 0.42)
		buf[i] = lp * 0.38
	return _pcm(buf, true)

func _make_rumble_loop(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		buf[i] = sin(TAU * 58.0 * t) * (0.45 + 0.45 * sin(TAU * 18.0 * t))
	return _pcm(buf, true)

func _make_siren_loop(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var freq := 680.0 + 360.0 * (0.5 - 0.5 * cos(TAU * t * 0.5))
		ph += TAU * freq / float(RATE)
		buf[i] = (sin(ph) * 0.55 + sin(ph * 2.0) * 0.16) * 0.42
	return _pcm(buf, true)

func _make_ambience_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.04)
		buf[i] = lp * (0.45 + 0.35 * sin(TAU * t * 0.5))
	return _pcm(buf, true)

func _make_impact(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var noise := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.52)
		buf[i] = (sin(TAU * (110.0 - 175.0 * t) * t) * 0.62 + noise * 0.58) * exp(-12.5 * t)
	return _pcm(buf, false)

func _make_horn(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var env := minf(1.0, t / 0.015) * clampf((float(n) / float(RATE) - t) / 0.035, 0.0, 1.0)
		buf[i] = (sin(TAU * 349.2 * t) + sin(TAU * 440.0 * t)) * 0.25 * env
	return _pcm(buf, false)

func _make_shift(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var pop := sin(TAU * (145.0 - 65.0 * t) * t) * 0.52
		buf[i] = (pop + rng.randf_range(-0.32, 0.32)) * exp(-30.0 * t)
	return _pcm(buf, false)

func _make_shutter(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		buf[i] = (rng.randf_range(-0.9, 0.9) * exp(-55.0 * t) + sin(TAU * 1480.0 * t) * 0.25 * exp(-18.0 * t))
	return _pcm(buf, false)

func _make_blowoff(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.36)
		buf[i] = lp * (0.45 * sin(t / (float(n) / float(RATE)) * PI))
	return _pcm(buf, false)

func _make_tone_burst(n: int, f0: float, f1: float, decay: float) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var freq := lerpf(f0, f1, float(i) / maxf(1.0, float(n)))
		buf[i] = sin(TAU * freq * t) * 0.38 * exp(-decay * t)
	return _pcm(buf, false)

func _make_chime(n: int, freqs: Array) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var dur := float(n) / float(RATE)
	var seg := dur / float(freqs.size())
	for i in n:
		var t := float(i) / float(RATE)
		var v := 0.0
		for k in freqs.size():
			var lt := t - float(k) * seg * 0.72
			if lt >= 0.0:
				v += (sin(TAU * float(freqs[k]) * lt) + 0.25 * sin(TAU * float(freqs[k]) * 2.0 * lt)) * exp(-6.8 * lt)
		buf[i] = v * 0.26
	return _pcm(buf, false)

func _make_fail(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var f := 220.0 - 110.0 * (t / (float(n) / float(RATE)))
		buf[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * 0.32 * exp(-4.5 * t)
	return _pcm(buf, false)

func _make_alert(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var tone := 520.0 if fmod(t, 0.14) < 0.07 else 390.0
		buf[i] = sin(TAU * tone * t) * 0.32 * (1.0 - t / (float(n) / float(RATE)))
	return _pcm(buf, false)

func ui_click() -> void:
	if sfx_muted or muted:
		return
	sfx_ui.pitch_scale = randf_range(0.95, 1.06)
	sfx_ui.play()

func countdown_beep(go := false) -> void:
	sfx_beep.pitch_scale = 1.48 if go else 0.92
	sfx_beep.play()

func handle_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"crash":
			var str_v: float = float(ev.get("strength", 0.7))
			sfx_impact.volume_db = lerpf(-12.0, -2.0, str_v)
			sfx_impact.pitch_scale = randf_range(0.86, 1.12)
			sfx_impact.play()
			_duck = 0.35
		"near_miss":
			sfx_chime.pitch_scale = 0.95 + float(ev.get("combo", 1)) * 0.08
			sfx_chime.play()
		"slipstream":
			sfx_blowoff.pitch_scale = 1.25
			sfx_blowoff.play()
		"speed_cam":
			sfx_cam.play()
		"cone":
			sfx_cone.pitch_scale = randf_range(0.9, 1.25)
			sfx_cone.play()
		"blowoff":
			sfx_blowoff.pitch_scale = randf_range(0.95, 1.12)
			sfx_blowoff.play()
		"badge":
			sfx_badge.play()
		"shift", "shift_auto":
			sfx_shift.pitch_scale = 0.85 if ev.get("reverse", false) else randf_range(0.95, 1.14)
			sfx_shift.play()
		"horn":
			sfx_horn.play()
		"checkpoint":
			sfx_chime.pitch_scale = 1.25
			sfx_chime.play()
		"park_beep":
			sfx_beep.pitch_scale = 1.55 if ev.get("aligned", false) else (0.95 + float(ev.get("urgency", 0.0)) * 0.45)
			sfx_beep.play()
		"red_light":
			sfx_alert.play()
		"perfect_turn":
			sfx_chime.pitch_scale = 1.18 + float(ev.get("combo", 1)) * 0.06
			sfx_chime.play()
		"good_turn", "drift_bank":
			sfx_chime.pitch_scale = 1.02
			sfx_chime.play()
		"submission":
			sfx_badge.pitch_scale = 1.12
			sfx_badge.play()
		"reroute", "warn":
			sfx_beep.pitch_scale = 0.72
			sfx_beep.play()
		"brake_fail":
			sfx_alert.pitch_scale = 0.78
			sfx_alert.play()
		"win":
			sfx_win.play()
		"fail":
			sfx_fail.play()

func update(rpm_val: float, speed_abs: float, slip_val: float, braking_hard: bool, on_rumble: bool, rain_amt: float, pitch_base: float, pursuit_gap: float, pursuit_active: bool, signal_dir: int, signal_blink: bool, paused: bool, dt: float) -> void:
	_duck = lerpf(_duck, 1.0 if not paused else 0.52, 1.0 - exp(-dt * 4.5))
	var m_out := 0.0 if music_muted else (music_vol * _duck)
	if absf(m_out - _last_music_out) > 0.005:
		_last_music_out = m_out
		_set_bus(&"Music", m_out)

	if not music.playing:
		music.play()
	music.pitch_scale = lerpf(music.pitch_scale, 1.0 + clampf(speed_abs / 120.0, 0.0, 0.14) + (0.06 if pursuit_active else 0.0), 1.0 - exp(-dt * 3.0))

	if rain_amt > 0.1:
		if not rain.playing: rain.play()
		rain.volume_db = lerpf(-28.0, -14.0, rain_amt)
	elif rain.playing:
		rain.stop()

	if paused:
		for l in [motor, screech, wind, siren, rumble]:
			if l.playing: l.stop()
		if not ambience.playing: ambience.play()
		ambience.volume_db = -26.0
		return

	if not motor.playing: motor.play()
	if not wind.playing: wind.play()
	if not ambience.playing: ambience.play()

	last_pitch_base = lerpf(last_pitch_base, pitch_base, 1.0 - exp(-dt * 8.0))
	var target_pitch := clampf((0.68 + 2.35 * rpm_val) * last_pitch_base, 0.45, 3.8)
	motor.pitch_scale = lerpf(motor.pitch_scale, target_pitch, 1.0 - exp(-dt * 11.0))
	motor.volume_db = lerpf(-22.0, -7.5, clampf(rpm_val, 0.0, 1.0))

	var wind_frac := clampf(speed_abs / 46.0, 0.0, 1.0)
	wind.volume_db = lerpf(-42.0, -13.0, wind_frac)
	wind.pitch_scale = 0.72 + wind_frac * 0.65
	ambience.volume_db = -22.0

	if on_rumble:
		if not rumble.playing: rumble.play()
		rumble.volume_db = lerpf(-26.0, -13.0, clampf(speed_abs / 30.0, 0.0, 1.0))
	elif rumble.playing:
		rumble.stop()

	var tire_amt := 0.0
	if speed_abs > 5.5 and (braking_hard or absf(slip_val) > 0.30):
		tire_amt = clampf((absf(slip_val) * 0.9 + (0.65 if braking_hard else 0.0)) * clampf(speed_abs / 18.0, 0.2, 1.0), 0.0, 1.0)
	if tire_amt > 0.06:
		if not screech.playing: screech.play()
		screech.volume_db = lerpf(-34.0, -11.0, tire_amt)
		screech.pitch_scale = 0.88 + tire_amt * 0.36
	elif screech.playing:
		screech.stop()

	if pursuit_active:
		if not siren.playing: siren.play()
		var prox := clampf(1.0 - pursuit_gap / 85.0, 0.1, 1.0)
		siren.volume_db = lerpf(-32.0, -10.5, prox)
		siren.pitch_scale = 0.94 + prox * 0.12
	elif siren.playing:
		siren.stop()

	if signal_dir != 0 and signal_blink and not _prev_signal_blink:
		sfx_tick.pitch_scale = 1.08
		sfx_tick.play()
	_prev_signal_blink = (signal_dir != 0 and signal_blink)

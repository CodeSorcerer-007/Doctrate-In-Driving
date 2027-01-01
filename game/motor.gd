extends Node

# Doctrate Driving v5.1 — Real Recorded Multi-Sample Supercar Audio Engine
# Replaces procedural sine/sawtooth engine loops with real CC BY 3.0 / CC0 / MIT recordings:
# - Porsche 911 GT3 RS (flat-6), Lamborghini Temerario (Novitec V8),
#   Lamborghini Aventador SVJ (V12), McLaren 765LT (twin-turbo V8 Fi Exhaust)
# - Real ON-throttle + OFF-throttle multi-RPM crossfading (Forza/GT7 style)
# - Real exhaust backfire pops on lift-off/downshift, real gear shifts, turbo spool,
#   real road tire screech, real car crash, real car horn, real police siren, real rain!

const RATE := 24000
const AUDIO_ROOT := "res://assets/v5/audio"

# Each bank lists [rpm_center, res_path] sorted ascending for seamless RPM crossfading
const ENGINE_BANKS := {
	"temerario": {
		"base_scale": 1.0,
		"turbo_gain": 0.08,
		"on": [
			[1000.0, AUDIO_ROOT + "/engines/temerario/on_1000.wav"],
			[3000.0, AUDIO_ROOT + "/engines/temerario/on_3000.wav"],
			[5000.0, AUDIO_ROOT + "/engines/temerario/on_5000.wav"],
			[7000.0, AUDIO_ROOT + "/engines/temerario/on_7000.wav"],
		],
		"off": [
			[2000.0, AUDIO_ROOT + "/engines/temerario/off_2000.wav"],
			[4000.0, AUDIO_ROOT + "/engines/temerario/off_4000.wav"],
			[6000.0, AUDIO_ROOT + "/engines/temerario/off_6000.wav"],
		],
	},
	"765lt": {
		"base_scale": 1.0,
		"turbo_gain": 0.34,
		"on": [
			[1000.0, AUDIO_ROOT + "/engines/765lt/on_1000.wav"],
			[3000.0, AUDIO_ROOT + "/engines/765lt/on_3000.wav"],
			[5000.0, AUDIO_ROOT + "/engines/765lt/on_5000.wav"],
			[7000.0, AUDIO_ROOT + "/engines/765lt/on_7000.wav"],
		],
		"off": [
			[3000.0, AUDIO_ROOT + "/engines/765lt/off_3000.wav"],
			[5000.0, AUDIO_ROOT + "/engines/765lt/off_5000.wav"],
			[7000.0, AUDIO_ROOT + "/engines/765lt/off_7000.wav"],
		],
	},
	"svj": {
		"base_scale": 1.0,
		"turbo_gain": 0.04,
		"on": [
			[950.0,  AUDIO_ROOT + "/engines/svj/on_950.wav"],
			[3000.0, AUDIO_ROOT + "/engines/svj/on_3000.wav"],
			[5000.0, AUDIO_ROOT + "/engines/svj/on_5000.wav"],
			[7000.0, AUDIO_ROOT + "/engines/svj/on_7000.wav"],
		],
		"off": [
			[2000.0, AUDIO_ROOT + "/engines/svj/off_2000.wav"],
		],
	},
	"gt3rs": {
		"base_scale": 1.0,
		"turbo_gain": 0.0,
		"on": [
			[2000.0, AUDIO_ROOT + "/engines/gt3rs/on_2000.wav"],
			[6000.0, AUDIO_ROOT + "/engines/gt3rs/on_6000.wav"],
			[8000.0, AUDIO_ROOT + "/engines/gt3rs/on_8000.wav"],
		],
		"off": [
			[2000.0, AUDIO_ROOT + "/engines/gt3rs/off_2000.wav"],
			[6000.0, AUDIO_ROOT + "/engines/gt3rs/off_6000.wav"],
			[8000.0, AUDIO_ROOT + "/engines/gt3rs/off_8000.wav"],
		],
	},
}

var music := AudioStreamPlayer.new()
var screech := AudioStreamPlayer.new()
var wind := AudioStreamPlayer.new()
var siren := AudioStreamPlayer.new()
var rain := AudioStreamPlayer.new()
var rumble := AudioStreamPlayer.new()
var ambience := AudioStreamPlayer.new()
var turbo_loop := AudioStreamPlayer.new()

var _on_layers: Array[Dictionary] = []  # {player: AudioStreamPlayer, rpm: float}
var _off_layers: Array[Dictionary] = [] # {player: AudioStreamPlayer, rpm: float}
var _active_bank := ""
var _bank_pitch_mult := 1.0
var _turbo_gain := 0.08
var _load_smooth := 0.0
var _prev_throttle := false
var _throttle_on := false
var _pop_cooldown := 0.0

var sfx_impact := AudioStreamPlayer.new()
var sfx_ui := AudioStreamPlayer.new()
var sfx_horn := AudioStreamPlayer.new()
var sfx_shift_up := AudioStreamPlayer.new()
var sfx_shift_down := AudioStreamPlayer.new()
var sfx_backfires: Array[AudioStreamPlayer] = []
var sfx_tick := AudioStreamPlayer.new()
var sfx_chime := AudioStreamPlayer.new()
var sfx_win := AudioStreamPlayer.new()
var sfx_fail := AudioStreamPlayer.new()
var sfx_beep := AudioStreamPlayer.new()
var sfx_alert := AudioStreamPlayer.new()
var sfx_cam := AudioStreamPlayer.new()
var sfx_cone := AudioStreamPlayer.new()
var sfx_badge := AudioStreamPlayer.new()

var master_vol := 0.85
var music_vol := 0.30 # Subtle behind real supercar exhaust note
var engine_vol := 0.86
var sfx_vol := 0.88
var ambience_vol := 0.72
var ui_vol := 0.82
var muted := false
var music_muted := false
var sfx_muted := false
var _bg_muted := false
var last_pitch_base := 1.0
var _duck := 1.0
var _last_music_out := -1.0
var _prev_signal_blink := false
var _audio_ready := false
var _stream_cache := {}

func _load_wav_loop(path: String, looped: bool) -> AudioStream:
	if _stream_cache.has(path):
		return _stream_cache[path]
	if not ResourceLoader.exists(path):
		push_warning("Missing audio asset: " + path)
		return null
	var s := load(path)
	if s is AudioStreamWAV and looped:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		# Godot WAV loop_end is in samples (frames), safe for 16-bit mono PCM!
		var bytes_per_sample := 2 if w.format == AudioStreamWAV.FORMAT_16_BITS else 1
		var ch := 2 if w.stereo else 1
		if w.data.size() > bytes_per_sample * ch * 4:
			var frames := int(w.data.size() / (bytes_per_sample * ch))
			w.loop_end = frames - 1
	elif s is AudioStreamOggVorbis and looped:
		(s as AudioStreamOggVorbis).loop = true
	_stream_cache[path] = s
	return s

func _ready() -> void:
	music.bus = &"Music"
	screech.bus = &"SFX"
	wind.bus = &"Ambience"
	siren.bus = &"SFX"
	rain.bus = &"Ambience"
	rumble.bus = &"SFX"
	ambience.bus = &"Ambience"
	turbo_loop.bus = &"Engine"
	sfx_ui.bus = &"UI"

	# Load REAL recorded SFX assets (zero synthetic engine/horn/crash/siren/rain!)
	sfx_impact.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/crash.wav", false)
	sfx_horn.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/horn.wav", false)
	sfx_shift_up.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/shift_up.wav", false)
	sfx_shift_down.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/shift_down.wav", false)
	screech.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/tire_screech.wav", true)
	turbo_loop.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/turbo_spool.wav", true)
	siren.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/police_siren.ogg", true)
	rain.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/rain_loop.ogg", true)

	for bi in [1, 2, 3]:
		var bp := AudioStreamPlayer.new()
		bp.bus = &"Engine"
		bp.max_polyphony = 2
		bp.stream = _load_wav_loop(AUDIO_ROOT + "/sfx/backfire_%d.wav" % bi, false)
		add_child(bp)
		sfx_backfires.append(bp)

	# Light crisp UI ticks / alerts / chimes (non-vehicle interface feedback)
	sfx_ui.stream = _make_tone_burst(int(RATE * 0.042), 820.0, 1120.0, 52.0)
	sfx_beep.stream = _make_tone_burst(int(RATE * 0.085), 920.0, 920.0, 20.0)
	sfx_tick.stream = _make_tone_burst(int(RATE * 0.022), 1480.0, 740.0, 95.0)
	sfx_cone.stream = _make_tone_burst(int(RATE * 0.095), 210.0, 95.0, 28.0)
	sfx_chime.stream = _make_chime(int(RATE * 0.24), [587.3, 880.0, 1174.6])
	sfx_win.stream = _make_chime(int(RATE * 0.65), [523.25, 659.25, 783.99, 1046.5])
	sfx_badge.stream = _make_chime(int(RATE * 0.50), [659.25, 830.61, 987.77, 1318.5])
	sfx_fail.stream = _make_fail(int(RATE * 0.42))
	sfx_alert.stream = _make_alert(int(RATE * 0.24))
	sfx_cam.stream = _make_tone_burst(int(RATE * 0.06), 1600.0, 600.0, 60.0)

	# Subtle filtered road-wind & curb-rumble beds (no synthetic car engine noise!)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2027
	wind.stream = _make_wind_loop(RATE, rng)
	rumble.stream = _make_rumble_loop(RATE)
	ambience.stream = _make_ambience_loop(RATE, rng)

	for p in [music, screech, wind, siren, rain, rumble, ambience, turbo_loop, sfx_impact, sfx_ui, sfx_horn, sfx_shift_up, sfx_shift_down, sfx_tick, sfx_chime, sfx_win, sfx_fail, sfx_beep, sfx_alert, sfx_cam, sfx_cone, sfx_badge]:
		if p != sfx_ui and p != wind and p != rain and p != ambience and p != turbo_loop:
			p.bus = &"SFX"
		p.max_polyphony = 3 if p in [sfx_impact, sfx_shift_up, sfx_shift_down, sfx_horn, sfx_chime, sfx_cone] else 1
		add_child(p)
	music.bus = &"Music"

	set_car_bank("ferrari_458")
	apply_volumes()
	_audio_ready = true

func _clear_engine_layers() -> void:
	for entry in _on_layers:
		var p: AudioStreamPlayer = entry["player"]
		if is_instance_valid(p):
			p.stop()
			p.queue_free()
	for entry in _off_layers:
		var p: AudioStreamPlayer = entry["player"]
		if is_instance_valid(p):
			p.stop()
			p.queue_free()
	_on_layers.clear()
	_off_layers.clear()

func set_car_bank(model_key: String) -> void:
	var bank_key := "temerario"
	var p_mult := 1.0
	match model_key:
		"gt3rs":
			bank_key = "gt3rs"
			p_mult = 1.0
		"m4":
			bank_key = "765lt"
			p_mult = 0.94
		"super_hero":
			bank_key = "svj"
			p_mult = 1.02
		"ferrari_458":
			bank_key = "temerario"
			p_mult = 1.06
		"truck", "bus":
			bank_key = "svj"
			p_mult = 0.56
		"van", "suv":
			bank_key = "765lt"
			p_mult = 0.72
		"police":
			bank_key = "765lt"
			p_mult = 0.92
		_:
			bank_key = "temerario"
			p_mult = 0.95

	_bank_pitch_mult = p_mult
	if _active_bank == bank_key:
		return
	_active_bank = bank_key
	_clear_engine_layers()

	var cfg: Dictionary = ENGINE_BANKS[bank_key]
	_turbo_gain = float(cfg["turbo_gain"])
	for pair in cfg["on"]:
		var p := AudioStreamPlayer.new()
		p.bus = &"Engine"
		p.stream = _load_wav_loop(str(pair[1]), true)
		p.volume_db = -60.0
		add_child(p)
		_on_layers.append({"player": p, "rpm": float(pair[0])})
	for pair in cfg["off"]:
		var p := AudioStreamPlayer.new()
		p.bus = &"Engine"
		p.stream = _load_wav_loop(str(pair[1]), true)
		p.volume_db = -60.0
		add_child(p)
		_off_layers.append({"player": p, "rpm": float(pair[0])})

func set_throttle(on: bool) -> void:
	_throttle_on = on

func _play_random_backfire(gain_db := -5.5) -> void:
	if sfx_backfires.is_empty() or _pop_cooldown > 0.0:
		return
	_pop_cooldown = 0.18
	var bp := sfx_backfires[randi() % sfx_backfires.size()]
	bp.volume_db = gain_db + randf_range(-2.0, 1.5)
	bp.pitch_scale = randf_range(0.88, 1.18)
	bp.play()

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
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(samples[i], -0.99, 0.99) * 32766.0))
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.data = data
	if looped and n > 1:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = n - 1
	return s

func _make_wind_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.07)
		buf[i] = lp * (0.72 + 0.28 * sin(TAU * 1.5 * t))
	return _pcm(buf, true)

func _make_rumble_loop(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		buf[i] = sin(TAU * 54.0 * t) * (0.45 + 0.45 * sin(TAU * 16.0 * t))
	return _pcm(buf, true)

func _make_ambience_loop(n: int, rng: RandomNumberGenerator) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	var lp := 0.0
	for i in n:
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.03)
		buf[i] = lp * 0.32
	return _pcm(buf, true)

func _make_tone_burst(n: int, f0: float, f1: float, decay: float) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var freq := lerpf(f0, f1, float(i) / maxf(1.0, float(n)))
		buf[i] = sin(TAU * freq * t) * 0.36 * exp(-decay * t)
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
		buf[i] = v * 0.24
	return _pcm(buf, false)

func _make_fail(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var f := 220.0 - 110.0 * (t / (float(n) / float(RATE)))
		buf[i] = (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * 0.30 * exp(-4.5 * t)
	return _pcm(buf, false)

func _make_alert(n: int) -> AudioStreamWAV:
	var buf := PackedFloat32Array()
	buf.resize(n)
	for i in n:
		var t := float(i) / float(RATE)
		var tone := 520.0 if fmod(t, 0.14) < 0.07 else 390.0
		buf[i] = sin(TAU * tone * t) * 0.28 * (1.0 - t / (float(n) / float(RATE)))
	return _pcm(buf, false)

func ui_click() -> void:
	if sfx_muted or muted:
		return
	sfx_ui.pitch_scale = randf_range(0.96, 1.05)
	sfx_ui.play()

func countdown_beep(go := false) -> void:
	sfx_beep.pitch_scale = 1.48 if go else 0.92
	sfx_beep.play()

func handle_event(ev: Dictionary) -> void:
	match str(ev.get("type", "")):
		"crash":
			var str_v: float = clampf(float(ev.get("strength", 0.7)), 0.15, 1.0)
			sfx_impact.volume_db = lerpf(-10.0, 0.0, str_v)
			sfx_impact.pitch_scale = randf_range(0.90, 1.08)
			sfx_impact.play()
			_duck = 0.35
		"near_miss":
			sfx_chime.pitch_scale = 0.95 + float(ev.get("combo", 1)) * 0.08
			sfx_chime.play()
		"slipstream", "blowoff":
			_play_random_backfire(-3.5)
		"speed_cam":
			sfx_cam.play()
		"cone":
			sfx_cone.pitch_scale = randf_range(0.9, 1.2)
			sfx_cone.play()
		"badge":
			sfx_badge.play()
		"shift", "shift_auto":
			if ev.get("reverse", false):
				sfx_shift_down.pitch_scale = 0.90
				sfx_shift_down.play()
			else:
				var up_p := randf_range(0.96, 1.08)
				sfx_shift_up.pitch_scale = up_p
				sfx_shift_up.play()
				if randf() < 0.65:
					_play_random_backfire(-6.5)
		"horn":
			sfx_horn.pitch_scale = randf_range(0.97, 1.03)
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

func _mix_layer_bank(layers: Array[Dictionary], rpm_hz: float, gain_mul: float, base_db: float) -> void:
	if layers.is_empty():
		return
	var n := layers.size()
	for i in n:
		var entry: Dictionary = layers[i]
		var p: AudioStreamPlayer = entry["player"]
		if not is_instance_valid(p) or p.stream == null:
			continue
		if not p.playing:
			p.play()
		var center: float = float(entry["rpm"])
		var w := 0.0
		if n == 1:
			w = 1.0
		elif i == 0:
			var hi: float = float(layers[1]["rpm"])
			w = 1.0 if rpm_hz <= center else clampf(1.0 - (rpm_hz - center) / maxf(1.0, hi - center), 0.0, 1.0)
		elif i == n - 1:
			var lo: float = float(layers[n - 2]["rpm"])
			w = 1.0 if rpm_hz >= center else clampf((rpm_hz - lo) / maxf(1.0, center - lo), 0.0, 1.0)
		else:
			var lo: float = float(layers[i - 1]["rpm"])
			var hi: float = float(layers[i + 1]["rpm"])
			if rpm_hz <= center:
				w = clampf((rpm_hz - lo) / maxf(1.0, center - lo), 0.0, 1.0)
			else:
				w = clampf(1.0 - (rpm_hz - center) / maxf(1.0, hi - center), 0.0, 1.0)
		# Equal-power crossfade sqrt(w) prevents volume dip between recorded RPM recordings!
		var lin := sqrt(clampf(w, 0.0, 1.0)) * clampf(gain_mul, 0.0, 1.0)
		p.pitch_scale = clampf((rpm_hz / maxf(400.0, center)) * _bank_pitch_mult, 0.55, 1.85)
		p.volume_db = -60.0 if lin <= 0.008 else (base_db + linear_to_db(lin))

func update(rpm_val: float, speed_abs: float, slip_val: float, braking_hard: bool, on_rumble: bool, rain_amt: float, pitch_base: float, pursuit_gap: float, pursuit_active: bool, signal_dir: int, signal_blink: bool, paused: bool, dt: float) -> void:
	if not _audio_ready:
		return
	if _pop_cooldown > 0.0:
		_pop_cooldown = maxf(0.0, _pop_cooldown - dt)
	_duck = lerpf(_duck, 1.0 if not paused else 0.52, 1.0 - exp(-dt * 4.5))
	var m_out := 0.0 if music_muted else (music_vol * _duck)
	if absf(m_out - _last_music_out) > 0.005:
		_last_music_out = m_out
		_set_bus(&"Music", m_out)

	if rain_amt > 0.08:
		if not rain.playing: rain.play()
		rain.volume_db = lerpf(-26.0, -9.0, rain_amt)
	elif rain.playing:
		rain.stop()

	if paused:
		for e in _on_layers:
			if (e["player"] as AudioStreamPlayer).playing: (e["player"] as AudioStreamPlayer).stop()
		for e in _off_layers:
			if (e["player"] as AudioStreamPlayer).playing: (e["player"] as AudioStreamPlayer).stop()
		for l in [screech, wind, siren, rumble, turbo_loop]:
			if l.playing: l.stop()
		if not ambience.playing: ambience.play()
		ambience.volume_db = -26.0
		return

	if not wind.playing: wind.play()
	if not ambience.playing: ambience.play()

	# Smooth RPM -> real recorded 950..8500 RPM crossfade & ON/OFF throttle load
	last_pitch_base = lerpf(last_pitch_base, pitch_base, 1.0 - exp(-dt * 8.0))
	var rpm_norm := clampf(rpm_val, 0.0, 1.0)
	var rpm_hz := lerpf(980.0, 8250.0, rpm_norm)
	var target_load := 1.0 if (_throttle_on or rpm_norm > 0.25 and not braking_hard) else 0.0
	if _prev_throttle and not _throttle_on and rpm_norm > 0.56:
		_play_random_backfire(-5.0) # Real lift-off exhaust pop!
	_prev_throttle = _throttle_on
	_load_smooth = lerpf(_load_smooth, target_load, 1.0 - exp(-dt * 9.5))

	var base_db := lerpf(-13.5, -2.5, rpm_norm * 0.72 + _load_smooth * 0.28)
	_mix_layer_bank(_on_layers, rpm_hz, lerpf(0.28, 1.0, _load_smooth), base_db)
	_mix_layer_bank(_off_layers, rpm_hz, lerpf(0.95, 0.14, _load_smooth), base_db - 1.5)

	# Real turbo spool whistle on boosted cars (M4 / 765LT / etc.)
	if _turbo_gain > 0.01 and rpm_norm > 0.35 and _load_smooth > 0.25:
		if not turbo_loop.playing: turbo_loop.play()
		turbo_loop.pitch_scale = lerpf(0.75, 1.48, rpm_norm)
		turbo_loop.volume_db = lerpf(-34.0, -14.0, _turbo_gain * rpm_norm * _load_smooth * 2.2)
	elif turbo_loop.playing:
		turbo_loop.stop()

	var wind_frac := clampf(speed_abs / 46.0, 0.0, 1.0)
	wind.volume_db = lerpf(-44.0, -14.0, wind_frac)
	wind.pitch_scale = 0.72 + wind_frac * 0.65
	ambience.volume_db = -24.0

	if on_rumble:
		if not rumble.playing: rumble.play()
		rumble.volume_db = lerpf(-26.0, -13.0, clampf(speed_abs / 30.0, 0.0, 1.0))
	elif rumble.playing:
		rumble.stop()

	var tire_amt := 0.0
	if speed_abs > 5.0 and (braking_hard or absf(slip_val) > 0.28):
		tire_amt = clampf((absf(slip_val) * 0.9 + (0.65 if braking_hard else 0.0)) * clampf(speed_abs / 18.0, 0.2, 1.0), 0.0, 1.0)
	if tire_amt > 0.05:
		if not screech.playing: screech.play()
		screech.volume_db = lerpf(-28.0, -5.5, tire_amt)
		screech.pitch_scale = 0.88 + tire_amt * 0.30
	elif screech.playing:
		screech.stop()

	if pursuit_active:
		if not siren.playing: siren.play()
		var prox := clampf(1.0 - pursuit_gap / 85.0, 0.12, 1.0)
		siren.volume_db = lerpf(-26.0, -7.5, prox)
		siren.pitch_scale = 0.95 + prox * 0.10
	elif siren.playing:
		siren.stop()

	if signal_dir != 0 and signal_blink and not _prev_signal_blink:
		sfx_tick.pitch_scale = 1.08
		sfx_tick.play()
	_prev_signal_blink = (signal_dir != 0 and signal_blink)

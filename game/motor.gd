extends Node

# Original, periodic PCM engine loop and a short, decaying impact transient.
const RATE := 22050
var motor := AudioStreamPlayer.new()
var impact := AudioStreamPlayer.new()
var last_impact := 0.0

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 87
	var engine := PackedFloat32Array()
	var thump := PackedFloat32Array()
	var noise := 0.0
	for i in RATE:
		var t := float(i)/RATE
		var phase := TAU*32*t + 0.12*sin(TAU*8*t)
		var rumble := sin(phase)*0.39 + sin(phase*2)*0.31 + sin(phase*3.5)*0.12 + sin(phase*5)*0.056
		engine.append(rumble*(0.91+0.09*sin(phase*0.5)))
		if t < 0.33:
			noise = lerpf(noise,rng.randf_range(-1,1),0.49)
			thump.append((0.57*sin(TAU*(97-185*t)*t)+noise*0.43)*exp(-16*t))
	motor.stream = pcm(engine,true)
	impact.stream = pcm(thump,false)
	add_child(motor)
	add_child(impact)
	motor.volume_db = -36
	impact.volume_db = -6

func pcm(samples: PackedFloat32Array, looped: bool) -> AudioStreamWAV:
	var sound := AudioStreamWAV.new()
	var data := PackedByteArray()
	data.resize(samples.size()*2)
	for i in samples.size():
		data.encode_s16(i*2,int(samples[i]*32766))
	sound.format = AudioStreamWAV.FORMAT_16_BITS
	sound.mix_rate = RATE
	sound.data = data
	if looped:
		sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		sound.loop_end = samples.size()
	return sound

func update(rpm: float, crash: float, muted: bool, dt: float) -> void:
	if muted and motor.playing:
		motor.stop()
	elif not muted and not motor.playing:
		motor.play()
	if not muted:
		motor.pitch_scale = lerpf(motor.pitch_scale,0.95+4.3*rpm,1.0-exp(-dt*9))
		motor.volume_db = -26 + 11*rpm
		if crash > last_impact:
			impact.play()
	last_impact = crash

extends SceneTree

const Drive = preload("res://game/drive.gd")
const DT := 1.0/60
# A prerecorded set of lane choices, expressed as physics frames and lateral
# targets. The driver still has to steer, accelerate, brake and avoid traffic.
const FAST := {51:-3.8,220:0.0,417:3.8,712:-3.8,923:3.8,1177:-3.8,1436:0.0}
const HAUL := {80:-3.8,234:0.0,490:3.8,652:-3.8,820:3.8,980:-3.8,1182:0.0,1474:3.8}
var failures := 0
var checks := 0

func check(ok: bool, name: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", name)

func drive(mode: int, assist: bool) -> Drive:
	var d := Drive.new()
	d.start(mode)
	var target := 0.0
	for frame in 5400:
		var gas := true
		var brake := false
		if assist:
			match mode:
				Drive.PARK:
					target = 6.22 if d.s>40 else 0.0
					brake = 135-d.s <= d.speed*d.speed/30 or d.s>134.65
					gas = not brake and d.speed<13
				Drive.ECO: gas = d.speed<14
				Drive.LANE: target = 0.0
				Drive.TRUCK: target = HAUL.get(frame,target)
				_: target = FAST.get(frame,target)
		d.step(DT,(target-d.x)*0.8 if assist else 0.0,gas,brake)
		if d.result:
			break
	return d

func _initialize() -> void:
	for mode in Drive.MODES.size():
		var d := drive(mode,true)
		print(Drive.MODES[mode][0],"   ",d.result,"   %.2f s   %d%%" % [d.elapsed,d.condition])
		if mode == Drive.FREE:
			check(d.result.is_empty() and d.s>=0 and d.s<Drive.LENGTH,"free drive loops")
		else:
			check(d.won and d.condition==100,"clean finish "+str(mode))
			check(d.reward == (0 if mode == Drive.DUEL else 200),"payout "+str(mode))
	for mode in [Drive.PARK,Drive.ECO,Drive.CLOCK,Drive.TRUCK,Drive.PURSUIT,Drive.LANE]:
		var d := drive(mode,false)
		check(not d.won and not d.result.is_empty(),"failure condition "+str(mode))
	var sim := Drive.new()
	sim.start(Drive.FREE)
	for i in 80:
		sim.step(DT,0,true,false)
	sim.shift()
	check(not sim.reverse,"moving shift interlock")
	for i in 80:
		sim.step(DT,0,false,true)
	var stopped := sim.s
	sim.shift()
	for i in 16:
		sim.step(DT,0,true,false)
	check(sim.s < stopped and sim.speed < 0,"backing up")
	check(absf(Drive.bend(Drive.LENGTH)-Drive.bend(0)) < 0.001,"seamless route")
	print("%d checks, %d failed" % [checks,failures])
	quit(1 if failures else 0)

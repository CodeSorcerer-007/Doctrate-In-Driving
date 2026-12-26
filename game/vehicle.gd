extends Node3D

const Geo = preload("res://game/geo.gd")
const PAINT := Color(1,1,1,0.5)
const GLASS := Color(1,1,1,0.2)
const LED := Color(1,0,0,0.7)
const BLACK := Color("0d1019")
const TRIM := Color("222733")
const CHROME := Color("b9bdc5")
const WHEEL := Color("111219")
const PALETTE := [Color("0984f8"),Color("ff4e16"),Color("d5ff44"),Color("e1edf5"),Color("8540de"),Color("1c2935")]

var enamel := ShaderMaterial.new()
var tires := []
var front := []

func make(color: Color, truck := false, patrol := false, detailed := false) -> void:
	enamel.shader = preload("res://game/enamel.gdshader")
	enamel.set_shader_parameter("paint",color)
	var g := Geo.new()
	var z := 3.25 if truck else 2.24
	var width := 1.14 if truck else 0.97
	# Soft-edged contact shadow, independent of the real-time shadow atlas.
	for i in 5:
		var w := width+0.28-i*0.061
		var d := z+0.35-i*0.084
		var y := 0.017+i*0.001
		for j in 18:
			var a := j*TAU/18
			var b := (j+1)*TAU/18
			var p := Vector3(w*signf(cos(a))*pow(absf(cos(a)),0.36),y,d*signf(sin(a))*pow(absf(sin(a)),0.36))
			var q := Vector3(w*signf(cos(b))*pow(absf(cos(b)),0.36),y,d*signf(sin(b))*pow(absf(sin(b)),0.36))
			g.face(p,q,Vector3(0,y,0),Vector3(0,y,0),Color("292b32").darkened(i*0.19))
	if truck:
		lorry(g)
	else:
		coupe(g,detailed)
	if patrol:
		g.box(Vector3(0,1.49,0),Vector3(1.28,0.08,0.32),BLACK)
		for k in [-1,1]:
			g.box(Vector3(0.42*k,1.60,0),Vector3(0.45,0.14,0.31),Color(1,0.02,0.04,0.8) if k>0 else Color(0.03,0.25,1,0.8))
	for axle in [-1,1]:
		for side in [-1,1]:
			var p := Vector3(side*(width-0.095),0.37,axle*(2.08 if truck else 1.47))
			if detailed:
				wheel(p,side,axle<0)
			else:
				g.box(p,Vector3(0.26,0.69,0.72),WHEEL)
	Geo.instance(self,g.mesh(enamel))

func wheel(p: Vector3, side: int, steer: bool) -> void:
	var hub := Node3D.new()
	add_child(hub)
	hub.position = p
	if steer:
		front.append(hub)
	var g := Geo.new()
	g.pole(Vector3(-0.15,0,0),Vector3(0.15,0,0),0.37,WHEEL,-1,24)
	var offset := Vector3.RIGHT*side*0.151
	for i in 24:
		var u := Vector3.UP.rotated(Vector3.RIGHT,i*TAU/24)
		var v := Vector3.UP.rotated(Vector3.RIGHT,(i+1)*TAU/24)
		g.face(offset,offset+u*0.37,offset+v*0.37,offset,WHEEL)
		g.face(offset+u*0.26,offset+u*0.28,offset+v*0.28,offset+v*0.26,CHROME)
		if i%3 == 0:
			g.face(offset+u*0.03,offset+u*0.26,offset+v*0.26,offset+v*0.03,Color("838690"))
	tires.append(Geo.instance(hub,g.mesh(enamel)))

func animate(distance: float, yaw: float, brake: bool) -> void:
	for hub in front:
		hub.rotation.y = -yaw
	for tire in tires:
		tire.rotate_x(-distance/0.37)
	enamel.set_shader_parameter("braking",brake)

func coupe(g: Geo, detailed: bool) -> void:
	# Profiles run from the nose through the wheel arches to the rear deck.
	var last := []
	for row in [[-2.21,0.78,0.74],[-2.03,0.92,0.84],[-1.46,0.98,0.93],[-0.98,0.945,0.94],
			[0.1,0.91,0.90],[0.86,0.96,0.95],[1.43,1.0,1.01],[1.95,0.99,1.04],[2.19,0.92,1.02],[2.25,0.83,0.97]]:
		var z: float = row[0]
		var w: float = row[1]
		var h: float = row[2]
		var ring := [Vector3(-w*0.94,0.22,z),Vector3(-w,0.37,z),Vector3(-w,h-0.15,z),
			Vector3(-w*0.98,h-0.065,z),Vector3(-w*0.85,h,z),Vector3(0,h+0.025,z),
			Vector3(w*0.85,h,z),Vector3(w*0.98,h-0.065,z),Vector3(w,h-0.15,z),
			Vector3(w,0.37,z),Vector3(w*0.94,0.22,z)]
		if last:
			for j in range(10):
				g.face(last[j],last[j+1],ring[j+1],ring[j],BLACK if j in [0,9] else PAINT)
		last = ring
	g.box(Vector3(0,0.61,-2.19),Vector3(1.53,0.44,0.08),PAINT)
	g.box(Vector3(0,0.44,-2.24),Vector3(1.17,0.26,0.08),BLACK)
	# Glasshouse, pillars and roof
	g.face(Vector3(-0.83,0.93,-1.07),Vector3(0.83,0.93,-1.07),Vector3(0.67,1.405,-0.33),Vector3(-0.67,1.405,-0.33),GLASS)
	g.face(Vector3(-0.66,1.405,0.56),Vector3(0.66,1.405,0.56),Vector3(0.79,1.03,1.62),Vector3(-0.79,1.03,1.62),GLASS)
	g.box(Vector3(0,1.405,0.12),Vector3(1.34,0.047,0.92),PAINT)
	for k in [-1,1]:
		var a := Vector3(0.85*k,0.9,-1.09)
		var b := Vector3(0.67*k,1.41,-0.33)
		var c := Vector3(0.67*k,1.41,0.56)
		var d := Vector3(0.89*k,0.99,1.55)
		g.face(a,b,c,d,GLASS)
		g.pole(a,b,0.044,PAINT)
		g.pole(b,c,0.045,PAINT)
		g.pole(c,d,0.079,PAINT,0.115)
		g.pole(a.lerp(d,0.54),b.lerp(c,0.67),0.045,BLACK)
		g.box(Vector3(k*0.97,1.004,-0.78),Vector3(0.37,0.078,0.11),BLACK)
		g.box(Vector3(k*1.09,1.044,-0.78),Vector3(0.27,0.13,0.165),PAINT)
		g.box(Vector3(k*1.09,1.036,-0.692),Vector3(0.24,0.095,0.02),TRIM)
		g.box(Vector3(0.62*k,0.69,-2.25),Vector3(0.38,0.071,0.025),Color("fff7de"))
	# Rear fascia
	g.box(Vector3(0,0.625,2.239),Vector3(1.66,0.676,0.035),PAINT)
	g.box(Vector3(0,0.775,2.266),Vector3(1.775,0.205,0.043),BLACK)
	g.box(Vector3(0,0.775,2.293),Vector3(1.56,0.018,0.012),Color("ad101b"))
	g.box(Vector3(0,0.94,2.25),Vector3(1.85,0.039,0.125),BLACK)
	g.box(Vector3(0,0.315,2.235),Vector3(1.72,0.18,0.13),BLACK)
	g.box(Vector3(0,0.54,2.273),Vector3(0.66,0.21,0.04),TRIM)
	g.box(Vector3(0,0.54,2.297),Vector3(0.49,0.147,0.015),Color("fff3d5"))
	for k in [-1,1]:
		g.box(Vector3(k*0.62,0.815,2.302),Vector3(0.50,0.045,0.02),LED)
		g.box(Vector3(k*0.705,0.749,2.302),Vector3(0.31,0.026,0.02),LED)
		g.box(Vector3(k*0.855,0.781,2.302),Vector3(0.033,0.09,0.02),LED)
		g.box(Vector3(k*0.929,0.803,2.12),Vector3(0.037,0.06,0.26),LED)
		g.box(Vector3(k*0.70,0.46,2.279),Vector3(0.22,0.028,0.025),Color("bd1515"))
		g.box(Vector3(k*0.652,0.312,2.31),Vector3(0.30,0.097,0.027),CHROME)
		g.box(Vector3(k*0.652,0.312,2.33),Vector3(0.268,0.069,0.016),BLACK)
		g.pole(Vector3(k*0.083,0.81,2.317),Vector3(0,0.742,2.317),0.014,Color.WHITE)
	if detailed:
		for i in range(-2,3):
			g.box(Vector3(i*0.165,0.288,2.31),Vector3(0.028,0.12,0.085),TRIM)
		var plate := Label3D.new()
		plate.text = "A Z U R E"
		plate.font = preload("res://assets/Barlow-SemiBold.ttf")
		plate.font_size = 64
		plate.modulate = BLACK
		plate.outline_size = 0
		plate.pixel_size = 0.00158
		plate.position = Vector3(0,0.54,2.31)
		add_child(plate)

func lorry(g: Geo) -> void:
	g.box(Vector3(0,0.56,0),Vector3(2.09,0.56,6.35),TRIM)
	g.box(Vector3(0,1.57,-2.28),Vector3(2.18,2.1,1.75),PAINT)
	g.box(Vector3(0,2,-2.33),Vector3(2.2,0.86,1.75),GLASS)
	g.box(Vector3(0,2.11,0.96),Vector3(2.3,2.77,4.47),Color("c5c5bd"))
	for k in [-1,1]:
		g.box(Vector3(0.55*k,2.12,3.21),Vector3(1.05,2.6,0.04),Color("e1e6e8"))
		g.box(Vector3(0.36*k,2.12,3.26),Vector3(0.048,2.57,0.062),TRIM)
		g.box(Vector3(0.83*k,0.61,3.21),Vector3(0.37,0.14,0.05),LED)
		g.box(Vector3(1.31*k,2.13,-2.87),Vector3(0.24,0.54,0.2),BLACK)

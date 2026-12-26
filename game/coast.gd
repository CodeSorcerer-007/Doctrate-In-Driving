extends Node3D

const Geo = preload("res://game/geo.gd")
const Drive = preload("res://game/drive.gd")
const TILE := 64
const ASPHALT := Color(0.185,0.201,0.231,0.0)
var surface := ShaderMaterial.new()
var skyline := Node3D.new()
var sections := []
var bay := Node3D.new()
var rng := RandomNumberGenerator.new()
var marker: Label3D

func create() -> void:
	rng.seed = 134
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://game/horizon.gdshader")
	env.environment.sky.sky_material = sky_material
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	add_child(env)
	surface.shader = preload("res://game/road.gdshader")
	var img := Image.create_empty(256,256,false,Image.FORMAT_R8)
	var bytes := PackedByteArray()
	for i in 65536:
		bytes.append(rng.randi() % 256)
	img.set_data(256,256,false,Image.FORMAT_R8,bytes)
	img.generate_mipmaps()
	surface.set_shader_parameter("grain",ImageTexture.create_from_image(img))
	add_child(skyline)
	backdrop()
	var tiles := []
	for i in 5:
		tiles.append(section(i))
	for i in range(-4,25):
		var tile := Geo.instance(self,tiles[posmod(i,5)],Vector3(0,0,-i*TILE))
		tile.extra_cull_margin = 20
		sections.append(tile)
	add_child(bay)
	var lines := Geo.new()
	var lime := Color("befd48")
	strip(lines,6.22,-4,4,3.25,Color("548347"),0.025)
	for side in [-1,1]:
		strip(lines,6.22+side*1.55,-4,4,0.14,lime,0.03)
		strip(lines,6.22,side*3.8,side*3.8+0.18,3.2,lime,0.03)
	Geo.instance(bay,lines.mesh(surface),Vector3(0,0,-135)).extra_cull_margin = 20
	marker = Label3D.new()
	marker.position = Vector3(Drive.bend(135)+6.22,2.55,-135)
	marker.text = "P"
	marker.font = preload("res://assets/BarlowCondensed-ExtraBoldItalic.ttf")
	marker.font_size = 100
	marker.outline_size = 28
	marker.modulate = lime
	marker.pixel_size = 0.023
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	bay.add_child(marker)

func update_road(d: float, parking: bool, far: float) -> void:
	skyline.position.z = -d
	for section_node in sections:
		var offset: float = -section_node.position.z - d
		section_node.visible = offset > -TILE-130 and offset < far
	bay.visible = parking
	marker.visible = d < 127
	marker.text = "P  %d m" % int(135-d)
	marker.pixel_size = maxf(0.018, 0.00063*(135-d))

func strip(g: Geo, x: float, a: float, b: float, w: float, col: Color, y := 0.013) -> void:
	g.face(Vector3(x-w/2,y,a), Vector3(x+w/2,y,a), Vector3(x+w/2,y,b), Vector3(x-w/2,y,b),col)

func section(id: int) -> ArrayMesh:
	var g := Geo.new()
	for i in 16:
		var z := -float(i)*4
		strip(g,0,z,z-4,15.9,ASPHALT,0)
		strip(g,12.7,z,z-4,9.6,Color("c1aea0"),-0.01)
		strip(g,-9.4,z,z-4,3.0,Color("b19f8d"),-0.02)
		strip(g,0,z,z-0.024,15.9,Color("403f41"),0.002)
		strip(g,-5.85,z,z-4,0.14,Color("ffbb46"))
		strip(g,-6.09,z,z-4,0.08,Color("ffbb46"))
		strip(g,5.83,z,z-4,0.14,Color("e8ded0"))
		for side in [-1,1]:
			var sx: float = side * 7.95
			if i%2 == 0:
				strip(g,side*1.9,z-0.5,z-3.75,0.145,Color("fff8e4"))
				g.box(Vector3(side*1.9,0.018,z-4.1),Vector3(0.13,0.026,0.12),Color("fff5ba"))
			g.box(Vector3(sx,0.10,z-2),Vector3(0.24,0.22,4),Color("dacfc3"))
		g.box(Vector3(-10.3,0.19,z-2),Vector3(0.48,0.55,4.0),Color("baa9a1"))
		g.box(Vector3(-10.3,0.76,z),Vector3(0.11,0.66,0.11),Color("333944"))
		for h in [0.66,1.03]:
			g.box(Vector3(-10.3,h,z-2),Vector3(0.1,0.075,4),Color("515560"))
		g.box(Vector3(12,0.43,z-2),Vector3(1.45,0.90,4),Color("3b5946"))
		if i % 4 == 0:
			palm(g, -9.0, z-1.8, rng.randf_range(6.4,10.4))
			palm(g, 10.4, z-7, rng.randf_range(7.4,11.1))
		if i % 8 == 1:
			lamp(g,8.45,z)
		if i % 4 == 0:
			building(g,Vector3(23,0,z-8.3),15.0, rng.randf_range(14,54),14.6,i+id)
	if id == 1 or id == 3:
		gantry(g)
	return g.mesh(surface)

func lamp(g: Geo, x: float, z: float) -> void:
	var p := Vector3(x,0,z)
	var metal := Color("41404a")
	g.pole(p,p+Vector3.UP*7.3,0.11,metal,0.055)
	g.pole(p+Vector3.UP*7.3,p+Vector3(-1.25,8,0),0.058,metal)
	g.pole(p+Vector3(-1.25,8,0),p+Vector3(-3.6,8,0),0.052,metal)
	g.box(p+Vector3(-3.6,7.97,0),Vector3(1.25,0.13,0.35),metal)
	g.box(p+Vector3(-3.6,7.9,0),Vector3(1.11,0.04,0.28),Color("fff2c8"))
	g.box(p+Vector3(-0.52,4.65,0),Vector3(0.94,2.55,0.07),Color("147b84"))
	for i in 3:
		g.box(p+Vector3(-0.56,4.05+i*0.37,0.05),Vector3(0.65,0.15,0.05),Color("c5ff59"))

func palm(g: Geo, x: float, z: float, h: float) -> void:
	var p := Vector3(x,0,z)
	var crown := p+Vector3(rng.randf_range(-1.4,1.4),h,0)
	var mid := p.lerp(crown,0.54)+Vector3(0.25,0,0.21)
	g.pole(p,mid,0.24,Color("594339"),0.16)
	g.pole(mid,crown,0.16,Color("745442"),0.125)
	for i in 16:
		var a := i*2.4
		var dir := Vector3(cos(a),0,sin(a))
		var side := Vector3(-dir.z,0,dir.x)
		var length := rng.randf_range(2.15,3.75)
		var up := 1.0 - i*0.175
		var color := Color("759147").lerp(Color("102f2c"),i/17.0)
		var last := crown
		for j in range(1,6):
			var t := j/5.0
			var tip := crown + dir*t*length+Vector3.UP*(up*t+sin(t*PI)*0.98)
			var w := (1.05-t)*0.52
			for k in [-1,1]:
				var leaf: Vector3 = side*k*w-dir*0.29-Vector3.UP*0.22
				g.face(last,tip,tip+leaf,last+leaf*0.78,color.darkened(0.14 if k==1 else 0))
			last = tip
	if x < 0:
		# Late afternoon shadows stretch across the asphalt from the water.
		var shadow := Color(0.135,0.15,0.193,0.35)
		var a := Vector3(x,0.007,z)
		var b := a + Vector3(1.0,0,1.49)*h
		var w := Vector3(0.22,0,0)
		g.face(a-w,a+w,b+w,b-w,shadow)
		for i in 11:
			var extent := Vector3(3.3*sin(i*2.4),0,4.1*cos(i*2.4))
			var rib := extent.cross(Vector3.UP)*0.095
			for j in 6:
				var t := j/6.0
				var edge := b + t*extent + rib*sin(t*PI)
				var tip := b + (t+0.18)*extent + rib*sin((t+0.18)*PI)
				var swept := rib*(1.2-t) - 0.09*extent
				g.face(edge,edge+swept,tip+swept*0.54,tip,shadow)
				g.face(edge,edge-swept,tip-swept*0.54,tip,shadow)

func building(g: Geo, p: Vector3, w: float, h: float, depth: float, kind: int) -> void:
	var stone: Color = [Color("edd2b8"),Color("c4c3bb"),Color("d99977"),Color("ffedd5")][kind%4]
	var glass: Color = [Color("497587"),Color("464560"),Color("527082")][kind%3]
	var size := Vector3(w,h,depth)
	var pane := glass
	pane.a = 0.58
	g.box(p+Vector3.UP*h/2,size,pane)
	g.box(p+Vector3.UP*(h+0.7),Vector3(w*0.62,1.4,depth*0.64),stone)
	for i in range(1,int(h/3.3)+1):
		var y := i*3.3
		g.box(p+Vector3.UP*y,Vector3(w+0.74,0.44,depth+0.74),stone)
		g.box(p+Vector3.UP*(y-0.36),Vector3(w+0.12,0.28,depth+0.12),glass.darkened(0.48))
	for i in 8:
		g.box(p+Vector3(-w*0.5,h/2,(i/7.0-0.5)*depth),Vector3(0.22,h,0.22 if i%3 else 0.72),stone)
		g.box(p+Vector3((i/7.0-0.5)*w,h/2,depth*0.5),Vector3(0.22,h,0.22),stone)
	g.box(p+Vector3(-w/2,3.35,0),Vector3(4,0.42,depth),stone)
	for k in [-1,1]:
		g.box(p+Vector3(-w/2-1.6,1.65,k*depth*0.43),Vector3(0.45,3.3,0.45),stone)

func gantry(g: Geo) -> void:
	var steel := Color("444b53")
	g.box(Vector3(8.5,4,-39),Vector3(0.42,8,0.42),steel)
	g.box(Vector3(1.4,7.7,-39),Vector3(14,0.38,0.37),steel)
	for x in Drive.LANES:
		g.box(Vector3(x,7.4,-38.7),Vector3(3.57,1.75,0.15),Color("e0edde"))
		g.box(Vector3(x,7.4,-38.6),Vector3(3.45,1.63,0.1),Color("126465"))
		var base := Vector3(x,6.85,-38.52)
		g.box(base+Vector3.UP*0.54,Vector3(0.17,1.05,0.04),Color.WHITE)
		for k in [-1,1]:
			g.pole(base+Vector3(k*0.48,0.64,0),base+Vector3.UP*1.13,0.10,Color.WHITE)

func backdrop() -> void:
	var g := Geo.new()
	for side in [-1,1]:
		for layer in 2:
			var last := Vector3(-540,-4,side*(345-layer*75))
			for j in 65:
				var peak := Vector3(-540+j*14,10+14*sin(j*0.46+layer)+rng.randf_range(1,12),last.z)
				peak.y = maxf(peak.y,3.0)
				g.face(last,peak,Vector3(peak.x,-15,peak.z),Vector3(last.x,-15,last.z),Color("745d77") if layer==0 else Color("685567"))
				last = peak
		for i in 52:
			var x := rng.randf_range(-136,112)
			var h := rng.randf_range(12,58) * (0.36 if x < -65 else 1.0)
			var p := Vector3(x,-5,side*rng.randf_range(154,245))
			var tint := Color("3c5368").lerp(Color("978090"),rng.randf())
			g.box(p+Vector3.UP*h/2,Vector3(9,h,10),tint)
			if i%4 == 1:
				g.box(p+Vector3.UP*h,Vector3(5,h*0.24,5),tint)
				g.pole(p+Vector3.UP*h,p+Vector3.UP*(h+13),0.31,tint)
			for j in range(3,int(h),4):
				g.box(p+Vector3.UP*j,Vector3(9.2,0.55,10.2),Color("dba88c"))
	var distant := surface.duplicate()
	distant.set_shader_parameter("curve",false)
	Geo.instance(skyline,g.mesh(distant))

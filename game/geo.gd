extends RefCounted

# Batch each static section into one mesh, including its small details.
var points := PackedVector3Array()
var colors := PackedColorArray()
var normals := PackedVector3Array()
var indices := PackedInt32Array()

func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	var n := points.size()
	var normal := (b - a).cross(c - a).normalized()
	points.append_array([a,b,c,d])
	for i in 4:
		colors.append(tint)
		normals.append(normal)
	indices.append_array([n,n+1,n+2,n,n+2,n+3])

func box(p: Vector3, size: Vector3, tint: Color) -> void:
	var m := size * 0.5
	var a := p - m
	var b := p + m
	var x := Vector3(size.x,0,0)
	var y := Vector3(0,size.y,0)
	var z := Vector3(0,0,size.z)
	face(a+y,a+y+z,b,b-z,tint.lightened(0.08))
	face(a,a+x,a+x+y,a+y,tint.darkened(0.32))
	face(a+z,b-y,b,a+y+z,tint.darkened(0.14))
	face(a+z,a,a+y,a+y+z,tint)
	face(a+x,b-y,b,b-z,tint.darkened(0.42))
	face(a,a+z,b-y,a+x,tint.darkened(0.52))

func pole(a: Vector3, b: Vector3, r: float, color: Color, top := -1.0, sides := 6) -> void:
	var dir := (b-a).normalized()
	var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.95 else Vector3.UP).normalized()
	var y := dir.cross(x)
	if top < 0:
		top = r
	for i in sides:
		var u := TAU * i / sides
		var v := TAU * (i+1) / sides
		var l := x*cos(u)+y*sin(u)
		var h := x*cos(v)+y*sin(v)
		face(a+r*l,a+r*h,b+top*h,b+top*l,color.darkened(0.24+0.22*l.x))

func mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	result.surface_set_material(0, material)
	return result

static func instance(parent: Node3D, model: Mesh, at := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = model
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

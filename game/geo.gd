extends RefCounted

# Fast batched procedural mesh builder with smooth lofting, closed caps & UVs.
var points := PackedVector3Array()
var colors := PackedColorArray()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var indices := PackedInt32Array()

func face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color, uv_a := Vector2(0, 0), uv_b := Vector2(1, 0), uv_c := Vector2(1, 1), uv_d := Vector2(0, 1)) -> void:
	var n := points.size()
	var normal := (b - a).cross(c - a)
	normal = normal.normalized() if normal.length_squared() > 0.0000001 else Vector3.UP
	points.append_array([a, b, c, d])
	uvs.append_array([uv_a, uv_b, uv_c, uv_d])
	for i in 4:
		colors.append(tint)
		normals.append(normal)
	indices.append_array([n, n + 1, n + 2, n, n + 2, n + 3])

func smooth_face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, na: Vector3, nb: Vector3, nc: Vector3, nd: Vector3, tint: Color) -> void:
	var n := points.size()
	points.append_array([a, b, c, d])
	normals.append_array([
		na.normalized() if na.length_squared() > 0.000001 else Vector3.UP,
		nb.normalized() if nb.length_squared() > 0.000001 else Vector3.UP,
		nc.normalized() if nc.length_squared() > 0.000001 else Vector3.UP,
		nd.normalized() if nd.length_squared() > 0.000001 else Vector3.UP,
	])
	uvs.append_array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for i in 4:
		colors.append(tint)
	indices.append_array([n, n + 1, n + 2, n, n + 2, n + 3])

func loft(rings: Array, mat_codes: Array, closed_ends := false, smooth_sides := true) -> void:
	if rings.size() < 2:
		return
	var rows := rings.size()
	var cols: int = rings[0].size()
	var vnorms := []
	if smooth_sides:
		for r in rows:
			var nr := []
			nr.resize(cols)
			for c in cols:
				nr[c] = Vector3.ZERO
			vnorms.append(nr)
		for r in rows - 1:
			for c in cols - 1:
				var p00: Vector3 = rings[r][c]
				var p10: Vector3 = rings[r][c + 1]
				var p11: Vector3 = rings[r + 1][c + 1]
				var fn := (p10 - p00).cross(p11 - p00)
				if fn.length_squared() > 0.00000001:
					fn = fn.normalized()
					vnorms[r][c] += fn
					vnorms[r][c + 1] += fn
					vnorms[r + 1][c + 1] += fn
					vnorms[r + 1][c] += fn
	for r in rows - 1:
		var col: Color = mat_codes[r] if r < mat_codes.size() else mat_codes[0]
		for c in cols - 1:
			var p00: Vector3 = rings[r][c]
			var p10: Vector3 = rings[r][c + 1]
			var p11: Vector3 = rings[r + 1][c + 1]
			var p01: Vector3 = rings[r + 1][c]
			if smooth_sides:
				smooth_face(p00, p10, p11, p01, vnorms[r][c], vnorms[r][c + 1], vnorms[r + 1][c + 1], vnorms[r + 1][c], col)
			else:
				face(p00, p10, p11, p01, col)
	if closed_ends:
		# Close ALL edges around the ring (including cols-1 -> 0 bottom span!) to prevent V-notches.
		var c0 := Vector3.ZERO
		for p in rings[0]:
			c0 += p
		c0 /= float(cols)
		var col0: Color = mat_codes[0]
		for c in cols:
			var cn := (c + 1) % cols
			face(rings[0][cn], rings[0][c], c0, c0, col0)
		var c1 := Vector3.ZERO
		for p in rings[rows - 1]:
			c1 += p
		c1 /= float(cols)
		var col1: Color = mat_codes[mini(rows - 1, mat_codes.size() - 1)]
		for c in cols:
			var cn := (c + 1) % cols
			face(rings[rows - 1][c], rings[rows - 1][cn], c1, c1, col1)

func box(p: Vector3, size: Vector3, tint: Color, shade := true) -> void:
	var m := size * 0.5
	var a := p - m
	var b := p + m
	var x := Vector3(size.x, 0, 0)
	var y := Vector3(0, size.y, 0)
	var z := Vector3(0, 0, size.z)
	if shade:
		face(a + y, a + y + z, b, b - z, Color(tint.r * 1.07, tint.g * 1.07, tint.b * 1.07, tint.a))
		face(a, a + x, a + x + y, a + y, Color(tint.r * 0.72, tint.g * 0.72, tint.b * 0.72, tint.a))
		face(a + z, b - y, b, a + y + z, Color(tint.r * 0.88, tint.g * 0.88, tint.b * 0.88, tint.a))
		face(a + z, a, a + y, a + y + z, tint)
		face(a + x, b - y, b, b - z, Color(tint.r * 0.62, tint.g * 0.62, tint.b * 0.62, tint.a))
		face(a, a + z, b - y, a + x, Color(tint.r * 0.52, tint.g * 0.52, tint.b * 0.52, tint.a))
	else:
		face(a + y, a + y + z, b, b - z, tint)
		face(a, a + x, a + x + y, a + y, tint)
		face(a + z, b - y, b, a + y + z, tint)
		face(a + z, a, a + y, a + y + z, tint)
		face(a + x, b - y, b, b - z, tint)
		face(a, a + z, b - y, a + x, tint)

func pole(a: Vector3, b: Vector3, r: float, color: Color, top := -1.0, sides := 8, smooth := true) -> void:
	var dir := (b - a).normalized()
	var x := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.95 else Vector3.UP).normalized()
	var y := dir.cross(x)
	if top < 0.0:
		top = r
	for i in sides:
		var u := TAU * i / sides
		var v := TAU * (i + 1) / sides
		var l := x * cos(u) + y * sin(u)
		var h := x * cos(v) + y * sin(v)
		if smooth:
			smooth_face(a + r * l, a + r * h, b + top * h, b + top * l, l, h, h, l, color)
		else:
			face(a + r * l, a + r * h, b + top * h, b + top * l, Color(color.r * (0.76 - 0.18 * l.x), color.g * (0.76 - 0.18 * l.x), color.b * (0.76 - 0.18 * l.x), color.a))

func mesh(material: Material) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	if points.size() > 0:
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(0, material)
	return result

static func instance(parent: Node3D, model: Mesh, at := Vector3.ZERO, layer_mask := 1) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = model
	node.position = at
	node.layers = layer_mask
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

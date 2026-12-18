class_name Shapes
extends RefCounted
## Procedural mesh builders for detailed geometry made in code: lathe (surfaces
## of revolution: armour plates, helms, blades, trunks) and noisy blobs (rocks,
## tree crowns). Meshes are cached by their parameters.

static var _cache := {}


## Surface of revolution around +Y. profile: Vector2(radius, y) from bottom to
## top. Smooth normals follow the profile; UV.x goes around, UV.y up the profile.
static func lathe(profile: PackedVector2Array, sides := 24) -> ArrayMesh:
	var key := "lathe:%s:%d" % [str(profile), sides]
	if _cache.has(key):
		return _cache[key]
	var n := profile.size()
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var length := 0.0
	var acc := [0.0]
	for i in range(1, n):
		length += profile[i].distance_to(profile[i - 1])
		acc.append(length)
	for i in n:
		var prev := profile[maxi(i - 1, 0)]
		var next := profile[mini(i + 1, n - 1)]
		var t := next - prev
		var nr := Vector2(t.y, -t.x).normalized()
		for j in sides + 1:
			var a := TAU * j / sides
			var c := cos(a)
			var s := sin(a)
			verts.append(Vector3(c * profile[i].x, profile[i].y, s * profile[i].x))
			normals.append(Vector3(c * nr.x, nr.y, s * nr.x).normalized())
			uvs.append(Vector2(float(j) / sides, acc[i] / maxf(length, 0.0001)))
	for i in n - 1:
		for j in sides:
			var a := i * (sides + 1) + j
			var b := a + 1
			var c := a + sides + 1
			var d := c + 1
			idx.append_array([a, b, d, a, d, c])
	var mesh := _commit(verts, normals, uvs, idx)
	_cache[key] = mesh
	return mesh

## Icosphere displaced by 3D noise. squash scales Y; flat_bottom clips below 0.
static func blob(radius: float, subdiv: int, roughness: float, seed_value: int, squash := 1.0, flat_bottom := false, freq := 1.6) -> ArrayMesh:
	var key := "blob:%f:%d:%f:%d:%f:%s:%f" % [radius, subdiv, roughness, seed_value, squash, flat_bottom, freq]
	if _cache.has(key):
		return _cache[key]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = freq / radius * 0.5
	noise.fractal_octaves = 3
	var ico := _icosphere(subdiv)
	var pts: PackedVector3Array = ico[0]
	var tris: PackedInt32Array = ico[1]
	var verts := PackedVector3Array()
	for p in pts:
		var q := p * radius
		var d := 1.0 + noise.get_noise_3dv(q * 1.0) * roughness
		var v := p * radius * d
		v.y *= squash
		if flat_bottom and v.y < 0.0:
			v.y *= 0.15
		verts.append(v)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(0, tris.size(), 3):
		for k in 3:
			var v := verts[tris[i + k]]
			st.set_uv(Vector2(atan2(v.z, v.x) / TAU + 0.5, v.y / radius * 0.5 + 0.5))
			st.add_vertex(v)
	st.index()
	st.generate_normals()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

static func _icosphere(subdiv: int) -> Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var pts := PackedVector3Array([
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in pts.size():
		pts[i] = pts[i].normalized()
	var tris := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4,
		11, 10, 2, 10, 7, 6, 7, 1, 8, 3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11,
		6, 2, 10, 8, 6, 7, 9, 8, 1])
	for s in subdiv:
		var mid := {}
		var out := PackedInt32Array()
		for i in range(0, tris.size(), 3):
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			var ab := _mid(pts, mid, a, b)
			var bc := _mid(pts, mid, b, c)
			var ca := _mid(pts, mid, c, a)
			out.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		tris = out
	# Godot treats clockwise triangles as front faces.
	for i in range(0, tris.size(), 3):
		var tmp := tris[i + 1]
		tris[i + 1] = tris[i + 2]
		tris[i + 2] = tmp
	return [pts, tris]

static func _mid(pts: PackedVector3Array, cache: Dictionary, a: int, b: int) -> int:
	var key := Vector2i(mini(a, b), maxi(a, b))
	if cache.has(key):
		return cache[key]
	pts.append(((pts[a] + pts[b]) * 0.5).normalized())
	cache[key] = pts.size() - 1
	return pts.size() - 1

static func _commit(verts: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh

## Shorthand: profile from a flat list r0, y0, r1, y1, ...
static func prof(values: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, values.size(), 2):
		out.append(Vector2(values[i], values[i + 1]))
	return out

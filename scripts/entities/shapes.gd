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

## Part of a lathe (angles a0..a1, 0 = +X, towards +Z) given real thickness:
## outer and inner faces plus closed edges. For layered plates (pauldron
## lames, visors, trims). Inner face is offset inwards along the normals.
static func shell(profile: PackedVector2Array, a0: float, a1: float, segs: int, thick: float) -> ArrayMesh:
	var key := "shell:%s:%f:%f:%d:%f" % [str(profile), a0, a1, segs, thick]
	if _cache.has(key):
		return _cache[key]
	var n := profile.size()
	var outer := []
	var inner := []
	var nrm := []
	for i in n:
		var prev := profile[maxi(i - 1, 0)]
		var next := profile[mini(i + 1, n - 1)]
		var t := next - prev
		var nr := Vector2(t.y, -t.x).normalized()
		var ro := []
		var ri := []
		var rn := []
		for j in segs + 1:
			var a := lerpf(a0, a1, float(j) / segs)
			var c := cos(a)
			var s := sin(a)
			var p := Vector3(c * profile[i].x, profile[i].y, s * profile[i].x)
			var nn := Vector3(c * nr.x, nr.y, s * nr.x).normalized()
			ro.append(p)
			ri.append(p - nn * thick)
			rn.append(nn)
		outer.append(ro)
		inner.append(ri)
		nrm.append(rn)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n - 1:
		for j in segs:
			var uv := [Vector2(float(j) / segs, float(i) / (n - 1)), Vector2(float(j + 1) / segs, float(i) / (n - 1)),
				Vector2(float(j + 1) / segs, float(i + 1) / (n - 1)), Vector2(float(j) / segs, float(i + 1) / (n - 1))]
			var o := [outer[i][j], outer[i][j + 1], outer[i + 1][j + 1], outer[i + 1][j]]
			var on := [nrm[i][j], nrm[i][j + 1], nrm[i + 1][j + 1], nrm[i + 1][j]]
			var q := [inner[i][j], inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j]]
			# Same winding as lathe() for the outer face, reversed inside.
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_normal(on[k])
				st.set_uv(uv[k])
				st.add_vertex(o[k])
			for k in [0, 2, 1, 0, 3, 2]:
				st.set_normal(-on[k])
				st.set_uv(uv[k])
				st.add_vertex(q[k])
	# Edges: bottom, top, start and end of the arc.
	var rims := []
	var bot := []
	var top := []
	for j in segs + 1:
		bot.append([outer[0][j], inner[0][j]])
		top.append([outer[n - 1][j], inner[n - 1][j]])
	rims.append(bot)
	rims.append(top)
	var s0 := []
	var s1 := []
	for i in n:
		s0.append([outer[i][0], inner[i][0]])
		s1.append([outer[i][segs], inner[i][segs]])
	rims.append(s0)
	rims.append(s1)
	# Rim faces point away from the shell centroid.
	var centre := Vector3.ZERO
	for i in n:
		for j in segs + 1:
			centre += outer[i][j]
	centre /= n * (segs + 1)
	for rim in rims:
		for k in rim.size() - 1:
			var a: Array = rim[k]
			var b: Array = rim[k + 1]
			_quad_out(st, a[0], b[0], b[1], a[1], centre)
	st.index()
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## Flat-shaded quad, wound so it faces away from `inside`.
static func _quad_out(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, inside: Vector3) -> void:
	var cr := (b - a).cross(c - a)
	if cr.length() < 0.0000001:
		cr = (c - a).cross(d - a)
	var out := (a + b + c + d) * 0.25 - inside
	# Godot front faces are clockwise: (b-a)x(c-a) points inwards on a front face.
	var keep := cr.dot(out) < 0.0
	var face := (-cr if keep else cr).normalized()
	var order := [a, b, c, a, c, d] if keep else [a, c, b, a, d, c]
	for v in order:
		st.set_normal(face)
		st.set_uv(Vector2.ZERO)
		st.add_vertex(v)

## Clump of curved grass blades. UV.y 0..1 root to tip, COLOR.r random per blade.
static func grass_clump(blades: int, height: float, spread: float, seed_value: int) -> ArrayMesh:
	var key := "grass:%d:%f:%f:%d" % [blades, height, spread, seed_value]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 4
	for b in blades:
		var ang := rng.randf() * TAU
		var r := sqrt(rng.randf()) * spread
		var root := Vector3(cos(ang) * r, 0, sin(ang) * r)
		var lean_dir := Vector3(cos(ang), 0, sin(ang)).rotated(Vector3.UP, rng.randf_range(-0.6, 0.6))
		var h := height * rng.randf_range(0.55, 1.15)
		var lean := rng.randf_range(0.15, 0.55) * h
		var w := rng.randf_range(0.018, 0.03) * (height / 0.3) ** 0.5
		var facing := lean_dir.cross(Vector3.UP).normalized()
		var tint := rng.randf()
		var pts := []
		for s in segs + 1:
			var t := float(s) / segs
			var centre := root + Vector3.UP * h * t + lean_dir * lean * t * t
			var half := w * (1.0 - t * 0.92) * 0.5
			pts.append([centre - facing * half, centre + facing * half, t])
		for s in segs:
			var p0: Array = pts[s]
			var p1: Array = pts[s + 1]
			var along: Vector3 = p1[0] - p0[0]
			var nrm := along.cross(facing).normalized()
			for v in [[p0[0], p0[2]], [p0[1], p0[2]], [p1[1], p1[2]], [p0[0], p0[2]], [p1[1], p1[2]], [p1[0], p1[2]]]:
				st.set_color(Color(tint, 0, 0))
				st.set_normal(nrm)
				st.set_uv(Vector2(0, v[1]))
				st.add_vertex(v[0])
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## Small meadow flower: thin stem and a flat five-petal head. UV.y > 0.9 marks petals.
static func flower(height: float, petal: float) -> ArrayMesh:
	var key := "flower:%f:%f" % [height, petal]
	if _cache.has(key):
		return _cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 0.006
	for v in [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w * 0.5, height, 0), Vector3(-w, 0, 0), Vector3(w * 0.5, height, 0), Vector3(-w * 0.5, height, 0)]:
		st.set_normal(Vector3.BACK)
		st.set_uv(Vector2(0, v.y / height * 0.8))
		st.add_vertex(v)
	var top := Vector3(0, height, 0)
	for k in 5:
		var a0 := TAU * k / 5.0
		var a1 := a0 + TAU / 5.0
		var am := (a0 + a1) * 0.5
		var tip := top + Vector3(cos(am), 0.15, sin(am)) * petal
		var l := top + Vector3(cos(am - 0.35), 0.1, sin(am - 0.35)) * petal * 0.7
		var r := top + Vector3(cos(am + 0.35), 0.1, sin(am + 0.35)) * petal * 0.7
		for v in [top, l, tip, top, tip, r]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(1, 1))
			st.add_vertex(v)
	var mesh := st.commit()
	_cache[key] = mesh
	return mesh

## One layer of a conifer: a drooping cone whose lower rim is a ring of
## pointed branch tips. Open at the bottom (the layer below covers it).
static func cone_layer(radius: float, height: float, points: int, seed_value: int) -> ArrayMesh:
	var key := "cone:%f:%f:%d:%d" % [radius, height, points, seed_value]
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var segs := points * 4
	var rings := 6
	var noise := []
	for j in segs:
		noise.append(rng.randf_range(-0.08, 0.08))
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in rings + 1:
		var t := float(i) / rings          # 0 at the tip, 1 at the rim
		for j in segs + 1:
			var a := TAU * j / segs
			var spike := pow(absf(cos(a * points * 0.5)), 3.0)
			var rr := radius * t * (0.82 + 0.28 * spike * t + float(noise[j % segs]) * t)
			var y := height * (1.0 - t) - 0.25 * height * t * t * (0.6 + 0.4 * spike)
			verts.append(Vector3(cos(a) * rr, y, sin(a) * rr))
			normals.append(Vector3(cos(a) * 0.75, 0.66, sin(a) * 0.75).normalized())
			uvs.append(Vector2(float(j) / segs, t))
	for i in rings:
		for j in segs:
			var a := i * (segs + 1) + j
			var b := a + 1
			var c := a + segs + 1
			var d := c + 1
			idx.append_array([a, d, b, a, c, d])
	var mesh := _commit(verts, normals, uvs, idx)
	_cache[key] = mesh
	return mesh

## Alpha texture of a small cluster of leaves; red channel is painted shading.
static func leaf_cluster_texture() -> ImageTexture:
	if _cache.has("leaf_tex"):
		return _cache["leaf_tex"]
	var n := 128
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 7:
		var cx := rng.randf_range(0.3, 0.7) * n
		var cy := rng.randf_range(0.3, 0.7) * n
		var ang := rng.randf() * TAU
		var ln := rng.randf_range(0.22, 0.32) * n
		var wd := ln * 0.45
		var dir := Vector2(cos(ang), sin(ang))
		var side := Vector2(-dir.y, dir.x)
		for y in n:
			for x in n:
				var d := Vector2(x - cx, y - cy)
				var u := d.dot(dir) / ln
				var v := d.dot(side) / wd
				if u < -0.5 or u > 0.5:
					continue
				var half := sqrt(maxf(0.0, 0.25 - u * u)) * 2.0 * (1.0 - 0.3 * (u + 0.5))
				if absf(v) < half:
					var shade := 0.6 + 0.4 * (u + 0.5) - absf(v) * 0.15
					if absf(v) < 0.06:
						shade += 0.1
					var prev := img.get_pixel(x, y)
					img.set_pixel(x, y, Color(maxf(prev.r * 0.8, shade), 0, 0, 1.0))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache["leaf_tex"] = t
	return t

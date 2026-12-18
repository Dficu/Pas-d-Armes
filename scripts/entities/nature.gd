class_name Nature
extends Node3D
## Albion-like landscape for the "hd" look, all procedural geometry with
## hand-painted shaders: painted ground, dense geometry grass that takes its
## colour from the ground patches, meadow flowers, broadleaf trees with lumpy
## crowns and a fringe of leaf cards, layered conifers, bushes and mossy
## boulders. Instanced (MultiMesh) and chunked so it stays cheap.
## Purely visual.

const GRASS_DARK := Color(0.20, 0.36, 0.11)
const GRASS_MID := Color(0.33, 0.50, 0.15)
const GRASS_LIGHT := Color(0.52, 0.64, 0.22)
const GRASS_DRY := Color(0.62, 0.62, 0.30)
const CHUNK := 8.0

var _rng := RandomNumberGenerator.new()
var _noise_big: NoiseTexture2D
var _noise_fine: NoiseTexture2D
var _wear: Callable
var _clear: Array = []
var _grass_mat: ShaderMaterial
## Instances gathered per mesh, committed as MultiMeshes at the end.
var _batches := {}


## wear_at(Vector2) -> 0..1 trodden amount; clear: [Vector2 centre, radius] spots kept free of trees.
func build(wear_mask: Texture2D, wear_at: Callable, clear: Array) -> void:
	_rng.seed = 2207
	_wear = wear_at
	_clear = clear
	_noise_big = _noise(3, 0.02)
	_noise_fine = _noise(9, 0.06)
	_build_ground(wear_mask)
	_build_grass()
	_build_flowers()
	_build_trees()
	_build_bushes()
	_build_rocks()
	_commit()

func _noise(seed_value: int, freq: float) -> NoiseTexture2D:
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	var fn := FastNoiseLite.new()
	fn.seed = seed_value
	fn.frequency = freq
	fn.fractal_octaves = 3
	t.noise = fn
	return t

func _grass_params(m: ShaderMaterial) -> void:
	m.set_shader_parameter("noise_big", _noise_big)
	m.set_shader_parameter("noise_fine", _noise_fine)
	m.set_shader_parameter("grass_dark", GRASS_DARK)
	m.set_shader_parameter("grass_mid", GRASS_MID)
	m.set_shader_parameter("grass_light", GRASS_LIGHT)
	m.set_shader_parameter("grass_dry", GRASS_DRY)

# --- Ground ---

func _build_ground(wear_mask: Texture2D) -> void:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/ground_stylized.gdshader")
	_grass_params(sm)
	sm.set_shader_parameter("wear_mask", wear_mask)
	sm.set_shader_parameter("field_size", CombatConfig.ARENA_HALF * 2.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = sm
	add_child(ground)

# --- Grass ---

func _inside(p: Vector2, margin := 0.0) -> bool:
	var h := CombatConfig.ARENA_HALF + margin
	return absf(p.x) < h and absf(p.y) < h

func _blocked(p: Vector2, extra := 0.0) -> bool:
	for c in _clear:
		if p.distance_to(c[0]) < float(c[1]) + extra:
			return true
	return false

func _build_grass() -> void:
	_grass_mat = ShaderMaterial.new()
	_grass_mat.shader = load("res://shaders/grass_blades.gdshader")
	_grass_params(_grass_mat)
	var tall := [Shapes.grass_clump(16, 0.34, 0.13, 1), Shapes.grass_clump(14, 0.42, 0.15, 2), Shapes.grass_clump(18, 0.3, 0.16, 3)]
	var short := [Shapes.grass_clump(12, 0.16, 0.1, 4), Shapes.grass_clump(10, 0.2, 0.12, 5)]
	for m in tall + short:
		m.surface_set_material(0, _grass_mat)
	var placed := 0
	var tries := 0
	while placed < 26000 and tries < 120000:
		tries += 1
		var p := Vector2(_rng.randf_range(-34, 34), _rng.randf_range(-36, 30))
		var d := p.length()
		# Denser near the lists, thinning out into the woods.
		if _rng.randf() > clampf(1.25 - d / 34.0, 0.15, 1.0):
			continue
		var w: float = _wear.call(p)
		if _blocked(p, -1.0):
			continue
		var on_fence := absf(maxf(absf(p.x), absf(p.y)) - CombatConfig.ARENA_HALF) < 0.35
		var list: Array
		var s := 1.0
		if w > 0.02:
			# Trodden ground: only sparse, short tufts.
			if _rng.randf() > (0.32 - w) * 1.4:
				continue
			list = short
			s = _rng.randf_range(0.7, 1.1)
		else:
			list = tall
			s = _rng.randf_range(0.8, 1.35) * (1.25 if on_fence else 1.0)
		placed += 1
		var bs := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(s, s * _rng.randf_range(0.85, 1.2), s))
		_add(list[_rng.randi() % list.size()], Transform3D(bs, Vector3(p.x, 0, p.y)), p)

# --- Flowers ---

func _build_flowers() -> void:
	var sm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;\nvarying vec4 col;\nvarying float petal;\nvoid vertex() {\n\tcol = COLOR;\n\tpetal = step(0.9, UV.y);\n\tvec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;\n\tVERTEX.x += sin(TIME * 1.8 + w.x * 0.5 + w.z * 0.3) * 0.02 * VERTEX.y / 0.25;\n}\nvoid fragment() {\n\tvec3 stem = vec3(0.22, 0.4, 0.12) * (0.6 + UV.y * 0.6);\n\tALBEDO = mix(stem, col.rgb, petal);\n\tROUGHNESS = 0.8;\n\tBACKLIGHT = ALBEDO * 0.3;\n}\n"
	sm.shader = sh
	var meshes := [Shapes.flower(0.22, 0.04), Shapes.flower(0.3, 0.05), Shapes.flower(0.16, 0.035)]
	for m in meshes:
		m.surface_set_material(0, sm)
	var colors := [Color(1.0, 0.95, 0.85), Color(1.0, 0.82, 0.2), Color(0.62, 0.45, 0.9), Color(0.95, 0.5, 0.6), Color(0.45, 0.6, 1.0)]
	var placed := 0
	var tries := 0
	while placed < 2600 and tries < 40000:
		tries += 1
		# Flowers grow in small drifts.
		var centre := Vector2(_rng.randf_range(-30, 30), _rng.randf_range(-32, 26))
		if _wear.call(centre) > 0.0 or _blocked(centre):
			continue
		var col: Color = colors[_rng.randi() % colors.size()]
		for k in _rng.randi_range(6, 16):
			var p := centre + Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(-1.2, 1.2))
			if _wear.call(p) > 0.0:
				continue
			placed += 1
			var s := _rng.randf_range(0.8, 1.3)
			var bs := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s)
			_add(meshes[_rng.randi() % meshes.size()], Transform3D(bs, Vector3(p.x, 0, p.y)), p, col.lerp(Color.WHITE, _rng.randf() * 0.2))

# --- Trees ---

func _build_trees() -> void:
	var bark := Mats.sty(Color(0.48, 0.36, 0.26), {"tex": Mats.tex("bark_brown_02"), "mode": 1, "scale": 1.2, "lod": 1.5,
		"grad": 0.45, "lo": 0.0, "hi": 3.0, "edge": 0.15, "brush": 0.1, "tint": Color(0.7, 0.72, 0.9)})
	var crown := Mats.canopy(Color(0.07, 0.19, 0.12), Color(0.2, 0.4, 0.13), Color(0.58, 0.7, 0.22))
	var crown2 := Mats.canopy(Color(0.1, 0.2, 0.1), Color(0.3, 0.44, 0.12), Color(0.72, 0.72, 0.24))
	var fir := Mats.canopy(Color(0.04, 0.14, 0.12), Color(0.1, 0.3, 0.2), Color(0.34, 0.52, 0.22))
	var cards := Mats.canopy(Color(0.07, 0.19, 0.12), Color(0.22, 0.42, 0.13), Color(0.6, 0.72, 0.24), Shapes.leaf_cluster_texture())
	var blobs := []
	for i in 5:
		var b := Shapes.blob(1.0, 4, 0.22, 40 + i, 0.85, false, 2.2)
		blobs.append(b)
	var card := QuadMesh.new()
	card.size = Vector2(0.75, 0.75)
	var placed := 0
	var tries := 0
	while placed < 110 and tries < 8000:
		tries += 1
		var ang := _rng.randf() * TAU
		var ring := _rng.randf_range(14.5, 46.0)
		var p := Vector2(cos(ang) * ring, sin(ang) * ring)
		if _inside(p, 3.5) or _blocked(p, 1.5):
			continue
		placed += 1
		var pos := Vector3(p.x, 0, p.y)
		if _rng.randf() < 0.3:
			_conifer(pos, _rng.randf_range(0.85, 1.35), bark, fir)
		else:
			_broadleaf(pos, _rng.randf_range(0.85, 1.35), bark, crown if _rng.randf() < 0.7 else crown2, blobs, cards, card)

func _broadleaf(pos: Vector3, s: float, bark: Material, crown: Material, blobs: Array, cards: Material, card: Mesh) -> void:
	var h := 2.6 * s
	var trunk := Shapes.lathe(Shapes.prof([0.5, -0.05, 0.36, 0.08, 0.26, 0.35, 0.22, 1.0, 0.19, 1.8, 0.15, 2.4, 0.1, 2.9]), 16)
	var t := _mesh(trunk, bark, pos, Vector3(s, s, s))
	t.rotation = Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf() * TAU, _rng.randf_range(-0.05, 0.05))
	# Two or three boughs reaching into the crown.
	var bough := Shapes.lathe(Shapes.prof([0.09, 0.0, 0.07, 0.6, 0.04, 1.2]), 10)
	for k in _rng.randi_range(2, 3):
		var b := _mesh(bough, bark, pos + Vector3(0, h * _rng.randf_range(0.55, 0.75), 0), Vector3.ONE * s)
		b.rotation_order = EULER_ORDER_YXZ
		b.rotation = Vector3(_rng.randf_range(0.6, 0.95), TAU * k / 3.0 + _rng.randf_range(-0.4, 0.4), 0)
	# Crown: lumpy painted masses on a dome, plus leaf cards on the surface.
	var n := _rng.randi_range(6, 9)
	var centre := pos + Vector3(0, h + 0.9 * s, 0)
	var lumps := [[centre + Vector3(0, 0.5 * s, 0), 1.45 * s]]
	for k in n:
		var a := TAU * k / n + _rng.randf_range(-0.3, 0.3)
		var r := _rng.randf_range(0.9, 1.35) * s
		var y := _rng.randf_range(-0.5, 0.6) * s
		lumps.append([centre + Vector3(cos(a) * r, y, sin(a) * r), _rng.randf_range(0.85, 1.2) * s])
	for l in lumps:
		var bs := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * float(l[1]))
		_add(blobs[_rng.randi() % blobs.size()], Transform3D(bs, l[0]), Vector2(pos.x, pos.z), Color.WHITE, crown, true)
		for c in 10:
			var dir := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 1), _rng.randf_range(-1, 1)).normalized()
			var cp: Vector3 = l[0] + dir * float(l[1]) * 0.98
			var z := dir
			var x := z.cross(Vector3.UP if absf(z.y) < 0.95 else Vector3.RIGHT).normalized()
			var y := x.cross(z).normalized()
			var cb := Basis(x, y, z).rotated(z, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.3) * s)
			_add(card, Transform3D(cb, cp), Vector2(pos.x, pos.z), Color.WHITE, cards)

func _conifer(pos: Vector3, s: float, bark: Material, fir: Material) -> void:
	var trunk := Shapes.lathe(Shapes.prof([0.36, -0.05, 0.24, 0.1, 0.18, 0.5, 0.12, 3.5, 0.04, 6.0]), 12)
	_mesh(trunk, bark, pos, Vector3.ONE * s)
	var layers := _rng.randi_range(5, 6)
	for i in layers:
		var t := float(i) / layers
		var r := lerpf(2.1, 0.5, t) * s
		var y := lerpf(1.0, 5.6, t) * s
		var mesh := Shapes.cone_layer(1.0, 1.0, 9, i % 3)
		var bs := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3(r, lerpf(1.7, 1.2, t) * s, r))
		_add(mesh, Transform3D(bs, pos + Vector3(0, y, 0)), Vector2(pos.x, pos.z), Color.WHITE, fir, true)

# --- Bushes and rocks ---

func _build_bushes() -> void:
	var bush := Mats.canopy(Color(0.06, 0.18, 0.1), Color(0.18, 0.38, 0.13), Color(0.5, 0.66, 0.22))
	var blob := Shapes.blob(1.0, 3, 0.25, 71, 0.75, true, 2.4)
	var berries := Mats.sty(Color(0.85, 0.2, 0.2), {"rough": 0.4, "edge": 0.3})
	var berry := Shapes.blob(0.03, 1, 0.0, 1)
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 3000:
		tries += 1
		var p := Vector2(_rng.randf_range(-24, 24), _rng.randf_range(-26, 18))
		# Along the outside of the fence and under the trees, not in the lists.
		if _inside(p, 1.0) or _blocked(p, 0.5):
			continue
		var edge := maxf(absf(p.x), absf(p.y)) - CombatConfig.ARENA_HALF
		if edge > 6.0 and _rng.randf() < 0.6:
			continue
		placed += 1
		var s := _rng.randf_range(0.45, 0.9)
		for k in _rng.randi_range(2, 4):
			var off := Vector3(_rng.randf_range(-0.5, 0.5), 0, _rng.randf_range(-0.5, 0.5)) * s
			var bs := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s * _rng.randf_range(0.7, 1.1))
			_add(blob, Transform3D(bs, Vector3(p.x, 0, p.y) + off), p, Color.WHITE, bush, true)
		if _rng.randf() < 0.35:
			for k in 12:
				var a := _rng.randf() * TAU
				var bp := Vector3(p.x + cos(a) * s * 0.7, _rng.randf_range(0.2, 0.6) * s, p.y + sin(a) * s * 0.7)
				_add(berry, Transform3D(Basis(), bp), p, Color.WHITE, berries)

func _build_rocks() -> void:
	var rock := Mats.sty(Color(0.56, 0.57, 0.58), {"grad": 0.4, "lo": 0.0, "hi": 1.0, "top": 0.25, "edge": 0.3,
		"brush": 0.2, "brush_scale": 3.0, "moss": 0.85, "rough": 0.9, "tint": Color(0.7, 0.75, 0.95)})
	var spots := [
		[Vector2(-22, -9), 1.3], [Vector2(-21, -7.6), 0.6], [Vector2(20, -2), 1.1], [Vector2(21.2, -0.8), 0.5],
		[Vector2(-19.5, 2.5), 0.9], [Vector2(24, -20), 1.5], [Vector2(-14.5, 8.5), 0.7], [Vector2(15.5, 9.5), 0.8],
		[Vector2(-26, -22), 1.6], [Vector2(8, -24), 1.0], [Vector2(-7, -25), 0.8], [Vector2(13.2, -11.5), 0.45],
		[Vector2(-12.8, 12.6), 0.5], [Vector2(28, 6), 1.4], [Vector2(-29, 4), 1.2]]
	for sp in spots:
		var p: Vector2 = sp[0]
		var s: float = sp[1]
		var mesh := Shapes.blob(1.0, 4, 0.38, _rng.randi_range(1, 9), 0.62, true, 1.3)
		var mi := _mesh(mesh, rock, Vector3(p.x, -0.08 * s, p.y), Vector3(s * _rng.randf_range(1.0, 1.3), s, s))
		mi.rotation.y = _rng.randf() * TAU

# --- Batching ---

func _mesh(mesh: Mesh, mat: Material, pos: Vector3, scl: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	add_child(mi)
	return mi

## Queues one instance; instances are grouped by mesh, material and chunk.
func _add(mesh: Mesh, xf: Transform3D, at: Vector2, col := Color.WHITE, mat: Material = null, shadows := false) -> void:
	var key := [mesh.get_rid().get_id(), mat.get_rid().get_id() if mat != null else 0, floori(at.x / CHUNK), floori(at.y / CHUNK)]
	var k := str(key)
	if not _batches.has(k):
		_batches[k] = {"mesh": mesh, "mat": mat, "shadows": shadows, "xf": [], "col": []}
	_batches[k]["xf"].append(xf)
	_batches[k]["col"].append(col)

func _commit() -> void:
	for k in _batches:
		var b: Dictionary = _batches[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = b["mesh"]
		mm.instance_count = b["xf"].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i, b["xf"][i])
			mm.set_instance_color(i, b["col"][i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		if b["mat"] != null:
			mmi.material_override = b["mat"]
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if b["shadows"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
	_batches.clear()

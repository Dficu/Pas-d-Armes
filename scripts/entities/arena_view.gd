class_name ArenaView
extends Node3D
## Tournament field diorama: trampled grass, wooden fence, hay bales and banner
## poles (the obstacles from CombatConfig.COLUMNS), pavilions, a stand, trees,
## sky and warm afternoon light. Purely visual: collisions are computed by the
## simulation from CombatConfig. Visual randomness uses a fixed seed so the
## field looks the same every run.

const GRASS := Color(0.42, 0.62, 0.30)
const GRASS_DARK := Color(0.30, 0.50, 0.24)
const TRAMPLED := Color(0.62, 0.64, 0.36)
const DIRT := Color(0.60, 0.47, 0.32)
const WOOD := Color(0.52, 0.34, 0.19)
const WOOD_LIGHT := Color(0.66, 0.47, 0.28)
const BLUE := Color(0.25, 0.42, 0.85)
const RED := Color(0.85, 0.27, 0.25)
const CREAM := Color(0.95, 0.90, 0.78)

var _rng := RandomNumberGenerator.new()
var _flags: Array[Node3D] = []
var _time := 0.0


func _ready() -> void:
	_rng.seed = 1415
	_build_environment()
	_build_field()
	_build_fence()
	_build_obstacles()
	_build_pavilions()
	_build_stand()
	_build_trees()
	_build_grass_tufts()

func _process(delta: float) -> void:
	_time += delta
	for i in _flags.size():
		var f := _flags[i]
		f.rotation.y = sin(_time * 2.2 + i * 1.7) * 0.25
		f.rotation.z = sin(_time * 3.1 + i) * 0.05

# --- Sky and light ---

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.38, 0.58, 0.85)
	sky_mat.sky_horizon_color = Color(0.86, 0.85, 0.80)
	sky_mat.ground_horizon_color = Color(0.62, 0.66, 0.55)
	sky_mat.ground_bottom_color = Color(0.32, 0.42, 0.26)
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.6
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.2
	env.glow_enabled = true
	env.glow_intensity = 0.12
	env.glow_bloom = 0.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.80, 0.84, 0.86)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.3
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Warm, low-ish afternoon sun from the back-left: long, readable shadows.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, -40, 0)
	sun.light_color = Color(1.0, 0.88, 0.70)
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)

	# Soft cool fill from the opposite side so shadowed armour stays readable.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 140, 0)
	fill.light_color = Color(0.70, 0.80, 1.0)
	fill.light_energy = 0.25
	add_child(fill)

# --- Ground ---

func _field_texture(n: int, field_size: float) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	var fine := FastNoiseLite.new()
	fine.seed = 11
	fine.frequency = 0.15
	for y in n:
		for x in n:
			# Metres from the field centre.
			var mx := (x / float(n) - 0.5) * field_size
			var mz := (y / float(n) - 0.5) * field_size
			var big := noise.get_noise_2d(x, y)
			var small := fine.get_noise_2d(x, y)
			# Worn oval in the middle where knights fight most.
			var d := Vector2(mx / 8.0, mz / 6.5).length()
			var wear := clampf(1.15 - d + big * 0.45, 0.0, 1.0)
			var c := GRASS.lerp(GRASS_DARK, clampf(0.5 + big * 0.8, 0.0, 1.0))
			c = c.lerp(TRAMPLED, smoothstep(0.15, 0.6, wear))
			c = c.lerp(DIRT, smoothstep(0.62, 0.9, wear + small * 0.15))
			# Trodden track along the fence.
			var edge := field_size * 0.5 - maxf(absf(mx), absf(mz))
			if edge > 0.0 and edge < 1.2:
				c = c.lerp(TRAMPLED, 0.35 * (1.0 - edge / 1.2))
			c = c.lightened(small * 0.06) if small > 0.0 else c.darkened(-small * 0.06)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_field() -> void:
	var size := CombatConfig.ARENA_HALF * 2.0
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _field_texture(384, size)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.roughness = 1.0
	var field := Toon.add_mesh(self, plane, m)
	field.position.y = 0.002

	# Meadow around the field.
	var outer := PlaneMesh.new()
	outer.size = Vector2(160, 160)
	var om := StandardMaterial3D.new()
	om.albedo_color = Color(0.40, 0.60, 0.29)
	om.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	om.roughness = 1.0
	Toon.add_mesh(self, outer, om, Vector3(0, -0.01, 0))

	# Gentle hills far away.
	var hill := Toon.mat(Color(0.36, 0.55, 0.30), false)
	for h in [Vector3(-40, -6, -55), Vector3(10, -9, -65), Vector3(45, -7, -50), Vector3(-60, -8, -20), Vector3(60, -8, -15)]:
		var s := Toon.sphere(18.0)
		var mi := Toon.add_mesh(self, s, hill, h)
		mi.scale = Vector3(1.6, 0.6, 1.0)

# --- Fence ---

func _build_fence() -> void:
	var half := CombatConfig.ARENA_HALF - 0.15
	var wood := Toon.mat(WOOD)
	var light := Toon.mat(WOOD_LIGHT)
	var post_mesh := Toon.box(Vector3(0.14, 0.95, 0.14))
	var cap_mesh := Toon.box(Vector3(0.18, 0.06, 0.18))
	var step := 2.0
	var n := int(round(half * 2.0 / step))
	for side in 4:
		var horizontal := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		for i in n + 1:
			var t := -half + i * (half * 2.0 / n)
			var p := Vector3(t, 0, sgn * half) if horizontal else Vector3(sgn * half, 0, t)
			var post := Toon.add_mesh(self, post_mesh, wood, p + Vector3(0, 0.475, 0))
			post.rotation.y = _rng.randf_range(-0.06, 0.06)
			Toon.add_mesh(self, cap_mesh, light, p + Vector3(0, 0.98, 0))
		# Two rails per side, slightly sagging segments.
		for i in n:
			var t0 := -half + i * (half * 2.0 / n)
			var t1 := t0 + half * 2.0 / n
			var mid := (t0 + t1) * 0.5
			for y in [0.42, 0.78]:
				var rail := Toon.box(Vector3(t1 - t0, 0.07, 0.06) if horizontal else Vector3(0.06, 0.07, t1 - t0))
				var rp := Vector3(mid, y, sgn * half) if horizontal else Vector3(sgn * half, y, mid)
				var r := Toon.add_mesh(self, rail, light if (i + int(y * 10)) % 3 else wood, rp)
				if horizontal:
					r.rotation.z = _rng.randf_range(-0.025, 0.025)
				else:
					r.rotation.x = _rng.randf_range(-0.025, 0.025)

# --- Obstacles (same circles the simulation collides with) ---

func _build_obstacles() -> void:
	var straw := Toon.mat(Color(0.78, 0.58, 0.26))
	var straw_dark := Toon.mat(Color(0.70, 0.52, 0.22), true, 0.01)
	var wood := Toon.mat(WOOD)
	var light := Toon.mat(WOOD_LIGHT)
	var r := CombatConfig.COLUMN_RADIUS
	for i in CombatConfig.COLUMNS.size():
		var c: Vector2 = CombatConfig.COLUMNS[i]
		var p := Vector3(c.x, 0, c.y)
		if absf(c.x) < 0.01:
			# Banner pole on a round wooden platform.
			Toon.add_mesh(self, Toon.cylinder(r, 0.22), light, p + Vector3(0, 0.11, 0))
			Toon.add_mesh(self, Toon.cylinder(r * 0.7, 0.12), wood, p + Vector3(0, 0.28, 0))
			Toon.add_mesh(self, Toon.cylinder(0.06, 3.0, 10), wood, p + Vector3(0, 1.8, 0))
			Toon.add_mesh(self, Toon.sphere(0.09), Toon.metal(Color(0.86, 0.68, 0.28)), p + Vector3(0, 3.33, 0))
			_add_flag(p + Vector3(0, 3.0, 0), BLUE if c.y < 0.0 else RED, 0.9, 0.6)
		else:
			# Round hay bales, one stacked on top.
			Toon.add_mesh(self, Toon.cylinder(r, 0.8), straw, p + Vector3(0, 0.4, 0))
			for y in [0.18, 0.62]:
				Toon.add_mesh(self, Toon.cylinder(r + 0.01, 0.04), straw_dark, p + Vector3(0, y, 0))
			var top := Toon.add_mesh(self, Toon.cylinder(r * 0.62, 0.55), straw, p + Vector3(0.08, 1.05, -0.05))
			top.rotation = Vector3(PI * 0.5, _rng.randf_range(0, PI), 0)
			# Loose straw around the base.
			for k in 5:
				var a := _rng.randf() * TAU
				var tuft := Toon.add_mesh(self, Toon.box(Vector3(0.18, 0.02, 0.05)), straw_dark, p + Vector3(cos(a), 0, sin(a)) * (r + 0.15) + Vector3(0, 0.01, 0))
				tuft.rotation.y = _rng.randf() * PI

func _add_flag(top: Vector3, color: Color, w: float, h: float) -> void:
	var pivot := Node3D.new()
	pivot.position = top
	add_child(pivot)
	var cloth := Toon.mat(color, true, 0.012)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	Toon.add_mesh(pivot, Toon.box(Vector3(w, h, 0.02)), cloth, Vector3(w * 0.5 + 0.05, -h * 0.5, 0))
	Toon.add_mesh(pivot, Toon.box(Vector3(w * 0.25, h * 0.25, 0.025)), Toon.mat(Color(0.95, 0.82, 0.35), false), Vector3(w * 0.5 + 0.05, -h * 0.5, 0))
	_flags.append(pivot)

# --- Pavilions and stand (outside the fence, never between camera and fight) ---

func _stripe_texture(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(64, 4, false, Image.FORMAT_RGBA8)
	for x in 64:
		for y in 4:
			img.set_pixel(x, y, a if (x / 8) % 2 == 0 else b)
	return ImageTexture.create_from_image(img)

func _build_pavilions() -> void:
	var spots := [[Vector3(-11, 0, -15), BLUE], [Vector3(11, 0, -15), RED], [Vector3(-16, 0, -6), BLUE], [Vector3(16, 0, -6), RED]]
	for s in spots:
		var p: Vector3 = s[0]
		var col: Color = s[1]
		var wall := StandardMaterial3D.new()
		wall.albedo_texture = _stripe_texture(CREAM, col)
		wall.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		wall.next_pass = Toon.mat(Color.BLACK).next_pass
		Toon.add_mesh(self, Toon.cylinder(1.7, 1.6, 24), wall, p + Vector3(0, 0.8, 0))
		var roof := Toon.cylinder(1.95, 1.4, 24)
		roof.top_radius = 0.05
		Toon.add_mesh(self, roof, Toon.mat(col), p + Vector3(0, 2.3, 0))
		Toon.add_mesh(self, Toon.cylinder(0.04, 0.9, 8), Toon.mat(WOOD), p + Vector3(0, 3.3, 0))
		_add_flag(p + Vector3(0, 3.7, 0), col, 0.6, 0.35)
		# Dark doorway facing the field.
		var door := Toon.add_mesh(self, Toon.box(Vector3(0.7, 1.2, 0.05)), Toon.mat(Color(0.2, 0.16, 0.14), false), p + Vector3(0, 0.6, 0) + (Vector3.ZERO - p).normalized() * 1.68)
		door.look_at(Vector3(0, 0.6, 0), Vector3.UP)
		door.position.y = 0.6

func _build_stand() -> void:
	var wood := Toon.mat(WOOD)
	var light := Toon.mat(WOOD_LIGHT)
	var z0 := -12.5
	for step in 3:
		var z := z0 - step * 0.9
		Toon.add_mesh(self, Toon.box(Vector3(9.0, 0.45 + step * 0.5, 0.9)), light if step % 2 == 0 else wood, Vector3(0, (0.45 + step * 0.5) * 0.5, z))
	Toon.add_mesh(self, Toon.box(Vector3(9.0, 2.6, 0.2)), wood, Vector3(0, 1.3, z0 - 2.7))
	for x in [-4.4, -1.5, 1.5, 4.4]:
		Toon.add_mesh(self, Toon.box(Vector3(0.18, 3.2, 0.18)), wood, Vector3(x, 1.6, z0 + 0.35))
	var canopy := StandardMaterial3D.new()
	canopy.albedo_texture = _stripe_texture(BLUE, RED)
	canopy.uv1_scale = Vector3(3, 1, 1)
	canopy.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	var roof := Toon.add_mesh(self, Toon.box(Vector3(9.6, 0.12, 3.6)), canopy, Vector3(0, 3.25, z0 - 1.2))
	roof.rotation.x = -0.12
	# Hanging banners along the stand's front.
	for i in 6:
		var x := -3.75 + i * 1.5
		var col := BLUE if i % 2 == 0 else RED
		Toon.add_mesh(self, Toon.box(Vector3(0.6, 0.8, 0.03)), Toon.mat(col, true, 0.01), Vector3(x, 2.75, z0 + 0.47))
		Toon.add_mesh(self, Toon.box(Vector3(0.2, 0.2, 0.035)), Toon.mat(Color(0.95, 0.82, 0.35), false), Vector3(x, 2.75, z0 + 0.49))

# --- Trees ---

func _build_trees() -> void:
	var trunk := Toon.mat(Color(0.42, 0.28, 0.18))
	var leaves := [Toon.mat(Color(0.28, 0.52, 0.25)), Toon.mat(Color(0.34, 0.58, 0.27)), Toon.mat(Color(0.24, 0.45, 0.24))]
	var pine := Toon.mat(Color(0.20, 0.40, 0.25))
	var placed := 0
	var tries := 0
	while placed < 70 and tries < 2000:
		tries += 1
		var p := Vector3(_rng.randf_range(-34, 34), 0, _rng.randf_range(-40, 22))
		var ax := absf(p.x)
		# Keep the field, the space around it and the camera side clear.
		if ax < 13.0 and p.z > -18.0:
			continue
		if p.z > -8.0 and ax < 19.0:
			continue
		if ax < 18.0 and p.z > -19.0 and p.z < -11.0:
			continue
		placed += 1
		var s := _rng.randf_range(0.8, 1.35)
		if _rng.randf() < 0.3:
			Toon.add_mesh(self, Toon.cylinder(0.14 * s, 0.8 * s, 8), trunk, p + Vector3(0, 0.4 * s, 0))
			for k in 3:
				var cone := Toon.cylinder(1.3 * s * (1.0 - k * 0.25), 1.4 * s, 10)
				cone.top_radius = 0.02
				Toon.add_mesh(self, cone, pine, p + Vector3(0, (1.2 + k * 0.85) * s, 0))
		else:
			Toon.add_mesh(self, Toon.cylinder(0.18 * s, 1.6 * s, 8), trunk, p + Vector3(0, 0.8 * s, 0))
			var blobs := _rng.randi_range(2, 4)
			for k in blobs:
				var off := Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(1.9, 2.8), _rng.randf_range(-0.6, 0.6)) * s
				var leaf := Toon.add_mesh(self, Toon.sphere(_rng.randf_range(0.8, 1.2) * s), leaves[_rng.randi() % 3], p + off)
				leaf.scale = Vector3(1, 0.85, 1)

# --- Grass tufts (one MultiMesh) ---

func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * i / 5.0 + 0.3
		var base := Vector3(cos(a), 0, sin(a)) * 0.04
		var tip := Vector3(cos(a), 0, sin(a)) * 0.1 + Vector3(0, 0.16 + 0.04 * (i % 2), 0)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.025
		st.set_color(Color(0.75, 0.75, 0.75))
		st.add_vertex(base - side)
		st.set_color(Color(0.75, 0.75, 0.75))
		st.add_vertex(base + side)
		st.set_color(Color(1.25, 1.25, 1.1))
		st.add_vertex(tip)
	st.generate_normals()
	return st.commit()

func _build_grass_tufts() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tuft_mesh()
	var transforms := []
	var half := CombatConfig.ARENA_HALF
	var tries := 0
	while transforms.size() < 3500 and tries < 20000:
		tries += 1
		var p := Vector3(_rng.randf_range(-30, 30), 0, _rng.randf_range(-35, 25))
		var inside := absf(p.x) < half and absf(p.z) < half
		if inside:
			# Inside the field only near the fence, never in the worn middle.
			var edge := half - maxf(absf(p.x), absf(p.z))
			if edge > 2.2 or _rng.randf() < 0.4:
				continue
		var t := Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.8, 1.6)), p)
		transforms.append([t, Color(0.36, 0.60, 0.28).lightened(_rng.randf_range(-0.1, 0.15))])
	mm.instance_count = transforms.size()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i][0])
		mm.set_instance_color(i, transforms[i][1])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 1.0
	mmi.material_override = m
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)

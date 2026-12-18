class_name ArenaView
extends Node3D
## Realistic tournament field: PBR ground (grass, trampled grass, mud), scanned
## grass/shrub/prop models (Poly Haven, CC0), bark and plank fence, hay bales and
## banner poles on the obstacle circles, pavilions, a stand, trees, HDRI sky.
## Purely visual: collisions are computed by the simulation from CombatConfig.
## Visual randomness uses fixed seeds so the field is identical every run.

const HDRI := "res://assets/hdri/kloofendal_48d_partly_cloudy_puresky_2k.hdr"
const MODELS := "res://assets/models/%s/%s.gltf"
const BLUE := Color(0.16, 0.30, 0.72)
const RED := Color(0.72, 0.14, 0.12)
const CREAM := Color(0.90, 0.85, 0.74)
const GOLD_THREAD := Color(0.85, 0.66, 0.25)

var _rng := RandomNumberGenerator.new()
var _flags: Array[Node3D] = []
var _time := 0.0
var _wood: StandardMaterial3D
var _bark: StandardMaterial3D
var _scenes := {}


func _ready() -> void:
	_rng.seed = 1415
	_wood = Mats.pbr("weathered_planks", Color(0.95, 0.9, 0.85), 1.2, true)
	_bark = Mats.pbr("bark_brown_02", Color.WHITE, 1.5, false)
	_build_environment()
	_build_ground()
	_build_fence()
	_build_obstacles()
	_build_pavilions()
	_build_stand()
	_build_trees()
	_build_props()
	_build_vegetation()

func _process(delta: float) -> void:
	_time += delta
	for i in _flags.size():
		var f := _flags[i]
		f.rotation.y = sin(_time * 1.9 + i * 1.7) * 0.22 + sin(_time * 4.3 + i) * 0.05
		f.rotation.x = sin(_time * 2.7 + i * 0.6) * 0.04

# --- Sky, sun and post-processing ---

func _build_environment() -> void:
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(HDRI)
	sky_mat.energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	env.ssao_radius = 0.9
	env.ssao_intensity = 1.6
	env.ssao_detail = 0.6
	env.ssil_enabled = true
	env.ssil_intensity = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.72, 0.78, 0.86)
	env.fog_density = 0.004
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	# Afternoon sun matching the HDRI: warm, soft-edged shadows.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.light_energy = 2.2
	sun.light_angular_distance = 1.2
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)

# --- Ground ---

func _wear_mask(n: int) -> ImageTexture:
	var img := Image.create(n, n, false, Image.FORMAT_RF)
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.05
	noise.fractal_octaves = 4
	var size := CombatConfig.ARENA_HALF * 2.0
	for y in n:
		for x in n:
			var mx := (x / float(n - 1) - 0.5) * size
			var mz := (y / float(n - 1) - 0.5) * size
			var big := noise.get_noise_2d(x, y)
			var d := Vector2(mx / 6.8, mz / 5.4).length()
			var w := clampf(1.05 - d + big * 0.55, 0.0, 1.0)
			# Trodden track along the fence and towards the gate gaps.
			var edge := size * 0.5 - maxf(absf(mx), absf(mz))
			if edge < 1.4:
				w = maxf(w, 0.45 * (1.0 - edge / 1.4) + big * 0.15)
			img.set_pixel(x, y, Color(w, 0, 0))
	return ImageTexture.create_from_image(img)

func _build_ground() -> void:
	var noise_tex := NoiseTexture2D.new()
	noise_tex.width = 256
	noise_tex.height = 256
	noise_tex.seamless = true
	var fn := FastNoiseLite.new()
	fn.seed = 3
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	noise_tex.noise = fn

	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/ground.gdshader")
	sm.set_shader_parameter("grass_albedo", Mats.tex("grass004", "diff"))
	sm.set_shader_parameter("grass_normal", Mats.tex("grass004", "nor_gl"))
	sm.set_shader_parameter("grass_rough", Mats.tex("grass004", "rough"))
	sm.set_shader_parameter("grass2_albedo", Mats.tex("grass001", "diff"))
	sm.set_shader_parameter("grass2_normal", Mats.tex("grass001", "nor_gl"))
	sm.set_shader_parameter("worn_albedo", Mats.tex("forrest_ground_01", "diff"))
	sm.set_shader_parameter("worn_normal", Mats.tex("forrest_ground_01", "nor_gl"))
	sm.set_shader_parameter("mud_albedo", Mats.tex("brown_mud_dry", "diff"))
	sm.set_shader_parameter("mud_normal", Mats.tex("brown_mud_dry", "nor_gl"))
	sm.set_shader_parameter("mud_rough", Mats.tex("brown_mud_dry", "rough"))
	sm.set_shader_parameter("wear_mask", _wear_mask(160))
	sm.set_shader_parameter("noise_tex", noise_tex)
	sm.set_shader_parameter("field_size", CombatConfig.ARENA_HALF * 2.0)

	var plane := PlaneMesh.new()
	plane.size = Vector2(140, 140)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = sm
	add_child(ground)

# --- Fence: bark posts and weathered plank rails ---

func _build_fence() -> void:
	var half := CombatConfig.ARENA_HALF - 0.15
	var n := 10
	for side in 4:
		var horizontal := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		for i in n + 1:
			var t := -half + i * (half * 2.0 / n)
			var p := Vector3(t, 0, sgn * half) if horizontal else Vector3(sgn * half, 0, t)
			var h := _rng.randf_range(1.0, 1.12)
			var post := Toon.cylinder(0.075, h, 10)
			post.top_radius = 0.065
			var pm := Toon.add_mesh(self, post, _bark, p + Vector3(0, h * 0.5 - 0.02, 0))
			pm.rotation = Vector3(_rng.randf_range(-0.04, 0.04), _rng.randf() * TAU, _rng.randf_range(-0.04, 0.04))
		for i in n:
			var t0 := -half + i * (half * 2.0 / n)
			var t1 := t0 + half * 2.0 / n
			var mid := (t0 + t1) * 0.5
			for y in [0.45, 0.85]:
				var len := t1 - t0 + 0.12
				var rail := Toon.box(Vector3(len, 0.09, 0.05) if horizontal else Vector3(0.05, 0.09, len))
				var off := 0.08 * sgn
				var rp := Vector3(mid, y + _rng.randf_range(-0.02, 0.02), sgn * half - off) if horizontal else Vector3(sgn * half - off, y + _rng.randf_range(-0.02, 0.02), mid)
				var r := Toon.add_mesh(self, rail, _wood, rp)
				if horizontal:
					r.rotation.z = _rng.randf_range(-0.03, 0.03)
				else:
					r.rotation.x = _rng.randf_range(-0.03, 0.03)

# --- Obstacles (same circles the simulation collides with) ---

func _build_obstacles() -> void:
	var hay := Mats.pbr("withered_grass", Color(1.25, 1.05, 0.62), 2.2, false)
	var hay_end := Mats.pbr("withered_grass", Color(1.15, 0.95, 0.55), 4.0, false)
	var twine := Mats.leather(Color(0.55, 0.42, 0.3))
	var r := CombatConfig.COLUMN_RADIUS
	for c: Vector2 in CombatConfig.COLUMNS:
		var p := Vector3(c.x, 0, c.y)
		if absf(c.x) < 0.01:
			# Banner pole on a round plank platform.
			Toon.add_mesh(self, Toon.cylinder(r, 0.2, 28), _wood, p + Vector3(0, 0.1, 0))
			Toon.add_mesh(self, Toon.cylinder(r * 0.75, 0.12, 28), _wood, p + Vector3(0, 0.26, 0))
			var pole := Toon.cylinder(0.065, 3.3, 12)
			pole.top_radius = 0.05
			Toon.add_mesh(self, pole, _bark, p + Vector3(0, 1.95, 0))
			Toon.add_mesh(self, Toon.sphere(0.09), Mats.gold(), p + Vector3(0, 3.65, 0))
			_add_flag(p + Vector3(0.05, 3.45, 0), BLUE if c.y < 0.0 else RED, 1.1, 0.75)
		else:
			# Round hay bales with twine, one lying on top.
			Toon.add_mesh(self, Toon.cylinder(r, 0.85, 32), hay, p + Vector3(0, 0.425, 0))
			for y in [0.2, 0.65]:
				Toon.add_mesh(self, Toon.cylinder(r + 0.008, 0.025, 32), twine, p + Vector3(0, y, 0))
			var top := Toon.add_mesh(self, Toon.cylinder(r * 0.65, 0.7, 28), hay_end, p + Vector3(0.05, 1.18, -0.05))
			top.rotation = Vector3(PI * 0.5, 0, _rng.randf_range(0, PI))
			top.rotation_order = EULER_ORDER_YXZ
			top.rotation = Vector3(PI * 0.5, _rng.randf_range(0, PI), 0)
			for k in 3:
				var a := _rng.randf() * TAU
				_place_scene("grass_medium_02", p + Vector3(cos(a), 0, sin(a)) * (r + 0.2), _rng.randf_range(0.8, 1.2))

func _add_flag(top: Vector3, color: Color, w: float, h: float) -> void:
	var pivot := Node3D.new()
	pivot.position = top
	add_child(pivot)
	var cloth := Mats.cloth(color)
	Toon.add_mesh(pivot, Toon.box(Vector3(w, h, 0.015)), cloth, Vector3(w * 0.5, -h * 0.5, 0))
	# Gold cross emblem.
	var emb := Mats.cloth(GOLD_THREAD)
	Toon.add_mesh(pivot, Toon.box(Vector3(w * 0.12, h * 0.6, 0.02)), emb, Vector3(w * 0.45, -h * 0.5, 0))
	Toon.add_mesh(pivot, Toon.box(Vector3(w * 0.4, h * 0.12, 0.02)), emb, Vector3(w * 0.45, -h * 0.45, 0))
	_flags.append(pivot)

# --- Pavilions and stand (outside the fence, never between camera and fight) ---

func _stripe_texture(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(256, 4, false, Image.FORMAT_RGBA8)
	for x in 256:
		for y in 4:
			img.set_pixel(x, y, a if (x / 32) % 2 == 0 else b)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _canvas(a: Color, b: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _stripe_texture(a, b)
	m.normal_enabled = true
	m.normal_texture = Mats.tex("fabric_pattern_05", "nor_gl")
	m.normal_scale = 0.6
	m.roughness = 0.9
	m.uv1_scale = Vector3(1, 1, 1)
	m.uv2_scale = Vector3(8, 8, 1)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _build_pavilions() -> void:
	var spots := [[Vector3(-12, 0, -16), BLUE], [Vector3(12, 0, -16), RED], [Vector3(-17, 0, -5), BLUE], [Vector3(17, 0, -5), RED]]
	for s in spots:
		var p: Vector3 = s[0]
		var col: Color = s[1]
		Toon.add_mesh(self, Toon.cylinder(1.8, 1.8, 32), _canvas(CREAM, col), p + Vector3(0, 0.9, 0))
		var roof := Toon.cylinder(2.1, 1.6, 32)
		roof.top_radius = 0.04
		Toon.add_mesh(self, roof, _canvas(col, col.lightened(0.15)), p + Vector3(0, 2.6, 0))
		# Scalloped valance under the roof edge.
		for k in 16:
			var a := TAU * k / 16.0
			var v := Toon.add_mesh(self, Toon.box(Vector3(0.62, 0.22, 0.02)), Mats.cloth(CREAM if k % 2 == 0 else col), p + Vector3(cos(a) * 2.02, 1.72, sin(a) * 2.02))
			v.rotation.y = -a + PI * 0.5
		var pole := Toon.cylinder(0.04, 1.0, 8)
		Toon.add_mesh(self, pole, _bark, p + Vector3(0, 3.8, 0))
		_add_flag(p + Vector3(0, 4.25, 0), col, 0.7, 0.4)
		# Guy ropes and pegs.
		for k in 6:
			var a := TAU * k / 6.0 + 0.3
			var peg := p + Vector3(cos(a), 0, sin(a)) * 3.0
			var top := p + Vector3(cos(a), 0, sin(a)) * 2.05 + Vector3(0, 1.8, 0)
			var rope := Toon.add_mesh(self, Toon.cylinder(0.008, peg.distance_to(top), 4), Mats.plain(Color(0.75, 0.68, 0.55)), (peg + top) * 0.5)
			rope.look_at_from_position(rope.position, top, Vector3.UP)
			rope.rotate_object_local(Vector3.RIGHT, PI * 0.5)

func _build_stand() -> void:
	var z0 := -12.6
	for step in 3:
		var z := z0 - step * 0.95
		var h := 0.5 + step * 0.5
		Toon.add_mesh(self, Toon.box(Vector3(9.0, h, 0.95)), _wood, Vector3(0, h * 0.5, z))
		# Bench boards.
		Toon.add_mesh(self, Toon.box(Vector3(8.8, 0.06, 0.35)), _wood, Vector3(0, h + 0.03, z + 0.15))
	Toon.add_mesh(self, Toon.box(Vector3(9.0, 2.8, 0.15)), _wood, Vector3(0, 1.4, z0 - 2.9))
	for x in [-4.4, -1.5, 1.5, 4.4]:
		var post := Toon.cylinder(0.09, 3.4, 10)
		Toon.add_mesh(self, post, _bark, Vector3(x, 1.7, z0 + 0.4))
		Toon.add_mesh(self, post, _bark, Vector3(x, 1.7, z0 - 2.85))
	var roof := Toon.add_mesh(self, Toon.box(Vector3(9.8, 0.06, 3.8)), _canvas(BLUE, CREAM), Vector3(0, 3.45, z0 - 1.25))
	roof.rotation.x = -0.1
	for i in 6:
		var x := -3.75 + i * 1.5
		var col := BLUE if i % 2 == 0 else RED
		Toon.add_mesh(self, Toon.box(Vector3(0.62, 0.9, 0.02)), Mats.cloth(col), Vector3(x, 2.9, z0 + 0.5))
		Toon.add_mesh(self, Toon.box(Vector3(0.1, 0.45, 0.025)), Mats.cloth(GOLD_THREAD), Vector3(x, 2.9, z0 + 0.51))
		Toon.add_mesh(self, Toon.box(Vector3(0.3, 0.1, 0.025)), Mats.cloth(GOLD_THREAD), Vector3(x, 2.98, z0 + 0.51))

# --- Trees: bark trunks with scanned shrub foliage as crowns ---

func _build_trees() -> void:
	var foliage := _meshes_of("shrub_02")
	var placed := 0
	var tries := 0
	while placed < 34 and tries < 3000:
		tries += 1
		var p := Vector3(_rng.randf_range(-36, 36), 0, _rng.randf_range(-42, 18))
		var ax := absf(p.x)
		if ax < 13.5 and p.z > -19.5:
			continue
		if p.z > -9.0 and ax < 20.5:
			continue
		placed += 1
		var s := _rng.randf_range(0.9, 1.4)
		var h := 3.2 * s
		var trunk := Toon.cylinder(0.2 * s, h, 12)
		trunk.top_radius = 0.11 * s
		var tm := Toon.add_mesh(self, trunk, _bark, p + Vector3(0, h * 0.5, 0))
		tm.rotation = Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf() * TAU, _rng.randf_range(-0.05, 0.05))
		# A few branches.
		for b in 3:
			var br := Toon.cylinder(0.06 * s, 1.3 * s, 8)
			br.top_radius = 0.03 * s
			var a := _rng.randf() * TAU
			var bm := Toon.add_mesh(self, br, _bark, p + Vector3(cos(a) * 0.35, h * _rng.randf_range(0.6, 0.85), sin(a) * 0.35) * Vector3(s, 1, s))
			bm.rotation = Vector3(0, -a, 0.9)
			bm.rotation_order = EULER_ORDER_YXZ
		# Crown: several foliage clumps around the top.
		var clumps := _rng.randi_range(4, 6)
		for k in clumps:
			var mesh: Mesh = foliage[_rng.randi() % foliage.size()]
			var a := TAU * k / clumps + _rng.randf_range(-0.3, 0.3)
			var rad := _rng.randf_range(0.4, 1.0) * s
			var pos := p + Vector3(cos(a) * rad, h * _rng.randf_range(0.65, 1.0), sin(a) * rad)
			var mi := _mesh_instance(mesh, pos, _rng.randf_range(1.2, 1.7) * s)
			mi.rotation.y = _rng.randf() * TAU
		var top: Mesh = foliage[_rng.randi() % foliage.size()]
		_mesh_instance(top, p + Vector3(0, h * 1.02, 0), 1.6 * s).rotation.y = _rng.randf() * TAU

# --- Props outside the fence ---

func _build_props() -> void:
	var props := [
		["wooden_barrels_01", Vector3(-10.9, 0, -9.2), 1.0, 0.6],
		["wooden_crate_01", Vector3(-11.0, 0, -7.8), 1.1, 1.2],
		["wooden_bucket_01", Vector3(-10.6, 0, -6.9), 1.0, 0.0],
		["wooden_barrels_01", Vector3(10.9, 0, -8.6), 1.0, 2.4],
		["wooden_crate_01", Vector3(11.2, 0, -3.0), 1.0, 1.6],
		["wooden_bucket_01", Vector3(4.7, 0, -11.0), 1.0, 0.5],
		["tree_stump_01", Vector3(-15.0, 0, -10.5), 1.2, 0.4],
		["tree_stump_01", Vector3(16.0, 0, -12.0), 1.0, 2.0],
		["rock_moss_set_01", Vector3(-22.0, 0, -9.0), 1.0, 0.0],
		["boulder_01", Vector3(20.0, 0, -2.0), 1.1, 1.0],
		["boulder_01", Vector3(-19.5, 0, 2.5), 0.9, 2.5],
		["rock_moss_set_01", Vector3(24.0, 0, -20.0), 1.3, 1.2],
	]
	for pr in props:
		var n := _place_scene(pr[0], pr[1], pr[2])
		if n != null:
			n.rotation.y = pr[3]

# --- Grass, shrubs and flowers (chunked MultiMeshes so culling works) ---

func _build_vegetation() -> void:
	var half := CombatConfig.ARENA_HALF
	# Dense short grass tufts everywhere except the worn middle.
	_scatter("grass_bermuda_01", 9000, Rect2(-30, -32, 60, 52), 1.6, 2.8, func(p: Vector2) -> bool:
		return _wear_at(p) < _rng.randf_range(0.15, 0.5))
	# Taller grass clumps: along the fence and outside the field.
	_scatter("grass_medium_01", 1400, Rect2(-30, -32, 60, 52), 0.7, 1.3, func(p: Vector2) -> bool:
		var inside := absf(p.x) < half - 0.1 and absf(p.y) < half - 0.1
		if inside:
			return half - maxf(absf(p.x), absf(p.y)) < 0.7 and _rng.randf() < 0.5
		return _rng.randf() < 0.8)
	_scatter("grass_medium_02", 1100, Rect2(-30, -32, 60, 52), 0.8, 1.4, func(p: Vector2) -> bool:
		return absf(p.x) > half + 0.15 or absf(p.y) > half + 0.15)
	_scatter("dandelion_01", 500, Rect2(-28, -30, 56, 48), 0.9, 1.3, func(p: Vector2) -> bool:
		return (absf(p.x) > half + 0.3 or absf(p.y) > half + 0.3) or _wear_at(p) < 0.08)
	_scatter("nettle_plant", 250, Rect2(-28, -30, 56, 48), 1.5, 2.5, func(p: Vector2) -> bool:
		return absf(p.x) > half + 0.4 or absf(p.y) > half + 0.4)
	# Bushes along the outside of the fence (not on the camera side).
	for i in 26:
		var p := Vector3(_rng.randf_range(-16, 16), 0, _rng.randf_range(-12.5, -11.0)) if i < 10 else \
			Vector3((half + _rng.randf_range(1.0, 3.0)) * (-1.0 if i % 2 == 0 else 1.0), 0, _rng.randf_range(-11, 6))
		if absf(p.x) < 5.0 and p.z < -11.0:
			continue
		var s := _place_scene("shrub_04" if i % 3 else "shrub_02", p, _rng.randf_range(0.5, 0.9) if i % 3 == 0 else _rng.randf_range(1.2, 1.8))
		if s != null:
			s.rotation.y = _rng.randf() * TAU

## Approximate wear (0 grass .. 1 mud) at a field position, matching the mask.
func _wear_at(p: Vector2) -> float:
	if absf(p.x) > CombatConfig.ARENA_HALF or absf(p.y) > CombatConfig.ARENA_HALF:
		return 0.0
	var d := Vector2(p.x / 6.8, p.y / 5.4).length()
	return clampf(1.05 - d, 0.0, 1.0)

func _scatter(id: String, count: int, area: Rect2, smin: float, smax: float, accept: Callable) -> void:
	var meshes := _meshes_of(id)
	if meshes.is_empty():
		return
	var chunk := 8.0
	var buckets := {}   # Vector2i chunk -> {mesh index -> [Transform3D]}
	var tries := 0
	var placed := 0
	while placed < count and tries < count * 6:
		tries += 1
		var p := Vector2(_rng.randf_range(area.position.x, area.end.x), _rng.randf_range(area.position.y, area.end.y))
		if not accept.call(p):
			continue
		placed += 1
		var mi := _rng.randi() % meshes.size()
		var basis := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(smin, smax))
		var key := Vector2i(floori(p.x / chunk), floori(p.y / chunk))
		if not buckets.has(key):
			buckets[key] = {}
		if not buckets[key].has(mi):
			buckets[key][mi] = []
		buckets[key][mi].append(Transform3D(basis, Vector3(p.x, 0, p.y)))
	for key in buckets:
		for mi in buckets[key]:
			var list: Array = buckets[key][mi]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = meshes[mi]
			mm.instance_count = list.size()
			for i in list.size():
				mm.set_instance_transform(i, list[i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)

# --- Imported model helpers ---

func _scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		var path := MODELS % [id, id]
		_scenes[id] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[id]

func _place_scene(id: String, pos: Vector3, scl: float) -> Node3D:
	var ps := _scene(id)
	if ps == null:
		return null
	var n: Node3D = ps.instantiate()
	n.position = pos
	n.scale = Vector3.ONE * scl
	add_child(n)
	_fix_materials(n)
	return n

func _fix_materials(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s)
			if m is StandardMaterial3D and (m as StandardMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				mi.set_surface_override_material(s, Mats.foliage(m))
			elif m is StandardMaterial3D and n.get_meta("foliage", false):
				mi.set_surface_override_material(s, Mats.foliage(m))
	for c in n.get_children():
		_fix_materials(c)

## Every mesh of a model, re-centred on its own footprint, with foliage materials.
func _meshes_of(id: String) -> Array:
	var ps := _scene(id)
	if ps == null:
		return []
	var root := ps.instantiate()
	var out := []
	var stack := [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D:
			var src: Mesh = (n as MeshInstance3D).mesh
			var aabb := src.get_aabb()
			var shift := Vector3(-aabb.get_center().x, -aabb.position.y, -aabb.get_center().z)
			var am := ArrayMesh.new()
			for s in src.get_surface_count():
				# Raw arrays keep tangents (needed by the normal maps).
				var arr := src.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for i in verts.size():
					verts[i] += shift
				arr[Mesh.ARRAY_VERTEX] = verts
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				var m := src.surface_get_material(s)
				if m is StandardMaterial3D:
					m = Mats.foliage(m)
				am.surface_set_material(s, m)
			out.append(am)
	root.free()
	return out

func _mesh_instance(mesh: Mesh, pos: Vector3, scl: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.scale = Vector3.ONE * scl
	add_child(mi)
	return mi

class_name ArenaView
extends Node3D
## Albion-like tournament field: landscape from Nature (painted ground,
## geometry grass, trees, bushes, rocks), plank fence, hay bales and banner
## poles on the obstacle circles, pavilions, a stand, sky and light from Look.
## A few scanned CC0 props (Poly Haven) are repainted by shaders.
## Purely visual: collisions are computed by the simulation from CombatConfig.

const MODELS := "res://assets/models/%s/%s.gltf"
const BLUE := Color(0.18, 0.38, 0.95)
const RED := Color(0.92, 0.2, 0.16)
const CREAM := Color(0.98, 0.92, 0.78)
## Size of the trodden earth in the lists (wear mask and _wear_at).
const SPREAD := 1.3

var _rng := RandomNumberGenerator.new()
var _flags: Array[Node3D] = []
var _time := 0.0
var _wood: Material
var _wood_dark: Material
var _bark: Material
var _scenes := {}


func _ready() -> void:
	_rng.seed = 1415
	_wood = Mats.painted_tex("weathered_planks", Color(0.78, 0.55, 0.32), 0.9, 2, 2.0, {"grad": 0.3, "lo": 0.0, "hi": 1.0})
	_wood_dark = Mats.painted_tex("weathered_planks", Color(0.55, 0.36, 0.2), 0.9, 2, 2.0, {"grad": 0.3, "lo": 0.0, "hi": 1.0})
	_bark = Mats.painted_tex("bark_brown_02", Color(0.62, 0.42, 0.26), 1.4, 1, 2.0, {"grad": 0.35, "lo": -1.0, "hi": 1.0})
	_build_environment()
	var nature := Nature.new()
	add_child(nature)
	nature.build(_wear_mask(200, SPREAD), _wear_at,
		[[Vector2(-12, -16), 4.2], [Vector2(12, -16), 4.2], [Vector2(-17, -5), 4.2], [Vector2(17, -5), 4.2], [Vector2(0, -14.5), 6.0]])
	_build_fence()
	_build_obstacles()
	_build_pavilions()
	_build_stand()
	_build_props()

func _process(delta: float) -> void:
	_time += delta
	for i in _flags.size():
		var f := _flags[i]
		f.rotation.y = sin(_time * 1.9 + i * 1.7) * 0.22 + sin(_time * 4.3 + i) * 0.05
		f.rotation.x = sin(_time * 2.7 + i * 0.6) * 0.04

# --- Sky, sun and grading (from Look) ---

func _build_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Look.get_value("sky_top")
	sky_mat.sky_horizon_color = Look.get_value("sky_horizon")
	sky_mat.ground_horizon_color = Look.get_value("ground_horizon")
	sky_mat.ground_bottom_color = (Look.get_value("ground_horizon") as Color).darkened(0.4)
	sky_mat.sun_angle_max = 25.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = Look.get_value("ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_exposure = Look.get_value("exposure")
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.6
	env.ssao_detail = 0.3
	env.ssao_sharpness = 0.9
	_add_vignette(Look.get_value("vignette"))
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = Look.get_value("fog")
	env.fog_density = Look.get_value("fog_density")
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = Look.get_value("saturation")
	env.adjustment_contrast = Look.get_value("contrast")
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Look.get_value("sun_rot")
	sun.light_color = Look.get_value("sun_color")
	sun.light_energy = Look.get_value("sun_energy")
	sun.light_angular_distance = 1.2
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = 0.9
	sun.directional_shadow_max_distance = 55.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)

## Darkened corners (screen overlay) for a heavier mood.
func _add_vignette(strength: float) -> void:
	if strength <= 0.0:
		return
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = "shader_type canvas_item;\nuniform float strength = 0.5;\nvoid fragment() {\n\tvec2 d = (UV - 0.5) * vec2(1.25, 1.0);\n\tfloat v = smoothstep(0.35, 0.85, length(d));\n\tCOLOR = vec4(0.02, 0.025, 0.035, v * strength);\n}\n"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("strength", strength)
	rect.material = m
	layer.add_child(rect)

# --- Ground ---

func _wear_mask(n: int, spread := 1.0) -> ImageTexture:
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
			var d := Vector2(mx / (6.8 * spread), mz / (5.4 * spread)).length()
			var w := clampf(1.05 - d + big * 0.55, 0.0, 1.0)
			var edge := size * 0.5 - maxf(absf(mx), absf(mz))
			if edge < 1.4:
				w = maxf(w, 0.42 * (1.0 - edge / 1.4) + big * 0.15)
			img.set_pixel(x, y, Color(w, 0, 0))
	return ImageTexture.create_from_image(img)

# --- Fence: chunky posts and plank rails ---

func _build_fence() -> void:
	var half := CombatConfig.ARENA_HALF - 0.15
	var n := 10
	var cap := Mats.painted(Color(0.5, 0.33, 0.2), {"grad": 0.2})
	for side in 4:
		var horizontal := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		for i in n + 1:
			var t := -half + i * (half * 2.0 / n)
			var p := Vector3(t, 0, sgn * half) if horizontal else Vector3(sgn * half, 0, t)
			var h := _rng.randf_range(1.05, 1.18)
			var post := Toon.cylinder(0.11, h, 8)
			post.top_radius = 0.1
			var pm := Toon.add_mesh(self, post, _bark, p + Vector3(0, h * 0.5 - 0.02, 0))
			pm.rotation = Vector3(_rng.randf_range(-0.05, 0.05), _rng.randf() * TAU, _rng.randf_range(-0.05, 0.05))
			var top := Toon.cylinder(0.07, 0.12, 8)
			top.top_radius = 0.01
			Toon.add_mesh(self, top, cap, p + Vector3(0, h + 0.03, 0))
		for i in n:
			var t0 := -half + i * (half * 2.0 / n)
			var t1 := t0 + half * 2.0 / n
			var mid := (t0 + t1) * 0.5
			for y in [0.45, 0.86]:
				var len := t1 - t0 + 0.16
				var rail := Toon.box(Vector3(len, 0.14, 0.07) if horizontal else Vector3(0.07, 0.14, len))
				var off := 0.11 * sgn
				var rp := Vector3(mid, y + _rng.randf_range(-0.03, 0.03), sgn * half - off) if horizontal else Vector3(sgn * half - off, y + _rng.randf_range(-0.03, 0.03), mid)
				var r := Toon.add_mesh(self, rail, _wood if (i + int(y * 10)) % 3 else _wood_dark, rp)
				if horizontal:
					r.rotation.z = _rng.randf_range(-0.04, 0.04)
				else:
					r.rotation.x = _rng.randf_range(-0.04, 0.04)

# --- Obstacles (same circles the simulation collides with) ---

func _build_obstacles() -> void:
	var hay := Mats.painted_tex("withered_grass", Color(0.9, 0.72, 0.36), 2.0, 1, 3.5, {"grad": 0.45, "lo": -0.45, "hi": 0.45, "sat": 1.1, "tex_strength": 0.6, "brush": 0.06, "brush_scale": 4.0})
	var hay_end := Mats.painted_tex("withered_grass", Color(0.85, 0.66, 0.32), 3.0, 1, 3.0, {"grad": 0.3, "sat": 1.1, "tex_strength": 0.6, "brush": 0.06, "brush_scale": 4.0})
	var twine := Mats.painted(Color(0.55, 0.3, 0.16), {"grad": 0.2})
	var r := CombatConfig.COLUMN_RADIUS
	for c: Vector2 in CombatConfig.COLUMNS:
		var p := Vector3(c.x, 0, c.y)
		if absf(c.x) < 0.01:
			Toon.add_mesh(self, Toon.cylinder(r, 0.22, 24), _wood_dark, p + Vector3(0, 0.11, 0))
			Toon.add_mesh(self, Toon.cylinder(r * 0.75, 0.14, 24), _wood, p + Vector3(0, 0.29, 0))
			var pole := Toon.cylinder(0.08, 3.3, 10)
			pole.top_radius = 0.06
			Toon.add_mesh(self, pole, _bark, p + Vector3(0, 1.95, 0))
			Toon.add_mesh(self, Toon.sphere(0.13), Mats.gold(), p + Vector3(0, 3.67, 0))
			_add_flag(p + Vector3(0.05, 3.45, 0), BLUE if c.y < 0.0 else RED, 1.1, 0.8)
		else:
			Toon.add_mesh(self, Toon.cylinder(r, 0.85, 28), hay, p + Vector3(0, 0.425, 0))
			for y in [0.2, 0.65]:
				Toon.add_mesh(self, Toon.cylinder(r + 0.012, 0.04, 28), twine, p + Vector3(0, y, 0))
			var top := Toon.add_mesh(self, Toon.cylinder(r * 0.65, 0.7, 24), hay_end, p + Vector3(0.05, 1.18, -0.05))
			top.rotation_order = EULER_ORDER_YXZ
			top.rotation = Vector3(PI * 0.5, _rng.randf_range(0, PI), 0)

func _add_flag(top: Vector3, color: Color, w: float, h: float) -> void:
	var pivot := Node3D.new()
	pivot.position = top
	add_child(pivot)
	var cloth := Mats.cloth(color)
	Toon.add_mesh(pivot, Toon.box(Vector3(w, h, 0.03)), cloth, Vector3(w * 0.5, -h * 0.5, 0))
	var tail := Toon.add_mesh(pivot, Toon.box(Vector3(0.3, 0.3, 0.03)), cloth, Vector3(w + 0.02, -h * 0.5, 0))
	tail.rotation.z = PI * 0.25
	var emb := Mats.gold()
	Toon.add_mesh(pivot, Toon.box(Vector3(w * 0.13, h * 0.62, 0.04)), emb, Vector3(w * 0.45, -h * 0.5, 0))
	Toon.add_mesh(pivot, Toon.box(Vector3(w * 0.42, h * 0.13, 0.04)), emb, Vector3(w * 0.45, -h * 0.44, 0))
	_flags.append(pivot)

# --- Pavilions and stand (outside the fence, never between camera and fight) ---

func _stripe_texture(a: Color, b: Color) -> ImageTexture:
	var img := Image.create(256, 4, false, Image.FORMAT_RGBA8)
	for x in 256:
		for y in 4:
			img.set_pixel(x, y, a if (x / 32) % 2 == 0 else b)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

## Striped canvas. The shader multiplies texture by 1.6, so stripes are pre-darkened.
func _canvas(a: Color, b: Color) -> Material:
	return Mats.painted(Color.WHITE, {"tex": _stripe_texture(a * 0.62, b * 0.62), "mode": 3, "lod": 0.0, "grad": 0.35, "lo": -0.9, "hi": 0.9, "sat": 1.3, "brush": 0.03, "edge": 0.15})

func _build_pavilions() -> void:
	var spots := [[Vector3(-12, 0, -16), BLUE], [Vector3(12, 0, -16), RED], [Vector3(-17, 0, -5), BLUE], [Vector3(17, 0, -5), RED]]
	for s in spots:
		var p: Vector3 = s[0]
		var col: Color = s[1]
		Toon.add_mesh(self, Toon.cylinder(1.8, 1.8, 32), _canvas(CREAM, col), p + Vector3(0, 0.9, 0))
		var roof := Toon.cylinder(2.15, 1.7, 32)
		roof.top_radius = 0.04
		Toon.add_mesh(self, roof, _canvas(col, CREAM), p + Vector3(0, 2.65, 0))
		for k in 16:
			var a := TAU * k / 16.0
			var v := Toon.add_mesh(self, Toon.box(Vector3(0.64, 0.26, 0.03)), Mats.cloth(CREAM if k % 2 == 0 else col), p + Vector3(cos(a) * 2.05, 1.72, sin(a) * 2.05))
			v.rotation.y = -a + PI * 0.5
		Toon.add_mesh(self, Toon.cylinder(0.05, 1.0, 8), _bark, p + Vector3(0, 3.9, 0))
		Toon.add_mesh(self, Toon.sphere(0.1), Mats.gold(), p + Vector3(0, 4.42, 0))
		_add_flag(p + Vector3(0, 4.3, 0), col, 0.7, 0.42)

func _build_stand() -> void:
	var z0 := -12.6
	for step in 3:
		var z := z0 - step * 0.95
		var h := 0.5 + step * 0.5
		Toon.add_mesh(self, Toon.box(Vector3(9.0, h, 0.95)), _wood_dark if step % 2 else _wood, Vector3(0, h * 0.5, z))
		Toon.add_mesh(self, Toon.box(Vector3(8.8, 0.08, 0.38)), _wood, Vector3(0, h + 0.04, z + 0.15))
	Toon.add_mesh(self, Toon.box(Vector3(9.0, 2.8, 0.18)), _wood_dark, Vector3(0, 1.4, z0 - 2.9))
	for x in [-4.4, -1.5, 1.5, 4.4]:
		var post := Toon.cylinder(0.12, 3.4, 8)
		Toon.add_mesh(self, post, _bark, Vector3(x, 1.7, z0 + 0.4))
		Toon.add_mesh(self, post, _bark, Vector3(x, 1.7, z0 - 2.85))
	var roof := Toon.add_mesh(self, Toon.box(Vector3(9.8, 0.1, 3.8)), _canvas(BLUE, CREAM), Vector3(0, 3.45, z0 - 1.25))
	roof.rotation.x = -0.1
	for i in 6:
		var x := -3.75 + i * 1.5
		var col := BLUE if i % 2 == 0 else RED
		Toon.add_mesh(self, Toon.box(Vector3(0.64, 0.92, 0.03)), Mats.cloth(col), Vector3(x, 2.9, z0 + 0.5))
		Toon.add_mesh(self, Toon.box(Vector3(0.11, 0.46, 0.04)), Mats.gold(), Vector3(x, 2.9, z0 + 0.52))
		Toon.add_mesh(self, Toon.box(Vector3(0.32, 0.11, 0.04)), Mats.gold(), Vector3(x, 2.98, z0 + 0.52))

# --- Props outside the fence ---

func _build_props() -> void:
	var props := [
		["wooden_barrels_01", Vector3(-10.9, 0, -9.2), 1.1, 0.6],
		["wooden_crate_01", Vector3(-11.0, 0, -7.8), 1.2, 1.2],
		["wooden_bucket_01", Vector3(-10.6, 0, -6.9), 1.2, 0.0],
		["wooden_barrels_01", Vector3(10.9, 0, -8.6), 1.1, 2.4],
		["wooden_crate_01", Vector3(11.2, 0, -3.0), 1.2, 1.6],
		["wooden_bucket_01", Vector3(4.7, 0, -11.0), 1.2, 0.5],
		["tree_stump_01", Vector3(-15.0, 0, -10.5), 1.2, 0.4],
		["tree_stump_01", Vector3(16.0, 0, -12.0), 1.0, 2.0],
	]
	for pr in props:
		var n := _place_scene(pr[0], pr[1], pr[2])
		if n != null:
			n.rotation.y = pr[3]

## How trodden the ground is at p (0 grass .. 1 bare earth).
func _wear_at(p: Vector2) -> float:
	if absf(p.x) > CombatConfig.ARENA_HALF or absf(p.y) > CombatConfig.ARENA_HALF:
		return 0.0
	var d := Vector2(p.x / (6.8 * SPREAD), p.y / (5.4 * SPREAD)).length()
	return clampf(1.05 - d, 0.0, 1.0)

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
	_repaint(n, id)
	return n

func _repaint(n: Node, id: String) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, Mats.painted_prop(mi.mesh.surface_get_material(s)))
	for c in n.get_children():
		_repaint(c, id)


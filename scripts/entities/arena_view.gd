class_name ArenaView
extends Node3D
## Hand-painted tournament field (WoW / Torchlight style): painted ground with a
## trampled centre, chunky plank fence, hay bales and banner poles on the
## obstacle circles, pavilions, a stand, trees, swaying painted grass, sky and
## light from the current Look preset. Scanned CC0 models (Poly Haven) supply
## only shapes and silhouettes; colour is painted by shaders.
## Purely visual: collisions are computed by the simulation from CombatConfig.

const MODELS := "res://assets/models/%s/%s.gltf"
const BLUE := Color(0.18, 0.38, 0.95)
const RED := Color(0.92, 0.2, 0.16)
const CREAM := Color(0.98, 0.92, 0.78)

## Painted colours per foliage model: [base, tip, local height, detail].
const FOLIAGE := {
	"grass_bermuda_01": [Color(0.16, 0.38, 0.10), Color(0.62, 0.86, 0.26), 0.16, 0.2],
	"grass_medium_01": [Color(0.14, 0.34, 0.10), Color(0.58, 0.82, 0.24), 0.34, 0.2],
	"grass_medium_02": [Color(0.18, 0.38, 0.10), Color(0.72, 0.82, 0.30), 0.41, 0.2],
	"dandelion_01": [Color(0.2, 0.45, 0.12), Color(1.0, 0.86, 0.2), 0.2, 0.5],
	"nettle_plant": [Color(0.12, 0.32, 0.12), Color(0.45, 0.72, 0.22), 0.22, 0.25],
	"shrub_02": [Color(0.10, 0.28, 0.12), Color(0.50, 0.78, 0.22), 1.98, 0.3],
	"shrub_04": [Color(0.14, 0.34, 0.12), Color(0.55, 0.80, 0.24), 0.22, 0.3],
}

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
	if Mats.hd():
		var nature := Nature.new()
		add_child(nature)
		nature.build(_wear_mask(200, _spread()), _wear_at,
			[[Vector2(-12, -16), 4.2], [Vector2(12, -16), 4.2], [Vector2(-17, -5), 4.2], [Vector2(17, -5), 4.2], [Vector2(0, -14.5), 6.0]])
	else:
		_build_ground()
	_build_fence()
	_build_obstacles()
	_build_pavilions()
	_build_stand()
	if not Mats.hd():
		_build_trees()
		_build_vegetation()
	_build_props()

func _process(delta: float) -> void:
	_time += delta
	for i in _flags.size():
		var f := _flags[i]
		f.rotation.y = sin(_time * 1.9 + i * 1.7) * 0.22 + sin(_time * 4.3 + i) * 0.05
		f.rotation.x = sin(_time * 2.7 + i * 0.6) * 0.04

# --- Sky, sun and grading (from the Look preset) ---

func _build_environment() -> void:
	if Mats.pbr():
		_build_environment_pbr()
		return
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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if Mats.hd() else Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Look.get_value("ambient")
	env.ambient_light_energy = Look.get_value("ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = Look.get_value("exposure")
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.0
	if Mats.hd():
		env.tonemap_mode = Environment.TONE_MAPPER_ACES
		env.tonemap_white = 6.0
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
	env.fog_sky_affect = 0.35 if Mats.hd() else 0.0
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
	sun.light_angular_distance = 1.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = 0.85
	if Mats.hd():
		sun.light_angular_distance = 1.2
		sun.shadow_opacity = 0.9
		sun.directional_shadow_max_distance = 55.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	if not Mats.hd():
		sun.directional_shadow_max_distance = 40.0
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.2
	sun.directional_shadow_split_3 = 0.45
	add_child(sun)

## Realistic look: HDRI sky for light and reflections, soft overcast sun,
## screen-space reflections for puddles and steel.
func _build_environment_pbr() -> void:
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(Look.get_value("hdri"))
	sky_mat.energy_multiplier = Look.get_value("sky_energy")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = Look.get_value("ambient_energy")
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = Look.get_value("exposure")
	env.ssao_enabled = true
	# Soft, low-frequency occlusion only: high detail AO and SSIL read as grain.
	env.ssao_radius = 1.2
	env.ssao_intensity = 1.4
	env.ssao_detail = 0.2
	env.ssao_sharpness = 0.9
	env.ssil_enabled = false
	env.ssr_enabled = Look.get_value("ssr")
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.1
	env.ssr_fade_out = 1.5
	env.glow_enabled = true
	env.glow_intensity = 0.25
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_light_color = Look.get_value("fog")
	env.fog_density = Look.get_value("fog_density")
	env.fog_aerial_perspective = 0.6
	env.fog_sky_affect = 0.25
	env.adjustment_enabled = true
	env.adjustment_contrast = Look.get_value("contrast")
	env.adjustment_saturation = Look.get_value("saturation")
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Look.get_value("sun_rot")
	sun.light_color = Look.get_value("sun_color")
	sun.light_energy = Look.get_value("sun_energy")
	sun.light_angular_distance = 2.5
	sun.shadow_enabled = true
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_opacity = 0.9
	_add_vignette(Look.get_value("vignette"))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 40.0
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

func _noise_tex(seed_value: int, freq: float) -> NoiseTexture2D:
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

func _build_ground() -> void:
	if Mats.pbr():
		_build_ground_pbr()
		return
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/ground_painted.gdshader")
	sm.set_shader_parameter("wear_mask", _wear_mask(160))
	sm.set_shader_parameter("noise_big", _noise_tex(3, 0.02))
	sm.set_shader_parameter("noise_fine", _noise_tex(9, 0.06))
	sm.set_shader_parameter("field_size", CombatConfig.ARENA_HALF * 2.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(140, 140)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = sm
	add_child(ground)

## Scanned grass outside, worn earth and dry mud with puddles inside the lists.
func _build_ground_pbr() -> void:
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
	sm.set_shader_parameter("wear_mask", _wear_mask(200, 1.45))
	sm.set_shader_parameter("noise_tex", _noise_tex(3, 0.02))
	sm.set_shader_parameter("puddle_noise", _noise_tex(21, 0.035))
	sm.set_shader_parameter("field_size", CombatConfig.ARENA_HALF * 2.0)
	sm.set_shader_parameter("calm", Look.get_value("ground_calm"))
	sm.set_shader_parameter("tint", Look.get_value("ground_tint"))
	sm.set_shader_parameter("normal_strength", 0.35 if Look.get_value("soft_tex") else 1.0)
	var plane := PlaneMesh.new()
	plane.size = Vector2(140, 140)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = sm
	add_child(ground)
	_build_debris()

## Fallen leaves and twigs scattered over the earth.
func _build_debris() -> void:
	var leaf_tex := _leaf_texture()
	var leaf := QuadMesh.new()
	leaf.size = Vector2(0.08, 0.12)
	leaf.orientation = PlaneMesh.FACE_Y
	var twig := BoxMesh.new()
	twig.size = Vector3(0.012, 0.01, 0.16)
	var kinds := [
		[leaf, 380, Color(0.36, 0.26, 0.15)], [leaf, 300, Color(0.5, 0.35, 0.18)],
		[leaf, 260, Color(0.26, 0.22, 0.16)], [leaf, 120, Color(0.55, 0.44, 0.24)],
		[twig, 0 if Look.get_value("soft_tex") else 220, Color(0.28, 0.22, 0.17)]]
	for kd in kinds:
		var m := StandardMaterial3D.new()
		m.albedo_color = kd[2]
		m.roughness = 0.85
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		if kd[0] == leaf:
			m.albedo_texture = leaf_tex
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = 0.5
			m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kd[0]
		mm.instance_count = kd[1]
		for i in kd[1]:
			var pos := Vector3(_rng.randf_range(-11, 11), 0.008 + _rng.randf() * 0.004, _rng.randf_range(-11, 11))
			var bs := Basis(Vector3.UP, _rng.randf() * TAU).rotated(Vector3.RIGHT, _rng.randf_range(-0.25, 0.25))
			mm.set_instance_transform(i, Transform3D(bs.scaled(Vector3.ONE * _rng.randf_range(0.6, 1.4)), pos))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)

## White leaf silhouette with a lighter midrib, alpha cut out.
func _leaf_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := (x + 0.5) / n * 2.0 - 1.0
			var v := (y + 0.5) / n * 2.0 - 1.0
			var w := 0.62 * sqrt(maxf(0.0, 1.0 - v * v)) * (1.0 - 0.25 * v)
			var inside := absf(u) < w and absf(v) < 0.95
			var shade := 0.85 + 0.15 * (1.0 - absf(u) / maxf(w, 0.01))
			if absf(u) < 0.05:
				shade = 1.0
			img.set_pixel(x, y, Color(shade, shade, shade, 1.0 if inside else 0.0))
	img.generate_mipmaps()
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
	var hd := Mats.hd()
	var hay := Mats.painted_tex("withered_grass", Color(0.9, 0.72, 0.36), 2.0, 1, 3.5 if hd else 1.5, {"grad": 0.45, "lo": -0.45, "hi": 0.45, "sat": 1.1, "tex_strength": 0.6, "brush": 0.06, "brush_scale": 4.0})
	var hay_end := Mats.painted_tex("withered_grass", Color(0.85, 0.66, 0.32), 3.0, 1, 3.0 if hd else 1.0, {"grad": 0.3, "sat": 1.1, "tex_strength": 0.6, "brush": 0.06, "brush_scale": 4.0})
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
			for k in 0 if Mats.hd() else 3:
				var a := _rng.randf() * TAU
				_place_scene("grass_medium_02", p + Vector3(cos(a), 0, sin(a)) * (r + 0.2), _rng.randf_range(0.9, 1.3))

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

# --- Trees: chunky trunks with painted foliage clumps ---

func _build_trees() -> void:
	var foliage := _meshes_of("shrub_02")
	var placed := 0
	var tries := 0
	# A ring of woodland all round the lists, clear of the pavilions and stand.
	var clear := [Vector2(-12, -16), Vector2(12, -16), Vector2(-17, -5), Vector2(17, -5)]
	while placed < 90 and tries < 5000:
		tries += 1
		var ang := _rng.randf() * TAU
		var ring := _rng.randf_range(15.5, 44.0)
		var p := Vector3(cos(ang) * ring, 0, sin(ang) * ring)
		if absf(p.x) < 13.5 and absf(p.z) < 13.5:
			continue
		if absf(p.x) < 6.5 and p.z < -11.0 and p.z > -18.5:
			continue
		var blocked := false
		for c: Vector2 in clear:
			if Vector2(p.x, p.z).distance_to(c) < 4.8:
				blocked = true
		if blocked:
			continue
		placed += 1
		var s := _rng.randf_range(0.9, 1.4)
		var h := 3.0 * s
		var trunk := Toon.cylinder(0.28 * s, h, 10)
		trunk.top_radius = 0.14 * s
		var tm := Toon.add_mesh(self, trunk, _bark, p + Vector3(0, h * 0.5, 0))
		tm.rotation = Vector3(_rng.randf_range(-0.06, 0.06), _rng.randf() * TAU, _rng.randf_range(-0.06, 0.06))
		var clumps := _rng.randi_range(8, 11)
		for k in clumps:
			var mesh: Mesh = foliage[_rng.randi() % foliage.size()]
			var a := TAU * k / clumps + _rng.randf_range(-0.3, 0.3)
			var rad := _rng.randf_range(0.3, 1.3) * s
			var pos := p + Vector3(cos(a) * rad, h * _rng.randf_range(0.6, 0.95), sin(a) * rad)
			_mesh_instance(mesh, pos, _rng.randf_range(1.9, 2.6) * s).rotation.y = _rng.randf() * TAU
		var top: Mesh = foliage[_rng.randi() % foliage.size()]
		_mesh_instance(top, p + Vector3(0, h * 1.0, 0), 1.7 * s).rotation.y = _rng.randf() * TAU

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
		["rock_moss_set_01", Vector3(-22.0, 0, -9.0), 1.0, 0.0],
		["boulder_01", Vector3(20.0, 0, -2.0), 1.1, 1.0],
		["boulder_01", Vector3(-19.5, 0, 2.5), 0.9, 2.5],
		["rock_moss_set_01", Vector3(24.0, 0, -20.0), 1.3, 1.2],
	]
	for pr in props:
		if Mats.hd() and (pr[0] == "rock_moss_set_01" or pr[0] == "boulder_01"):
			continue
		var n := _place_scene(pr[0], pr[1], pr[2])
		if n != null:
			n.rotation.y = pr[3]

# --- Grass, shrubs and flowers (chunked MultiMeshes so culling works) ---

func _build_vegetation() -> void:
	var half := CombatConfig.ARENA_HALF
	_scatter("grass_bermuda_01", 10000, Rect2(-30, -32, 60, 52), 1.8, 3.0, func(p: Vector2) -> bool:
		return _wear_at(p) < _rng.randf_range(0.1, 0.45))
	_scatter("grass_medium_01", 1400, Rect2(-30, -32, 60, 52), 0.8, 1.4, func(p: Vector2) -> bool:
		var inside := absf(p.x) < half - 0.1 and absf(p.y) < half - 0.1
		if inside:
			return half - maxf(absf(p.x), absf(p.y)) < 0.8 and _rng.randf() < 0.6
		return _rng.randf() < 0.8)
	_scatter("grass_medium_02", 1100, Rect2(-30, -32, 60, 52), 0.9, 1.5, func(p: Vector2) -> bool:
		return absf(p.x) > half + 0.15 or absf(p.y) > half + 0.15)
	_scatter("dandelion_01", 700, Rect2(-28, -30, 56, 48), 1.2, 1.8, func(p: Vector2) -> bool:
		return (absf(p.x) > half + 0.3 or absf(p.y) > half + 0.3) or _wear_at(p) < 0.05)
	_scatter("nettle_plant", 250, Rect2(-28, -30, 56, 48), 1.6, 2.6, func(p: Vector2) -> bool:
		return absf(p.x) > half + 0.4 or absf(p.y) > half + 0.4)
	if Mats.pbr():
		# Sparse tough tufts that survive in the trodden earth.
		_scatter("grass_medium_01", 420, Rect2(-half, -half, half * 2.0, half * 2.0), 0.5, 1.0, func(p: Vector2) -> bool:
			return _rng.randf() < 0.55 - _wear_at(p) * 0.35)
		_scatter("grass_medium_02", 160, Rect2(-half, -half, half * 2.0, half * 2.0), 0.5, 0.9, func(p: Vector2) -> bool:
			return _rng.randf() < 0.5 - _wear_at(p) * 0.4)
	for i in 26:
		var p := Vector3(_rng.randf_range(-16, 16), 0, _rng.randf_range(-12.5, -11.0)) if i < 10 else \
			Vector3((half + _rng.randf_range(1.0, 3.0)) * (-1.0 if i % 2 == 0 else 1.0), 0, _rng.randf_range(-11, 6))
		if absf(p.x) < 5.0 and p.z < -11.0:
			continue
		var s := _place_scene("shrub_04" if i % 3 else "shrub_02", p, _rng.randf_range(0.5, 0.9) if i % 3 == 0 else _rng.randf_range(1.4, 2.0))
		if s != null:
			s.rotation.y = _rng.randf() * TAU

func _wear_at(p: Vector2) -> float:
	if absf(p.x) > CombatConfig.ARENA_HALF or absf(p.y) > CombatConfig.ARENA_HALF:
		return 0.0
	var sp := _spread()
	var d := Vector2(p.x / (6.8 * sp), p.y / (5.4 * sp)).length()
	return clampf(1.05 - d, 0.0, 1.0)

func _spread() -> float:
	if Mats.hd():
		return 1.3
	return 1.45 if Mats.pbr() else 1.0

func _scatter(id: String, count: int, area: Rect2, smin: float, smax: float, accept: Callable) -> void:
	var meshes := _meshes_of(id)
	if meshes.is_empty():
		return
	var chunk := 8.0
	var buckets := {}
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

func _material_for(id: String, src: Material) -> Material:
	if FOLIAGE.has(id):
		var f: Array = FOLIAGE[id]
		return Mats.foliage(src, f[0], f[1], f[2], f[3])
	return Mats.painted_prop(src)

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
			mi.set_surface_override_material(s, _material_for(id, mi.mesh.surface_get_material(s)))
	for c in n.get_children():
		_repaint(c, id)

## Every mesh of a model, re-centred on its footprint, with painted materials.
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
				var arr := src.surface_get_arrays(s)
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for i in verts.size():
					verts[i] += shift
				arr[Mesh.ARRAY_VERTEX] = verts
				am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
				am.surface_set_material(s, _material_for(id, src.surface_get_material(s)))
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

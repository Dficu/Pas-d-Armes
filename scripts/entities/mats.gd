class_name Mats
extends RefCounted
## Hand-painted material library (WoW / Torchlight style). Textures from
## assets/ are only used blurred, as brush texture under painted colour.

const PAINTED := preload("res://shaders/painted.gdshader")
const FOLIAGE := preload("res://shaders/foliage_painted.gdshader")

static var _tex := {}
static var _noise: NoiseTexture2D


static func tex(id: String, kind := "diff") -> Texture2D:
	var key := id + ":" + kind
	if not _tex.has(key):
		var path := "res://assets/textures/%s/%s_%s_1k.jpg" % [id, id, kind]
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]

static func noise() -> NoiseTexture2D:
	if _noise == null:
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		var fn := FastNoiseLite.new()
		fn.seed = 5
		fn.frequency = 0.03
		fn.fractal_octaves = 3
		_noise.noise = fn
	return _noise

## Painted surface. opts: tex (Texture2D), mode (1 local, 2 world triplanar, 3 UV),
## scale, lod, tex_strength, grad (strength), lo/hi (gradient local heights),
## spec, spec_size, rim, sat, noise.
static func painted(color: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAINTED
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("noise_tex", noise())
	if opts.has("tex") and opts["tex"] != null:
		m.set_shader_parameter("albedo_tex", opts["tex"])
		m.set_shader_parameter("tex_mode", opts.get("mode", 1))
	m.set_shader_parameter("tex_scale", opts.get("scale", 1.0))
	m.set_shader_parameter("tex_lod", opts.get("lod", 2.5))
	m.set_shader_parameter("tex_strength", opts.get("tex_strength", 1.0))
	m.set_shader_parameter("grad_strength", opts.get("grad", 0.35))
	m.set_shader_parameter("grad_bottom", opts.get("lo", -0.25))
	m.set_shader_parameter("grad_top", opts.get("hi", 0.25))
	m.set_shader_parameter("spec_strength", opts.get("spec", 0.0))
	m.set_shader_parameter("spec_size", opts.get("spec_size", 0.9))
	m.set_shader_parameter("rim_strength", opts.get("rim", 0.12))
	m.set_shader_parameter("saturation", opts.get("sat", 1.15))
	m.set_shader_parameter("noise_strength", opts.get("noise", 0.08))
	m.set_shader_parameter("shade_color", Look.get_value("shade"))
	if Look.get_value("outline") and opts.get("outline", true):
		m.next_pass = _outline(opts.get("outline_width", 0.018))
	return m

static func _outline(width: float) -> StandardMaterial3D:
	var o := StandardMaterial3D.new()
	o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	o.albedo_color = Color(0.1, 0.08, 0.1)
	o.cull_mode = BaseMaterial3D.CULL_FRONT
	o.grow = true
	o.grow_amount = width
	return o

static func painted_tex(id: String, color: Color, scale := 1.0, mode := 1, lod := 2.5, extra := {}) -> ShaderMaterial:
	var opts := {"tex": tex(id), "mode": mode, "scale": scale, "lod": lod}
	opts.merge(extra, true)
	return painted(color, opts)

# --- Character materials ---

static func steel(color: Color, shine := 0.9) -> ShaderMaterial:
	return painted(color, {"spec": shine, "spec_size": 0.94, "rim": 0.18, "grad": 0.5, "sat": 1.05})

static func mail() -> ShaderMaterial:
	return painted(Color(0.46, 0.5, 0.58), {"spec": 0.5, "spec_size": 0.8, "rim": 0.15, "grad": 0.45, "noise": 0.35})

static func gold() -> ShaderMaterial:
	return painted(Color(0.95, 0.72, 0.28), {"spec": 1.0, "spec_size": 0.92, "rim": 0.18, "grad": 0.45, "sat": 1.1})

static func cloth(color: Color) -> ShaderMaterial:
	var m := painted(color, {"grad": 0.4, "rim": 0.1, "sat": 1.3})
	m.render_priority = 0
	return m

static func leather(tint := Color(0.5, 0.32, 0.2)) -> ShaderMaterial:
	return painted(tint, {"grad": 0.35, "spec": 0.25, "spec_size": 0.8})

static func plain(color: Color, _rough := 0.8) -> ShaderMaterial:
	return painted(color, {"grad": 0.2, "rim": 0.05, "outline": false})

## The sword blade keeps a StandardMaterial: its glow is driven per frame.
static func blade() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.9, 0.98)
	m.metallic = 0.7
	m.roughness = 0.2
	m.rim_enabled = true
	m.rim = 0.4
	return m

# --- Foliage ---

## Painted foliage using the scan's alpha as silhouette.
static func foliage(src: Material, base: Color, tip: Color, height: float, detail := 0.25) -> Material:
	var std := src as StandardMaterial3D
	if std == null or std.albedo_texture == null:
		return src
	var m := ShaderMaterial.new()
	m.shader = FOLIAGE
	m.set_shader_parameter("alpha_tex", std.albedo_texture)
	m.set_shader_parameter("base_color", base)
	m.set_shader_parameter("tip_color", tip)
	m.set_shader_parameter("height", height)
	m.set_shader_parameter("detail", detail)
	return m

## Scanned prop re-shaded as paint: its own texture, blurred and saturated.
static func painted_prop(src: Material) -> Material:
	var std := src as StandardMaterial3D
	if std == null:
		return src
	return painted(std.albedo_color, {"tex": std.albedo_texture, "mode": 3, "lod": 2.0, "grad": 0.3, "sat": 1.35, "lo": 0.0, "hi": 0.8})

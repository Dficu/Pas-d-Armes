class_name Mats
extends RefCounted
## Material library for the Albion-like look: hand-painted colour under real
## light (stylized.gdshader) and painted foliage (canopy.gdshader). Photo
## textures, where used at all (wood, bark, straw, props), are sampled
## blurred so they read as brush work.

const STYLIZED := preload("res://shaders/stylized.gdshader")
const CANOPY := preload("res://shaders/canopy.gdshader")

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

## Painted surface; see sty() for the options.
static func painted(color: Color, opts := {}) -> Material:
	return sty(color, opts)

static func painted_tex(id: String, color: Color, scale := 1.0, mode := 1, lod := 2.5, extra := {}) -> Material:
	var opts := {"tex": tex(id), "mode": mode, "scale": scale, "lod": lod}
	opts.merge(extra, true)
	return sty(color, opts)

# --- Character materials ---

static func steel(color: Color, shine := 0.9) -> Material:
	return sty(color, {"metal": 0.4, "rough": lerpf(0.55, 0.36, clampf(shine, 0.0, 1.0)), "edge": 0.4, "grad": 0.3,
		"top": 0.2, "brush": 0.08, "spec": 0.65, "sat": 0.9, "tint": Color(0.86, 0.88, 0.96)})

static func mail() -> Material:
	return sty(Color(0.4, 0.41, 0.43), {"metal": 0.35, "rough": 0.65, "edge": 0.3, "brush": 0.18, "brush_scale": 90.0, "grad": 0.4, "sat": 0.9})

static func gold() -> Material:
	return sty(Color(0.86, 0.62, 0.26), {"metal": 0.55, "rough": 0.34, "edge": 0.5, "edge_color": Color(1.0, 0.92, 0.7), "grad": 0.3, "spec": 0.7, "tint": Color(0.85, 0.7, 0.6)})

static func cloth(color: Color) -> Material:
	return sty(color, {"rough": 0.9, "edge": 0.3, "grad": 0.4, "brush": 0.14, "sat": 1.12, "back": 0.25, "spec": 0.2})

static func leather(tint := Color(0.5, 0.32, 0.2)) -> Material:
	return sty(tint, {"rough": 0.6, "edge": 0.3, "grad": 0.35, "brush": 0.15, "spec": 0.35})

static func plain(color: Color, rough := 0.8) -> Material:
	return sty(color, {"rough": rough, "edge": 0.0, "grad": 0.0, "brush": 0.0, "top": 0.0})

## The sword blade keeps a StandardMaterial: its glow is driven per frame.
static func blade() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.9, 0.98)
	m.metallic = 0.7
	m.roughness = 0.2
	m.rim_enabled = true
	m.rim = 0.4
	return m

## Scanned prop re-shaded as paint: its own texture, blurred.
static func painted_prop(src: Material) -> Material:
	var ss := src as StandardMaterial3D
	if ss == null:
		return src
	return sty(ss.albedo_color, {"tex": ss.albedo_texture, "mode": 3, "lod": 3.0, "grad": 0.3, "lo": 0.0, "hi": 0.8, "sat": 1.15, "edge": 0.25})

## Hand-painted surface under real light. opts: tex, mode (1 local / 2 world
## triplanar, 3 UV), scale, lod, tex_strength, grad, lo, hi, top, edge,
## edge_color, sat, metal, rough, spec, brush, brush_scale, moss, moss_color,
## tint (dark-end hue), back.
static func sty(color: Color, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = STYLIZED
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("noise_tex", noise())
	if opts.has("tex") and opts["tex"] != null:
		m.set_shader_parameter("albedo_tex", opts["tex"])
		m.set_shader_parameter("tex_mode", opts.get("mode", 1))
	m.set_shader_parameter("tex_scale", opts.get("scale", 1.0))
	m.set_shader_parameter("tex_lod", opts.get("lod", 2.5))
	m.set_shader_parameter("tex_strength", opts.get("tex_strength", 1.0))
	m.set_shader_parameter("grad_strength", opts.get("grad", 0.3))
	m.set_shader_parameter("grad_bottom", opts.get("lo", -0.25))
	m.set_shader_parameter("grad_top", opts.get("hi", 0.25))
	m.set_shader_parameter("top_light", opts.get("top", 0.15))
	m.set_shader_parameter("edge", opts.get("edge", 0.2))
	m.set_shader_parameter("edge_color", opts.get("edge_color", Color(1.0, 0.96, 0.86)))
	m.set_shader_parameter("saturation", opts.get("sat", 1.08))
	m.set_shader_parameter("metallic", opts.get("metal", 0.0))
	m.set_shader_parameter("roughness", opts.get("rough", 0.8))
	m.set_shader_parameter("specular", opts.get("spec", 0.35))
	m.set_shader_parameter("brush", opts.get("brush", 0.12))
	m.set_shader_parameter("brush_scale", opts.get("brush_scale", 2.0))
	m.set_shader_parameter("moss", opts.get("moss", 0.0))
	m.set_shader_parameter("moss_color", opts.get("moss_color", Color(0.34, 0.5, 0.15)))
	m.set_shader_parameter("shade_tint", opts.get("tint", Color(0.74, 0.76, 0.92)))
	m.set_shader_parameter("backlight", opts.get("back", 0.0))
	return m

## Painted leaves for crowns and bushes (cards when alpha is given).
static func canopy(dark: Color, mid: Color, light: Color, alpha: Texture2D = null) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = CANOPY
	m.set_shader_parameter("leaf_dark", dark)
	m.set_shader_parameter("leaf_mid", mid)
	m.set_shader_parameter("leaf_light", light)
	m.set_shader_parameter("noise_tex", noise())
	if alpha != null:
		m.set_shader_parameter("use_alpha", true)
		m.set_shader_parameter("alpha_tex", alpha)
	return m

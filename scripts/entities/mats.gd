class_name Mats
extends RefCounted
## Material library. Three families, chosen by the Look preset:
##  - hd (Look "hd", default "albion" look): Albion-like hand-painted colour
##    under real light (stylized.gdshader), no photo textures on characters;
##  - PBR (Look "pbr"): StandardMaterial3D with the scanned CC0 textures and
##    normal maps, metal that reflects the HDRI sky (default "overcast" look);
##  - painted (WoW / Torchlight style): custom light model, textures blurred.

const PAINTED := preload("res://shaders/painted.gdshader")
const FOLIAGE := preload("res://shaders/foliage_painted.gdshader")
const STYLIZED := preload("res://shaders/stylized.gdshader")
const CANOPY := preload("res://shaders/canopy.gdshader")

static var _tex := {}
static var _noise: NoiseTexture2D


static func tex(id: String, kind := "diff") -> Texture2D:
	var key := id + ":" + kind + (":soft" if Look.get_value("soft_tex") else "")
	if not _tex.has(key):
		var path := "res://assets/textures/%s/%s_%s_1k.jpg" % [id, id, kind]
		var t: Texture2D = load(path) if ResourceLoader.exists(path) else null
		_tex[key] = soften(t) if t != null and Look.get_value("soft_tex") else t
	return _tex[key]

## Hand-painted feel from a photo texture: shrink it so only soft colour
## patches remain (bilinear magnification does the painting).
static func soften(t: Texture2D, size := 96) -> Texture2D:
	if t == null:
		return null
	var key := "soft:%d:%d" % [t.get_rid().get_id(), size]
	if _tex.has(key):
		return _tex[key]
	var img := t.get_image()
	if img == null:
		return t
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	img.generate_mipmaps()
	var out := ImageTexture.create_from_image(img)
	_tex[key] = out
	return out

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
static func painted(color: Color, opts := {}) -> Material:
	if hd():
		return sty(color, opts)
	if pbr():
		return _std(color, opts)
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

static func painted_tex(id: String, color: Color, scale := 1.0, mode := 1, lod := 2.5, extra := {}) -> Material:
	var opts := {"tex": tex(id), "id": id, "mode": mode, "scale": scale, "lod": lod}
	opts.merge(extra, true)
	return painted(color, opts)

# --- Character materials ---

static func steel(color: Color, shine := 0.9) -> Material:
	if hd():
		return sty(color, {"metal": 0.4, "rough": lerpf(0.55, 0.36, clampf(shine, 0.0, 1.0)), "edge": 0.4, "grad": 0.3,
			"top": 0.2, "brush": 0.08, "spec": 0.65, "sat": 0.9, "tint": Color(0.86, 0.88, 0.96)})
	if pbr():
		return _metal(color.lightened(0.55), lerpf(0.36, 0.2, clampf(shine, 0.0, 1.0)) * float(Look.get_value("steel_rough")))
	return painted(color, {"spec": shine, "spec_size": 0.94, "rim": 0.18, "grad": 0.5, "sat": 1.05})

static func mail() -> Material:
	if hd():
		return sty(Color(0.4, 0.41, 0.43), {"metal": 0.35, "rough": 0.65, "edge": 0.3, "brush": 0.18, "brush_scale": 90.0, "grad": 0.4, "sat": 0.9})
	if pbr():
		var mm := _metal(Color(0.5, 0.52, 0.56), 0.5)
		mm.normal_enabled = true
		mm.normal_texture = tex("fabric_pattern_05", "nor_gl")
		mm.normal_scale = 1.6
		mm.uv1_triplanar = true
		mm.uv1_scale = Vector3.ONE * 14.0
		return mm
	return painted(Color(0.46, 0.5, 0.58), {"spec": 0.5, "spec_size": 0.8, "rim": 0.15, "grad": 0.45, "noise": 0.35})

static func gold() -> Material:
	if hd():
		return sty(Color(0.86, 0.62, 0.26), {"metal": 0.55, "rough": 0.34, "edge": 0.5, "edge_color": Color(1.0, 0.92, 0.7), "grad": 0.3, "spec": 0.7, "tint": Color(0.85, 0.7, 0.6)})
	if pbr():
		return _metal(Color(0.95, 0.74, 0.38), 0.3)
	return painted(Color(0.95, 0.72, 0.28), {"spec": 1.0, "spec_size": 0.92, "rim": 0.18, "grad": 0.45, "sat": 1.1})

static func cloth(color: Color) -> Material:
	if hd():
		var cm := sty(color, {"rough": 0.9, "edge": 0.3, "grad": 0.4, "brush": 0.14, "sat": 1.12, "back": 0.25, "spec": 0.2})
		cm.set_meta("cloth", true)
		return cm
	if pbr():
		var c := _std(color, {"rough": 0.92})
		c.normal_enabled = true
		c.normal_texture = tex("fabric_pattern_05", "nor_gl")
		c.normal_scale = 0.6
		c.uv1_triplanar = true
		c.uv1_scale = Vector3.ONE * 5.0
		c.rim_enabled = true
		c.rim = 0.25
		c.rim_tint = 0.6
		c.cull_mode = BaseMaterial3D.CULL_DISABLED
		return c
	var m := painted(color, {"grad": 0.4, "rim": 0.1, "sat": 1.3})
	m.render_priority = 0
	return m

static func leather(tint := Color(0.5, 0.32, 0.2)) -> Material:
	if hd():
		return sty(tint, {"rough": 0.6, "edge": 0.3, "grad": 0.35, "brush": 0.15, "spec": 0.35})
	if pbr():
		return _std(tint.lightened(0.45), {"tex": tex("brown_leather"), "id": "brown_leather", "mode": 1, "scale": 4.0, "rough": 0.6})
	return painted(tint, {"grad": 0.35, "spec": 0.25, "spec_size": 0.8})

static func plain(color: Color, _rough := 0.8) -> Material:
	if hd():
		return sty(color, {"rough": _rough, "edge": 0.0, "grad": 0.0, "brush": 0.0, "top": 0.0})
	if pbr():
		return _std(color, {"rough": _rough})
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
	if hd():
		return _scan_foliage(src)
	if pbr():
		return _scan_foliage(src)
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
	if hd():
		var ss := src as StandardMaterial3D
		if ss == null:
			return src
		return sty(ss.albedo_color, {"tex": ss.albedo_texture, "mode": 3, "lod": 3.0, "grad": 0.3, "lo": 0.0, "hi": 0.8, "sat": 1.15, "edge": 0.25})
	if pbr():
		var sm := src as StandardMaterial3D
		if sm == null or not Look.get_value("soft_tex"):
			return src
		var m := sm.duplicate() as StandardMaterial3D
		m.albedo_texture = soften(sm.albedo_texture, 128)
		m.normal_scale = 0.35
		return m
	var std := src as StandardMaterial3D
	if std == null:
		return src
	return painted(std.albedo_color, {"tex": std.albedo_texture, "mode": 3, "lod": 2.0, "grad": 0.3, "sat": 1.35, "lo": 0.0, "hi": 0.8})

# --- HD family (Albion-like) ---

static func hd() -> bool:
	return Look.get_value("hd")

## Hand-painted surface under real light. opts: tex, mode, scale, lod,
## tex_strength, grad, lo, hi, top, edge, edge_color, sat, metal, rough, spec,
## brush, brush_scale, moss, moss_color, tint (dark-end hue), back.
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

# --- PBR family ---

static func pbr() -> bool:
	return Look.get_value("pbr")

## StandardMaterial3D equivalent of painted(): opts tex, id (for the normal
## map), mode (1 local / 2 world triplanar, 3 UV), scale, rough, metal.
static func _std(color: Color, opts := {}) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = opts.get("rough", 0.82)
	m.metallic = opts.get("metal", 0.0)
	var t: Texture2D = opts.get("tex", null)
	if t != null:
		# Painted colours were picked for textures brightened 1.6x.
		m.albedo_color = Color(minf(color.r * 1.35, 1.0), minf(color.g * 1.35, 1.0), minf(color.b * 1.35, 1.0))
		m.albedo_texture = t
		var id: String = opts.get("id", "")
		if id != "" and tex(id, "nor_gl") != null:
			m.normal_enabled = true
			m.normal_texture = tex(id, "nor_gl")
		var mode: int = opts.get("mode", 1)
		if mode != 3:
			m.uv1_triplanar = true
			m.uv1_world_triplanar = mode == 2
			m.uv1_scale = Vector3.ONE * float(opts.get("scale", 1.0))
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

## Worn steel: low-frequency roughness variation breaks up the reflections.
static func _metal(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.85
	m.metallic_specular = 0.7
	if Look.get_value("soft_tex"):
		# Clean, painted-looking steel.
		m.roughness = clampf(rough, 0.0, 1.0)
		return m
	m.roughness = clampf(rough * 1.6, 0.0, 1.0)
	m.roughness_texture = noise()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 2.0
	return m

## The scan's own material, cut out by its alpha and lit from both sides.
static func _scan_foliage(src: Material) -> Material:
	var std := src as StandardMaterial3D
	if std == null:
		return src
	var m := std.duplicate() as StandardMaterial3D
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.3
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.25, 0.3, 0.15)
	return m

class_name Mats
extends RefCounted
## PBR material library built from the CC0 textures in assets/textures.
## Textures are cached; materials use triplanar mapping so primitives built in
## code need no UVs. `scale` = texture repeats per metre.

static var _tex := {}


static func tex(id: String, kind: String) -> Texture2D:
	var key := id + ":" + kind
	if not _tex.has(key):
		var path := "res://assets/textures/%s/%s_%s_1k.jpg" % [id, id, kind]
		_tex[key] = load(path) if ResourceLoader.exists(path) else null
	return _tex[key]

## Textured surface. `tint` multiplies the albedo texture; `use_albedo` false keeps
## only the surface detail (normal + roughness) under a flat colour.
static func pbr(id: String, tint := Color.WHITE, scale := 1.0, world := false, use_albedo := true, normal_strength := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	if use_albedo:
		m.albedo_texture = tex(id, "diff")
	var n := tex(id, "nor_gl")
	if n != null:
		m.normal_enabled = true
		m.normal_texture = n
		m.normal_scale = normal_strength
	var r := tex(id, "rough")
	if r != null:
		m.roughness_texture = r
		m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE * scale
	m.uv1_triplanar_sharpness = 4.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

## Polished plate armour: metallic, slightly hammered surface.
static func steel(color: Color, rough := 0.28) -> StandardMaterial3D:
	var m := pbr("metal_plate", color, 3.0, false, false, 0.35)
	m.metallic = 1.0
	m.roughness_texture = null
	m.roughness = rough
	return m

## Chainmail: dark metal with a fine, strong normal pattern.
static func mail() -> StandardMaterial3D:
	var m := pbr("metal_plate", Color(0.42, 0.43, 0.47), 18.0, false, false, 1.6)
	m.metallic = 0.9
	m.roughness_texture = null
	m.roughness = 0.5
	return m

static func gold() -> StandardMaterial3D:
	var m := steel(Color(0.95, 0.72, 0.32), 0.25)
	return m

static func cloth(color: Color) -> StandardMaterial3D:
	var m := pbr("quatrefoil_jacquard_fabric", color, 5.0, false, false, 0.8)
	m.roughness_texture = null
	m.roughness = 0.85
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func leather(tint := Color(0.75, 0.6, 0.5)) -> StandardMaterial3D:
	return pbr("brown_leather", tint, 4.0)

static func plain(color: Color, rough := 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m

## Material for imported foliage: alpha-tested (with MSAA alpha-to-coverage),
## two-sided, slightly translucent to the sun.
static func foliage(src: Material) -> Material:
	var m := src.duplicate() as StandardMaterial3D
	if m == null:
		return src
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.45
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.25, 0.3, 0.12)
	# Scanned ARM maps read as metal on thin blades: plants are never metallic.
	m.metallic = 0.0
	m.metallic_texture = null
	m.normal_enabled = false
	m.roughness_texture = null
	m.roughness = 0.85
	return m

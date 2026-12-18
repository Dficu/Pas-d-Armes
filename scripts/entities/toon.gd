class_name Toon
extends RefCounted
## Material and mesh helpers for the placeholder look (toon shading + outline).

const OUTLINE_COLOR := Color(0.13, 0.11, 0.16)


static func mat(color: Color, outline := true, outline_width := 0.022) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_TOON
	m.roughness = 0.75
	if outline:
		var o := StandardMaterial3D.new()
		o.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		o.albedo_color = OUTLINE_COLOR
		o.cull_mode = BaseMaterial3D.CULL_FRONT
		o.grow = true
		o.grow_amount = outline_width
		m.next_pass = o
	return m

## Polished armour: toon shading with a crisp specular highlight.
static func metal(color: Color, outline_width := 0.018) -> StandardMaterial3D:
	var m := mat(color, true, outline_width)
	m.metallic = 0.45
	m.metallic_specular = 0.6
	m.roughness = 0.3
	return m

static func flat(color: Color, transparent := true, vertex_colors := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	if vertex_colors:
		m.vertex_color_use_as_albedo = true
	return m

static func add_mesh(parent: Node, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	parent.add_child(mi)
	return mi

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func sphere(radius: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = radius
	s.height = radius * 2.0
	s.radial_segments = 24
	s.rings = 12
	return s

static func capsule(radius: float, height: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = radius
	c.height = height
	c.radial_segments = 20
	c.rings = 6
	return c

static func cylinder(radius: float, height: float, segments := 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = segments
	return c

## Flat sector on the ground (XZ), centred on -Z (forward). Alpha can fade
## from one edge to the other to show where a sweep starts.
static func sector_mesh(radius: float, arc_deg: float, alpha_from := 1.0, alpha_to := 1.0, inner := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 24
	var half := deg_to_rad(arc_deg) * 0.5
	for i in steps:
		var t0 := float(i) / steps
		var t1 := float(i + 1) / steps
		var a0 := lerpf(-half, half, t0)
		var a1 := lerpf(-half, half, t1)
		var c0 := Color(1, 1, 1, lerpf(alpha_from, alpha_to, t0))
		var c1 := Color(1, 1, 1, lerpf(alpha_from, alpha_to, t1))
		var o0 := Vector3(sin(a0), 0, -cos(a0))
		var o1 := Vector3(sin(a1), 0, -cos(a1))
		st.set_color(c0); st.add_vertex(o0 * inner)
		st.set_color(c0); st.add_vertex(o0 * radius)
		st.set_color(c1); st.add_vertex(o1 * radius)
		st.set_color(c0); st.add_vertex(o0 * inner)
		st.set_color(c1); st.add_vertex(o1 * radius)
		st.set_color(c1); st.add_vertex(o1 * inner)
	return st.commit()

## Flat rectangle on the ground from `from` to `to` metres ahead (-Z).
static func strip_mesh(from: float, to: float, half_width: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var a := Color(1, 1, 1, 0.55)
	var b := Color(1, 1, 1, 1.0)
	var p := [Vector3(-half_width, 0, -from), Vector3(half_width, 0, -from),
		Vector3(half_width, 0, -to), Vector3(-half_width, 0, -to)]
	var c := [a, a, b, b]
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_color(c[idx])
		st.add_vertex(p[idx])
	return st.commit()

## Half disc in the XY plane (y >= 0), used for block shields.
static func half_disc(radius: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 20
	for i in steps:
		var a0 := PI * i / steps
		var a1 := PI * (i + 1) / steps
		st.set_color(Color(1, 1, 1, 0.25)); st.add_vertex(Vector3.ZERO)
		st.set_color(Color(1, 1, 1, 0.9)); st.add_vertex(Vector3(cos(a0), sin(a0), 0) * radius)
		st.set_color(Color(1, 1, 1, 0.9)); st.add_vertex(Vector3(cos(a1), sin(a1), 0) * radius)
	return st.commit()

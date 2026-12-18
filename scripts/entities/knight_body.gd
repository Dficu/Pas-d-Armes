class_name KnightBody
extends Node3D
## Full-size armoured knight (about 1.8 m) built from lathed plate pieces on a
## small skeleton. Arms and legs are solved with two-bone IK every frame: both
## gauntlets follow the longsword grip, feet step with the movement.
## Purely visual: posed from values KnightView derives from the simulation.

const HIP_HEIGHT := 0.96
const UPPER_ARM := 0.31
const FOREARM := 0.29
const THIGH := 0.46
const SHIN := 0.45
const ANKLE := 0.085
const GRIP_SPACING := 0.115     # distance between the hands along the grip
const SHOULDER := Vector3(0.2, 0.37, 0.0)   # in torso space
const HIP := Vector3(0.1, -0.05, 0.0)       # in pelvis space

var team_color := Color(0.3, 0.5, 0.95)
var parts: Array[MeshInstance3D] = []

var pelvis: Node3D
var torso: Node3D
var head: Node3D
var _cape: Node3D
var _tabard_front: Node3D
var _upper := [null, null]
var _fore := [null, null]
var _glove := [null, null]
var _thigh := [null, null]
var _shin := [null, null]
var _foot := [null, null]

# Materials shared by the parts.
var _steel: Material
var _steel_dark: Material
var _mail: Material
var _team: Material
var _team_dark: Material
var _gold: Material
var _leather: Material
var _black: Material


func build(team: Color) -> void:
	team_color = team
	_steel = Mats.steel(Color(0.56, 0.59, 0.66))
	_steel_dark = Mats.steel(Color(0.36, 0.38, 0.44), 0.5)
	_mail = Mats.mail()
	_team = Mats.cloth(team)
	_team_dark = Mats.cloth(team.darkened(0.4))
	_gold = Mats.gold()
	_leather = Mats.leather()
	_black = Mats.plain(Color(0.02, 0.02, 0.025), 0.9)

	pelvis = Node3D.new()
	pelvis.position.y = HIP_HEIGHT
	add_child(pelvis)
	torso = Node3D.new()
	torso.position.y = 0.06
	pelvis.add_child(torso)
	head = Node3D.new()
	head.position.y = 0.5
	torso.add_child(head)
	_build_pelvis()
	_build_torso()
	_build_head()
	for s in 2:
		_build_arm(s)
		_build_leg(s)

func _part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	parts.append(mi)
	return mi

func _node(parent: Node3D) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	return n

func _l(values: Array, sides := 24) -> ArrayMesh:
	return Shapes.lathe(Shapes.prof(values), sides)

# --- Construction ---

func _build_pelvis() -> void:
	# Mail skirt under steel fauld bands, leather belt with a gold buckle.
	_part(pelvis, _l([0.215, -0.24, 0.2, -0.1, 0.175, 0.04]), _mail, Vector3.ZERO, Vector3(1, 1, 0.85))
	for i in 3:
		var y := 0.02 - i * 0.06
		var r := 0.178 + i * 0.012
		_part(pelvis, _l([r + 0.012, y - 0.065, r, y]), _steel if i % 2 == 0 else _steel_dark, Vector3.ZERO, Vector3(1, 1, 0.86))
	_part(pelvis, _l([0.177, 0.03, 0.18, 0.085, 0.175, 0.09]), _leather, Vector3.ZERO, Vector3(1, 1, 0.86))
	_part(pelvis, Toon.box(Vector3(0.06, 0.05, 0.02)), _gold, Vector3(0, 0.06, -0.155))
	# Tabard panels hang from the belt and swing with the legs.
	_tabard_front = _node(pelvis)
	_tabard_front.position = Vector3(0, 0.07, -0.165)
	_part(_tabard_front, Toon.box(Vector3(0.27, 0.5, 0.012)), _team, Vector3(0, -0.25, 0))
	_part(_tabard_front, Toon.box(Vector3(0.27, 0.03, 0.016)), _gold, Vector3(0, -0.49, 0))

func _build_torso() -> void:
	# Cuirass, sleeveless surcoat in team colours with a gold cross.
	var torso_scale := Vector3(1.15, 1, 0.8)
	_part(torso, _l([0.15, -0.03, 0.165, 0.06, 0.19, 0.18, 0.2, 0.28, 0.185, 0.36, 0.13, 0.42, 0.08, 0.45], 32), _steel, Vector3.ZERO, torso_scale)
	_part(torso, _l([0.158, -0.02, 0.172, 0.08, 0.198, 0.19, 0.206, 0.28, 0.19, 0.345, 0.15, 0.385], 32), _team, Vector3.ZERO, torso_scale)
	_part(torso, Toon.box(Vector3(0.05, 0.27, 0.02)), _gold, Vector3(0, 0.19, -0.168), Vector3.ONE, Vector3(-0.08, 0, 0))
	_part(torso, Toon.box(Vector3(0.2, 0.05, 0.02)), _gold, Vector3(0, 0.24, -0.172), Vector3.ONE, Vector3(-0.12, 0, 0))
	# Gorget.
	_part(torso, _l([0.14, 0.38, 0.12, 0.44, 0.085, 0.5, 0.075, 0.53]), _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	_part(torso, _l([0.142, 0.39, 0.142, 0.405]), _gold, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	# Layered pauldrons over the shoulder joints.
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var p := _node(torso)
		p.position = Vector3(SHOULDER.x * sx + 0.025 * sx, SHOULDER.y + 0.02, 0)
		p.rotation = Vector3(0, 0, -0.45 * sx)
		_part(p, _l([0.13, -0.035, 0.12, 0.02, 0.09, 0.07, 0.045, 0.095, 0.0, 0.1], 28), _steel, Vector3.ZERO, Vector3(1, 1, 1.05))
		_part(p, _l([0.132, -0.04, 0.132, -0.022], 28), _gold, Vector3.ZERO, Vector3(1, 1, 1.05))
		_part(p, _l([0.125, -0.1, 0.12, -0.05], 28), _steel_dark, Vector3(0.015 * sx, 0, 0), Vector3(1, 1, 1.0))
		_part(p, _l([0.112, -0.15, 0.108, -0.105], 28), _steel, Vector3(0.03 * sx, 0, 0), Vector3(1, 1, 0.95))
		_part(p, Toon.sphere(0.014), _gold, Vector3(0, 0.09, 0))
	# Cape from the shoulders, hanging behind.
	_cape = _node(torso)
	_cape.position = Vector3(0, 0.42, 0.19)
	_part(_cape, _cape_mesh(0.0, 0.0), _team_dark)
	_part(_cape, _cape_mesh(0.006, 0.016), _gold)
	# Emblem: a gold cross pattée on the back.
	_part(_cape, Toon.box(Vector3(0.05, 0.3, 0.012)), _gold, Vector3(0, -0.36, 0.085))
	_part(_cape, Toon.box(Vector3(0.22, 0.05, 0.012)), _gold, Vector3(0, -0.32, 0.087))
	_part(_cape, Toon.box(Vector3(0.44, 0.03, 0.03)), _gold, Vector3(0, -0.005, 0.0))

## Cape hanging along -Y, curved round the back and widening towards the hem.
## grow > 0 makes the slightly larger trim shell behind it (only its rim shows).
func _cape_mesh(grow: float, border: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 10
	var rows := 12
	for r in rows + 1:
		for c in cols + 1:
			var u := float(c) / cols * 2.0 - 1.0
			var v := float(r) / rows
			var half := lerpf(0.22, 0.3, v) + grow + (border if v > 0.0 else 0.0)
			var y := -v * (0.88 + border) - 0.0
			var z := 0.07 * (1.0 - u * u) - grow * 0.8 + sin(v * PI * 1.0) * 0.01
			st.set_uv(Vector2((u + 1.0) * 0.5, v))
			st.add_vertex(Vector3(u * half, y, z))
	for r in rows:
		for c in cols:
			var i := r * (cols + 1) + c
			st.add_index(i)
			st.add_index(i + 1)
			st.add_index(i + cols + 1)
			st.add_index(i + 1)
			st.add_index(i + cols + 2)
			st.add_index(i + cols + 1)
	st.generate_normals()
	var m := st.commit()
	return m

func _build_head() -> void:
	# Great helm with eye slit, breaths, gold cross and a crest plume.
	var helm := _l([0.105, 0.0, 0.118, 0.04, 0.124, 0.13, 0.12, 0.2, 0.1, 0.25, 0.06, 0.28, 0.0, 0.29], 32)
	_part(head, helm, _steel, Vector3.ZERO, Vector3(1, 1, 1.1))
	_part(head, _l([0.126, 0.125, 0.126, 0.14], 32), _gold, Vector3.ZERO, Vector3(1, 1, 1.1))
	_part(head, Toon.box(Vector3(0.2, 0.022, 0.05)), _black, Vector3(0, 0.16, -0.125))
	_part(head, Toon.box(Vector3(0.028, 0.13, 0.02)), _gold, Vector3(0, 0.1, -0.137))
	_part(head, Toon.box(Vector3(0.1, 0.022, 0.02)), _gold, Vector3(0, 0.205, -0.128), Vector3.ONE, Vector3(-0.35, 0, 0))
	for i in 4:
		_part(head, Toon.box(Vector3(0.012, 0.012, 0.04)), _black, Vector3(0.05 + 0.022 * (i % 2), 0.08 + 0.025 * (i / 2), -0.127))
	var plume := _node(head)
	plume.position = Vector3(0, 0.29, 0.01)
	for i in 6:
		var a := -0.5 + i * 0.32
		var f := _part(plume, Toon.sphere(0.045), _team if i % 2 == 0 else _team_dark,
			Vector3(0, 0.04 + sin(i * 0.5) * 0.02, i * 0.035), Vector3(0.55, 0.5, 2.0), Vector3(a, 0, 0))
		f.position.y += 0.02 * (1.0 - absf(i - 2.5) / 3.0)

func _build_arm(s: int) -> void:
	var up := _node(self)
	_part(up, _l([0.054, 0.0, 0.058, 0.1, 0.052, 0.27, 0.048, 0.31]), _steel)
	_part(up, _l([0.06, 0.04, 0.06, 0.06]), _steel_dark)
	_part(up, Toon.sphere(0.058), _steel_dark, Vector3(0, UPPER_ARM, 0))
	var wing := _part(up, Toon.cylinder(0.06, 0.012, 20), _steel, Vector3(0.045 * (-1.0 if s == 0 else 1.0), UPPER_ARM, 0.02), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	wing.scale = Vector3(1, 1, 1)
	_upper[s] = up
	var fore := _node(self)
	_part(fore, _l([0.05, 0.03, 0.05, 0.12, 0.043, 0.25, 0.04, 0.27]), _steel)
	_part(fore, _l([0.045, 0.24, 0.064, 0.31, 0.062, 0.32]), _steel_dark)
	_fore[s] = fore
	# Gauntlet: closed fist around the grip (grip runs along local Y).
	var g := _node(self)
	_part(g, Toon.box(Vector3(0.075, 0.09, 0.085)), _steel_dark, Vector3(0, 0, 0.012))
	_part(g, Toon.box(Vector3(0.08, 0.075, 0.03)), _steel, Vector3(0, 0, -0.04))
	_part(g, Toon.sphere(0.03), _steel, Vector3(-0.035 if s == 1 else 0.035, 0.03, -0.02))
	_glove[s] = g

func _build_leg(s: int) -> void:
	var th := _node(self)
	_part(th, _l([0.075, 0.0, 0.088, 0.06, 0.085, 0.22, 0.07, 0.4, 0.062, 0.45]), _steel)
	_part(th, _l([0.09, 0.08, 0.09, 0.1]), _steel_dark)
	_part(th, Toon.sphere(0.064), _steel_dark, Vector3(0, THIGH, -0.012), Vector3(1, 1, 1.05))
	_part(th, Toon.cylinder(0.055, 0.012, 20), _steel, Vector3(0.05 * (-1.0 if s == 0 else 1.0), THIGH, -0.005), Vector3.ONE, Vector3(0, 0, PI * 0.5))
	_thigh[s] = th
	var sh := _node(self)
	_part(sh, _l([0.058, 0.03, 0.064, 0.12, 0.058, 0.25, 0.045, 0.4, 0.043, 0.45]), _steel)
	_shin[s] = sh
	# Sabaton: articulated lames ending in a pointed toe; sole at local y = -ANKLE.
	var f := _node(self)
	_part(f, Toon.sphere(0.052), _steel_dark, Vector3(0, -0.01, 0.01), Vector3(1, 0.9, 1.15))
	_part(f, Toon.box(Vector3(0.1, 0.04, 0.12)), _leather, Vector3(0, -ANKLE + 0.02, -0.03))
	for i in 3:
		var l := _part(f, _l([0.05, -0.02, 0.048, 0.0, 0.0, 0.012], 16), _steel if i % 2 == 0 else _steel_dark,
			Vector3(0, -ANKLE + 0.05 - i * 0.01, -0.05 - i * 0.04), Vector3(1.0, 1.0, 0.8))
		l.rotation.x = -0.35
	_part(f, Toon.sphere(0.04), _steel, Vector3(0, -ANKLE + 0.028, -0.17), Vector3(0.9, 0.6, 1.6))
	_foot[s] = f

# --- Posing ---

## grip: sword hand transform in this node's space (origin at the right hand,
## +Y along the blade). feet: local foot positions; lift: per-foot lift.
## Returns where the right hand actually is (arms have limited reach).
func solve(grip: Transform3D, feet: Array, lifts: Array) -> Vector3:
	var torso_xf := pelvis.transform * torso.transform
	var blade := grip.basis.y.normalized()
	var targets := [grip.origin - blade * GRIP_SPACING, grip.origin]
	var reached := grip.origin
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var sh := torso_xf * Vector3(SHOULDER.x * sx, SHOULDER.y, SHOULDER.z)
		var pole := torso_xf.basis * Vector3(0.7 * sx, -0.7, 0.35)
		var r := _ik(sh, targets[s], UPPER_ARM, FOREARM, pole)
		_aim(_upper[s], sh, r[0], pole)
		_aim(_fore[s], r[0], r[1], pole)
		var g: Node3D = _glove[s]
		g.transform = Transform3D(grip.basis.orthonormalized(), r[1])
		if s == 1:
			reached = r[1]
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var hip := pelvis.transform * Vector3(HIP.x * sx, HIP.y, HIP.z)
		var foot: Vector3 = feet[s]
		var ankle := foot + Vector3(0, ANKLE + float(lifts[s]), 0)
		var knee_pole := (pelvis.basis * Vector3(0.12 * sx, 0.0, -1.0)).normalized()
		var r := _ik(hip, ankle, THIGH, SHIN, knee_pole)
		_aim(_thigh[s], hip, r[0], knee_pole)
		_aim(_shin[s], r[0], r[1], knee_pole)
		var fn: Node3D = _foot[s]
		fn.position = r[1]
		fn.rotation = Vector3(float(lifts[s]) * 1.6, pelvis.rotation.y * 0.5, 0)
	return reached

## Two-bone IK: returns [joint, end] with the end clamped to reach.
static func _ik(a: Vector3, target: Vector3, la: float, lb: float, pole: Vector3) -> Array:
	var v := target - a
	var d := clampf(v.length(), absf(la - lb) + 0.01, (la + lb) * 0.999)
	var dir := v.normalized() if v.length() > 0.0001 else Vector3.DOWN
	var end := a + dir * d
	var cos_a := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var side := pole - dir * dir.dot(pole)
	if side.length() < 0.0001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var joint := a + (dir * cos_a + side * sqrt(1.0 - cos_a * cos_a)) * la
	return [joint, end]

## Places a limb node at a, local +Y towards b, local -Z leaning towards hint.
static func _aim(n: Node3D, a: Vector3, b: Vector3, hint: Vector3) -> void:
	var y := (b - a).normalized()
	var z := -(hint - y * y.dot(hint))
	if z.length() < 0.0001:
		z = y.cross(Vector3.RIGHT)
	z = z.normalized()
	var x := y.cross(z).normalized()
	n.transform = Transform3D(Basis(x, y, z), a)

## Cloth follows the body: lean is the forward tilt, swing comes from the legs.
func cloth(lean: float, swing: float, speed: float, t: float) -> void:
	# Positive rotation.x swings a hanging panel's bottom forward (-Z).
	_tabard_front.rotation.x = clampf(absf(swing) * 0.35 + lean * 0.3, -0.2, 0.7)
	_cape.rotation.x = -clampf(0.22 + speed * 0.1 + sin(t * 2.3) * 0.03 + lean * 0.6, 0.1, 1.1)

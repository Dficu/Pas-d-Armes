class_name KnightBody
extends Node3D
## Full-size knight in heavy plate (about 1.8 m), every piece a lathed or
## curved plate (no boxes): breastplate with a medial ridge and plackart,
## layered pauldrons, winged couters and poleyns, tassets, hourglass gauntlets,
## laminated sabatons, great helm with a crest. Team colours on the tabard
## skirt and plume. Arms and legs are solved with two-bone IK every frame:
## both gauntlets close round the longsword grip, feet are placed by
## KnightView's stepping. Purely visual.

## Albion-like proportions: legs a little shorter, broad chest and
## shoulders, slightly larger head, hands and feet, chunky limbs.
const HIP_HEIGHT := 0.93
const UPPER_ARM := 0.31
const FOREARM := 0.29
const THIGH := 0.41
const SHIN := 0.405
const ANKLE := 0.094
const LEG_GIRTH := 1.14
const ARM_GIRTH := 1.12
const HEAD_SCALE := 1.12
const HAND_SCALE := 1.25
const FOOT_SCALE := 1.12
const PAULDRON_SCALE := 1.1
const TORSO_SCALE := Vector3(1.1, 1.0, 1.06)
const GRIP_SPACING := 0.115     # distance between the hands along the grip
const SHOULDER := Vector3(0.2, 0.37, 0.0)   # in torso space
const HIP := Vector3(0.1, -0.05, 0.0)       # in pelvis space

var team_color := Color(0.3, 0.5, 0.95)
var parts: Array[MeshInstance3D] = []

var pelvis: Node3D
var torso: Node3D
var head: Node3D
var _skirt_front: Node3D
var _skirt_back: Node3D
var _upper := [null, null]
var _fore := [null, null]
var _glove := [null, null]
var _thigh := [null, null]
var _shin := [null, null]
var _foot := [null, null]

var _steel: Material
var _steel_dark: Material
var _mail: Material
var _team: Material
var _gold: Material
var _leather: Material
var _black: Material


func build(team: Color) -> void:
	team_color = team
	_steel = Mats.steel(Color(0.56, 0.59, 0.66))
	_steel_dark = Mats.steel(Color(0.34, 0.36, 0.41), 0.4)
	_mail = Mats.mail()
	_team = Mats.cloth(team)
	_gold = Mats.gold()
	_leather = Mats.leather()
	_black = Mats.plain(Color(0.02, 0.02, 0.025), 0.9)

	pelvis = Node3D.new()
	pelvis.position.y = HIP_HEIGHT
	add_child(pelvis)
	torso = Node3D.new()
	torso.position.y = 0.06
	torso.scale = TORSO_SCALE
	pelvis.add_child(torso)
	head = Node3D.new()
	head.position.y = 0.5
	head.scale = Vector3(HEAD_SCALE / TORSO_SCALE.x, HEAD_SCALE, HEAD_SCALE / TORSO_SCALE.z)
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

## Child node that scales a limb's meshes (the bone itself stays unscaled).
func _holder(bone: Node3D, scl: Vector3) -> Node3D:
	var h := _node(bone)
	h.scale = scl
	return h

func _l(values: Array, sides := 24) -> ArrayMesh:
	return Shapes.lathe(Shapes.prof(values), sides)

## Curved sheet hanging along -Y from its top edge, bulging towards -Z (its
## front), with real thickness so it reads as plate or heavy cloth.
static func _sheet(w_top: float, w_bot: float, length: float, curve: float, thick: float) -> ArrayMesh:
	var key := "sheet:%f:%f:%f:%f:%f" % [w_top, w_bot, length, curve, thick]
	if Shapes._cache.has(key):
		return Shapes._cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 10
	var rows := 6
	for side in 2:
		var off := -thick * 0.5 if side == 0 else thick * 0.5
		for r in rows + 1:
			for c in cols + 1:
				var u := float(c) / cols * 2.0 - 1.0
				var v := float(r) / rows
				var half := lerpf(w_top, w_bot, v) * 0.5
				st.set_uv(Vector2((u + 1.0) * 0.5, v))
				st.add_vertex(Vector3(u * half, -v * length, -curve * (1.0 - u * u) + off))
	var per := (rows + 1) * (cols + 1)
	for side in 2:
		var base := side * per
		for r in rows:
			for c in cols:
				var i := base + r * (cols + 1) + c
				# Godot front faces are clockwise as seen from outside.
				var quad := [i, i + cols + 1, i + 1, i + 1, i + cols + 1, i + cols + 2]
				if side == 1:
					quad = [i, i + 1, i + cols + 1, i + 1, i + cols + 2, i + cols + 1]
				for q in quad:
					st.add_index(q)
	# Edges: close the outline between the two faces.
	var ring := []
	for c in cols + 1:
		ring.append(c)
	for r in range(1, rows + 1):
		ring.append(r * (cols + 1) + cols)
	for c in range(cols - 1, -1, -1):
		ring.append(rows * (cols + 1) + c)
	for r in range(rows - 1, 0, -1):
		ring.append(r * (cols + 1))
	for k in ring.size():
		var a: int = ring[k]
		var b: int = ring[(k + 1) % ring.size()]
		for q in [a, b, a + per, b, b + per, a + per]:
			st.add_index(q)
	st.generate_normals()
	var mesh := st.commit()
	Shapes._cache[key] = mesh
	return mesh

# --- Construction ---

func _build_pelvis() -> void:
	# Mail under the fauld (also fills the waist when the torso twists),
	# then three flaring steel lames.
	_part(pelvis, _l([0.168, -0.02, 0.172, 0.1, 0.165, 0.22], 32), _mail, Vector3.ZERO, Vector3(1.08, 1, 0.84))
	_part(pelvis, _l([0.2, -0.2, 0.19, -0.08, 0.172, 0.04], 32), _mail, Vector3.ZERO, Vector3(1, 1, 0.86))
	for i in 3:
		var y := 0.03 - i * 0.055
		var r := 0.185 + i * 0.014
		_part(pelvis, _l([r + 0.016, y - 0.06, r + 0.004, y - 0.01, r, y], 40), _steel if i % 2 == 0 else _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 0.88))
		_part(pelvis, _l([r + 0.018, y - 0.066, r + 0.018, y - 0.058], 40), _gold, Vector3.ZERO, Vector3(1.05, 1, 0.88))
	# Tabard skirt in team colours, front and back, swinging with the legs.
	_skirt_front = _node(pelvis)
	_skirt_front.position = Vector3(0, -0.05, -0.17)
	_part(_skirt_front, _sheet(0.3, 0.34, 0.36, 0.04, 0.012), _team)
	_part(_skirt_front, _sheet(0.34, 0.345, 0.03, 0.04, 0.016), _gold, Vector3(0, -0.34, 0))
	_emblem(_skirt_front)
	_skirt_back = _node(pelvis)
	_skirt_back.position = Vector3(0, -0.05, 0.16)
	_skirt_back.rotation.y = PI
	_part(_skirt_back, _sheet(0.3, 0.34, 0.36, 0.04, 0.012), _team)
	_part(_skirt_back, _sheet(0.34, 0.345, 0.03, 0.04, 0.016), _gold, Vector3(0, -0.34, 0))
	_emblem(_skirt_back)

## Gold cross on a tabard panel (in front of its bulge).
func _emblem(panel: Node3D) -> void:
	_part(panel, _sheet(0.045, 0.045, 0.2, 0.0, 0.01), _gold, Vector3(0, -0.07, -0.05))
	_part(panel, _sheet(0.15, 0.15, 0.045, 0.0, 0.01), _gold, Vector3(0, -0.12, -0.051))

func _build_torso() -> void:
	var sc := Vector3(1.14, 1, 0.86)
	# Breastplate and backplate as one shell, a plackart over the belly,
	# a medial ridge, brass edge rolls.
	_part(torso, _l([0.165, -0.03, 0.18, 0.07, 0.205, 0.19, 0.214, 0.27, 0.205, 0.34, 0.16, 0.4, 0.1, 0.44, 0.085, 0.45], 48), _steel, Vector3.ZERO, sc)
	_part(torso, _l([0.174, -0.035, 0.188, 0.06, 0.196, 0.13, 0.19, 0.16], 48), _steel, Vector3.ZERO, sc)
	_part(torso, _l([0.197, 0.125, 0.199, 0.14, 0.195, 0.155], 48), _gold, Vector3.ZERO, sc)
	_part(torso, _l([0.094, 0.43, 0.104, 0.445, 0.096, 0.46], 32), _gold, Vector3.ZERO, Vector3(1.08, 1, 0.92))
	# Gorget: two overlapping lames.
	_part(torso, _l([0.15, 0.4, 0.13, 0.45, 0.1, 0.48], 40), _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	_part(torso, _l([0.11, 0.46, 0.09, 0.5, 0.078, 0.53], 32), _steel, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	# Heavy layered pauldrons over the shoulder joints.
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var p := _node(torso)
		p.position = Vector3((SHOULDER.x + 0.03) * sx, SHOULDER.y + 0.03, 0)
		p.rotation = Vector3(0, 0, -0.42 * sx)
		p.scale = Vector3.ONE * PAULDRON_SCALE
		_part(p, _l([0.158, -0.045, 0.15, 0.02, 0.12, 0.075, 0.07, 0.105, 0.0, 0.115], 40), _steel, Vector3.ZERO, Vector3(1, 0.72, 1.12))
		_part(p, _l([0.162, -0.05, 0.162, -0.035], 40), _gold, Vector3.ZERO, Vector3(1, 0.72, 1.12))
		# Lames tucked under the dome, getting narrower down the arm.
		for i in 2:
			var y := -0.055 - i * 0.04
			var r := 0.14 - i * 0.018
			_part(p, _l([r, y - 0.045, r + 0.004, y - 0.02, r - 0.006, y], 40), _steel_dark if i == 0 else _steel, Vector3(0.01 * sx * (i + 1), 0, 0), Vector3(1, 1, 1.02 - i * 0.06))
		for k in 3:
			var a := -0.6 + k * 0.6
			_part(p, _l([0.0, 0.0, 0.012, 0.004, 0.0, 0.01], 10), _gold, Vector3(sin(a) * 0.155, -0.035, cos(a) * 0.155 * 1.12 * (-1.0 if k == 1 else 1.0)))

func _build_head() -> void:
	# Great helm: tapered shell, medial ridge, eye slits, breaths, brass
	# cross straps and a team crest.
	var sc := Vector3(1, 1, 1.12)
	_part(head, _l([0.11, -0.01, 0.124, 0.05, 0.13, 0.14, 0.127, 0.2, 0.114, 0.245, 0.078, 0.275, 0.0, 0.285], 48), _steel, Vector3.ZERO, sc)
	_part(head, _l([0.0, 0.0, 0.01, 0.05, 0.011, 0.22, 0.0, 0.26], 10), _steel, Vector3(0, 0.0, -0.142), Vector3(1, 1, 0.9))
	_part(head, _l([0.132, 0.13, 0.134, 0.145, 0.132, 0.16], 48), _gold, Vector3.ZERO, sc)
	for sx in [-1.0, 1.0]:
		_part(head, Shapes.lathe(Shapes.prof([0.0, -0.05, 0.012, -0.03, 0.012, 0.03, 0.0, 0.05]), 8), _black, Vector3(0.055 * sx, 0.165, -0.135), Vector3(1, 1, 0.5), Vector3(0, 0, PI * 0.5 + 0.12 * sx))
	for i in 6:
		_part(head, _l([0.0, 0.0, 0.006, 0.002, 0.0, 0.012], 8), _black, Vector3(0.04 + 0.022 * (i % 3), 0.06 + 0.026 * (i / 3), -0.136), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(head, _l([0.0, 0.0, 0.011, 0.02, 0.011, 0.25, 0.0, 0.27], 10), _gold, Vector3(0, 0.025, -0.147), Vector3(1, 1, 0.5))
	# Crest: a fan of team-coloured feathers sweeping back.
	var crest := _node(head)
	crest.position = Vector3(0, 0.28, 0.0)
	_part(crest, _l([0.03, 0.0, 0.034, 0.03, 0.0, 0.05], 16), _gold)
	for i in 7:
		var a := -0.4 + i * 0.22
		_part(crest, _l([0.0, 0.0, 0.025, 0.05, 0.022, 0.16, 0.0, 0.22], 12), _team,
			Vector3(0, 0.03, 0.01), Vector3(0.35, 1, 1), Vector3(a + 0.35, 0, 0))

func _build_arm(s: int) -> void:
	var sx := -1.0 if s == 0 else 1.0
	var up_bone := _node(self)
	var up := _holder(up_bone, Vector3(ARM_GIRTH, 1, ARM_GIRTH))
	_part(up, _l([0.056, 0.0, 0.06, 0.08, 0.055, 0.22, 0.05, 0.3], 24), _steel)
	_part(up, _l([0.062, 0.06, 0.062, 0.075], 24), _gold)
	# Couter: cup with a fan-shaped wing on the outside.
	_part(up, _l([0.0, -0.06, 0.045, -0.045, 0.06, 0.0, 0.05, 0.04, 0.0, 0.055], 24), _steel_dark, Vector3(0, UPPER_ARM, 0.0))
	_part(up, _l([0.0, -0.008, 0.055, -0.004, 0.06, 0.0, 0.0, 0.008], 24), _steel, Vector3(0.05 * sx, UPPER_ARM, 0.01), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	_upper[s] = up_bone
	var fore_bone := _node(self)
	var fore := _holder(fore_bone, Vector3(ARM_GIRTH, 1, ARM_GIRTH))
	_part(fore, _l([0.052, 0.03, 0.054, 0.1, 0.046, 0.22, 0.042, 0.26], 24), _steel)
	# Flared gauntlet cuff at the wrist.
	_part(fore, _l([0.044, 0.215, 0.05, 0.25, 0.072, 0.3, 0.07, 0.31], 24), _steel_dark)
	_part(fore, _l([0.073, 0.295, 0.073, 0.31], 24), _gold)
	_fore[s] = fore_bone
	# Fist closed round the grip (grip runs along local Y), knuckle ridge.
	var g_bone := _node(self)
	var g := _holder(g_bone, Vector3.ONE * HAND_SCALE)
	_part(g, _l([0.03, -0.045, 0.043, -0.035, 0.046, 0.0, 0.043, 0.035, 0.03, 0.045], 20), _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 1.15))
	_part(g, _l([0.0, -0.04, 0.02, -0.03, 0.022, 0.03, 0.0, 0.04], 12), _steel, Vector3(0, 0, -0.044), Vector3(1.4, 1, 0.6))
	_glove[s] = g_bone

func _build_leg(s: int) -> void:
	var sx := -1.0 if s == 0 else 1.0
	var th_bone := _node(self)
	var th := _holder(th_bone, Vector3(LEG_GIRTH, THIGH / 0.46, LEG_GIRTH))
	_part(th, _l([0.08, 0.0, 0.092, 0.06, 0.088, 0.22, 0.072, 0.4, 0.064, 0.45], 28), _steel)
	# Tassets: two lames hanging over the front of the thigh.
	var tas := _node(th)
	tas.position = Vector3(0.02 * sx, 0.02, -0.07)
	tas.rotation = Vector3(-PI, 0, 0)
	_part(tas, _sheet(0.17, 0.16, 0.12, 0.05, 0.01), _steel, Vector3(0, 0.0, 0), Vector3.ONE, Vector3(0, PI, 0))
	_part(tas, _sheet(0.16, 0.15, 0.11, 0.05, 0.01), _steel_dark, Vector3(0, -0.1, -0.006), Vector3.ONE, Vector3(0, PI, 0))
	# Poleyn: knee cup with a side wing.
	_part(th, _l([0.0, -0.065, 0.05, -0.05, 0.068, 0.0, 0.058, 0.045, 0.0, 0.06], 24), _steel_dark, Vector3(0, 0.46, -0.02), Vector3(1, 1, 1.1))
	_part(th, _l([0.0, -0.008, 0.06, -0.004, 0.065, 0.0, 0.0, 0.008], 24), _steel, Vector3(0.055 * sx, 0.46, -0.01), Vector3(1, 1, 1.2), Vector3(0, 0, PI * 0.5))
	_thigh[s] = th_bone
	var sh_bone := _node(self)
	var sh := _holder(sh_bone, Vector3(LEG_GIRTH, SHIN / 0.45, LEG_GIRTH))
	_part(sh, _l([0.058, 0.03, 0.066, 0.12, 0.06, 0.25, 0.047, 0.4, 0.045, 0.45], 28), _steel)
	_shin[s] = sh_bone
	# Sabaton: laminated plates round a forward axis, pointed toe, leather sole.
	var f_bone := _node(self)
	var f := _holder(f_bone, Vector3.ONE * FOOT_SCALE)
	_part(f, _l([0.0, -0.05, 0.05, -0.035, 0.056, 0.0, 0.05, 0.035, 0.0, 0.05], 20), _steel_dark, Vector3(0, -0.01, 0.01), Vector3(1, 0.9, 1.1))
	var shoe := _l([0.0, -0.075, 0.04, -0.07, 0.052, -0.035, 0.054, 0.0, 0.048, 0.006, 0.052, 0.03, 0.046, 0.036, 0.048, 0.06, 0.041, 0.066, 0.043, 0.09, 0.03, 0.13, 0.012, 0.17, 0.0, 0.18], 24)
	_part(f, shoe, _steel, Vector3(0, -0.085 + 0.032, -0.045), Vector3(1.0, 1.0, 0.62), Vector3(-PI * 0.5, 0, 0))
	_part(f, _l([0.0, -0.08, 0.05, -0.07, 0.052, 0.13, 0.0, 0.18], 16), _leather, Vector3(0, -0.085 + 0.006, -0.045), Vector3(1.0, 1.0, 0.12), Vector3(-PI * 0.5, 0, 0))
	_foot[s] = f_bone

# --- Posing ---

## grip: sword hand transform in this node's space (origin at the right hand,
## +Y along the blade). feet: local foot positions; lifts: per-foot lift.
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
		var lift := float(lifts[s])
		var ankle := foot + Vector3(0, ANKLE + lift, 0)
		# Knees always point forward and slightly out, never with the hips' twist.
		var knee_pole := Vector3(0.15 * sx, 0.0, -1.0).normalized()
		var r := _ik(hip, ankle, THIGH, SHIN, knee_pole)
		_aim(_thigh[s], hip, r[0], knee_pole)
		_aim(_shin[s], r[0], r[1], knee_pole)
		var fn: Node3D = _foot[s]
		fn.position = r[1]
		# Toes slightly out; the toe lifts a little through the swing.
		fn.rotation = Vector3(lift * 1.2, -0.12 * sx, 0)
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

## Tabard skirt follows the legs: swing > 0 when the left leg is forward.
func cloth(lean: float, swing: float, speed: float, _t: float) -> void:
	_skirt_front.rotation.x = clampf(absf(swing) * 0.3 + lean * 0.3 + speed * 0.03, -0.1, 0.6)
	_skirt_back.rotation.x = clampf(absf(swing) * 0.25 + speed * 0.05 - lean * 0.2, -0.1, 0.6)

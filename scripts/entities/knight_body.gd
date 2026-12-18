class_name KnightBody
extends Node3D
## Full-size knight (about 1.8 m) in Albion-like heroic plate: V-shaped
## breastplate with a plackart, big layered pauldrons with gilded edges and
## rivets, a belt with a buckle, a knee-length tabard in team colours split
## into flaps that follow the legs, mail between the plates, winged couters
## and poleyns, flared gauntlets, laminated sabatons, a closed armet with a
## visor, crest and plume. Pieces are lathes, shells (partial lathes with
## thickness) and curved sheets, all fairly dense. Arms and legs are solved
## with two-bone IK every frame: both gauntlets close round the longsword
## grip, feet are placed by KnightView's stepping. Purely visual.

## Heroic proportions: broad chest and shoulders, narrow waist, legs a
## little short, slightly larger head, hands and feet.
const HIP_HEIGHT := 0.93
const UPPER_ARM := 0.31
const FOREARM := 0.29
const THIGH := 0.41
const SHIN := 0.405
const ANKLE := 0.094
const LEG_GIRTH := 1.12
const ARM_GIRTH := 1.12
const HEAD_SCALE := 1.14
const HAND_SCALE := 1.28
const FOOT_SCALE := 1.12
const PAULDRON_SCALE := 1.22
const TORSO_SCALE := Vector3(1.12, 1.0, 1.04)
const GRIP_SPACING := 0.115     # distance between the hands along the grip
const SHOULDER := Vector3(0.215, 0.37, 0.0)  # in torso space
const HIP := Vector3(0.1, -0.05, 0.0)        # in pelvis space
const FRONT := -PI * 0.5                     # lathe angle facing -Z (forward)

var team_color := Color(0.3, 0.5, 0.95)
var parts: Array[MeshInstance3D] = []

var pelvis: Node3D
var torso: Node3D
var head: Node3D
## Tabard: two flaps [left, right] in front and one panel behind, swung by the thighs.
var _flap_front := [null, null]
var _flap_back: Node3D
var _thigh_ang := [0.0, 0.0]
var _cloth_lean := 0.0
var _cloth_speed := 0.0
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
var _team_dark: Material
var _gold: Material
var _leather: Material
var _black: Material


func build(team: Color) -> void:
	team_color = team
	_steel = Mats.steel(Color(0.7, 0.71, 0.73))
	_steel_dark = Mats.steel(Color(0.44, 0.45, 0.47), 0.5)
	_mail = Mats.mail()
	_team = Mats.cloth(team)
	_team_dark = Mats.cloth(team.darkened(0.35))
	_gold = Mats.gold()
	_leather = Mats.leather(Color(0.36, 0.22, 0.13))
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

func _l(values: Array, sides := 32) -> ArrayMesh:
	return Shapes.lathe(Shapes.prof(values), sides)

## Shell (partial lathe with thickness) centred on angle `mid`, spanning `span`.
func _sh(values: Array, mid: float, span: float, thick := 0.008, segs := 32) -> ArrayMesh:
	return Shapes.shell(Shapes.prof(values), mid - span * 0.5, mid + span * 0.5, segs, thick)

## Curved sheet hanging along -Y from its top edge, bulging towards -Z (its
## front), with real thickness so it reads as plate or heavy cloth.
static func _sheet(w_top: float, w_bot: float, length: float, curve: float, thick: float) -> ArrayMesh:
	var key := "sheet:%f:%f:%f:%f:%f" % [w_top, w_bot, length, curve, thick]
	if Shapes._cache.has(key):
		return Shapes._cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := 12
	var rows := 10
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
	# Mail skirt (shows between the tabard flaps), then the belt.
	_part(pelvis, _l([0.2, -0.3, 0.19, -0.2, 0.178, -0.05, 0.17, 0.08, 0.165, 0.2], 48), _mail, Vector3.ZERO, Vector3(1.08, 1, 0.86))
	# Steel fauld lames on the hips under the belt.
	for i in 2:
		var y := -0.0 - i * 0.06
		var r := 0.192 + i * 0.012
		_part(pelvis, _l([r + 0.014, y - 0.07, r + 0.004, y - 0.02, r, y], 48), _steel if i == 0 else _steel_dark, Vector3.ZERO, Vector3(1.06, 1, 0.9))
		_part(pelvis, _l([r + 0.017, y - 0.078, r + 0.017, y - 0.066], 48), _gold, Vector3.ZERO, Vector3(1.06, 1, 0.9))
	# Belt with a gilded buckle and a pouch.
	_part(pelvis, _l([0.188, 0.02, 0.196, 0.035, 0.196, 0.075, 0.188, 0.09], 48), _leather, Vector3.ZERO, Vector3(1.08, 1, 0.9))
	_part(pelvis, _l([0.0, -0.012, 0.035, -0.008, 0.04, 0.0, 0.035, 0.008, 0.0, 0.012], 20), _gold, Vector3(0, 0.055, -0.18), Vector3(1, 1, 0.8), Vector3(PI * 0.5, 0, 0))
	_part(pelvis, _l([0.0, -0.01, 0.02, -0.006, 0.022, 0.0, 0.02, 0.006, 0.0, 0.01], 16), _steel_dark, Vector3(0, 0.055, -0.19), Vector3(1, 1, 0.6), Vector3(PI * 0.5, 0, 0))
	_part(pelvis, _l([0.0, -0.06, 0.045, -0.05, 0.05, 0.0, 0.045, 0.03, 0.0, 0.04], 20), _leather, Vector3(0.19, -0.0, 0.07), Vector3(0.6, 1, 1))
	# Tabard: two flaps in front, one wide panel behind, knee length, gilded hems.
	for s in 2:
		var sx := -1.0 if s == 0 else 1.0
		var front := _node(pelvis)
		front.position = Vector3(0.085 * sx, 0.04, -0.175)
		_flap(front, 0.185, sx, true)
		_flap_front[s] = front
	_flap_back = _node(pelvis)
	_flap_back.position = Vector3(0, 0.04, 0.165)
	_flap_back.rotation.y = PI
	_flap(_flap_back, 0.36, 0.0, false)

## One tabard panel of width w; sx is the side of its outer edge (0: both edges).
func _flap(n: Node3D, w: float, sx: float, split: bool) -> void:
	var length := 0.5
	_part(n, _sheet(w, w + 0.03, length, 0.018 if split else 0.045, 0.014), _team)
	_part(n, _sheet(w + 0.034, w + 0.034, 0.035, 0.018 if split else 0.045, 0.018), _gold, Vector3(0, -length + 0.03, 0))
	for e in ([sx] if split else [-1.0, 1.0]):
		_part(n, _sheet(0.018, 0.018, length - 0.02, 0.0, 0.018), _gold, Vector3(e * (w * 0.5 + 0.004), 0, -0.004), Vector3.ONE, Vector3(0, 0, -0.03 * e))
	if split:
		# A gilded inner hem where the front flaps meet.
		_part(n, _sheet(0.012, 0.012, length - 0.04, 0.0, 0.016), _gold, Vector3(-sx * (w * 0.5 - 0.01), -0.01, -0.006))

func _build_torso() -> void:
	var sc := Vector3(1.16, 1, 0.84)
	# Breast and back as one V-shaped shell: narrow waist, deep chest.
	_part(torso, _l([0.15, -0.04, 0.158, 0.04, 0.178, 0.13, 0.198, 0.22, 0.205, 0.29, 0.198, 0.35, 0.17, 0.405, 0.12, 0.44, 0.088, 0.455], 64), _steel, Vector3.ZERO, sc)
	# Medial ridge down the front.
	_part(torso, _l([0.0, 0.0, 0.009, 0.04, 0.009, 0.3, 0.0, 0.36], 10), _steel, Vector3(0, 0.06, -0.168), Vector3(1, 1, 0.7))
	# Gilded heraldic cross raised on the breastplate.
	_part(torso, _sh([0.198, 0.19, 0.204, 0.22, 0.211, 0.29, 0.204, 0.35, 0.19, 0.38], FRONT, 0.3, 0.008, 12), _gold, Vector3.ZERO, sc)
	_part(torso, _sh([0.206, 0.252, 0.212, 0.29, 0.208, 0.322], FRONT, 1.0, 0.008, 24), _gold, Vector3.ZERO, sc)
	# Plackart over the belly: a front shell with a gilded upper edge.
	_part(torso, _sh([0.16, -0.045, 0.166, 0.03, 0.18, 0.12, 0.186, 0.17], FRONT, 2.6, 0.01, 40), _steel_dark, Vector3.ZERO, sc)
	_part(torso, _sh([0.186, 0.162, 0.19, 0.172, 0.186, 0.182], FRONT, 2.6, 0.008, 40), _gold, Vector3.ZERO, sc)
	# Gilded neckline.
	_part(torso, _l([0.092, 0.44, 0.104, 0.452, 0.094, 0.466], 40), _gold, Vector3.ZERO, Vector3(1.1, 1, 0.94))
	# Gorget: two lames.
	_part(torso, _l([0.15, 0.4, 0.13, 0.45, 0.1, 0.48], 48), _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	_part(torso, _l([0.112, 0.46, 0.092, 0.5, 0.08, 0.53], 40), _steel, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	_part(torso, _l([0.114, 0.455, 0.116, 0.465], 40), _gold, Vector3.ZERO, Vector3(1.05, 1, 0.95))
	for s in 2:
		_pauldron(s)

## Big layered pauldron: a domed cap over the shoulder and three lames down
## the arm, each with a gilded edge, a raised ridge and rivets.
func _pauldron(s: int) -> void:
	var sx := -1.0 if s == 0 else 1.0
	var p := _node(torso)
	p.position = Vector3((SHOULDER.x + 0.02) * sx, SHOULDER.y + 0.035, 0)
	# Local +Y tilts outwards over the shoulder; the shells open towards the neck.
	p.rotation = Vector3(0, 0.0 if s == 1 else PI, -0.55)
	p.scale = Vector3.ONE * PAULDRON_SCALE
	var out := 0.0          # lathe angle facing local +X (outwards)
	_part(p, _l([0.15, -0.05, 0.152, -0.01, 0.138, 0.04, 0.1, 0.085, 0.05, 0.108, 0.0, 0.115], 56), _steel, Vector3.ZERO, Vector3(1, 0.85, 1.12))
	_part(p, _l([0.156, -0.058, 0.159, -0.05, 0.156, -0.042], 56), _gold, Vector3.ZERO, Vector3(1, 0.85, 1.12))
	# Raised ridge across the cap.
	_part(p, _sh([0.12, 0.066, 0.124, 0.075, 0.118, 0.084], out, 4.0, 0.012, 40), _steel_dark, Vector3.ZERO, Vector3(1, 0.85, 1.12))
	for i in 3:
		var y := -0.055 - i * 0.038
		var r := 0.15 - i * 0.008
		var span := 3.6 - i * 0.35
		_part(p, _sh([r, y - 0.05, r + 0.006, y - 0.03, r - 0.002, y], out, span, 0.01, 40), _steel_dark if i % 2 == 0 else _steel, Vector3(0.006 * (i + 1), 0, 0), Vector3(1, 1, 1.1))
		_part(p, _sh([r + 0.004, y - 0.054, r + 0.008, y - 0.047, r + 0.004, y - 0.04], out, span, 0.008, 40), _gold, Vector3(0.006 * (i + 1), 0, 0), Vector3(1, 1, 1.1))
	for k in 5:
		var a := -0.9 + k * 0.45
		_part(p, _l([0.0, 0.0, 0.011, 0.004, 0.0, 0.01], 10), _gold, Vector3(cos(a) * 0.152, -0.028, sin(a) * 0.152 * 1.12), Vector3.ONE, Vector3(0, -a, -PI * 0.5))

func _build_head() -> void:
	# Armet: rounded skull, a visor in two parts with an eye slit, breaths,
	# gilded edges, a crest over the top and a plume in team colours.
	var sc := Vector3(1, 1, 1.1)
	_part(head, _l([0.112, -0.02, 0.124, 0.04, 0.131, 0.12, 0.127, 0.19, 0.108, 0.245, 0.068, 0.28, 0.0, 0.292], 56), _steel, Vector3.ZERO, sc)
	# Dark eye slit band behind the visor gap.
	_part(head, _sh([0.133, 0.118, 0.134, 0.14], FRONT, 2.2, 0.01, 32), _black, Vector3.ZERO, sc)
	# Upper visor, gilded lower edge.
	_part(head, _sh([0.143, 0.14, 0.148, 0.165, 0.14, 0.2, 0.122, 0.228], FRONT, 2.4, 0.01, 40), _steel, Vector3.ZERO, sc)
	_part(head, _sh([0.146, 0.138, 0.149, 0.144, 0.146, 0.15], FRONT, 2.4, 0.008, 40), _gold, Vector3.ZERO, sc)
	# Bevor (lower visor) up to the slit, with breaths on the right.
	_part(head, _sh([0.1, -0.04, 0.128, -0.005, 0.145, 0.05, 0.146, 0.116], FRONT, 2.7, 0.012, 40), _steel_dark, Vector3.ZERO, sc)
	_part(head, _sh([0.146, 0.11, 0.149, 0.116, 0.146, 0.122], FRONT, 2.7, 0.008, 40), _gold, Vector3.ZERO, sc)
	for i in 6:
		var ang := FRONT + 0.25 + 0.13 * (i % 3)
		var y := 0.05 + 0.028 * (i / 3)
		_part(head, _l([0.0, 0.0, 0.006, 0.002, 0.0, 0.012], 8), _black, Vector3(cos(ang) * 0.147, y, sin(ang) * 0.147 * 1.1), Vector3.ONE, Vector3(PI * 0.5, -ang - PI * 0.5, 0))
	# Visor pivots.
	for sx in [-1.0, 1.0]:
		_part(head, _l([0.0, -0.008, 0.018, -0.004, 0.02, 0.0, 0.018, 0.004, 0.0, 0.008], 16), _gold, Vector3(0.132 * sx, 0.14, 0.01), Vector3.ONE, Vector3(0, 0, PI * 0.5))
	# Crest: a gilded comb over the skull from brow to nape.
	var crest := _node(head)
	crest.position = Vector3(0, 0.15, 0.0)
	crest.rotation = Vector3(0, 0, PI * 0.5)
	_part(crest, Shapes.shell(Shapes.prof([0.142, -0.008, 0.154, -0.004, 0.157, 0.0, 0.154, 0.004, 0.142, 0.008]), -1.2, 1.75, 40, 0.006), _gold, Vector3.ZERO, Vector3(1, 1, 1.1))
	# Plume sweeping back from a gilded socket.
	var plume := _node(head)
	plume.position = Vector3(0, 0.27, 0.05)
	_part(plume, _l([0.022, 0.0, 0.026, 0.03, 0.016, 0.05], 16), _gold)
	for i in 9:
		var a := 0.25 + i * 0.16
		var len := 0.26 - absf(i - 4) * 0.02
		_part(plume, _l([0.0, 0.0, 0.03, 0.06, 0.028, len * 0.7, 0.0, len], 14), _team if i % 2 == 0 else _team_dark,
			Vector3(0, 0.035, 0.0), Vector3(0.38, 1, 1), Vector3(a, 0, 0))

func _build_arm(s: int) -> void:
	var sx := -1.0 if s == 0 else 1.0
	var up_bone := _node(self)
	var up := _holder(up_bone, Vector3(ARM_GIRTH, 1, ARM_GIRTH))
	_part(up, _l([0.054, 0.0, 0.06, 0.08, 0.056, 0.2, 0.05, 0.3], 32), _steel)
	_part(up, _l([0.061, 0.07, 0.063, 0.08, 0.061, 0.09], 32), _gold)
	_part(up, _l([0.0575, 0.18, 0.059, 0.19, 0.0575, 0.2], 32), _steel_dark)
	# Couter: cup with a fan-shaped wing on the outside.
	_part(up, _l([0.0, -0.06, 0.045, -0.045, 0.062, 0.0, 0.052, 0.04, 0.0, 0.056], 32), _steel_dark, Vector3(0, UPPER_ARM, 0.0))
	_part(up, _l([0.0, -0.01, 0.06, -0.006, 0.066, 0.0, 0.0, 0.01], 32), _steel, Vector3(0.05 * sx, UPPER_ARM, 0.01), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	_part(up, _l([0.067, -0.004, 0.068, 0.0, 0.067, 0.004], 32), _gold, Vector3(0.05 * sx, UPPER_ARM, 0.01), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	_upper[s] = up_bone
	var fore_bone := _node(self)
	var fore := _holder(fore_bone, Vector3(ARM_GIRTH, 1, ARM_GIRTH))
	_part(fore, _l([0.05, 0.03, 0.054, 0.1, 0.047, 0.21, 0.042, 0.25], 32), _steel)
	# Big flared gauntlet cuff with a gilded rim.
	_part(fore, _l([0.043, 0.2, 0.05, 0.24, 0.074, 0.29, 0.078, 0.31], 32), _steel_dark)
	_part(fore, _l([0.077, 0.302, 0.08, 0.31, 0.077, 0.318], 32), _gold)
	_fore[s] = fore_bone
	# Fist closed round the grip (grip runs along local Y), knuckle plates.
	var g_bone := _node(self)
	var g := _holder(g_bone, Vector3.ONE * HAND_SCALE)
	_part(g, _l([0.03, -0.045, 0.043, -0.035, 0.046, 0.0, 0.043, 0.035, 0.03, 0.045], 24), _steel_dark, Vector3.ZERO, Vector3(1.05, 1, 1.15))
	_part(g, _l([0.0, -0.042, 0.02, -0.032, 0.023, 0.032, 0.0, 0.042], 16), _steel, Vector3(0, 0, -0.045), Vector3(1.4, 1, 0.6))
	_part(g, _l([0.0, -0.035, 0.012, -0.03, 0.013, 0.03, 0.0, 0.035], 12), _gold, Vector3(0, 0, -0.058), Vector3(1.2, 1, 0.4))
	_glove[s] = g_bone

func _build_leg(s: int) -> void:
	var sx := -1.0 if s == 0 else 1.0
	var th_bone := _node(self)
	var th := _holder(th_bone, Vector3(LEG_GIRTH, THIGH / 0.46, LEG_GIRTH))
	_part(th, _l([0.08, 0.0, 0.092, 0.06, 0.088, 0.22, 0.072, 0.4, 0.064, 0.45], 36), _steel)
	_part(th, _l([0.0905, 0.12, 0.093, 0.13, 0.0905, 0.14], 36), _gold)
	# Poleyn: knee cup with a side wing and a gilded rim.
	_part(th, _l([0.0, -0.065, 0.05, -0.05, 0.07, 0.0, 0.06, 0.045, 0.0, 0.06], 32), _steel_dark, Vector3(0, 0.46, -0.02), Vector3(1, 1, 1.1))
	_part(th, _l([0.0, -0.01, 0.062, -0.006, 0.068, 0.0, 0.0, 0.01], 32), _steel, Vector3(0.056 * sx, 0.46, -0.01), Vector3(1, 1, 1.2), Vector3(0, 0, PI * 0.5))
	_part(th, _l([0.069, -0.004, 0.07, 0.0, 0.069, 0.004], 32), _gold, Vector3(0.056 * sx, 0.46, -0.01), Vector3(1, 1, 1.2), Vector3(0, 0, PI * 0.5))
	_thigh[s] = th_bone
	var sh_bone := _node(self)
	var sh := _holder(sh_bone, Vector3(LEG_GIRTH, SHIN / 0.45, LEG_GIRTH))
	_part(sh, _l([0.058, 0.03, 0.068, 0.12, 0.062, 0.25, 0.048, 0.4, 0.05, 0.45], 36), _steel)
	_part(sh, _l([0.05, 0.03, 0.06, 0.05, 0.064, 0.07], 36), _steel_dark)
	_part(sh, _l([0.0645, 0.068, 0.066, 0.074, 0.0645, 0.08], 36), _gold)
	_shin[s] = sh_bone
	# Sabaton: ankle cup and laminated plates down to a rounded toe, leather sole.
	var f_bone := _node(self)
	var f := _holder(f_bone, Vector3.ONE * FOOT_SCALE)
	_part(f, _l([0.0, -0.05, 0.052, -0.035, 0.058, 0.0, 0.052, 0.035, 0.0, 0.05], 24), _steel_dark, Vector3(0, -0.01, 0.01), Vector3(1, 0.9, 1.1))
	var shoe := _l([0.0, -0.075, 0.04, -0.07, 0.052, -0.035, 0.055, 0.0, 0.049, 0.006, 0.053, 0.03, 0.047, 0.036, 0.049, 0.06, 0.042, 0.066, 0.044, 0.09, 0.034, 0.13, 0.018, 0.165, 0.0, 0.175], 32)
	_part(f, shoe, _steel, Vector3(0, -0.085 + 0.034, -0.045), Vector3(1.0, 1.0, 0.64), Vector3(-PI * 0.5, 0, 0))
	_part(f, _l([0.0, -0.08, 0.052, -0.07, 0.054, 0.13, 0.0, 0.18], 24), _leather, Vector3(0, -0.085 + 0.006, -0.045), Vector3(1.0, 1.0, 0.12), Vector3(-PI * 0.5, 0, 0))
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
		_swing_flaps(s, hip, r[0])
	_flap_back.rotation.x = clampf(maxf(maxf(-_thigh_ang[0], -_thigh_ang[1]), 0.0) * 0.8 + 0.04 + _cloth_speed * 0.06 - _cloth_lean * 0.2, -0.05, 1.0)
	return reached

## Tabard flaps hang from the pelvis and are pushed by the thigh: a front
## flap rises when its leg goes forward, the back panel when either goes back.
func _swing_flaps(s: int, hip: Vector3, knee: Vector3) -> void:
	var d := pelvis.basis.inverse() * (knee - hip).normalized()
	var ang := atan2(-d.z, -d.y)           # > 0 when the thigh points forward
	var base := 0.04 + _cloth_speed * 0.03
	_thigh_ang[s] = ang
	var front: Node3D = _flap_front[s]
	front.rotation.x = clampf(maxf(ang, 0.0) * 0.95 + base + _cloth_lean * 0.25, -0.05, 1.2)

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

## Body lean and speed for the tabard (flaps are swung in solve()).
func cloth(lean: float, _swing: float, speed: float, _t: float) -> void:
	_cloth_lean = lean
	_cloth_speed = speed

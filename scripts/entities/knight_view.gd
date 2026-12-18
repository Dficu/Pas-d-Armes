class_name KnightView
extends Node3D
## Displays one KnightState with placeholder chibi geometry built in code.
## Never changes the simulation: it only reads state and reacts to events.

const STEEL := Color(0.64, 0.71, 0.84)
const DARK := Color(0.25, 0.24, 0.30)

var team_color := Color(0.3, 0.5, 0.95)
var display_name := "P1"

var _body: Node3D          # squash / bob / lean
var _hand: Node3D
var _yaw: Node3D
var _pitch: Node3D
var _blade_mat: StandardMaterial3D
var _flash_mat: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []
var _telegraph: MeshInstance3D
var _telegraph_mat: StandardMaterial3D
var _telegraph_meshes := {}
var _shield: MeshInstance3D
var _shield_mat: StandardMaterial3D
var _label: Label3D
var _info: Label3D

var _prev_pos := Vector2.ZERO
var _cur_pos := Vector2.ZERO
var _prev_facing := 0.0
var _cur_facing := 0.0
var _walk_phase := 0.0
var _flash := 0.0
var _shake := 0.0
var _state: KnightState
var _trail_cd := 0.0

var vfx: Vfx


func _ready() -> void:
	_build()

func _build() -> void:
	_body = Node3D.new()
	add_child(_body)
	_knight_rig = Node3D.new()
	_body.add_child(_knight_rig)
	_dummy_rig = Node3D.new()
	_body.add_child(_dummy_rig)
	_build_knight(_knight_rig)
	_build_dummy(_dummy_rig)

	# Sword: hand -> yaw -> pitch -> blade along +Y.
	_hand = Node3D.new()
	_knight_rig.add_child(_hand)
	_yaw = Node3D.new()
	_hand.add_child(_yaw)
	_pitch = Node3D.new()
	_yaw.add_child(_pitch)
	_blade_mat = Mats.blade()
	var gold := Mats.gold()
	var leather := Mats.leather(Color(0.55, 0.4, 0.3))
	_part(_pitch, Toon.box(Vector3(0.07, 0.66, 0.022)), _blade_mat, Vector3(0, 0.45, 0))
	_part(_pitch, Toon.box(Vector3(0.05, 0.08, 0.02)), _blade_mat, Vector3(0, 0.80, 0), Vector3(0.7, 1, 1), Vector3(0, 0, PI * 0.25))
	_part(_pitch, Toon.box(Vector3(0.018, 0.5, 0.026)), Mats.steel(Color(0.6, 0.63, 0.7), 0.35), Vector3(0, 0.4, 0))
	_part(_pitch, Toon.box(Vector3(0.26, 0.04, 0.05)), gold, Vector3(0, 0.11, 0))
	_part(_pitch, Toon.cylinder(0.022, 0.15, 8), leather, Vector3(0, 0.02, 0))
	_part(_pitch, Toon.sphere(0.035), gold, Vector3(0, -0.07, 0))
	_part(_hand, Toon.sphere(0.065), Mats.steel(STEEL_DARK, 0.38), Vector3.ZERO, Vector3(1, 0.9, 1.15))

	_flash_mat = Toon.flat(Color(1, 1, 1, 0))
	for m in _meshes:
		m.material_overlay = _flash_mat

	# Ground telegraph for the attack shape.
	_telegraph_mat = Toon.flat(Color.WHITE, true, true)
	_telegraph = MeshInstance3D.new()
	_telegraph.material_override = _telegraph_mat
	_telegraph.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_telegraph.position.y = 0.03
	_telegraph.visible = false
	add_child(_telegraph)
	for d in CombatConfig.ATTACKS:
		var a: Dictionary = CombatConfig.ATTACKS[d]
		match a["shape"]:
			"arc":
				var left: bool = d == CombatConfig.Dir.LEFT
				_telegraph_meshes[d] = Toon.sector_mesh(a["range"], a["arc_deg"], 1.0 if left else 0.25, 0.25 if left else 1.0, 0.25)
			_:
				_telegraph_meshes[d] = Toon.strip_mesh(0.2, a["range"], a["half_width"])

	# Block shield (half disc on the guarded side).
	_shield_mat = Toon.flat(Color.WHITE, true, true)
	_shield = MeshInstance3D.new()
	_shield.mesh = Toon.half_disc(0.5)
	_shield.material_override = _shield_mat
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	add_child(_shield)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 10
	_label.pixel_size = 0.0045
	_label.position = Vector3(0, 1.55, 0)
	_label.modulate = team_color.lightened(0.35)
	_label.text = display_name
	add_child(_label)

	_info = Label3D.new()
	_info.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_info.no_depth_test = true
	_info.font_size = 34
	_info.outline_size = 10
	_info.pixel_size = 0.0045
	_info.position = Vector3(0, 2.0, 0)
	add_child(_info)

## Called every simulation tick.
func sync_from(k: KnightState, snap := false) -> void:
	_state = k
	_prev_pos = k.pos if snap else _cur_pos
	_prev_facing = k.facing if snap else _cur_facing
	_cur_pos = k.pos
	_cur_facing = k.facing
	if not snap:
		_walk_phase += (_cur_pos - _prev_pos).length() * 9.0

func flash(strength := 1.0) -> void:
	_flash = maxf(_flash, strength)

func shake(amount := 1.0) -> void:
	_shake = maxf(_shake, amount)

func _process(delta: float) -> void:
	if _state == null:
		return
	var k := _state
	var f := Engine.get_physics_interpolation_fraction()
	var p := _prev_pos.lerp(_cur_pos, f)
	var face := lerp_angle(_prev_facing, _cur_facing, f)
	position = Vector3(p.x, 0, p.y)
	var fwd := Vector2(cos(face), sin(face))
	rotation.y = atan2(-fwd.x, -fwd.y)

	_flash = maxf(0.0, _flash - delta * 7.0)
	_flash_mat.albedo_color.a = _flash * 0.85
	_shake = maxf(0.0, _shake - delta * (2.0 if k.is_dummy else 6.0))

	_knight_rig.visible = not k.is_dummy
	_dummy_rig.visible = k.is_dummy
	_animate_body(k)
	_animate_sword(k)
	_update_telegraph(k)
	_update_shield(k)

	if k.is_dummy:
		_info.visible = k.last_hit_dir >= 0
		if k.last_hit_dir >= 0:
			_info.text = "%s  from %s  (#%d)" % [CombatConfig.ATTACKS[k.last_hit_dir]["name"], k.last_hit_side, k.hits_taken]
			_info.modulate = CombatConfig.DIR_COLORS[k.last_hit_dir]
	else:
		_info.visible = k.state == KnightState.S.STAGGER and k.stagger_kind != KnightState.Stagger.HIT
		match k.stagger_kind:
			KnightState.Stagger.PARRIED: _info.text = "PARRIED!"
			KnightState.Stagger.GUARD_BREAK: _info.text = "GUARD BREAK!"
			KnightState.Stagger.WHIFF: _info.text = "missed parry"
		_info.modulate = Color(1, 0.9, 0.4)

	if k.state == KnightState.S.ROLL and vfx != null:
		_trail_cd -= delta
		if _trail_cd <= 0.0:
			_trail_cd = 0.03
			vfx.ghost(global_position, team_color)

func _progress(k: KnightState) -> float:
	return clampf(float(k.state_tick) / maxf(1.0, k.state_len), 0.0, 1.0)

func _animate_body(k: KnightState) -> void:
	var sc := Vector3.ONE
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var t := _progress(k)
	match k.state:
		KnightState.S.IDLE:
			off.y = absf(sin(_walk_phase)) * 0.06
			rot.z = sin(_walk_phase) * 0.06
			if k.blocking:
				sc = Vector3(1.05, 0.95, 1.05)
		KnightState.S.WINDUP:
			var e := ease(t, 0.4)
			sc = Vector3(1.0 + 0.14 * e, 1.0 - 0.14 * e, 1.0 + 0.14 * e)
			rot.x = -0.12 * e
		KnightState.S.ACTIVE:
			sc = Vector3(0.9, 1.14, 0.9).lerp(Vector3.ONE, t)
			rot.x = 0.22
		KnightState.S.RECOVERY:
			# Exaggerated braking: overshoot forward, then settle.
			var w := sin(t * PI) * (1.0 - t)
			rot.x = 0.22 * (1.0 - t) + 0.15 * w
			sc = Vector3(1.0 + 0.05 * w, 1.0 - 0.05 * w, 1.0 + 0.05 * w)
		KnightState.S.ROLL:
			sc = Vector3(1.25, 0.55, 1.25)
			off.y = sin(t * PI) * 0.12
		KnightState.S.DASH:
			sc = Vector3(0.9, 0.95, 1.2)
			rot.x = 0.3
		KnightState.S.STAGGER:
			rot.x = -0.3 * (1.0 - t)
			rot.z = sin(k.state_tick * 0.8) * 0.08 * (1.0 - t)
			if k.stagger_kind == KnightState.Stagger.GUARD_BREAK or k.stagger_kind == KnightState.Stagger.PARRIED:
				sc = Vector3(1.08, 0.9, 1.08)
		KnightState.S.PARRY_STANCE:
			sc = Vector3(1.06, 0.95, 1.06)
		KnightState.S.DEAD:
			rot.z = lerpf(0.0, PI * 0.5, clampf(k.state_tick / 20.0, 0.0, 1.0))
			off.y = 0.15 * clampf(k.state_tick / 20.0, 0.0, 1.0)
	if k.is_dummy:
		# Training dummy rocks on its post when struck.
		var w := sin(Time.get_ticks_msec() * 0.025) * 0.3 * _shake
		rot = Vector3(w, 0, w * 0.4)
		off = Vector3.ZERO
		sc = Vector3.ONE
	elif _shake > 0.0:
		off.x += sin(Time.get_ticks_msec() * 0.09) * 0.06 * _shake
	_body.scale = sc
	_body.position = off
	_body.rotation = rot

# Sword pose: [hand position, yaw degrees, pitch degrees]
const READY := [Vector3(0.28, 0.42, -0.05), -15.0, -45.0]
const STAGGER_POSE := [Vector3(0.3, 0.32, 0.05), -35.0, 25.0]
const WINDUP_POSES := {
	0: [Vector3(0.15, 0.9, 0.12), 0.0, 40.0],
	1: [Vector3(-0.32, 0.5, 0.05), 110.0, -80.0],
	2: [Vector3(0.36, 0.5, 0.05), -110.0, -80.0],
	3: [Vector3(0.25, 0.45, 0.28), 0.0, -90.0],
}
const END_POSES := {
	0: [Vector3(0.1, 0.38, -0.3), 0.0, -130.0],
	1: [Vector3(0.32, 0.45, -0.1), -100.0, -80.0],
	2: [Vector3(-0.32, 0.45, -0.1), 100.0, -80.0],
	3: [Vector3(0.12, 0.45, -0.5), 0.0, -90.0],
}
const BLOCK_POSES := {
	0: [Vector3(0.0, 1.0, -0.15), 90.0, -90.0],
	1: [Vector3(-0.32, 0.5, -0.22), 0.0, -8.0],
	2: [Vector3(0.32, 0.5, -0.22), 0.0, -8.0],
	3: [Vector3(0.0, 0.42, -0.32), 0.0, 0.0],
}
const PARRY_POSE := [Vector3(0.0, 0.7, -0.28), 0.0, -20.0]

func _pose(p: Array) -> void:
	_hand.position = p[0]
	_yaw.rotation_degrees.y = p[1]
	_pitch.rotation_degrees.x = p[2]

func _blend(a: Array, b: Array, t: float) -> Array:
	return [(a[0] as Vector3).lerp(b[0], t), lerpf(a[1], b[1], t), lerpf(a[2], b[2], t)]

func _animate_sword(k: KnightState) -> void:
	var t := _progress(k)
	var glow := 0.0
	var glow_col := Color.WHITE
	match k.state:
		KnightState.S.WINDUP:
			var p: Array = _blend(READY, WINDUP_POSES[k.attack_dir], ease(t, 0.35))
			if t > 0.8:
				p[0] += Vector3(sin(k.state_tick * 2.1), 0, 0) * 0.01
			_pose(p)
			glow = 0.5 + 1.5 * t
			glow_col = CombatConfig.DIR_COLORS[k.attack_dir]
		KnightState.S.ACTIVE:
			_pose(_blend(WINDUP_POSES[k.attack_dir], END_POSES[k.attack_dir], ease(t, 0.3)))
			glow = 3.0
			glow_col = CombatConfig.DIR_COLORS[k.attack_dir]
		KnightState.S.RECOVERY:
			if k.attack_dir >= 0:
				_pose(_blend(END_POSES[k.attack_dir], READY, ease(t, 2.2)))
		KnightState.S.STAGGER:
			_pose(STAGGER_POSE)
		KnightState.S.PARRY_STANCE:
			_pose(PARRY_POSE)
			glow = 2.0
			glow_col = Color(1, 0.95, 0.6)
		_:
			if k.blocking:
				_pose(BLOCK_POSES[k.block_dir])
				glow = 0.8
				glow_col = CombatConfig.DIR_COLORS[k.block_dir]
			else:
				_pose(READY)
	_blade_mat.emission_enabled = glow > 0.0
	_blade_mat.emission = glow_col
	_blade_mat.emission_energy_multiplier = glow

func _update_telegraph(k: KnightState) -> void:
	var show := k.state == KnightState.S.WINDUP or k.state == KnightState.S.ACTIVE
	_telegraph.visible = show and k.attack_dir >= 0
	if not _telegraph.visible:
		# Faint preview of the shape while the player is choosing a gesture.
		if _pv_kind == "attack" and _pv_dir >= 0 and k.state == KnightState.S.IDLE:
			_telegraph.visible = true
			_telegraph.mesh = _telegraph_meshes[_pv_dir]
			var pc: Color = CombatConfig.DIR_COLORS[_pv_dir]
			pc.a = 0.12
			_telegraph_mat.albedo_color = pc
		return
	_telegraph.mesh = _telegraph_meshes[k.attack_dir]
	var c: Color = CombatConfig.DIR_COLORS[k.attack_dir]
	if k.state == KnightState.S.WINDUP:
		c.a = lerpf(0.18, 0.5, _progress(k))
	else:
		c = c.lerp(Color.WHITE, 0.4)
		c.a = 0.9
	_telegraph_mat.albedo_color = c

func _update_shield(k: KnightState) -> void:
	var parry := k.state == KnightState.S.PARRY_STANCE
	_shield.visible = k.blocking or parry
	if not _shield.visible:
		return
	var c: Color
	var dir := CombatConfig.Dir.THRUST if parry else k.block_dir
	match dir:
		CombatConfig.Dir.UP:
			_shield.position = Vector3(0, 1.2, 0.05)
			_shield.rotation = Vector3(-PI * 0.5, 0, 0)
		CombatConfig.Dir.LEFT:
			_shield.position = Vector3(-0.42, 0.15, -0.05)
			_shield.rotation = Vector3(0, PI * 0.5, 0)
		CombatConfig.Dir.RIGHT:
			_shield.position = Vector3(0.42, 0.15, -0.05)
			_shield.rotation = Vector3(0, PI * 0.5, 0)
		_:
			_shield.position = Vector3(0, 0.15, -0.45)
			_shield.rotation = Vector3.ZERO
	if parry:
		c = Color(1, 0.95, 0.6, 0.75)
		_shield.scale = Vector3.ONE * 1.4
	else:
		c = CombatConfig.DIR_COLORS[k.block_dir]
		c.a = 0.55
		_shield.scale = Vector3.ONE
	_shield_mat.albedo_color = c

# --- Gesture preview (local player only): shows what releasing the button will do ---
var _preview_label: Label3D
var _pv_kind := ""
var _pv_dir := -1

func set_preview(kind: String, dir: int) -> void:
	_pv_kind = kind
	_pv_dir = dir
	if _preview_label == null:
		_preview_label = Label3D.new()
		_preview_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_preview_label.no_depth_test = true
		_preview_label.font_size = 64
		_preview_label.outline_size = 14
		_preview_label.pixel_size = 0.0045
		_preview_label.position = Vector3(0.75, 1.1, 0)
		add_child(_preview_label)
	_preview_label.visible = kind != "" and dir >= 0
	if not _preview_label.visible:
		return
	const ARROWS := ["↑", "←", "→", "↓"]
	var what := ""
	match kind:
		"attack": what = CombatConfig.ATTACKS[dir]["name"]
		"block": what = "Block " + CombatConfig.DIR_NAMES[dir].to_lower()
		"parry": what = "Parry"
	_preview_label.text = ARROWS[dir] + " " + what if kind != "parry" else ("↖ " if dir == CombatConfig.Dir.LEFT else "↗ ") + what
	_preview_label.modulate = CombatConfig.DIR_COLORS[dir] if kind != "parry" else Color(1, 0.95, 0.6)

# --- Models (placeholder geometry, built in code) ---

const STEEL_DARK := Color(0.44, 0.48, 0.60)
const MAIL := Color(0.42, 0.44, 0.50)
var _knight_rig: Node3D
var _dummy_rig: Node3D

func _part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := Toon.add_mesh(parent, mesh, material, pos)
	mi.scale = scl
	mi.rotation = rot
	_meshes.append(mi)
	return mi

func _cone(top: float, bottom: float, height: float, segments := 20) -> CylinderMesh:
	var c := Toon.cylinder(bottom, height, segments)
	c.top_radius = top
	return c

func _build_knight(r: Node3D) -> void:
	var steel := Mats.steel(STEEL)
	var steel_dark := Mats.steel(STEEL_DARK, 0.38)
	var mail := Mats.mail()
	var team := Mats.cloth(team_color)
	var team_dark := Mats.cloth(team_color.darkened(0.35))
	var gold := Mats.gold()
	var leather := Mats.leather()
	var slit := Mats.plain(Color(0.02, 0.02, 0.025), 0.9)

	# Legs: sabatons, greaves, knee cops, mail thighs.
	for x in [-0.1, 0.1]:
		_part(r, Toon.box(Vector3(0.11, 0.06, 0.19)), steel_dark, Vector3(x, 0.03, -0.03))
		_part(r, _cone(0.06, 0.07, 0.17, 12), steel, Vector3(x, 0.14, 0))
		_part(r, Toon.sphere(0.055), steel_dark, Vector3(x, 0.23, -0.035), Vector3(1, 0.8, 1))
		_part(r, Toon.capsule(0.065, 0.18), mail, Vector3(x, 0.27, 0))

	# Mail skirt, belt, breastplate.
	_part(r, _cone(0.19, 0.25, 0.16), mail, Vector3(0, 0.31, 0))
	_part(r, Toon.capsule(0.205, 0.40), steel, Vector3(0, 0.49, 0), Vector3(1.0, 1.0, 0.86))
	_part(r, Toon.cylinder(0.205, 0.045), leather, Vector3(0, 0.37, 0), Vector3(1.0, 1.0, 0.9))
	_part(r, Toon.box(Vector3(0.06, 0.05, 0.03)), gold, Vector3(0, 0.37, -0.19))

	# Tabard (front and back) with a gold cross, and a short cape.
	_part(r, Toon.box(Vector3(0.25, 0.36, 0.025)), team, Vector3(0, 0.40, -0.185))
	_part(r, Toon.box(Vector3(0.25, 0.36, 0.025)), team, Vector3(0, 0.40, 0.18))
	_part(r, Toon.box(Vector3(0.035, 0.15, 0.01)), gold, Vector3(0, 0.45, -0.2))
	_part(r, Toon.box(Vector3(0.11, 0.035, 0.01)), gold, Vector3(0, 0.47, -0.2))
	_part(r, Toon.box(Vector3(0.40, 0.42, 0.025)), team_dark, Vector3(0, 0.44, 0.225), Vector3.ONE, Vector3(0.18, 0, 0))

	# Shoulders: layered pauldrons, rerebraces, off-hand gauntlet.
	for sx in [-1.0, 1.0]:
		_part(r, Toon.sphere(0.15), steel, Vector3(0.25 * sx, 0.66, 0), Vector3(1.15, 0.72, 1.12), Vector3(0, 0, -0.35 * sx))
		_part(r, Toon.cylinder(0.168, 0.035, 24), gold, Vector3(0.262 * sx, 0.625, 0), Vector3(1.0, 1.0, 0.98), Vector3(0, 0, -0.35 * sx))
		_part(r, Toon.sphere(0.12), steel_dark, Vector3(0.28 * sx, 0.57, 0), Vector3(1.05, 0.6, 1.0), Vector3(0, 0, -0.45 * sx))
		_part(r, Toon.sphere(0.04), gold, Vector3(0.3 * sx, 0.735, 0))
		_part(r, Toon.capsule(0.055, 0.18), steel, Vector3(0.28 * sx, 0.48, -0.02))
	_part(r, Toon.sphere(0.065), steel_dark, Vector3(-0.27, 0.40, -0.05), Vector3(1, 0.9, 1.15))
	_part(r, _cone(0.05, 0.065, 0.06, 12), steel_dark, Vector3(-0.27, 0.45, -0.04))

	# Gorget and great helm: about half of the knight's height.
	_part(r, _cone(0.12, 0.16, 0.07), steel_dark, Vector3(0, 0.68, 0))
	_part(r, Toon.cylinder(0.255, 0.30), steel, Vector3(0, 0.85, 0))
	_part(r, Toon.sphere(0.255), steel, Vector3(0, 0.99, 0), Vector3(1, 0.55, 1))
	_part(r, Toon.cylinder(0.262, 0.035), gold, Vector3(0, 0.715, 0))
	_part(r, Toon.cylinder(0.262, 0.03), steel_dark, Vector3(0, 0.95, 0))
	# Visor: eye slit, nasal cross and breathing holes (shows where the knight faces).
	_part(r, Toon.box(Vector3(0.34, 0.035, 0.05)), slit, Vector3(0, 0.88, -0.24))
	_part(r, Toon.box(Vector3(0.045, 0.23, 0.03)), gold, Vector3(0, 0.83, -0.255))
	for i in 3:
		_part(r, Toon.box(Vector3(0.025, 0.025, 0.04)), slit, Vector3(0.08 + 0.045 * i, 0.79, -0.24))
	# Crest plume.
	_part(r, Toon.sphere(0.1), team, Vector3(0, 1.12, 0.03), Vector3(0.45, 0.75, 1.5))
	_part(r, Toon.sphere(0.07), team_dark, Vector3(0, 1.08, 0.17), Vector3(0.45, 0.8, 1.2))

func _build_dummy(r: Node3D) -> void:
	var wood := Mats.painted_tex("bark_brown_02", Color(0.6, 0.4, 0.24), 3.0)
	var straw := Mats.painted_tex("withered_grass", Color(1.0, 0.76, 0.3), 4.0, 1, 1.5, {"sat": 1.4})
	var sack := Mats.painted(Color(0.82, 0.66, 0.46), {"grad": 0.35, "noise": 0.2})
	var rope := Mats.leather(Color(0.6, 0.48, 0.34))
	var paint := Mats.plain(Color(0.62, 0.1, 0.08), 0.7)
	# Base cross and post.
	_part(r, Toon.box(Vector3(0.7, 0.07, 0.12)), wood, Vector3(0, 0.035, 0))
	_part(r, Toon.box(Vector3(0.12, 0.07, 0.7)), wood, Vector3(0, 0.035, 0))
	_part(r, Toon.cylinder(0.05, 0.5, 10), wood, Vector3(0, 0.28, 0))
	# Straw body with rope bands, crossbar arms.
	_part(r, Toon.capsule(0.21, 0.48), straw, Vector3(0, 0.55, 0), Vector3(1, 1, 0.85))
	for y in [0.42, 0.66]:
		_part(r, Toon.cylinder(0.205, 0.03), rope, Vector3(0, y, 0), Vector3(1, 1, 0.85))
	_part(r, Toon.box(Vector3(0.8, 0.06, 0.06)), wood, Vector3(0, 0.62, 0))
	for sx in [-1.0, 1.0]:
		_part(r, Toon.sphere(0.07), straw, Vector3(0.42 * sx, 0.62, 0), Vector3(1.3, 0.8, 0.8))
	# Target painted on the chest (front), sack head with a painted face.
	_part(r, Toon.cylinder(0.11, 0.01), Mats.plain(Color(0.88, 0.84, 0.76), 0.75), Vector3(0, 0.55, -0.18), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(r, Toon.cylinder(0.07, 0.012), paint, Vector3(0, 0.55, -0.182), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(r, Toon.cylinder(0.03, 0.014), Mats.plain(Color(0.88, 0.84, 0.76), 0.75), Vector3(0, 0.55, -0.184), Vector3.ONE, Vector3(PI * 0.5, 0, 0))
	_part(r, Toon.sphere(0.19), sack, Vector3(0, 0.93, 0), Vector3(1, 1.05, 1))
	_part(r, Toon.cylinder(0.08, 0.06), rope, Vector3(0, 0.78, 0))
	for sx in [-1.0, 1.0]:
		_part(r, Toon.box(Vector3(0.05, 0.012, 0.02)), paint, Vector3(0.07 * sx, 0.97, -0.18), Vector3.ONE, Vector3(0, 0, PI * 0.25))
		_part(r, Toon.box(Vector3(0.05, 0.012, 0.02)), paint, Vector3(0.07 * sx, 0.97, -0.18), Vector3.ONE, Vector3(0, 0, -PI * 0.25))
	_part(r, Toon.box(Vector3(0.1, 0.014, 0.02)), paint, Vector3(0, 0.87, -0.182))

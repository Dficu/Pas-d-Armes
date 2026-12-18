class_name KnightView
extends Node3D
## Displays one KnightState as a full-size armoured knight (KnightBody) with a
## two-handed longsword; the dummy is a straw pell.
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
var _flash := 0.0
var _shake := 0.0
var _state: KnightState
var _trail_cd := 0.0
var _knight: KnightBody
var _move_world := Vector2.ZERO
var _vel := Vector2.ZERO
var _feet := [Vector3.ZERO, Vector3.ZERO]
var _lifts := [0.0, 0.0]
var _foot_w := [Vector3.ZERO, Vector3.ZERO]   # planted feet, world space
var _step_from := [Vector3.ZERO, Vector3.ZERO]
var _step_t := [-1.0, -1.0]                    # < 0: planted
var _feet_ready := false
var _last_foot := 1
var _body_x := Vector3.ZERO                    # spring: lean, crouch, twist
var _body_v := Vector3.ZERO
var _twist_target := 0.0
var _hand_bob := 0.0
var _hp := Vector3.ZERO                        # spring: sword hand position
var _hv := Vector3.ZERO
var _hq := Quaternion.IDENTITY                 # spring: sword orientation
var _hav := Vector3.ZERO
var _pose_ready := false
var _ticking := false
var _last_tick := -1
var _last_state := -1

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
	_knight = KnightBody.new()
	_knight_rig.add_child(_knight)
	_knight.build(team_color)
	_meshes.append_array(_knight.parts)
	_build_dummy(_dummy_rig)
	_dummy_rig.scale = Vector3.ONE * 1.45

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
	# Longsword, right hand at the origin, left hand GRIP_SPACING lower.
	var dark := Mats.steel(Color(0.36, 0.38, 0.44), 0.5)
	_part(_pitch, Shapes.lathe(Shapes.prof([0.026, 0.0, 0.025, 0.62, 0.019, 0.86, 0.0, 0.98]), 4), _blade_mat, Vector3(0, 0.1, 0), Vector3(1, 1, 0.22))
	_part(_pitch, Shapes.lathe(Shapes.prof([0.007, 0.0, 0.007, 0.6, 0.0, 0.7]), 6), dark, Vector3(0, 0.12, 0), Vector3(1, 1, 2.4))
	_part(_pitch, Shapes.lathe(Shapes.prof([0.016, -0.13, 0.022, -0.1, 0.022, 0.1, 0.016, 0.13]), 10), gold, Vector3(0, 0.08, 0), Vector3(1, 1, 1), Vector3(0, 0, PI * 0.5))
	_part(_pitch, Toon.sphere(0.024), gold, Vector3(0.13, 0.085, 0))
	_part(_pitch, Toon.sphere(0.024), gold, Vector3(-0.13, 0.085, 0))
	_part(_pitch, Shapes.lathe(Shapes.prof([0.017, -0.2, 0.02, -0.12, 0.019, 0.0, 0.016, 0.06]), 12), leather, Vector3.ZERO)
	_part(_pitch, Shapes.lathe(Shapes.prof([0.0, -0.27, 0.03, -0.25, 0.034, -0.225, 0.022, -0.2]), 16), gold, Vector3.ZERO, Vector3(1, 1, 0.6))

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
	_shield.mesh = Toon.half_disc(0.7)
	_shield.material_override = _shield_mat
	_shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield.visible = false
	add_child(_shield)

	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font_size = 40
	_label.outline_size = 10
	_label.pixel_size = 0.0028
	_label.position = Vector3(0, 2.25, 0)
	_label.modulate = team_color.lightened(0.35)
	_label.text = display_name
	add_child(_label)

	_info = Label3D.new()
	_info.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_info.no_depth_test = true
	_info.font_size = 34
	_info.outline_size = 10
	_info.pixel_size = 0.0028
	_info.position = Vector3(0, 2.65, 0)
	add_child(_info)

## Called every simulation tick.
func sync_from(k: KnightState, snap := false) -> void:
	_state = k
	_prev_pos = k.pos if snap else _cur_pos
	_prev_facing = k.facing if snap else _cur_facing
	_cur_pos = k.pos
	_cur_facing = k.facing
	_ticking = not snap and (k.state_tick != _last_tick or k.state != _last_state)
	_last_tick = k.state_tick
	_last_state = k.state
	if snap:
		_feet_ready = false
		_pose_ready = false
		_move_world = Vector2.ZERO
		_vel = Vector2.ZERO
	else:
		_move_world = (_cur_pos - _prev_pos) * float(CombatConfig.TICK_RATE)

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
	# Sub-tick interpolation so poses move every rendered frame (not only at
	# 60 Hz); frozen ticks (hit stop) do not creep forward.
	var frac := Engine.get_physics_interpolation_fraction() if _ticking else 0.0
	return clampf((float(k.state_tick) + frac) / maxf(1.0, k.state_len), 0.0, 1.0)

# --- Springs: everything follows its target with inertia and a little
# follow-through instead of snapping between key poses. ---

const SUB_DT := 1.0 / 240.0
const POSE_DROP := 0.09

static func _spring3(x: Vector3, v: Vector3, target: Vector3, freq: float, zeta: float, dt: float) -> Array:
	var w := TAU * freq
	var n := maxi(1, ceili(dt / SUB_DT))
	var h := dt / n
	for i in n:
		v += (-(x - target) * w * w - v * 2.0 * zeta * w) * h
		x += v * h
	return [x, v]

static func _spring_q(q: Quaternion, av: Vector3, target: Quaternion, freq: float, zeta: float, dt: float) -> Array:
	var w := TAU * freq
	var n := maxi(1, ceili(dt / SUB_DT))
	var h := dt / n
	for i in n:
		var d := target * q.inverse()
		if d.w < 0.0:
			d = -d
		var s := Vector3(d.x, d.y, d.z)
		var sl := s.length()
		var err := Vector3.ZERO if sl < 0.000001 else s / sl * (2.0 * atan2(sl, d.w))
		av += (err * w * w - av * 2.0 * zeta * w) * h
		var ang := av.length() * h
		if ang > 0.0000001:
			q = (Quaternion(av.normalized(), ang) * q).normalized()
	return [q, av]

# --- Body: lean / crouch / twist springs, stepping feet, roll and fall ---

func _animate_body(k: KnightState) -> void:
	var t := _progress(k)
	var delta := get_process_delta_time()
	if k.is_dummy:
		# Training dummy rocks on its post when struck.
		var w := sin(Time.get_ticks_msec() * 0.025) * 0.3 * _shake
		_body.transform = Transform3D(Basis.from_euler(Vector3(w, 0, w * 0.4)), Vector3.ZERO)
		return
	var lean := 0.0
	var crouch := 0.0
	var roll := 0.0
	var fall := 0.0
	match k.state:
		KnightState.S.WINDUP:
			lean = -0.08 * smoothstep(0.0, 1.0, t)
			crouch = 0.06 * smoothstep(0.0, 1.0, t)
		KnightState.S.ACTIVE:
			lean = 0.22
			crouch = 0.1
		KnightState.S.RECOVERY:
			lean = 0.22 * (1.0 - smoothstep(0.0, 1.0, t))
			crouch = 0.1 * (1.0 - smoothstep(0.0, 1.0, t))
		KnightState.S.ROLL:
			roll = t
		KnightState.S.DASH:
			lean = 0.3
			crouch = 0.08
		KnightState.S.STAGGER:
			lean = -0.3 * (1.0 - t)
			crouch = 0.05
		KnightState.S.PARRY_STANCE:
			crouch = 0.07
		KnightState.S.DEAD:
			fall = clampf(k.state_tick / 26.0, 0.0, 1.0)
		_:
			if k.blocking:
				crouch = 0.06

	# Smoothed velocity in world and in the knight's own frame (it faces -Z).
	_vel = _vel.lerp(_move_world, 1.0 - exp(-delta * 10.0))
	var speed := _vel.length()
	var sf := clampf(speed / CombatConfig.WALK_SPEED, 0.0, 1.0)
	var xf := global_transform
	var local_v := xf.basis.inverse() * Vector3(_vel.x, 0, _vel.y)
	lean += -local_v.z * 0.035
	crouch += sf * 0.05

	var r := _spring3(_body_x, _body_v, Vector3(lean, crouch, _twist_target), 3.2, 0.55, delta)
	_body_x = r[0]
	_body_v = r[1]

	# Whole-body transforms: forward roll and falling backwards, about pivots.
	var bb := Basis()
	var origin := Vector3.ZERO
	var lifts := [0.0, 0.0]
	if roll > 0.0:
		var pivot := Vector3(0, 0.55, 0)
		bb = Basis(Vector3.RIGHT, -smoothstep(0.0, 1.0, roll) * TAU)
		origin = pivot - bb * pivot + Vector3(0, -0.2 * sin(roll * PI), 0)
		for s in 2:
			_feet[s] = Vector3(-0.12 if s == 0 else 0.12, 0.35 * sin(roll * PI), 0.05)
		_feet_ready = false
	elif fall > 0.0:
		bb = Basis(Vector3.RIGHT, ease(fall, 2.4) * PI * 0.48)
		origin = Vector3(0, 0.1 * fall, 0)
		_feet_ready = false
	else:
		lifts = _step_feet(xf, sf, delta)
	if _shake > 0.0:
		origin.x += sin(Time.get_ticks_msec() * 0.09) * 0.05 * _shake
	_body.transform = Transform3D(bb, origin)

	# Pelvis rises while a foot swings and shifts over the planted foot.
	var swing_l := sin(PI * clampf(_step_t[0], 0.0, 1.0)) if _step_t[0] >= 0.0 else 0.0
	var swing_r := sin(PI * clampf(_step_t[1], 0.0, 1.0)) if _step_t[1] >= 0.0 else 0.0
	var breathe := sin(Time.get_ticks_msec() * 0.0017) * (1.0 - sf)
	var bob := (swing_l + swing_r) * 0.022
	var sway := (swing_l - swing_r) * 0.03
	var b := _body_x
	_knight.pelvis.position = Vector3(sway, KnightBody.HIP_HEIGHT - b.y + bob - 0.03 * (1.0 - sf), 0)
	_knight.pelvis.rotation = Vector3(-b.x * 0.35, b.z * 0.35 - 0.18 * (1.0 - sf) + (swing_l - swing_r) * 0.06, -sway * 1.2 + local_v.x * 0.01)
	_knight.torso.rotation = Vector3(-b.x * 0.65 + breathe * 0.015, b.z * 0.65 + 0.18 * (1.0 - sf) - (swing_l - swing_r) * 0.08, sway * 1.4)
	_knight.torso.position.y = 0.06 + breathe * 0.006
	_knight.head.rotation = Vector3(b.x * 0.5, -b.z * 0.45, -sway * 0.8)
	_knight.cloth(b.x, swing_l - swing_r, speed, Time.get_ticks_msec() * 0.001)
	_lifts = lifts
	_hand_bob = bob * 0.6 + breathe * 0.008

## Feet stay planted in the world and step when the body has moved or turned
## too far from them: no sliding, natural steps when turning on the spot.
## Strict alternation (a foot only lifts once the other is down), cadence and
## stride from the speed, and the feet never cross (side-stepping).
func _step_feet(xf: Transform3D, sf: float, delta: float) -> Array:
	var stance_idle := [Vector3(-0.13, 0, -0.14), Vector3(0.15, 0, 0.15)]
	var local_v := xf.basis.inverse() * Vector3(_vel.x, 0, _vel.y)
	var lateral := absf(local_v.x) / maxf(local_v.length(), 0.001) if sf > 0.05 else 0.0
	var dur := lerpf(0.3, 0.21, sf) * lerpf(1.0, 0.8, lateral)
	var lead := Vector3(_vel.x, 0, _vel.y) * dur * 0.5
	var desired := [Vector3.ZERO, Vector3.ZERO]
	for s in 2:
		var st: Vector3 = (stance_idle[s] as Vector3).lerp(Vector3(-0.13 if s == 0 else 0.13, 0, 0), sf)
		desired[s] = xf * st + lead
		desired[s].y = 0.0
	if not _feet_ready:
		for s in 2:
			_foot_w[s] = desired[s]
			_step_t[s] = -1.0
		_feet_ready = true
	var thresh := lerpf(0.12, 0.05, sf)
	if _step_t[0] < 0.0 and _step_t[1] < 0.0:
		var err := [0.0, 0.0]
		for s in 2:
			err[s] = Vector2(_foot_w[s].x - desired[s].x, _foot_w[s].z - desired[s].z).length()
		# Alternate: the foot that did not step last goes first if it needs to.
		var first := 1 - _last_foot
		var pick := -1
		if err[first] > thresh:
			pick = first
		elif err[1 - first] > thresh:
			pick = 1 - first
		if pick >= 0:
			_step_from[pick] = _foot_w[pick]
			_step_t[pick] = 0.0
			_last_foot = pick
	var lifts := [0.0, 0.0]
	var inv := xf.affine_inverse()
	for s in 2:
		if _step_t[s] >= 0.0:
			_step_t[s] += delta / dur
			var u := clampf(_step_t[s], 0.0, 1.0)
			_foot_w[s] = (_step_from[s] as Vector3).lerp(desired[s], smoothstep(0.0, 1.0, u))
			lifts[s] = sin(PI * u) * lerpf(0.06, 0.11, sf)
			if _step_t[s] >= 1.0:
				_step_t[s] = -1.0
		var lf: Vector3 = inv * (_foot_w[s] as Vector3)
		lf.y = 0.0
		# Never let the feet cross under the body.
		lf.x = minf(lf.x, -0.06) if s == 0 else maxf(lf.x, 0.06)
		_feet[s] = lf
	return lifts

# Sword pose: [right hand position, yaw degrees, pitch degrees, torso twist]
# (knight space: x right, y up, -z forward; the blade runs along the pose's +Y).
const READY := [Vector3(0.1, 1.08, -0.3), -12.0, -52.0, 0.0]
const STAGGER_POSE := [Vector3(0.3, 1.0, 0.02), -35.0, 25.0, -0.2]
const WINDUP_POSES := {
	0: [Vector3(0.12, 1.86, 0.04), 0.0, 40.0, -0.1],
	1: [Vector3(-0.36, 1.42, 0.04), 110.0, -80.0, 0.45],
	2: [Vector3(0.44, 1.42, 0.08), -110.0, -80.0, -0.55],
	3: [Vector3(0.22, 1.16, 0.14), 0.0, -90.0, -0.35],
}
const END_POSES := {
	0: [Vector3(0.05, 1.0, -0.46), 0.0, -128.0, 0.05],
	1: [Vector3(0.42, 1.18, -0.3), -100.0, -80.0, -0.5],
	2: [Vector3(-0.42, 1.18, -0.3), 100.0, -80.0, 0.5],
	3: [Vector3(0.06, 1.24, -0.6), 0.0, -90.0, 0.25],
}
const BLOCK_POSES := {
	0: [Vector3(0.05, 1.86, -0.2), 90.0, -90.0, 0.0],
	1: [Vector3(-0.3, 1.16, -0.3), 0.0, -8.0, 0.25],
	2: [Vector3(0.34, 1.16, -0.3), 0.0, -8.0, -0.2],
	3: [Vector3(0.02, 1.06, -0.38), 0.0, -14.0, 0.0],
}
const PARRY_POSE := [Vector3(0.0, 1.45, -0.4), 0.0, -20.0, 0.0]

## Blend two poses. arc: 0 straight, 1 horizontal sweep round the body,
## 2 vertical sweep over the shoulder (overhead cut).
func _blend(a: Array, b: Array, t: float, arc := 0) -> Array:
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var p := pa.lerp(pb, t)
	if arc == 1:
		var aa := atan2(pa.x, -pa.z)
		var ab := atan2(pb.x, -pb.z)
		var rr := lerpf(Vector2(pa.x, pa.z).length(), Vector2(pb.x, pb.z).length(), t) + sin(t * PI) * 0.16
		var an := lerpf(aa, ab, t)
		p = Vector3(sin(an) * rr, lerpf(pa.y, pb.y, t) + sin(t * PI) * 0.05, -cos(an) * rr)
	elif arc == 2:
		var c := Vector3(0, 1.42, 0)
		var da := pa - c
		var db := pb - c
		var aa := atan2(-da.z, da.y)
		var ab := atan2(-db.z, db.y)
		var rr := lerpf(Vector2(da.y, da.z).length(), Vector2(db.y, db.z).length(), t) + sin(t * PI) * 0.12
		var an := lerpf(aa, ab, t)
		p = Vector3(lerpf(pa.x, pb.x, t), c.y + cos(an) * rr, -sin(an) * rr)
	return [p, lerpf(a[1], b[1], t), lerpf(a[2], b[2], t), lerpf(a[3], b[3], t)]

static func _arc_of(dir: int) -> int:
	match dir:
		CombatConfig.Dir.LEFT, CombatConfig.Dir.RIGHT: return 1
		CombatConfig.Dir.UP: return 2
	return 0

func _animate_sword(k: KnightState) -> void:
	var t := _progress(k)
	var delta := get_process_delta_time()
	var glow := 0.0
	var glow_col := Color.WHITE
	var target: Array = READY
	var freq := 6.0
	var zeta := 0.62
	match k.state:
		KnightState.S.WINDUP:
			# Slow gather, then the blade settles cocked and trembles briefly.
			target = _blend(READY, WINDUP_POSES[k.attack_dir], smoothstep(0.0, 1.0, minf(t * 1.15, 1.0)))
			if t > 0.85:
				target[0] += Vector3(sin(Time.get_ticks_msec() * 0.07), 0, 0) * 0.006
			glow = 0.5 + 1.5 * t
			glow_col = CombatConfig.DIR_COLORS[k.attack_dir]
			freq = 7.0
		KnightState.S.ACTIVE:
			# Fast sweep along an arc with an ease-out: the blade decelerates.
			var e := 1.0 - pow(1.0 - t, 2.4)
			target = _blend(WINDUP_POSES[k.attack_dir], END_POSES[k.attack_dir], e, _arc_of(k.attack_dir))
			glow = 3.0
			glow_col = CombatConfig.DIR_COLORS[k.attack_dir]
			freq = 16.0
			zeta = 0.75
		KnightState.S.RECOVERY:
			if k.attack_dir >= 0:
				target = _blend(END_POSES[k.attack_dir], READY, smoothstep(0.15, 1.0, t))
			freq = 4.5
			zeta = 0.5
		KnightState.S.STAGGER:
			target = STAGGER_POSE
			freq = 5.0
			zeta = 0.4
		KnightState.S.PARRY_STANCE:
			target = PARRY_POSE
			glow = 2.0
			glow_col = Color(1, 0.95, 0.6)
			freq = 11.0
		_:
			if k.blocking:
				target = BLOCK_POSES[k.block_dir]
				glow = 0.8
				glow_col = CombatConfig.DIR_COLORS[k.block_dir]
				freq = 10.0
				zeta = 0.7
	# Poses were authored for longer legs: shift them down to the shoulders.
	var tpos: Vector3 = target[0] + Vector3(0, _hand_bob - POSE_DROP, 0)
	var tq := Quaternion(Vector3.UP, deg_to_rad(target[1])) * Quaternion(Vector3.RIGHT, deg_to_rad(target[2]))
	_twist_target = target[3]
	if not _pose_ready:
		_hp = tpos
		_hq = tq
		_pose_ready = true
	var r := _spring3(_hp, _hv, tpos, freq, zeta, delta)
	_hp = r[0]
	_hv = r[1]
	var rq := _spring_q(_hq, _hav, tq, freq, zeta, delta)
	_hq = rq[0]
	_hav = rq[1]
	_yaw.quaternion = _hq
	_pitch.quaternion = Quaternion.IDENTITY
	_hand.position = _hp
	if not k.is_dummy:
		# Arms reach for the grip; the sword stays in the right gauntlet.
		var grip := Transform3D(Basis(_hq), _hp)
		_hand.position = _knight.solve(grip, _feet, _lifts)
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
			_shield.position = Vector3(0, 2.05, 0.0)
			_shield.rotation = Vector3(-PI * 0.5, 0, 0)
		CombatConfig.Dir.LEFT:
			_shield.position = Vector3(-0.55, 0.35, -0.1)
			_shield.rotation = Vector3(0, PI * 0.5, 0)
		CombatConfig.Dir.RIGHT:
			_shield.position = Vector3(0.55, 0.35, -0.1)
			_shield.rotation = Vector3(0, PI * 0.5, 0)
		_:
			_shield.position = Vector3(0, 0.35, -0.6)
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
		_preview_label.pixel_size = 0.0028
		_preview_label.position = Vector3(0.9, 1.7, 0)
		add_child(_preview_label)
	_preview_label.visible = kind != "" and dir >= 0
	if not _preview_label.visible:
		return
	# Attack arrows show where the blade travels (a cut from the left moves right).
	var ARROWS := ["↑", "→", "←", "↓"] if kind == "attack" else ["↑", "←", "→", "↓"]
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
	_part(r, Toon.sphere(0.13), sack, Vector3(0, 0.9, 0), Vector3(1, 1.1, 1))
	_part(r, Toon.cylinder(0.08, 0.06), rope, Vector3(0, 0.78, 0))
	for sx in [-1.0, 1.0]:
		_part(r, Toon.box(Vector3(0.05, 0.012, 0.02)), paint, Vector3(0.07 * sx, 0.97, -0.18), Vector3.ONE, Vector3(0, 0, PI * 0.25))
		_part(r, Toon.box(Vector3(0.05, 0.012, 0.02)), paint, Vector3(0.07 * sx, 0.97, -0.18), Vector3.ONE, Vector3(0, 0, -PI * 0.25))
	_part(r, Toon.box(Vector3(0.1, 0.014, 0.02)), paint, Vector3(0, 0.87, -0.182))

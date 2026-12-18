class_name PlayerInput
extends Node
## Turns keyboard + mouse gestures into one InputFrame per simulation tick.
## Gestures are measured in SCREEN space (like Mount & Blade):
##   up = overhead / block up, left/right = block side; a side cut follows
##   the mouse: dragging left swings the blade leftwards (= cut from the right),
##   down ("pull") = thrust / block thrust.
## While a mouse button is held the knight's facing is locked.
## Shoulder camera: the knight always faces the opponent (lock-on) and WASD is
## relative to the camera, so screen gestures stay relative to the knight.


var rig: CameraRig
var parry_mode := CombatConfig.PARRY_MODE   # "rmb" or "diagonal"

var _lmb := false
var _lmb_start := Vector2.ZERO
var _rmb := false
var _rmb_anchor := Vector2.ZERO
var _locked_aim := Vector2(0, -1)
var _last_aim := Vector2(0, -1)
var _last_attack_dir := 0
var _block_dir := 0

var _pending_attack := -1
var _pending_parry := -1
var _pending_roll := false
var _pending_dash := false

## For the on-screen indicator: what the current gesture would do.
var preview_kind := ""   # "", "attack", "block", "parry"
var preview_dir := -1


var _mouse_pos := Vector2.ZERO


func _input(event: InputEvent) -> void:
	if event is InputEventMouse:
		_mouse_pos = event.position
	if event.is_action_pressed("attack"):
		_lmb = true
		_lmb_start = _mouse()
		_locked_aim = _last_aim
	elif event.is_action_released("attack") and _lmb:
		_lmb = false
		var g := _classify(_mouse() - _lmb_start, parry_mode == "diagonal")
		if g[0] == "parry":
			_pending_parry = g[1]
		else:
			if g[1] >= 0:
				_last_attack_dir = g[1]
			_pending_attack = _last_attack_dir
	elif event.is_action_pressed("block"):
		_rmb = true
		_rmb_anchor = _mouse()
		if not _lmb:
			_locked_aim = _last_aim
	elif event.is_action_released("block"):
		_rmb = false
	elif event.is_action_pressed("roll"):
		_pending_roll = true
	elif event.is_action_pressed("dash"):
		_pending_dash = true

func _mouse() -> Vector2:
	return _mouse_pos

## Returns [kind, dir]; dir -1 when the gesture is too short.
func _classify(v: Vector2, diagonal_parry: bool) -> Array:
	if v.length() < CombatConfig.GESTURE_MIN_PX:
		return ["attack", -1]
	var a := rad_to_deg(atan2(-v.y, v.x))   # 0 = right, 90 = up
	if a < 0.0:
		a += 360.0
	if diagonal_parry:
		if a >= 22.5 and a < 67.5:
			return ["parry", CombatConfig.Dir.RIGHT]
		if a >= 112.5 and a < 157.5:
			return ["parry", CombatConfig.Dir.LEFT]
	if a >= 45.0 and a < 135.0:
		return ["attack", CombatConfig.Dir.UP]
	# Side cuts follow the drag: left drag = blade travels left = cut from the right.
	if a >= 135.0 and a < 225.0:
		return ["attack", CombatConfig.Dir.RIGHT]
	if a >= 225.0 and a < 315.0:
		return ["attack", CombatConfig.Dir.THRUST]
	return ["attack", CombatConfig.Dir.LEFT]

## Blocks keep the plain screen mapping: drag left = guard the left side.
func _block_of(v: Vector2) -> int:
	var d: int = _classify(v, false)[1]
	if d == CombatConfig.Dir.LEFT:
		return CombatConfig.Dir.RIGHT
	if d == CombatConfig.Dir.RIGHT:
		return CombatConfig.Dir.LEFT
	return d

func _process(_delta: float) -> void:
	if _rmb:
		var v := _mouse() - _rmb_anchor
		if v.length() >= CombatConfig.GESTURE_MIN_PX:
			_block_dir = _block_of(v)
			_rmb_anchor = _mouse()
		preview_kind = "block"
		preview_dir = _block_dir
	elif _lmb:
		var g := _classify(_mouse() - _lmb_start, parry_mode == "diagonal")
		preview_kind = g[0]
		preview_dir = g[1] if g[1] >= 0 else _last_attack_dir
	else:
		preview_kind = ""
		preview_dir = -1

## Build this tick's frame from the player's and the opponent's positions (XZ).
func produce(knight_pos: Vector2, opponent_pos: Vector2) -> InputFrame:
	var f := InputFrame.new()
	var mx := int(Input.is_action_pressed("move_right")) - int(Input.is_action_pressed("move_left"))
	var mz := int(Input.is_action_pressed("move_down")) - int(Input.is_action_pressed("move_up"))
	if rig != null and rig.mode == CameraRig.Mode.SHOULDER:
		var fwd := rig.forward()
		var right := Vector2(-fwd.y, fwd.x)
		var m := right * mx - fwd * mz
		if m != Vector2.ZERO:
			m = m.normalized()
			f.move_x = int(round(m.x * InputFrame.AIM_SCALE))
			f.move_z = int(round(m.y * InputFrame.AIM_SCALE))
		var to_opp := opponent_pos - knight_pos
		if to_opp.length() > 0.05:
			_last_aim = to_opp.normalized()
		f.set_aim(_last_aim)
	else:
		f.move_x = mx
		f.move_z = mz
		if _lmb or _rmb:
			f.set_aim(_locked_aim)
		else:
			var p = rig.floor_point(_mouse()) if rig != null else null
			if p != null and (p - knight_pos).length() > 0.2:
				_last_aim = (p - knight_pos).normalized()
			f.set_aim(_last_aim)
	f.attack_dir = _pending_attack
	f.parry_dir = _pending_parry
	f.roll = _pending_roll
	f.dash = _pending_dash
	f.block_held = _rmb
	f.block_dir = _block_dir
	_pending_attack = -1
	_pending_parry = -1
	_pending_roll = false
	_pending_dash = false
	return f

func reset() -> void:
	_lmb = false
	_rmb = false
	_pending_attack = -1
	_pending_parry = -1
	_pending_roll = false
	_pending_dash = false

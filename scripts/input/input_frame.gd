class_name InputFrame
extends RefCounted
## What one player (human or AI) asks for during one simulation tick.
## The simulation only ever sees these, never the keyboard or mouse.
## All fields are small ints/bools so frames serialize exactly (replays, netcode).

const AIM_SCALE := 1024.0  # aim direction is quantized to 1/1024

var move_x := 0          # movement direction, any ints (normalized by move()):
var move_z := 0          # -1..1 per axis from the AI, quantized vectors (x1024) from the camera-relative player
var aim_x := 0           # facing target direction, quantized (world XZ)
var aim_z := -1024
var attack_dir := -1     # >= 0: attack released this tick (CombatConfig.Dir)
var block_held := false
var block_dir := 0       # CombatConfig.Dir, valid while block_held
var parry_dir := -1      # >= 0: diagonal-mode parry gesture released this tick
var roll := false        # pressed this tick
var dash := false        # pressed this tick


func set_aim(dir: Vector2) -> void:
	if dir.length_squared() < 0.000001:
		return
	dir = dir.normalized()
	aim_x = int(round(dir.x * AIM_SCALE))
	aim_z = int(round(dir.y * AIM_SCALE))

func aim() -> Vector2:
	return Vector2(aim_x, aim_z) / AIM_SCALE

func move() -> Vector2:
	var v := Vector2(move_x, move_z)
	return v.normalized() if v != Vector2.ZERO else v

func to_array() -> Array:
	return [move_x, move_z, aim_x, aim_z, attack_dir, int(block_held), block_dir, parry_dir, int(roll), int(dash)]

static func from_array(a: Array) -> InputFrame:
	var f := InputFrame.new()
	f.move_x = a[0]
	f.move_z = a[1]
	f.aim_x = a[2]
	f.aim_z = a[3]
	f.attack_dir = a[4]
	f.block_held = a[5] != 0
	f.block_dir = a[6]
	f.parry_dir = a[7]
	f.roll = a[8] != 0
	f.dash = a[9] != 0
	return f

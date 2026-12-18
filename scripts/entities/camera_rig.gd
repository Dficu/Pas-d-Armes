class_name CameraRig
extends Node3D
## Fixed-angle camera (never rotates, so mouse gestures always mean the same)
## that follows the midpoint of both knights and pulls back to keep both in view.
## Shake and parry zoom are visual only.

var camera: Camera3D
var orthographic := CombatConfig.CAMERA_ORTHOGRAPHIC

var _focus := Vector3.ZERO
var _dist := CombatConfig.CAMERA_MIN_DIST
var _shake := 0.0
var _zoom := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 40.0
	camera.far = 200.0
	add_child(camera)
	camera.current = true
	_apply_projection()

func set_orthographic(on: bool) -> void:
	orthographic = on
	_apply_projection()

func _apply_projection() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func parry_zoom() -> void:
	_zoom = 1.0

func follow(a: Vector3, b: Vector3, delta: float, snap := false) -> void:
	var mid := (a + b) * 0.5
	var sep := Vector2(a.x - b.x, a.z - b.z).length()
	var want := maxf(CombatConfig.CAMERA_MIN_DIST, 4.5 + sep * CombatConfig.CAMERA_DIST_PER_M)
	var k := 1.0 if snap else 1.0 - exp(-delta * 5.0)
	_focus = _focus.lerp(mid, k)
	_dist = lerpf(_dist, want, k)

func _process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 2.5)
	_zoom = maxf(0.0, _zoom - delta * 2.0)
	var dist := _dist * (1.0 - 0.12 * ease(_zoom, 0.5))
	var pitch := deg_to_rad(CombatConfig.CAMERA_PITCH_DEG)
	var offset := Vector3(0, sin(pitch), cos(pitch)) * dist
	var jitter := Vector3.ZERO
	if _shake > 0.0:
		var s := _shake * _shake * 0.25
		jitter = Vector3(randf_range(-s, s), randf_range(-s, s), 0)
	camera.position = _focus + offset + jitter
	camera.look_at(_focus + jitter, Vector3.UP)
	camera.size = dist * 1.05

## Point on the arena floor (y = 0) under a screen position, as XZ.
func floor_point(screen_pos: Vector2) -> Variant:
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return null
	var t := -origin.y / dir.y
	if t < 0.0:
		return null
	var p := origin + dir * t
	return Vector2(p.x, p.z)

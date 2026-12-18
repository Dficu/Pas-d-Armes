class_name CameraRig
extends Node3D
## Camera modes (F3 cycles):
##  SHOULDER - behind the player, locked on the opponent (default). Screen
##             gestures stay relative to the knight because the view turns
##             with it; WASD is camera-relative (PlayerInput).
##  TOP      - fixed-angle perspective that never rotates, framing both.
##  TOP_ORTHO- same, orthographic.
## For TOP, _view is the framed height in metres. Shake and parry zoom are
## visual only.

enum Mode { SHOULDER, TOP, TOP_ORTHO }

var camera: Camera3D
var mode := Mode.SHOULDER

var _focus := Vector3.ZERO
var _view := CombatConfig.CAMERA_MIN_VIEW
var _yaw_dir := Vector2(0, -1)     # smoothed shoulder direction (XZ)
var _player := Vector3.ZERO
var _shake := 0.0
var _zoom := 0.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.near = 0.1
	camera.far = 200.0
	add_child(camera)
	camera.current = true
	_apply_projection()

func next_mode() -> void:
	mode = (mode + 1) % Mode.size() as Mode
	_apply_projection()

func _apply_projection() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if mode == Mode.TOP_ORTHO else Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = CombatConfig.CAMERA_SHOULDER_FOV if mode == Mode.SHOULDER else CombatConfig.CAMERA_FOV

## Direction the shoulder camera looks along (XZ, unit).
func forward() -> Vector2:
	return _yaw_dir

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func parry_zoom() -> void:
	_zoom = 1.0

## a = the player's knight, b = the opponent.
func follow(a: Vector3, b: Vector3, delta: float, snap := false) -> void:
	var mid := (a + b) * 0.5
	var sep := Vector2(a.x - b.x, a.z - b.z).length()
	var want := maxf(CombatConfig.CAMERA_MIN_VIEW, CombatConfig.CAMERA_VIEW_BASE + sep * CombatConfig.CAMERA_VIEW_PER_M)
	var k := 1.0 if snap else 1.0 - exp(-delta * 5.0)
	_focus = _focus.lerp(mid, k)
	_view = lerpf(_view, want, k)
	_player = _player.lerp(a, 1.0 if snap else 1.0 - exp(-delta * 12.0))
	var d := Vector2(b.x - a.x, b.z - a.z)
	if d.length() > 0.3:
		var ka := 1.0 if snap else 1.0 - exp(-delta * 6.0)
		var ang := lerp_angle(_yaw_dir.angle(), d.angle(), ka)
		_yaw_dir = Vector2.from_angle(ang)

func _process(delta: float) -> void:
	_shake = maxf(0.0, _shake - delta * 2.5)
	_zoom = maxf(0.0, _zoom - delta * 2.0)
	var jitter := Vector3.ZERO
	if _shake > 0.0:
		var s := _shake * _shake * 0.12
		jitter = Vector3(randf_range(-s, s), randf_range(-s, s), 0)
	var z := 1.0 - 0.12 * ease(_zoom, 0.5)
	if mode == Mode.SHOULDER:
		var f := Vector3(_yaw_dir.x, 0, _yaw_dir.y)
		var pos := _player - f * CombatConfig.CAMERA_SHOULDER_BACK * z + Vector3(0, CombatConfig.CAMERA_SHOULDER_HEIGHT * lerpf(1.0, z, 0.5), 0)
		var look := _player + f * CombatConfig.CAMERA_SHOULDER_LOOK_AHEAD + Vector3(0, 0.9, 0)
		camera.position = pos + jitter
		camera.look_at(look + jitter, Vector3.UP)
		return
	var view := _view * z
	var dist := view / (2.0 * tan(deg_to_rad(camera.fov) * 0.5))
	var pitch := deg_to_rad(CombatConfig.CAMERA_PITCH_DEG)
	var offset := Vector3(0, sin(pitch), cos(pitch)) * dist
	camera.position = _focus + offset + jitter
	camera.look_at(_focus + jitter, Vector3.UP)
	camera.size = view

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

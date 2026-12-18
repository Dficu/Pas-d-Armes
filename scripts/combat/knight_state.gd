class_name KnightState
extends RefCounted
## Pure data for one knight. No nodes, no engine physics.
## Positions live on the XZ plane (Vector2.x = world X, Vector2.y = world Z).
## Facing angle `facing`: forward = Vector2(cos(facing), sin(facing)).

enum S { IDLE, WINDUP, ACTIVE, RECOVERY, ROLL, DASH, STAGGER, PARRY_STANCE, DEAD }
const STATE_NAMES := ["IDLE", "WINDUP", "ACTIVE", "RECOVERY", "ROLL", "DASH", "STAGGER", "PARRY", "DEAD"]

enum Act { NONE, ATTACK, ROLL, DASH, PARRY }
enum Stagger { NONE, HIT, PARRIED, GUARD_BREAK, WHIFF }

var id := 0
var is_dummy := false

var pos := Vector2.ZERO
var facing := 0.0
var hp := 100
var stamina := 100.0
var since_spend := 0            # ticks since stamina was last spent

var state := S.IDLE
var state_tick := 0             # ticks spent in the current state
var state_len := 0              # length of the current timed state (0 = untimed)
var stagger_kind := Stagger.NONE

var attack_dir := -1
var attack_has_hit := false
var active_start := -1          # global tick when the current attack became active
var combo_count := 0
var dash_cancel_used := false

var blocking := false
var block_dir := 0
var block_since := 0            # global tick when the current block direction started
var prev_block_held := false

var move_dir := Vector2.ZERO    # roll/dash direction
var kb_dir := Vector2.ZERO      # knockback direction
var kb_ticks := 0

var buf_action := Act.NONE      # input buffer
var buf_dir := -1
var buf_age := 0

# Dummy info: last hit it took (for the training display)
var last_hit_dir := -1
var last_hit_side := ""
var last_hit_result := ""
var hits_taken := 0


func forward() -> Vector2:
	return Vector2(cos(facing), sin(facing))

func right() -> Vector2:
	var f := forward()
	return Vector2(-f.y, f.x)

func set_state(s: int, length: int = 0) -> void:
	state = s
	state_tick = 0
	state_len = length

func to_array() -> Array:
	return [id, is_dummy, pos.x, pos.y, facing, hp, stamina, since_spend,
		state, state_tick, state_len, stagger_kind,
		attack_dir, attack_has_hit, active_start, combo_count, dash_cancel_used,
		blocking, block_dir, block_since, prev_block_held,
		move_dir.x, move_dir.y, kb_dir.x, kb_dir.y, kb_ticks,
		buf_action, buf_dir, buf_age,
		last_hit_dir, last_hit_side, last_hit_result, hits_taken]

func from_array(a: Array) -> void:
	var i := 0
	id = a[i]; i += 1
	is_dummy = a[i]; i += 1
	pos = Vector2(a[i], a[i + 1]); i += 2
	facing = a[i]; i += 1
	hp = a[i]; i += 1
	stamina = a[i]; i += 1
	since_spend = a[i]; i += 1
	state = a[i]; i += 1
	state_tick = a[i]; i += 1
	state_len = a[i]; i += 1
	stagger_kind = a[i]; i += 1
	attack_dir = a[i]; i += 1
	attack_has_hit = a[i]; i += 1
	active_start = a[i]; i += 1
	combo_count = a[i]; i += 1
	dash_cancel_used = a[i]; i += 1
	blocking = a[i]; i += 1
	block_dir = a[i]; i += 1
	block_since = a[i]; i += 1
	prev_block_held = a[i]; i += 1
	move_dir = Vector2(a[i], a[i + 1]); i += 2
	kb_dir = Vector2(a[i], a[i + 1]); i += 2
	kb_ticks = a[i]; i += 1
	buf_action = a[i]; i += 1
	buf_dir = a[i]; i += 1
	buf_age = a[i]; i += 1
	last_hit_dir = a[i]; i += 1
	last_hit_side = a[i]; i += 1
	last_hit_result = a[i]; i += 1
	hits_taken = a[i]; i += 1

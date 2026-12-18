extends Node
## Every combat number lives here (autoload "CombatConfig").
## Times are written in milliseconds for readability; the simulation only ever
## uses the tick values derived from them (60 ticks per second).
## Both knights always use exactly the same values (symmetric rules).

## Bump this whenever a rule or number changes: replays store it.
const CONFIG_VERSION := "0.1.0"

const TICK_RATE := 60

static func ms(milliseconds: float) -> int:
	return int(round(milliseconds * TICK_RATE / 1000.0))

# --- Attack directions (shared by input, simulation, AI and visuals) ---
enum Dir { UP, LEFT, RIGHT, THRUST }
const DIR_NAMES := ["UP", "LEFT", "RIGHT", "THRUST"]
const DIR_COLORS := [
	Color(1.0, 0.85, 0.2),   # up: yellow
	Color(0.35, 0.9, 0.35),  # left: green
	Color(0.7, 0.4, 1.0),    # right: purple
	Color(0.55, 0.95, 1.0),  # thrust: white/cyan
]

## true: a cut from the attacker's LEFT arrives at the defender's RIGHT side,
## so it is blocked with RIGHT (and vice versa). Overhead and thrust are not mirrored.
const BLOCK_MIRRORED := true

# --- Attacks ---
# shape: "strip" (narrow rectangle), "arc" (circle sector), "rect" (long rectangle)
const ATTACKS := {
	Dir.UP: {
		"name": "Overhead", "windup_ms": 450, "active_ms": 120, "recovery_ms": 450,
		"damage": 30, "stamina": 20, "shape": "strip", "range": 1.4, "half_width": 0.3,
	},
	Dir.LEFT: {
		"name": "Side cut (L)", "windup_ms": 350, "active_ms": 150, "recovery_ms": 350,
		"damage": 20, "stamina": 15, "shape": "arc", "range": 1.3, "arc_deg": 120.0,
	},
	Dir.RIGHT: {
		"name": "Side cut (R)", "windup_ms": 350, "active_ms": 150, "recovery_ms": 350,
		"damage": 20, "stamina": 15, "shape": "arc", "range": 1.3, "arc_deg": 120.0,
	},
	Dir.THRUST: {
		"name": "Thrust", "windup_ms": 300, "active_ms": 100, "recovery_ms": 400,
		"damage": 18, "stamina": 15, "shape": "rect", "range": 1.8, "half_width": 0.22,
		"step": 0.3,  # metres stepped forward during the active phase
	},
}

## Feint: a block pressed in the first part of the windup cancels the attack.
const FEINT_WINDOW := 0.6
const FEINT_STAMINA := 10.0

# --- Defence ---
const BLOCK_STAMINA := 10.0           # defender's cost per blocked hit
const PARRY_WINDOW_MS := 150          # block (in the right direction) started this close before the hit
const PARRY_STAGGER_MS := 600         # attacker stagger after a perfect parry
const GUARD_BREAK_STAGGER_MS := 800   # stamina hits 0 while blocking
const BLOCK_MOVE_FACTOR := 0.5
const FRONT_ARC_DEG := 180.0          # attacks from outside this front arc cannot be blocked

## parry_mode "rmb": block/parry with the right mouse button.
## parry_mode "diagonal": a left-button gesture up-left or up-right starts a short
## parry stance that parries any frontal attack; whiffing it leaves you open.
## The right button still blocks in both modes. Switch at runtime with F4.
const PARRY_MODE := "rmb"
const PARRY_STANCE_MS := 200
const PARRY_WHIFF_MS := 300
const PARRY_STANCE_STAMINA := 10.0

# --- Getting hit ---
const HIT_STUN_MS := 250
const KNOCKBACK_DIST := 0.6
const KNOCKBACK_MS := 130
const HITSTOP_HIT_MS := 60      # simulation-wide freeze (deterministic)
const HITSTOP_PARRY_MS := 100

# --- Movement ---
const KNIGHT_RADIUS := 0.35
const WALK_SPEED := 3.5               # m/s
const WINDUP_MOVE_FACTOR := 0.4
const ACTIVE_MOVE_FACTOR := 0.15
const RECOVERY_MOVE_FACTOR := 0.5
const TURN_SPEED_DEG := 720.0         # deg/s while free
const ATTACK_TURN_SPEED_DEG := 160.0  # deg/s during windup/active

const ROLL_MS := 350
const ROLL_DIST := 2.5
const ROLL_IFRAMES_MS := 200
const ROLL_STAMINA := 25.0

const DASH_MS := 150
const DASH_DIST := 1.5
const DASH_STAMINA := 15.0

# --- Resources ---
const MAX_HP := 100
const MAX_STAMINA := 100.0
const STAMINA_REGEN_PER_S := 25.0
const STAMINA_REGEN_DELAY_MS := 600

# --- Combos ---
const COMBO_ENABLED := true
const COMBO_WINDOW_MS := 150          # last part of active + first part of recovery
const COMBO_WINDUP_FACTOR := 0.8
const COMBO_MAX := 3

# --- Input ---
const INPUT_BUFFER_TICKS := 6
const GESTURE_MIN_PX := 25.0

# --- Arena (logic) ---
const ARENA_HALF := 10.0              # floor is 20 x 20 m
const WALL_THICKNESS := 0.4
const COLUMN_RADIUS := 0.55
const COLUMNS := [
	Vector2(-4.5, -4.0), Vector2(4.5, -4.0),
	Vector2(-4.5, 4.0), Vector2(4.5, 4.0),
	Vector2(0.0, -7.0), Vector2(0.0, 7.0),
]
const SPAWNS := [Vector2(-2.5, 0.0), Vector2(2.5, 0.0)]

# --- Rounds ---
const ROUNDS_TO_WIN := 3
const COUNTDOWN_MS := 3000
const ROUND_END_MS := 2000
const ROUND_TIME_LIMIT_MS := 90000

# --- AI (randomness is allowed here, with its own seed) ---
const AI_DEFAULT_DIFFICULTY := "normal"
const AI_DIFFICULTIES := {
	"easy": {"reaction_ms": 250, "block_chance": 0.45, "parry_chance": 0.10, "feint_chance": 0.05, "attack_delay_ms": 700, "dodge_chance": 0.05},
	"normal": {"reaction_ms": 200, "block_chance": 0.65, "parry_chance": 0.25, "feint_chance": 0.10, "attack_delay_ms": 450, "dodge_chance": 0.10},
	"hard": {"reaction_ms": 150, "block_chance": 0.85, "parry_chance": 0.45, "feint_chance": 0.15, "attack_delay_ms": 250, "dodge_chance": 0.15},
}

# --- Camera (visual only) ---
const CAMERA_PITCH_DEG := 42.0
## Shoulder camera (default): behind the player, locked on the opponent.
const CAMERA_SHOULDER_BACK := 3.1
const CAMERA_SHOULDER_HEIGHT := 2.55
const CAMERA_SHOULDER_LOOK_AHEAD := 2.6
const CAMERA_SHOULDER_FOV := 50.0
## Top-down camera (F3).
const CAMERA_FOV := 30.0
## Framed view height in metres: max(MIN_VIEW, VIEW_BASE + separation * VIEW_PER_M).
const CAMERA_MIN_VIEW := 4.0
const CAMERA_VIEW_BASE := 2.6
const CAMERA_VIEW_PER_M := 0.62


## Attack data converted to ticks, built once.
var attack_ticks := {}

func _init() -> void:
	for d in ATTACKS:
		var a: Dictionary = ATTACKS[d].duplicate()
		a["windup"] = ms(a["windup_ms"])
		a["active"] = ms(a["active_ms"])
		a["recovery"] = ms(a["recovery_ms"])
		attack_ticks[d] = a

func attack(dir: int) -> Dictionary:
	return attack_ticks[dir]

## The block direction that stops an attack coming from `attack_dir`.
static func required_block(attack_dir: int) -> int:
	if not BLOCK_MIRRORED:
		return attack_dir
	match attack_dir:
		Dir.LEFT: return Dir.RIGHT
		Dir.RIGHT: return Dir.LEFT
	return attack_dir

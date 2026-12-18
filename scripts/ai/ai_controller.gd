class_name AIController
extends RefCounted
## Training opponent. Reads only what a player could see on screen (positions,
## facing, the visible phase of the enemy's attack) and outputs the same
## InputFrame a human produces: it never touches the simulation directly.
## Its randomness comes from its own seeded RNG.

enum Mode { APPROACH, ATTACK, DEFEND, RETREAT, PUNISH }
const MODE_NAMES := ["approach", "attack", "defend", "retreat", "punish"]

var me := 1
var seed_value := 0
var difficulty := "normal"
var mode := Mode.APPROACH

var _rng := RandomNumberGenerator.new()
var _d: Dictionary
var _strafe := 1
var _strafe_until := 0
var _next_attack_tick := 0
var _recent_dirs: Array = []
var _seen_windup := -1
var _block_from := -1
var _block_dir := 0
var _dodge := false
var _feint_tick := -1
var _combo_tried := false
var _punish_until := -1


func _init(index: int, rng_seed: int, difficulty_name: String) -> void:
	me = index
	seed_value = rng_seed
	difficulty = difficulty_name
	_rng.seed = rng_seed
	_d = CombatConfig.AI_DIFFICULTIES[difficulty_name]

func mode_name() -> String:
	return MODE_NAMES[mode]

func think(sim) -> InputFrame:
	var f := InputFrame.new()
	var k: KnightState = sim.knights[me]
	var foe: KnightState = sim.knights[1 - me]
	var t: int = sim.tick
	var to_foe := foe.pos - k.pos
	var dist := to_foe.length()
	f.set_aim(to_foe)
	if sim.phase != CombatSim.Phase.FIGHT or k.state == KnightState.S.DEAD:
		return f

	# Learn from the last step: a successful block/parry or a whiff opens a punish window.
	for ev in sim.events:
		if ev.get("target", -1) == me and (ev["type"] == "parry" or ev["type"] == "block"):
			_punish_until = t + 20
		if ev["type"] == "whiff" and ev.get("knight", -1) == 1 - me and dist < 2.2:
			_punish_until = t + 15

	# --- Defence: react to a visible windup after the reaction time ---
	var foe_attacking := foe.state == KnightState.S.WINDUP or foe.state == KnightState.S.ACTIVE
	if foe.state == KnightState.S.WINDUP:
		var windup_start := t - foe.state_tick
		if windup_start != _seen_windup:
			_seen_windup = windup_start
			_plan_defence(foe, windup_start)
	if not foe_attacking:
		_block_from = -1
		_dodge = false

	var defending := _block_from >= 0 and t >= _block_from and foe_attacking
	if defending:
		mode = Mode.DEFEND
		if _dodge:
			_dodge = false
			_block_from = -1
			f.roll = true
			_set_move(f, -to_foe + Vector2(-to_foe.y, to_foe.x) * _strafe)
			return f
		f.block_held = true
		f.block_dir = _block_dir
		_set_move(f, Vector2(-to_foe.y, to_foe.x) * _strafe * 0.5)
		return f

	# --- Feint: tap block early in our own windup ---
	if _feint_tick >= 0 and t >= _feint_tick:
		_feint_tick = -1
		if k.state == KnightState.S.WINDUP:
			f.block_held = true
			return f

	# --- Stamina management ---
	if mode == Mode.RETREAT:
		if k.stamina >= 70.0:
			mode = Mode.APPROACH
	elif k.stamina < 25.0:
		mode = Mode.RETREAT

	# --- Offence ---
	if k.state == KnightState.S.IDLE:
		_combo_tried = false
		if t <= _punish_until and k.stamina > 15.0 and dist < 2.0:
			mode = Mode.PUNISH
			f.attack_dir = CombatConfig.Dir.THRUST if dist > 1.25 else _pick_dir(dist)
			_punish_until = -1
			_after_attack(f.attack_dir, t)
		elif mode != Mode.RETREAT and t >= _next_attack_tick and k.stamina >= 20.0:
			var dir := _pick_dir(dist)
			if dist <= float(CombatConfig.attack(dir)["range"]) + 0.15:
				mode = Mode.ATTACK
				f.attack_dir = dir
				_after_attack(dir, t)
	elif k.state == KnightState.S.ACTIVE and not _combo_tried and CombatConfig.COMBO_ENABLED:
		# Try a follow-up from a different direction sometimes.
		if k.state_len - k.state_tick <= 2:
			_combo_tried = true
			if _rng.randf() < 0.3 and k.stamina > 30.0 and dist < 1.6:
				var d := _pick_dir(dist)
				if d != k.attack_dir:
					f.attack_dir = d
					_after_attack(d, t)

	# --- Movement ---
	if t >= _strafe_until:
		_strafe = -1 if _rng.randf() < 0.5 else 1
		_strafe_until = t + _rng.randi_range(40, 110)
	var side := Vector2(-to_foe.y, to_foe.x).normalized() * _strafe
	var dirn := to_foe.normalized() if dist > 0.001 else Vector2.ZERO
	if mode == Mode.RETREAT:
		_set_move(f, -dirn + side * 0.6)
	elif dist > 1.3:
		_set_move(f, dirn + side * 0.35)
		if mode != Mode.PUNISH:
			mode = Mode.APPROACH
	elif dist < 0.95:
		_set_move(f, -dirn + side * 0.5)
	else:
		_set_move(f, side)
	return f

func _plan_defence(foe: KnightState, windup_start: int) -> void:
	_block_from = -1
	_dodge = false
	var roll := _rng.randf()
	var right := CombatConfig.required_block(foe.attack_dir)
	if roll < float(_d["dodge_chance"]):
		_dodge = true
		_block_from = windup_start + CombatConfig.ms(_d["reaction_ms"])
		return
	if _rng.randf() >= float(_d["block_chance"]):
		# Misread: block the wrong way (or not at all).
		if _rng.randf() < 0.5:
			_block_dir = (right + 1 + _rng.randi_range(0, 2)) % 4
			_block_from = windup_start + CombatConfig.ms(_d["reaction_ms"])
		return
	_block_dir = right
	var earliest := windup_start + CombatConfig.ms(_d["reaction_ms"])
	if _rng.randf() < float(_d["parry_chance"]):
		# Time the block to start just before the swing becomes active.
		_block_from = maxi(earliest, windup_start + foe.state_len - 4)
	else:
		_block_from = earliest

func _pick_dir(dist: float) -> int:
	var weights := [0.25, 0.3, 0.3, 0.15]
	if dist > 1.35:
		weights = [0.1, 0.05, 0.05, 0.8]
	var n := _recent_dirs.size()
	if n >= 2 and _recent_dirs[n - 1] == _recent_dirs[n - 2]:
		weights[_recent_dirs[n - 1]] = 0.0   # never the same direction three times
	var total := 0.0
	for w in weights:
		total += w
	var r := _rng.randf() * total
	for i in 4:
		r -= weights[i]
		if r <= 0.0 and weights[i] > 0.0:
			return i
	return CombatConfig.Dir.THRUST

func _after_attack(dir: int, t: int) -> void:
	_recent_dirs.append(dir)
	if _recent_dirs.size() > 4:
		_recent_dirs.pop_front()
	_next_attack_tick = t + CombatConfig.ms(_d["attack_delay_ms"]) + _rng.randi_range(0, 30)
	if _rng.randf() < float(_d["feint_chance"]):
		_feint_tick = t + 4

func _set_move(f: InputFrame, v: Vector2) -> void:
	if v.length() < 0.05:
		return
	v = v.normalized()
	f.move_x = 1 if v.x > 0.38 else (-1 if v.x < -0.38 else 0)
	f.move_z = 1 if v.y > 0.38 else (-1 if v.y < -0.38 else 0)

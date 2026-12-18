class_name CombatSim
extends RefCounted
## The whole duel as pure data, stepped at a fixed 60 Hz.
## Same state + same inputs = same result: no engine physics, no unseeded
## randomness, no reading devices. Nodes only display this state.

enum Phase { COUNTDOWN, FIGHT, ROUND_END, MATCH_END }
const PHASE_NAMES := ["COUNTDOWN", "FIGHT", "ROUND_END", "MATCH_END"]

var tick := 0
var freeze := 0                 # hit stop: ticks during which knights do not advance
var phase := Phase.COUNTDOWN
var phase_tick := 0
var round_no := 1
var wins := [0, 0]
var round_winner := -1          # 0/1, 2 = draw
var match_winner := -1
var training := false           # knight 1 is a training dummy
var knights: Array = []

## Events produced by the last step (hits, blocks...). Not part of the state:
## visuals and audio react to them.
var events: Array = []


func setup(training_mode: bool) -> void:
	training = training_mode
	tick = 0
	freeze = 0
	round_no = 1
	wins = [0, 0]
	match_winner = -1
	_reset_round()
	if training:
		phase = Phase.FIGHT

func emit_event(ev: Dictionary) -> void:
	ev["tick"] = tick
	events.append(ev)

func _reset_round() -> void:
	knights = []
	for i in 2:
		var k := KnightState.new()
		k.id = i
		k.is_dummy = training and i == 1
		k.pos = CombatConfig.SPAWNS[i]
		k.hp = CombatConfig.MAX_HP
		k.stamina = CombatConfig.MAX_STAMINA
		knights.append(k)
	knights[0].facing = 0.0
	knights[1].facing = PI
	phase = Phase.COUNTDOWN
	phase_tick = 0
	round_winner = -1
	freeze = 0

func step(inputs: Array) -> void:
	events.clear()
	tick += 1
	if freeze > 0:
		# Hit stop: the world pauses, presses are still buffered.
		freeze -= 1
		for i in 2:
			if phase == Phase.FIGHT and not knights[i].is_dummy:
				KnightLogic.buffer_input(knights[i], inputs[i])
		return

	phase_tick += 1
	match phase:
		Phase.COUNTDOWN:
			if phase_tick >= CombatConfig.ms(CombatConfig.COUNTDOWN_MS):
				phase = Phase.FIGHT
				phase_tick = 0
				emit_event({"type": "round_start", "round": round_no})
		Phase.ROUND_END:
			if phase_tick >= CombatConfig.ms(CombatConfig.ROUND_END_MS):
				if match_winner >= 0:
					phase = Phase.MATCH_END
					phase_tick = 0
				else:
					round_no += 1
					_reset_round()
					return

	var control := phase == Phase.FIGHT
	var neutral := InputFrame.new()
	for i in 2:
		var k: KnightState = knights[i]
		if k.is_dummy:
			k.state_tick += 1
			continue
		KnightLogic.tick(self, k, inputs[i] if control else neutral, control)

	_resolve_collisions()
	if control:
		CombatRules.resolve(self)
		_check_round_end()

## Body collisions: circles vs circles, columns and the arena wall.
func _resolve_collisions() -> void:
	var r := CombatConfig.KNIGHT_RADIUS
	var a: KnightState = knights[0]
	var b: KnightState = knights[1]
	if a.state != KnightState.S.DEAD and b.state != KnightState.S.DEAD:
		var d := b.pos - a.pos
		var dist := d.length()
		if dist < r * 2.0:
			var n := d / dist if dist > 0.0001 else Vector2(1, 0)
			var overlap := r * 2.0 - dist
			if a.is_dummy:
				b.pos += n * overlap
			elif b.is_dummy:
				a.pos -= n * overlap
			else:
				a.pos -= n * (overlap * 0.5)
				b.pos += n * (overlap * 0.5)
	var lim := CombatConfig.ARENA_HALF - CombatConfig.WALL_THICKNESS - r
	for k in knights:
		for c in CombatConfig.COLUMNS:
			var d: Vector2 = k.pos - c
			var min_d := CombatConfig.COLUMN_RADIUS + r
			var dist := d.length()
			if dist < min_d:
				var n := d / dist if dist > 0.0001 else Vector2(0, 1)
				k.pos = c + n * min_d
		k.pos.x = clampf(k.pos.x, -lim, lim)
		k.pos.y = clampf(k.pos.y, -lim, lim)

func _check_round_end() -> void:
	if training:
		return
	var dead0: bool = knights[0].hp <= 0
	var dead1: bool = knights[1].hp <= 0
	var timeout := phase_tick >= CombatConfig.ms(CombatConfig.ROUND_TIME_LIMIT_MS)
	if not (dead0 or dead1 or timeout):
		return
	if dead0 and dead1:
		round_winner = 2
	elif dead1:
		round_winner = 0
	elif dead0:
		round_winner = 1
	elif knights[0].hp == knights[1].hp:
		round_winner = 2
	else:
		round_winner = 0 if knights[0].hp > knights[1].hp else 1
	if round_winner < 2:
		wins[round_winner] += 1
		if wins[round_winner] >= CombatConfig.ROUNDS_TO_WIN:
			match_winner = round_winner
	phase = Phase.ROUND_END
	phase_tick = 0
	emit_event({"type": "round_end", "winner": round_winner, "timeout": timeout and not (dead0 or dead1)})

# --- Snapshots (future rollback netcode) ---

func save_state() -> Array:
	return [tick, freeze, phase, phase_tick, round_no, wins.duplicate(), round_winner,
		match_winner, training, knights[0].to_array(), knights[1].to_array()]

func load_state(s: Array) -> void:
	tick = s[0]
	freeze = s[1]
	phase = s[2]
	phase_tick = s[3]
	round_no = s[4]
	wins = (s[5] as Array).duplicate()
	round_winner = s[6]
	match_winner = s[7]
	training = s[8]
	knights = []
	for i in 2:
		var k := KnightState.new()
		k.from_array(s[9 + i])
		knights.append(k)
	events.clear()

func checksum() -> int:
	return hash(var_to_bytes(save_state()))

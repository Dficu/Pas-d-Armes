class_name KnightLogic
extends RefCounted
## Per-tick rules for one knight: input buffer, state timers, actions,
## blocking, facing, movement and stamina. Reads only its own state and input.



static func spend(k: KnightState, amount: float) -> void:
	k.stamina = maxf(0.0, k.stamina - amount)
	k.since_spend = 0

static func tick(sim, k: KnightState, inp: InputFrame, control: bool) -> void:
	if control:
		buffer_input(k, inp)

	k.state_tick += 1
	_advance_timed_state(sim, k)

	# Feint: pressing block early in the windup cancels the attack.
	var block_pressed := control and inp.block_held and not k.prev_block_held
	if block_pressed and k.state == KnightState.S.WINDUP \
			and k.state_tick < int(k.state_len * CombatConfig.FEINT_WINDOW) and k.stamina > 0.0:
		spend(k, CombatConfig.FEINT_STAMINA)
		k.set_state(KnightState.S.IDLE)
		k.combo_count = 0
		sim.emit_event({"type": "feint", "knight": k.id, "pos": k.pos})
	k.prev_block_held = control and inp.block_held

	# Buffered action: retried every tick until it fits or grows too old.
	if control and k.buf_action != KnightState.Act.NONE:
		if _try_action(sim, k, k.buf_action, k.buf_dir, inp):
			k.buf_action = KnightState.Act.NONE
		else:
			k.buf_age += 1
			if k.buf_age > CombatConfig.INPUT_BUFFER_TICKS:
				k.buf_action = KnightState.Act.NONE
	elif not control:
		k.buf_action = KnightState.Act.NONE

	# Blocking lasts while the button is held (only when free to act).
	if k.state == KnightState.S.IDLE and control and inp.block_held:
		if not k.blocking or k.block_dir != inp.block_dir:
			k.block_since = sim.tick
		k.blocking = true
		k.block_dir = inp.block_dir
	else:
		k.blocking = false

	if control:
		_turn(k, inp)
	_move(k, inp, control)

	# Stamina regenerates after a pause in spending.
	if k.state != KnightState.S.DEAD:
		k.since_spend += 1
		if k.since_spend >= CombatConfig.ms(CombatConfig.STAMINA_REGEN_DELAY_MS):
			k.stamina = minf(CombatConfig.MAX_STAMINA, k.stamina + CombatConfig.STAMINA_REGEN_PER_S / CombatConfig.TICK_RATE)

	# A short rest ends the combo chain.
	if k.state == KnightState.S.IDLE and k.state_tick >= CombatConfig.ms(500):
		k.combo_count = 0
		k.dash_cancel_used = false

static func buffer_input(k: KnightState, inp: InputFrame) -> void:
	var act := KnightState.Act.NONE
	var dir := -1
	if inp.attack_dir >= 0:
		act = KnightState.Act.ATTACK
		dir = inp.attack_dir
	elif inp.parry_dir >= 0:
		act = KnightState.Act.PARRY
		dir = inp.parry_dir
	elif inp.roll:
		act = KnightState.Act.ROLL
	elif inp.dash:
		act = KnightState.Act.DASH
	if act != KnightState.Act.NONE:
		k.buf_action = act
		k.buf_dir = dir
		k.buf_age = 0

static func _advance_timed_state(sim, k: KnightState) -> void:
	match k.state:
		KnightState.S.WINDUP:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.ACTIVE, int(CombatConfig.attack(k.attack_dir)["active"]))
				k.active_start = sim.tick
				sim.emit_event({"type": "swing", "knight": k.id, "dir": k.attack_dir, "pos": k.pos})
		KnightState.S.ACTIVE:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.RECOVERY, int(CombatConfig.attack(k.attack_dir)["recovery"]))
				if not k.attack_has_hit:
					sim.emit_event({"type": "whiff", "knight": k.id, "pos": k.pos})
		KnightState.S.RECOVERY:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.IDLE)
				k.combo_count = 0
				k.dash_cancel_used = false
		KnightState.S.ROLL, KnightState.S.DASH:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.IDLE)
		KnightState.S.STAGGER:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.IDLE)
				k.stagger_kind = KnightState.Stagger.NONE
		KnightState.S.PARRY_STANCE:
			if k.state_tick >= k.state_len:
				k.set_state(KnightState.S.STAGGER, CombatConfig.ms(CombatConfig.PARRY_WHIFF_MS))
				k.stagger_kind = KnightState.Stagger.WHIFF

static func _try_action(sim, k: KnightState, act: int, dir: int, inp: InputFrame) -> bool:
	match act:
		KnightState.Act.ATTACK:
			if k.stamina <= 0.0:
				return false
			if k.state == KnightState.S.IDLE:
				_start_attack(sim, k, dir, false)
				return true
			if CombatConfig.COMBO_ENABLED and k.combo_count < CombatConfig.COMBO_MAX and dir != k.attack_dir:
				var w := CombatConfig.ms(CombatConfig.COMBO_WINDOW_MS)
				var in_window := (k.state == KnightState.S.ACTIVE and k.state_len - k.state_tick < w) \
					or (k.state == KnightState.S.RECOVERY and k.state_tick < w)
				if in_window:
					_start_attack(sim, k, dir, true)
					return true
			return false
		KnightState.Act.ROLL:
			if k.state != KnightState.S.IDLE or k.stamina <= 0.0:
				return false
			var d := inp.move()
			k.move_dir = d if d != Vector2.ZERO else -k.forward()
			spend(k, CombatConfig.ROLL_STAMINA)
			k.blocking = false
			k.set_state(KnightState.S.ROLL, CombatConfig.ms(CombatConfig.ROLL_MS))
			sim.emit_event({"type": "roll", "knight": k.id, "pos": k.pos})
			return true
		KnightState.Act.DASH:
			if k.stamina <= 0.0:
				return false
			if k.state == KnightState.S.RECOVERY:
				if k.dash_cancel_used:
					return false
				k.dash_cancel_used = true
			elif k.state != KnightState.S.IDLE:
				return false
			var d := inp.move()
			k.move_dir = d if d != Vector2.ZERO else k.forward()
			spend(k, CombatConfig.DASH_STAMINA)
			k.blocking = false
			k.set_state(KnightState.S.DASH, CombatConfig.ms(CombatConfig.DASH_MS))
			sim.emit_event({"type": "dash", "knight": k.id, "pos": k.pos})
			return true
		KnightState.Act.PARRY:
			if k.state != KnightState.S.IDLE or k.stamina <= 0.0:
				return false
			spend(k, CombatConfig.PARRY_STANCE_STAMINA)
			k.blocking = false
			k.set_state(KnightState.S.PARRY_STANCE, CombatConfig.ms(CombatConfig.PARRY_STANCE_MS))
			sim.emit_event({"type": "parry_stance", "knight": k.id, "pos": k.pos})
			return true
	return false

static func _start_attack(sim, k: KnightState, dir: int, combo: bool) -> void:
	var a: Dictionary = CombatConfig.attack(dir)
	var windup: int = a["windup"]
	if combo:
		windup = int(round(windup * CombatConfig.COMBO_WINDUP_FACTOR))
		k.combo_count += 1
	else:
		k.combo_count = 1
	k.attack_dir = dir
	k.attack_has_hit = false
	k.blocking = false
	spend(k, float(a["stamina"]))
	k.set_state(KnightState.S.WINDUP, windup)
	sim.emit_event({"type": "windup", "knight": k.id, "dir": dir, "combo": k.combo_count, "pos": k.pos})

static func _turn(k: KnightState, inp: InputFrame) -> void:
	var rate: float
	match k.state:
		KnightState.S.IDLE, KnightState.S.RECOVERY, KnightState.S.PARRY_STANCE:
			rate = CombatConfig.TURN_SPEED_DEG
		KnightState.S.WINDUP, KnightState.S.ACTIVE:
			rate = CombatConfig.ATTACK_TURN_SPEED_DEG
		_:
			return
	var aim := inp.aim()
	if aim == Vector2.ZERO:
		return
	var max_step := deg_to_rad(rate) / CombatConfig.TICK_RATE
	var delta := wrapf(atan2(aim.y, aim.x) - k.facing, -PI, PI)
	k.facing = wrapf(k.facing + clampf(delta, -max_step, max_step), -PI, PI)

static func _move(k: KnightState, inp: InputFrame, control: bool) -> void:
	match k.state:
		KnightState.S.ROLL:
			k.pos += k.move_dir * (CombatConfig.ROLL_DIST / k.state_len)
		KnightState.S.DASH:
			k.pos += k.move_dir * (CombatConfig.DASH_DIST / k.state_len)
		KnightState.S.ACTIVE:
			var a: Dictionary = CombatConfig.attack(k.attack_dir)
			if a.has("step"):
				k.pos += k.forward() * (float(a["step"]) / k.state_len)
	if k.kb_ticks > 0:
		k.pos += k.kb_dir * (CombatConfig.KNOCKBACK_DIST / CombatConfig.ms(CombatConfig.KNOCKBACK_MS))
		k.kb_ticks -= 1
	if not control:
		return
	var factor := 0.0
	match k.state:
		KnightState.S.IDLE: factor = CombatConfig.BLOCK_MOVE_FACTOR if k.blocking else 1.0
		KnightState.S.WINDUP: factor = CombatConfig.WINDUP_MOVE_FACTOR
		KnightState.S.ACTIVE: factor = CombatConfig.ACTIVE_MOVE_FACTOR
		KnightState.S.RECOVERY: factor = CombatConfig.RECOVERY_MOVE_FACTOR
	if factor > 0.0:
		k.pos += inp.move() * (CombatConfig.WALK_SPEED * factor / CombatConfig.TICK_RATE)

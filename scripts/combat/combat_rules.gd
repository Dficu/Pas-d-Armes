class_name CombatRules
extends RefCounted
## THE place where hits are decided. Pure math on the XZ plane, no engine physics.
##
## Resolution rules, applied once per tick after movement:
##  1. An attack can land only in its ACTIVE phase, once per swing, on a target
##     that is not dead and not inside roll invulnerability, and whose body circle
##     overlaps the attack shape.
##  2. Simultaneous hits (both attacks connect in the same tick): the attack that
##     became active EARLIER wins and the other is cancelled. If both became
##     active in the same tick, both land (a trade).
##  3. Every outcome is decided from the state at the start of resolution, then
##     all outcomes are applied together (order-independent, symmetric).
##  4. Attacks from outside the defender's front arc (the back) cannot be blocked.
##  5. Block in the matching direction (CombatConfig.required_block) stops the hit
##     and costs the defender stamina; reaching 0 stamina breaks the guard.
##  6. If that matching block direction started at most PARRY_WINDOW ticks before
##     the hit, it is a perfect parry: the attacker is staggered.
##  7. A parry stance (diagonal mode) parries any frontal attack early in the
##     stance and blocks it later in the stance.

enum Outcome { HIT, BLOCK, PARRY }


static func is_invulnerable(k: KnightState) -> bool:
	return k.state == KnightState.S.ROLL and k.state_tick < CombatConfig.ms(CombatConfig.ROLL_IFRAMES_MS)

## Does the attacker's current attack shape overlap the target's body circle?
static func attack_reaches(att: KnightState, tgt: KnightState) -> bool:
	var a: Dictionary = CombatConfig.attack(att.attack_dir)
	return shape_overlaps(a, att.pos, att.forward(), tgt.pos, CombatConfig.KNIGHT_RADIUS)

static func shape_overlaps(a: Dictionary, origin: Vector2, fwd: Vector2, target: Vector2, radius: float) -> bool:
	var d := target - origin
	var u := d.dot(fwd)                       # along the facing
	var v := d.dot(Vector2(-fwd.y, fwd.x))    # sideways
	var rng: float = a["range"]
	match a["shape"]:
		"strip", "rect":
			return u >= -radius and u <= rng + radius and absf(v) <= float(a["half_width"]) + radius
		"arc":
			var dist := d.length()
			if dist > rng + radius:
				return false
			if dist <= radius:
				return true
			var ang := absf(fwd.angle_to(d))
			var slack := asin(clampf(radius / dist, 0.0, 1.0))
			return ang <= deg_to_rad(float(a["arc_deg"])) * 0.5 + slack
	return false

## Is `from_pos` inside the defender's front arc?
static func is_front(def: KnightState, from_pos: Vector2) -> bool:
	var d := from_pos - def.pos
	if d.length_squared() < 0.000001:
		return true
	return def.forward().dot(d.normalized()) >= cos(deg_to_rad(CombatConfig.FRONT_ARC_DEG * 0.5))

static func outcome(sim, att: KnightState, def: KnightState) -> int:
	if not is_front(def, att.pos):
		return Outcome.HIT
	var window := CombatConfig.ms(CombatConfig.PARRY_WINDOW_MS)
	if def.state == KnightState.S.PARRY_STANCE:
		return Outcome.PARRY if def.state_tick <= window else Outcome.BLOCK
	if def.blocking and def.block_dir == CombatConfig.required_block(att.attack_dir):
		return Outcome.PARRY if sim.tick - def.block_since <= window else Outcome.BLOCK
	return Outcome.HIT

static func resolve(sim) -> void:
	var k: Array = sim.knights
	var connects := [false, false]
	for i in 2:
		var a: KnightState = k[i]
		var b: KnightState = k[1 - i]
		connects[i] = a.state == KnightState.S.ACTIVE and not a.attack_has_hit \
			and b.state != KnightState.S.DEAD and not is_invulnerable(b) and attack_reaches(a, b)
	if connects[0] and connects[1]:
		if k[0].active_start < k[1].active_start:
			connects[1] = false
		elif k[1].active_start < k[0].active_start:
			connects[0] = false
	var results := []
	for i in 2:
		if connects[i]:
			results.append([i, outcome(sim, k[i], k[1 - i])])
	for r in results:
		_apply(sim, k[r[0]], k[1 - r[0]], r[1])

static func _apply(sim, att: KnightState, def: KnightState, result: int) -> void:
	var a: Dictionary = CombatConfig.attack(att.attack_dir)
	att.attack_has_hit = true
	var ev := {"attacker": att.id, "target": def.id, "dir": att.attack_dir,
		"pos": (att.pos + def.pos) * 0.5}
	if def.is_dummy:
		def.last_hit_dir = att.attack_dir
		def.last_hit_side = _side_name(def, att.pos)
		def.last_hit_result = "HIT"
		def.hits_taken += 1
		ev["type"] = "hit"
		ev["damage"] = a["damage"]
		sim.freeze = maxi(sim.freeze, CombatConfig.ms(CombatConfig.HITSTOP_HIT_MS))
		sim.emit_event(ev)
		return
	match result:
		Outcome.HIT:
			def.hp = maxi(0, def.hp - int(a["damage"]))
			def.blocking = false
			def.combo_count = 0
			var push := def.pos - att.pos
			def.kb_dir = push.normalized() if push.length_squared() > 0.000001 else att.forward()
			def.kb_ticks = CombatConfig.ms(CombatConfig.KNOCKBACK_MS)
			if def.hp <= 0:
				def.set_state(KnightState.S.DEAD)
				ev["ko"] = true
			else:
				def.set_state(KnightState.S.STAGGER, CombatConfig.ms(CombatConfig.HIT_STUN_MS))
				def.stagger_kind = KnightState.Stagger.HIT
			ev["type"] = "hit"
			ev["damage"] = a["damage"]
			ev["back"] = not is_front(def, att.pos)
			sim.freeze = maxi(sim.freeze, CombatConfig.ms(CombatConfig.HITSTOP_HIT_MS))
		Outcome.BLOCK:
			KnightLogic.spend(def, CombatConfig.BLOCK_STAMINA)
			att.set_state(KnightState.S.RECOVERY, int(a["recovery"]))
			ev["type"] = "block"
			if def.stamina <= 0.0:
				def.blocking = false
				def.set_state(KnightState.S.STAGGER, CombatConfig.ms(CombatConfig.GUARD_BREAK_STAGGER_MS))
				def.stagger_kind = KnightState.Stagger.GUARD_BREAK
				ev["type"] = "guard_break"
		Outcome.PARRY:
			att.set_state(KnightState.S.STAGGER, CombatConfig.ms(CombatConfig.PARRY_STAGGER_MS))
			att.stagger_kind = KnightState.Stagger.PARRIED
			att.combo_count = 0
			if def.state == KnightState.S.PARRY_STANCE:
				def.set_state(KnightState.S.IDLE)
			ev["type"] = "parry"
			sim.freeze = maxi(sim.freeze, CombatConfig.ms(CombatConfig.HITSTOP_PARRY_MS))
	sim.emit_event(ev)

static func _side_name(def: KnightState, from_pos: Vector2) -> String:
	var d := (from_pos - def.pos).normalized()
	var f := def.forward()
	var fwd := f.dot(d)
	var side := Vector2(-f.y, f.x).dot(d)
	if fwd >= 0.7071:
		return "FRONT"
	if fwd <= -0.7071:
		return "BACK"
	return "RIGHT" if side > 0.0 else "LEFT"

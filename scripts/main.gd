extends Node3D
## Wires the pure simulation to input, AI, visuals, HUD and replays.
## Simulation runs only in _physics_process (60 Hz); everything else just reads it.
##
## Run headless determinism check:  godot --headless --path . -- --selftest
## Watch AI vs AI:                    godot --path . -- --demo
## Screenshot after N seconds:        godot --path . -- --demo --shot=C:/tmp/a.png:4

signal audio_event(type: String, data: Dictionary)   # placeholder hook for sounds

enum Mode { LIVE, REPLAY }

const HELP := "WASD move (camera-relative, you always face the opponent)  ·  LMB hold + gesture + release: attack (↑ overhead  ← → cut  ↓ thrust)  ·  RMB hold + gesture: block  ·  Shift roll  ·  Space dash\nR restart  ·  P replay  ·  T dummy/AI  ·  F1 debug  ·  F2 AI level  ·  F3 camera (shoulder / top)  ·  F4 parry mode  ·  F6 graphics style"

var sim: CombatSim
var ai: AIController
var replay: Replay
var playback: Replay
var mode := Mode.LIVE
var training := true   # start against the training dummy (T switches to the AI)
var difficulty: String = CombatConfig.AI_DEFAULT_DIFFICULTY
var ai_seed := 0
var debug := false

var _views: Array[KnightView] = []
var _rig: CameraRig
var _hud: Hud
var _vfx: Vfx
var _debug_draw: DebugDraw
var _input: PlayerInput
var _replay_index := 0
var _replay_diverged := -1
var _match_counter := 0
var _demo_ai: AIController          # --demo: an AI also drives the blue knight
var _shot_path := ""
var _shot_time := 0.0


func _ready() -> void:
	# The visual style must be known before the arena and knights are built.
	# Only the first launch reads --look, so F6 cycling survives scene reloads.
	if not Look.arg_applied:
		Look.arg_applied = true
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--look=") and Look.PRESETS.has(arg.substr(7)):
				Look.current = arg.substr(7)
	if "--selftest" in OS.get_cmdline_user_args():
		_selftest()
		return
	add_child(ArenaView.new())
	_vfx = Vfx.new()
	add_child(_vfx)
	_rig = CameraRig.new()
	add_child(_rig)
	for i in 2:
		var v := KnightView.new()
		v.team_color = Color(0.3, 0.5, 0.95) if i == 0 else Color(0.92, 0.32, 0.3)
		v.display_name = "P1" if i == 0 else "AI"
		v.vfx = _vfx
		add_child(v)
		_views.append(v)
	_debug_draw = DebugDraw.new()
	add_child(_debug_draw)
	_input = PlayerInput.new()
	_input.rig = _rig
	add_child(_input)
	_hud = Hud.new()
	add_child(_hud)
	_hud.set_help(HELP)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			var parts := arg.substr(7).rsplit(":", true, 1)
			_shot_path = parts[0]
			_shot_time = float(parts[1]) if parts.size() > 1 else 3.0
		elif arg == "--training":
			training = true
		elif arg == "--debug":
			debug = true
	start_match()

func start_match() -> void:
	_match_counter += 1
	ai_seed = hash([Time.get_ticks_usec(), _match_counter]) & 0x7fffffff
	sim = CombatSim.new()
	sim.setup(training)
	ai = AIController.new(1, ai_seed, difficulty)
	if "--demo" in OS.get_cmdline_user_args():
		_demo_ai = AIController.new(0, ai_seed + 1, "hard")
	replay = Replay.new()
	replay.begin(sim, ai_seed, difficulty)
	mode = Mode.LIVE
	_input.reset()
	_views[1].display_name = "DUMMY" if training else "AI (%s)" % difficulty
	_views[1]._label.text = _views[1].display_name
	_hud.set_names("BLUE  -  you", ("RED  -  training dummy" if training else "RED  -  AI %s" % difficulty))
	_hud.set_status("")
	_snap_views()

func _snap_views() -> void:
	for i in 2:
		_views[i].sync_from(sim.knights[i], true)
	var a: KnightState = sim.knights[0]
	var b: KnightState = sim.knights[1]
	_rig.follow(Vector3(a.pos.x, 0, a.pos.y), Vector3(b.pos.x, 0, b.pos.y), 0.0, true)

func _physics_process(_delta: float) -> void:
	if sim == null:
		return
	if mode == Mode.LIVE:
		var p0 := _demo_ai.think(sim) if _demo_ai != null else _input.produce(sim.knights[0].pos, sim.knights[1].pos)
		var frames := [p0, InputFrame.new() if sim.training else ai.think(sim)]
		sim.step(frames)
		replay.record(frames, sim)
	elif _replay_index < playback.length():
		sim.step(playback.frames_at(_replay_index))
		if _replay_diverged < 0 and sim.checksum() != playback.checksums[_replay_index]:
			_replay_diverged = _replay_index
		_replay_index += 1
		if _replay_index == playback.length():
			_finish_replay()
	for i in 2:
		_views[i].sync_from(sim.knights[i])
	_handle_events(sim.events)

func _process(delta: float) -> void:
	if sim == null:
		return
	if _shot_path != "":
		_shot_time -= delta
		if _shot_time <= 0.0:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()
			_shot_path = ""
	_rig.follow(_views[0].position, _views[1].position, delta)
	_views[0]._label.visible = _rig.mode != CameraRig.Mode.SHOULDER
	if mode == Mode.LIVE:
		_views[0].set_preview(_input.preview_kind, _input.preview_dir)
	else:
		_views[0].set_preview("", -1)
	_hud.update_from(sim, delta)
	if debug:
		_debug_draw.draw(sim)
		_hud.set_debug(true, _debug_text())
	else:
		_debug_draw.clear()
		_hud.set_debug(false, "")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart"):
		start_match()
	elif event.is_action_pressed("debug"):
		debug = not debug
	elif event.is_action_pressed("replay"):
		_start_replay()
	elif event.is_action_pressed("toggle_opponent"):
		training = not training
		start_match()
	elif event.is_action_pressed("ai_difficulty"):
		var names := CombatConfig.AI_DIFFICULTIES.keys()
		difficulty = names[(names.find(difficulty) + 1) % names.size()]
		start_match()
	elif event.is_action_pressed("toggle_camera"):
		_rig.next_mode()
	elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		# Visual style preset: rebuild the scene with the next Look.
		Look.next()
		get_tree().reload_current_scene()
	elif event.is_action_pressed("toggle_parry_mode"):
		_input.parry_mode = "diagonal" if _input.parry_mode == "rmb" else "rmb"
		_hud.set_status("Parry mode: %s" % ("LMB diagonal gesture ↖ ↗" if _input.parry_mode == "diagonal" else "RMB block"))

# --- Replays ---

func _start_replay() -> void:
	var source := replay if mode == Mode.LIVE else playback
	if source == null or source.length() == 0:
		return
	playback = source
	playback.save_to_disk()
	var bad := playback.verify()
	if bad < 0:
		_hud.set_status("REPLAY OK  (%d ticks re-simulated from inputs)" % playback.length())
	else:
		_hud.set_status("REPLAY DESYNC at tick %d" % bad, false)
	sim = CombatSim.new()
	sim.load_state(playback.initial_state)
	mode = Mode.REPLAY
	_replay_index = 0
	_replay_diverged = -1
	_snap_views()

func _finish_replay() -> void:
	var same_end := var_to_bytes(sim.save_state()) == var_to_bytes(playback.final_state)
	if _replay_diverged < 0 and same_end:
		_hud.set_status("REPLAY OK  -  final HP %d / %d and positions identical" % [sim.knights[0].hp, sim.knights[1].hp])
	else:
		_hud.set_status("REPLAY DESYNC at tick %d" % maxi(_replay_diverged, 0), false)

# --- Feedback (visual only) ---

func _handle_events(events: Array) -> void:
	for ev in events:
		var p := Vector3.ZERO
		if ev.has("pos"):
			p = Vector3(ev["pos"].x, 0.6, ev["pos"].y)
		match ev["type"]:
			"hit":
				_views[ev["target"]].flash(1.0)
				_views[ev["target"]].shake(1.0)
				_vfx.sparks(p, Color(1, 0.95, 0.8), 14, 3.0)
				_rig.shake(ev.get("damage", 20) / 30.0)
			"block":
				_vfx.sparks(p, Color(1, 0.85, 0.3), 18, 4.0, 0.04)
				_rig.shake(0.3)
			"parry":
				_vfx.sparks(p, Color(1, 1, 0.6), 36, 6.0, 0.06)
				_vfx.ring(Vector3(p.x, 0.05, p.z), Color(1, 0.95, 0.5), 2.2, 0.35)
				_views[ev["attacker"]].flash(0.6)
				_rig.parry_zoom()
				_rig.shake(0.5)
			"guard_break":
				_vfx.sparks(p, Color(1, 0.4, 0.3), 30, 5.0)
				_vfx.ring(Vector3(p.x, 0.05, p.z), Color(1, 0.3, 0.25), 1.8)
				_views[ev["target"]].flash(0.8)
				_rig.shake(0.8)
			"feint":
				_vfx.ring(Vector3(p.x, 0.05, p.z), Color(1, 1, 1), 0.9, 0.2)
		audio_event.emit(ev["type"], ev)

# --- Debug overlay ---

func _debug_text() -> String:
	var lines := []
	lines.append("tick %d   phase %s (%d)   hitstop %d   %s" % [sim.tick, CombatSim.PHASE_NAMES[sim.phase], sim.phase_tick, sim.freeze,
		"REPLAY %d/%d" % [_replay_index, playback.length()] if mode == Mode.REPLAY else "LIVE rec %d" % replay.length()])
	lines.append("checksum %x   parry mode %s   camera %s" % [sim.checksum() & 0xffffffff, _input.parry_mode, CameraRig.Mode.keys()[_rig.mode].to_lower()])
	lines.append("")
	for k: KnightState in sim.knights:
		var who := "P1" if k.id == 0 else ("DUMMY" if k.is_dummy else "AI")
		var phase: String = KnightState.STATE_NAMES[k.state]
		var timing := "%d/%d t" % [k.state_tick, k.state_len] if k.state_len > 0 else "%d t" % k.state_tick
		var atk: String = CombatConfig.DIR_NAMES[k.attack_dir] if k.attack_dir >= 0 else "-"
		lines.append("%-5s %-9s %-10s atk %-6s combo %d  hp %3d  st %5.1f" % [who, phase, timing, atk, k.combo_count, k.hp, k.stamina])
		var blk := "-"
		if k.blocking:
			var since := sim.tick - k.block_since
			var open := since <= CombatConfig.ms(CombatConfig.PARRY_WINDOW_MS)
			blk = "%s for %d t  parry window %s" % [CombatConfig.DIR_NAMES[k.block_dir], since, "OPEN" if open else "closed"]
		lines.append("      block %s   buffer %s   dash-cancel %s" % [blk,
			KnightState.Act.keys()[k.buf_action] + (" age %d" % k.buf_age if k.buf_action != KnightState.Act.NONE else ""),
			"used" if k.dash_cancel_used else "ready"])
	if not sim.training:
		lines.append("AI: %s  mode %s  seed %d" % [difficulty, ai.mode_name(), ai_seed])
	lines.append("")
	lines.append("frame data (ticks @60Hz): windup / active / recovery   dmg  stam")
	for d in CombatConfig.ATTACKS:
		var a: Dictionary = CombatConfig.attack(d)
		lines.append("  %-13s %2d / %2d / %2d   %3d  %3d" % [a["name"], a["windup"], a["active"], a["recovery"], a["damage"], a["stamina"]])
	lines.append("parry window %d t   roll %d t (iframes %d)   dash %d t   buffer %d t" % [
		CombatConfig.ms(CombatConfig.PARRY_WINDOW_MS), CombatConfig.ms(CombatConfig.ROLL_MS),
		CombatConfig.ms(CombatConfig.ROLL_IFRAMES_MS), CombatConfig.ms(CombatConfig.DASH_MS), CombatConfig.INPUT_BUFFER_TICKS])
	return "\n".join(lines)

# --- Headless determinism self test (AI vs AI) ---

func _selftest() -> void:
	var ok := true
	var s := CombatSim.new()
	s.setup(false)
	var bots := [AIController.new(0, 12345, "hard"), AIController.new(1, 67890, "normal")]
	var rec := Replay.new()
	rec.begin(s, 67890, "normal")
	var counts := {}
	var snap: Array = []
	var snap_at := 1500
	var total := 7200
	for t in total:
		var frames := [bots[0].think(s), bots[1].think(s)]
		s.step(frames)
		rec.record(frames, s)
		for ev in s.events:
			counts[ev["type"]] = counts.get(ev["type"], 0) + 1
		if t == snap_at:
			snap = s.save_state()
	# 1) Full replay from inputs.
	var bad := rec.verify()
	print("replay verify: ", "OK" if bad < 0 else "DESYNC at %d" % bad)
	ok = ok and bad < 0
	# 2) Snapshot load + re-simulation from the middle (rollback-style).
	var s2 := CombatSim.new()
	s2.load_state(snap)
	for t in range(snap_at + 1, total):
		s2.step(rec.frames_at(t))
		if s2.checksum() != rec.checksums[t]:
			print("snapshot resim DESYNC at ", t)
			ok = false
			break
	print("snapshot resim: ", "OK" if ok else "FAIL")
	print("events: ", counts)
	print("score %d:%d  phase %s  round %d  hp %d/%d" % [s.wins[0], s.wins[1], CombatSim.PHASE_NAMES[s.phase], s.round_no, s.knights[0].hp, s.knights[1].hp])
	print("SELFTEST ", "OK" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)

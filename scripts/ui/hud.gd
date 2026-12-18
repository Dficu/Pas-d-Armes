class_name Hud
extends CanvasLayer
## Screen-space UI: HP/stamina in the corners, round pips, announcements,
## controls help and the F1 debug panel. Reads state, never changes it.

var _bars := []        # per player: {hp, hp_ghost, st, name, pips}
var _center: Label
var _sub: Label
var _top: Label
var _status: Label
var _debug_panel: PanelContainer
var _debug_label: Label
var _help: Label
var _flash_t := 0.0


func _ready() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for i in 2:
		_bars.append(_make_player_panel(root, i))

	_top = _label(root, 26, Color(1, 1, 1))
	_place(_top, 0.5, 0.0, -200, 14, 200, 54)
	_top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_center = _label(root, 96, Color(1, 0.95, 0.8))
	_place(_center, 0.5, 0.5, -600, -160, 600, -30)
	_center.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_sub = _label(root, 30, Color(1, 1, 1))
	_place(_sub, 0.5, 0.5, -600, -20, 600, 24)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_status = _label(root, 26, Color(0.6, 1, 0.6))
	_place(_status, 0.5, 0.0, -500, 56, 500, 92)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_help = _label(root, 17, Color(1, 1, 1, 0.85))
	_help.anchor_left = 0.0
	_help.anchor_right = 1.0
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_top = -58
	_help.offset_bottom = -6
	_help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_debug_panel = PanelContainer.new()
	_debug_panel.position = Vector2(16, 120)
	_debug_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.6)
	sb.set_content_margin_all(10)
	_debug_panel.add_theme_stylebox_override("panel", sb)
	root.add_child(_debug_panel)
	_debug_label = Label.new()
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	_debug_label.add_theme_font_override("font", mono)
	_debug_label.add_theme_font_size_override("font_size", 15)
	_debug_panel.add_child(_debug_label)
	_debug_panel.visible = false

## Anchors a control at (ax, ay) of the screen with explicit offsets.
func _place(c: Control, ax: float, ay: float, l: float, t: float, r: float, b: float) -> void:
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b

func _label(parent: Control, size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.1, 0.08, 0.12))
	l.add_theme_constant_override("outline_size", maxi(6, size / 6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _rect(parent: Control, color: Color, pos: Vector2, size: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.position = pos
	r.size = size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _make_player_panel(root: Control, i: int) -> Dictionary:
	var box := Control.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if i == 0:
		_place(box, 0.0, 0.0, 24, 18, 444, 118)
	else:
		_place(box, 1.0, 0.0, -444, 18, -24, 118)
	root.add_child(box)
	var team := Color(0.35, 0.55, 1.0) if i == 0 else Color(1.0, 0.38, 0.35)
	var name_l := _label(box, 24, team.lightened(0.3))
	name_l.size = Vector2(420, 30)
	if i == 1:
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rect(box, Color(0, 0, 0, 0.55), Vector2(0, 34), Vector2(420, 24))
	var ghost := _rect(box, Color(1, 1, 1, 0.8), Vector2(2, 36), Vector2(416, 20))
	var hp := _rect(box, team, Vector2(2, 36), Vector2(416, 20))
	_rect(box, Color(0, 0, 0, 0.55), Vector2(0, 62), Vector2(420, 12))
	var st := _rect(box, Color(0.95, 0.85, 0.35), Vector2(2, 64), Vector2(416, 8))
	var pips := []
	for p in CombatConfig.ROUNDS_TO_WIN:
		var x := 4 + p * 26 if i == 0 else 420 - 22 - p * 26
		pips.append(_rect(box, Color(0, 0, 0, 0.5), Vector2(x, 80), Vector2(18, 18)))
	return {"box": box, "name": name_l, "hp": hp, "ghost": ghost, "st": st, "pips": pips, "right": i == 1}

func _set_fill(r: ColorRect, frac: float, right_aligned: bool) -> void:
	var w := 416.0 * clampf(frac, 0.0, 1.0)
	r.size.x = w
	r.position.x = 2 + (416.0 - w if right_aligned else 0.0)

func set_names(a: String, b: String) -> void:
	_bars[0]["name"].text = a
	_bars[1]["name"].text = b

func update_from(sim: CombatSim, delta: float) -> void:
	for i in 2:
		var k: KnightState = sim.knights[i]
		var b: Dictionary = _bars[i]
		var hp_frac := float(k.hp) / CombatConfig.MAX_HP
		_set_fill(b["hp"], hp_frac, b["right"])
		var ghost: ColorRect = b["ghost"]
		var gw := maxf(416.0 * hp_frac, ghost.size.x - delta * 160.0)
		ghost.size.x = gw
		ghost.position.x = 2 + (416.0 - gw if b["right"] else 0.0)
		_set_fill(b["st"], k.stamina / CombatConfig.MAX_STAMINA, b["right"])
		b["st"].color = Color(0.95, 0.85, 0.35) if k.stamina > 20.0 else Color(1.0, 0.45, 0.2)
		var team := Color(0.35, 0.55, 1.0) if i == 0 else Color(1.0, 0.38, 0.35)
		for p in b["pips"].size():
			b["pips"][p].color = team.lightened(0.2) if sim.wins[i] > p else Color(0, 0, 0, 0.5)
		b["pips"][0].get_parent().visible = true
	for p in _bars[1]["pips"]:
		p.visible = not sim.training
	for p in _bars[0]["pips"]:
		p.visible = not sim.training

	_top.text = "TRAINING" if sim.training else "ROUND %d   %ds" % [sim.round_no,
		maxi(0, (CombatConfig.ms(CombatConfig.ROUND_TIME_LIMIT_MS) - (sim.phase_tick if sim.phase == CombatSim.Phase.FIGHT else 0)) / CombatConfig.TICK_RATE)]

	_center.text = ""
	_sub.text = ""
	match sim.phase:
		CombatSim.Phase.COUNTDOWN:
			var left := CombatConfig.ms(CombatConfig.COUNTDOWN_MS) - sim.phase_tick
			_center.text = str(ceili(left / float(CombatConfig.TICK_RATE)))
			_sub.text = "Round %d" % sim.round_no
		CombatSim.Phase.FIGHT:
			if sim.phase_tick < 40 and not sim.training:
				_center.text = "FIGHT!"
		CombatSim.Phase.ROUND_END:
			_center.text = "DRAW" if sim.round_winner == 2 else ("BLUE" if sim.round_winner == 0 else "RED") + " TAKES THE ROUND"
			_center.add_theme_font_size_override("font_size", 64)
		CombatSim.Phase.MATCH_END:
			_center.text = ("BLUE" if sim.match_winner == 0 else "RED") + " WINS THE PAS D'ARMES"
			_center.add_theme_font_size_override("font_size", 56)
			_sub.text = "%d : %d    -   R: new duel    P: watch replay" % [sim.wins[0], sim.wins[1]]
	if sim.phase == CombatSim.Phase.COUNTDOWN or sim.phase == CombatSim.Phase.FIGHT:
		_center.add_theme_font_size_override("font_size", 96)

func set_status(text: String, ok := true) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", Color(0.6, 1, 0.6) if ok else Color(1, 0.45, 0.4))

func set_help(text: String) -> void:
	_help.text = text

func set_debug(visible_: bool, text: String) -> void:
	_debug_panel.visible = visible_
	if visible_:
		_debug_label.text = text

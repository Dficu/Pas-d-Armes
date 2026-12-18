class_name DebugDraw
extends MeshInstance3D
## F1 overlay in the world: body circles, facing, attack hitboxes
## (grey = windup preview, red = active, dim = recovery), front arcs while
## blocking (green = parry window open), columns and the arena limit.
## Shapes come from the same CombatConfig data the rules use.

var _im := ImmediateMesh.new()


func _ready() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.no_depth_test = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material_override = m

func clear() -> void:
	_im.clear_surfaces()

func draw(sim: CombatSim) -> void:
	_im.clear_surfaces()
	_im.surface_begin(Mesh.PRIMITIVE_LINES)
	var r := CombatConfig.KNIGHT_RADIUS
	for k: KnightState in sim.knights:
		var col := Color(0.3, 0.6, 1.0) if k.id == 0 else Color(1.0, 0.4, 0.35)
		if CombatRules.is_invulnerable(k):
			col = Color(1, 1, 1, 0.5)
		_circle(k.pos, r, col)
		_line(k.pos, k.pos + k.forward() * 0.6, col)
		if k.attack_dir >= 0 and k.state in [KnightState.S.WINDUP, KnightState.S.ACTIVE, KnightState.S.RECOVERY]:
			var c := Color(0.7, 0.7, 0.7, 0.7)
			if k.state == KnightState.S.ACTIVE:
				c = Color(1, 0.1, 0.1) if not k.attack_has_hit else Color(1, 0.6, 0.1)
			elif k.state == KnightState.S.RECOVERY:
				c = Color(0.5, 0.2, 0.2, 0.35)
			_shape(CombatConfig.attack(k.attack_dir), k.pos, k.forward(), c)
		if k.blocking or k.state == KnightState.S.PARRY_STANCE:
			var parry_open := (sim.tick - k.block_since) <= CombatConfig.ms(CombatConfig.PARRY_WINDOW_MS)
			if k.state == KnightState.S.PARRY_STANCE:
				parry_open = k.state_tick <= CombatConfig.ms(CombatConfig.PARRY_WINDOW_MS)
			_arc(k.pos, k.forward(), r + 0.25, deg_to_rad(CombatConfig.FRONT_ARC_DEG), Color(0.2, 1, 0.3) if parry_open else Color(0.9, 0.9, 0.3))
	for c in CombatConfig.COLUMNS:
		_circle(c, CombatConfig.COLUMN_RADIUS, Color(1, 1, 1, 0.5))
	# 1 m grid to judge distances.
	var h := int(CombatConfig.ARENA_HALF)
	for i in range(-h, h + 1):
		_line(Vector2(i, -h), Vector2(i, h), Color(1, 1, 1, 0.12))
		_line(Vector2(-h, i), Vector2(h, i), Color(1, 1, 1, 0.12))
	var lim := CombatConfig.ARENA_HALF - CombatConfig.WALL_THICKNESS
	var pts := [Vector2(-lim, -lim), Vector2(lim, -lim), Vector2(lim, lim), Vector2(-lim, lim)]
	for i in 4:
		_line(pts[i], pts[(i + 1) % 4], Color(1, 1, 1, 0.4))
	_im.surface_end()

func _v(p: Vector2) -> Vector3:
	return Vector3(p.x, 0.06, p.y)

func _line(a: Vector2, b: Vector2, c: Color) -> void:
	_im.surface_set_color(c)
	_im.surface_add_vertex(_v(a))
	_im.surface_add_vertex(_v(b))

func _circle(center: Vector2, radius: float, c: Color) -> void:
	var n := 24
	for i in n:
		var a0 := TAU * i / n
		var a1 := TAU * (i + 1) / n
		_line(center + Vector2(cos(a0), sin(a0)) * radius, center + Vector2(cos(a1), sin(a1)) * radius, c)

func _arc(center: Vector2, fwd: Vector2, radius: float, width: float, c: Color) -> void:
	var n := 16
	var base := fwd.angle()
	for i in n:
		var a0 := base - width * 0.5 + width * i / n
		var a1 := base - width * 0.5 + width * (i + 1) / n
		_line(center + Vector2(cos(a0), sin(a0)) * radius, center + Vector2(cos(a1), sin(a1)) * radius, c)

func _shape(a: Dictionary, o: Vector2, f: Vector2, c: Color) -> void:
	var rt := Vector2(-f.y, f.x)
	var rng: float = a["range"]
	match a["shape"]:
		"arc":
			var w := deg_to_rad(float(a["arc_deg"]))
			_arc(o, f, rng, w, c)
			_line(o, o + f.rotated(-w * 0.5) * rng, c)
			_line(o, o + f.rotated(w * 0.5) * rng, c)
		_:
			var hw: float = a["half_width"]
			var p := [o - rt * hw, o + rt * hw, o + rt * hw + f * rng, o - rt * hw + f * rng]
			for i in 4:
				_line(p[i], p[(i + 1) % 4], c)

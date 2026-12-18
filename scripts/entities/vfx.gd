class_name Vfx
extends Node3D
## One-shot visual effects (sparks, rings, roll ghosts). Visual only; may use
## unseeded randomness because it never touches the simulation.


func sparks(pos: Vector3, color: Color, amount := 16, speed := 3.5, size := 0.05) -> void:
	var p := CPUParticles3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var m := Toon.flat(color, false)
	mesh.material = m
	p.mesh = mesh
	p.amount = amount
	p.one_shot = true
	p.explosiveness = 1.0
	p.lifetime = 0.35
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1))
	curve.add_point(Vector2(1, 0))
	p.scale_amount_curve = curve
	p.position = pos
	add_child(p)
	p.emitting = true
	_free_later(p, 1.0)

func ring(pos: Vector3, color: Color, radius := 1.2, time := 0.3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = Toon.sector_mesh(1.0, 360.0, 1, 1, 0.82)
	var m := Toon.flat(color, true, true)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.scale = Vector3.ONE * 0.2
	add_child(mi)
	var tw := create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3.ONE * radius, time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, time)
	tw.chain().tween_callback(mi.queue_free)

func ghost(pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.3
	s.height = 0.35
	mi.mesh = s
	var c := color
	c.a = 0.35
	var m := Toon.flat(c)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos + Vector3(0, 0.2, 0)
	add_child(mi)
	var tw := create_tween().set_parallel()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.tween_property(mi, "scale", Vector3(1.3, 0.5, 1.3), 0.25)
	tw.chain().tween_callback(mi.queue_free)

func _free_later(n: Node, seconds: float) -> void:
	get_tree().create_timer(seconds).timeout.connect(n.queue_free)

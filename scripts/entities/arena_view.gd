class_name ArenaView
extends Node3D
## Placeholder courtyard: gridded floor, columns, low wall, light. Purely visual:
## collisions are computed by the simulation from CombatConfig.


func _ready() -> void:
	_build_environment()
	_build_floor()
	_build_columns()
	_build_wall()

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.53, 0.68, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.82, 0.95)
	env.ambient_light_energy = 0.4
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-58, -35, 0)
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.1
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

func _grid_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var base := Color(0.80, 0.73, 0.60)
	var line := Color(0.66, 0.58, 0.46)
	for y in n:
		for x in n:
			var c := base
			if x < 2 or y < 2:
				c = line
			elif (x + y) % 17 == 0:
				c = base.darkened(0.03)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)

func _build_floor() -> void:
	var half := CombatConfig.ARENA_HALF
	var plane := PlaneMesh.new()
	plane.size = Vector2(half * 2.0, half * 2.0)
	var m := StandardMaterial3D.new()
	m.albedo_texture = _grid_texture()
	m.uv1_scale = Vector3(half * 2.0, half * 2.0, 1)  # one cell = 1 m
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.roughness = 1.0
	Toon.add_mesh(self, plane, m)

	# Outer ground (grass) around the courtyard.
	var outer := PlaneMesh.new()
	outer.size = Vector2(120, 120)
	Toon.add_mesh(self, outer, Toon.mat(Color(0.47, 0.66, 0.42), false), Vector3(0, -0.02, 0))

	# Centre mark.
	var ring := Toon.add_mesh(self, Toon.sector_mesh(1.2, 360.0, 1, 1, 1.1), Toon.flat(Color(0.6, 0.5, 0.38, 0.6), true, true), Vector3(0, 0.005, 0))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _build_columns() -> void:
	var stone := Toon.mat(Color(0.80, 0.78, 0.84))
	var cap := Toon.mat(Color(0.70, 0.67, 0.75))
	for c in CombatConfig.COLUMNS:
		var p := Vector3(c.x, 0, c.y)
		Toon.add_mesh(self, Toon.cylinder(CombatConfig.COLUMN_RADIUS, 1.8), stone, p + Vector3(0, 0.9, 0))
		Toon.add_mesh(self, Toon.box(Vector3(1.4, 0.25, 1.4)), cap, p + Vector3(0, 0.12, 0))
		Toon.add_mesh(self, Toon.box(Vector3(1.4, 0.25, 1.4)), cap, p + Vector3(0, 1.85, 0))

func _build_wall() -> void:
	var half := CombatConfig.ARENA_HALF
	var t := CombatConfig.WALL_THICKNESS
	var h := 0.45
	var stone := Toon.mat(Color(0.74, 0.70, 0.78))
	var top := Toon.mat(Color(0.64, 0.60, 0.70))
	for side in 4:
		var horizontal := side < 2
		var sgn := -1.0 if side % 2 == 0 else 1.0
		var size := Vector3(half * 2.0, h, t) if horizontal else Vector3(t, h, half * 2.0)
		var pos := Vector3(0, h * 0.5, sgn * (half - t * 0.5)) if horizontal else Vector3(sgn * (half - t * 0.5), h * 0.5, 0)
		Toon.add_mesh(self, Toon.box(size), stone, pos)
		# Little crenels on top.
		var count := 10
		for i in count:
			var off := -half + (i + 0.5) * (half * 2.0 / count)
			var cp := Vector3(off, h + 0.1, pos.z) if horizontal else Vector3(pos.x, h + 0.1, off)
			Toon.add_mesh(self, Toon.box(Vector3(0.8, 0.2, t) if horizontal else Vector3(t, 0.2, 0.8)), top, cp)

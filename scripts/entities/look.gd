class_name Look
extends RefCounted
## Visual style presets (lighting, sky, colour grading, outlines). Visual only.
## Switch in game with F6 or start with  -- --look=<name>.

const ORDER := ["overcast", "day", "golden", "storybook", "moody"]
## Keys a preset may leave out.
const DEFAULTS := {"pbr": false, "hdri": "", "sky_energy": 1.0, "ssr": false}
const PRESETS := {
	"overcast": {
		"title": "Overcast (realistic PBR)", "pbr": true, "ssr": true,
		"hdri": "res://assets/hdri/kloofendal_48d_partly_cloudy_puresky_2k.hdr", "sky_energy": 1.0,
		"sun_rot": Vector3(-48, -28, 0), "sun_color": Color(0.94, 0.95, 1.0), "sun_energy": 1.25,
		"ambient": Color(0.70, 0.76, 0.86), "ambient_energy": 0.55,
		"sky_top": Color(0.55, 0.62, 0.72), "sky_horizon": Color(0.78, 0.82, 0.86), "ground_horizon": Color(0.50, 0.52, 0.50),
		"fog": Color(0.72, 0.77, 0.83), "fog_density": 0.007, "saturation": 0.92, "contrast": 1.06, "exposure": 1.0,
		"shade": Color(0.5, 0.55, 0.7), "outline": false,
	},
	"day": {
		"title": "Heroic day",
		"sun_rot": Vector3(-50, -35, 0), "sun_color": Color(1.0, 0.94, 0.82), "sun_energy": 1.3,
		"ambient": Color(0.62, 0.70, 0.88), "ambient_energy": 0.75,
		"sky_top": Color(0.28, 0.52, 0.92), "sky_horizon": Color(0.78, 0.88, 0.98), "ground_horizon": Color(0.56, 0.68, 0.48),
		"fog": Color(0.70, 0.82, 0.95), "fog_density": 0.004, "saturation": 1.0, "contrast": 1.05, "exposure": 1.0,
		"shade": Color(0.45, 0.55, 0.95), "outline": false,
	},
	"golden": {
		"title": "Golden hour",
		"sun_rot": Vector3(-24, -60, 0), "sun_color": Color(1.0, 0.72, 0.45), "sun_energy": 1.9,
		"ambient": Color(0.66, 0.55, 0.75), "ambient_energy": 0.6,
		"sky_top": Color(0.35, 0.42, 0.75), "sky_horizon": Color(1.0, 0.72, 0.52), "ground_horizon": Color(0.62, 0.50, 0.40),
		"fog": Color(0.95, 0.72, 0.58), "fog_density": 0.006, "saturation": 1.05, "contrast": 1.08, "exposure": 1.0,
		"shade": Color(0.50, 0.40, 0.85), "outline": false,
	},
	"storybook": {
		"title": "Storybook (outlined)",
		"sun_rot": Vector3(-55, -30, 0), "sun_color": Color(1.0, 0.97, 0.88), "sun_energy": 1.45,
		"ambient": Color(0.72, 0.78, 0.92), "ambient_energy": 0.9,
		"sky_top": Color(0.35, 0.62, 0.98), "sky_horizon": Color(0.86, 0.94, 1.0), "ground_horizon": Color(0.6, 0.75, 0.5),
		"fog": Color(0.80, 0.90, 1.0), "fog_density": 0.003, "saturation": 1.15, "contrast": 1.02, "exposure": 1.0,
		"shade": Color(0.5, 0.6, 1.0), "outline": true,
	},
	"moody": {
		"title": "Overcast, darker",
		"sun_rot": Vector3(-38, -20, 0), "sun_color": Color(0.85, 0.88, 0.95), "sun_energy": 1.0,
		"ambient": Color(0.50, 0.55, 0.62), "ambient_energy": 0.8,
		"sky_top": Color(0.38, 0.44, 0.52), "sky_horizon": Color(0.62, 0.66, 0.70), "ground_horizon": Color(0.40, 0.44, 0.38),
		"fog": Color(0.55, 0.60, 0.65), "fog_density": 0.012, "saturation": 0.85, "contrast": 1.15, "exposure": 0.95,
		"shade": Color(0.40, 0.45, 0.60), "outline": false,
	},
}

static var current := "overcast"
static var arg_applied := false


static func get_value(key: String) -> Variant:
	var p: Dictionary = PRESETS[current]
	return p[key] if p.has(key) else DEFAULTS[key]

static func next() -> void:
	current = ORDER[(ORDER.find(current) + 1) % ORDER.size()]

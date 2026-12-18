class_name Look
extends RefCounted
## Visual style: Albion-like hand-painted look (sun, sky, fog, grading).
## Visual only.

const VALUES := {
	"sun_rot": Vector3(-52, -38, 0), "sun_color": Color(1.0, 0.92, 0.78), "sun_energy": 1.55,
	"ambient_energy": 0.75,
	"sky_top": Color(0.30, 0.50, 0.80), "sky_horizon": Color(0.74, 0.82, 0.88), "ground_horizon": Color(0.40, 0.46, 0.34),
	"fog": Color(0.7, 0.78, 0.86), "fog_density": 0.011, "saturation": 1.06, "contrast": 1.06, "exposure": 1.0,
	"vignette": 0.22,
}


static func get_value(key: String) -> Variant:
	return VALUES[key]

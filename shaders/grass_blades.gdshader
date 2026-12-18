shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Geometry grass clumps (Albion-like): each blade is real geometry, coloured
// from the same painted patches as the ground below (so tufts melt into it),
// darker at the root, sunlit at the tip, swaying in gusts. Normals lean
// upward so the tufts light softly like the ground.
// UV.y: 0 at the root, 1 at the tip. COLOR.r: per-blade random.

uniform sampler2D noise_big : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_fine : filter_linear_mipmap, repeat_enable;
uniform vec4 grass_dark : source_color = vec4(0.20, 0.36, 0.11, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.33, 0.50, 0.15, 1.0);
uniform vec4 grass_light : source_color = vec4(0.52, 0.64, 0.22, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.62, 0.62, 0.30, 1.0);
uniform vec4 tip_tint : source_color = vec4(1.18, 1.12, 0.8, 1.0);
uniform float wind = 0.09;
uniform float up_normal = 0.75;

varying float vh;
varying vec3 vbase;
varying float vrand;

vec3 patch_color(vec2 p) {
	vec2 warp = vec2(texture(noise_big, p * 0.05).r, texture(noise_big, p * 0.05 + 0.37).r) - 0.5;
	vec2 q = p + warp * 2.5;
	float big = texture(noise_big, q * 0.03).r;
	float mid = texture(noise_big, q * 0.09 + 0.3).r;
	float fine = texture(noise_fine, p * 0.22).r;
	vec2 sp = vec2(p.x * 0.5 + p.y * 0.3, p.y * 1.4 - p.x * 0.7);
	float streak = texture(noise_fine, sp * 0.18).r;
	float g = big * 0.55 + mid * 0.45 + (streak - 0.5) * 0.3;
	vec3 grass = mix(grass_dark.rgb, grass_mid.rgb, smoothstep(0.38, 0.44, g));
	grass = mix(grass, grass_light.rgb, smoothstep(0.56, 0.62, g + (fine - 0.5) * 0.25));
	grass = mix(grass, grass_dry.rgb, smoothstep(0.66, 0.7, mid + (fine - 0.5) * 0.3) * 0.7);
	return grass;
}

void vertex() {
	vh = UV.y;
	vrand = COLOR.r;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vbase = patch_color(origin.xz);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Rolling gusts plus a quick flutter.
	float gust = texture(noise_big, w.xz * 0.04 + vec2(TIME * 0.05, TIME * 0.02)).r;
	float sway = (sin(TIME * 1.7 + w.x * 0.5 + w.z * 0.3) * 0.6 + 0.6) * gust * 1.6
		+ sin(TIME * 5.3 + vrand * 20.0) * 0.12;
	float bend = vh * vh * wind * sway;
	vec3 wdir = normalize(vec3(1.0, 0.0, 0.45));
	VERTEX += (inverse(mat3(MODEL_MATRIX)) * wdir) * bend;
	NORMAL = normalize(mix(NORMAL, inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 1.0, 0.0), up_normal));
}

void fragment() {
	vec3 root = vbase * 0.55;
	vec3 tip = vbase * tip_tint.rgb;
	vec3 c = mix(root, vbase, smoothstep(0.0, 0.45, vh));
	c = mix(c, tip, smoothstep(0.55, 1.0, vh));
	c *= 0.9 + vrand * 0.2;
	ALBEDO = clamp(c, 0.0, 1.0);
	ROUGHNESS = 0.9;
	BACKLIGHT = c * 0.35;
}

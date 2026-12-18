shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
// Albion-like tree crowns and bushes: lumpy geometry painted from dark
// blue-green underneath to sunlit yellow-green on top, leaf clusters from
// posterised noise, soft wrapped light, light through the leaves. With
// use_alpha it shades leaf cards (the fringe round each crown).

uniform vec4 leaf_dark : source_color = vec4(0.08, 0.20, 0.12, 1.0);
uniform vec4 leaf_mid : source_color = vec4(0.22, 0.42, 0.13, 1.0);
uniform vec4 leaf_light : source_color = vec4(0.58, 0.70, 0.22, 1.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float clump_scale = 0.9;
uniform bool use_alpha = false;
uniform sampler2D alpha_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform float wind = 0.03;

varying vec3 wpos;
varying vec3 wnrm;
varying float vtint;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 o = MODEL_MATRIX[3].xyz;
	vtint = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float sway = sin(TIME * 1.3 + wpos.x * 0.3 + wpos.z * 0.2) * wind * max(wpos.y - 1.0, 0.0) * 0.3;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(sway, 0.0, sway * 0.4);
}

void fragment() {
	if (use_alpha) {
		vec4 a = texture(alpha_tex, UV);
		if (a.a < 0.4) {
			discard;
		}
	}
	vec3 n = normalize(wnrm);
	// Leaf clusters: posterised noise in three planes.
	vec3 w = pow(abs(n), vec3(3.0));
	w /= (w.x + w.y + w.z);
	vec3 p = wpos * clump_scale;
	float cl = texture(noise_tex, p.zy * 0.5).r * w.x + texture(noise_tex, p.xz * 0.5).r * w.y + texture(noise_tex, p.xy * 0.5).r * w.z;
	float step1 = smoothstep(0.4, 0.55, cl);
	float step2 = smoothstep(0.56, 0.68, cl);
	// Painted light: underside dark, top bright, clusters catch light.
	float up = n.y * 0.5 + 0.5;
	float t = clamp(up * 0.75 + step1 * 0.2 + step2 * 0.2 - 0.12, 0.0, 1.0);
	vec3 c = mix(leaf_dark.rgb, leaf_mid.rgb, smoothstep(0.15, 0.55, t));
	c = mix(c, leaf_light.rgb, smoothstep(0.6, 0.95, t));
	c *= 0.9 + vtint * 0.2;
	if (use_alpha) {
		c *= 0.85 + texture(alpha_tex, UV).r * 0.25;
	}
	ALBEDO = clamp(c, 0.0, 1.0);
	ROUGHNESS = 0.85;
	BACKLIGHT = c * 0.5;
	AO = mix(0.55, 1.0, up);
}

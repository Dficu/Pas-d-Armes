shader_type spatial;
render_mode cull_disabled;
// Painted foliage: the scanned plant supplies only its silhouette (alpha);
// colour is a saturated root-to-tip gradient with per-instance variation,
// normals lean upward for soft, even lighting, and it sways in the wind.

uniform sampler2D alpha_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 base_color : source_color = vec4(0.16, 0.36, 0.12, 1.0);
uniform vec4 tip_color : source_color = vec4(0.62, 0.82, 0.25, 1.0);
uniform float height = 0.4;
uniform float variation = 0.18;
uniform float detail = 0.25;      // how much of the scan's luminance shows through
uniform float wind = 0.04;
uniform float up_normal = 0.7;

varying float vh;
varying float vtint;

float hash(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

void vertex() {
	vh = clamp(VERTEX.y / height, 0.0, 1.0);
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 origin = MODEL_MATRIX[3].xyz;
	vtint = hash(origin.x * 0.73 + origin.z * 1.31 + float(INSTANCE_ID));
	float sway = sin(TIME * 1.6 + w.x * 0.45 + w.z * 0.35) + 0.4 * sin(TIME * 3.7 + w.x * 1.3);
	VERTEX.x += sway * wind * vh * vh;
	VERTEX.z += sway * wind * 0.5 * vh * vh;
}

void fragment() {
	vec4 t = texture(alpha_tex, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	vec3 c = mix(base_color.rgb, tip_color.rgb, smoothstep(0.0, 1.0, vh));
	c *= 1.0 + (vtint - 0.5) * variation * 2.0;
	float lum = dot(t.rgb, vec3(0.333));
	c *= mix(1.0, 0.6 + lum * 1.4, detail);
	ALBEDO = clamp(c, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(FRONT_FACING ? NORMAL : -NORMAL, up, up_normal));
	BACKLIGHT = c * 0.4;
}

void light() {
	float d = smoothstep(-0.4, 1.0, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI * d;
}

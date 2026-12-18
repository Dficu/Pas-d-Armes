shader_type spatial;
// Hand-painted look (WoW / Torchlight style): saturated colour, a painted
// light-to-dark gradient over the object's height, soft wrapped lighting, a
// crisp stylised highlight for metal and a gentle rim. Textures, when used, are
// sampled blurred (high mip) so they read as brush work, not photographs.

uniform vec4 color : source_color = vec4(1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int tex_mode = 0;            // 0 none, 1 triplanar local, 2 triplanar world, 3 mesh UV
uniform float tex_scale = 1.0;
uniform float tex_lod = 2.5;         // blur of the texture (painterly)
uniform float tex_strength = 1.0;
uniform float saturation = 1.25;
uniform float grad_bottom = 0.0;     // local height of the dark end
uniform float grad_top = 1.0;        // local height of the bright end
uniform float grad_strength = 0.35;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float noise_strength = 0.08;
uniform float spec_strength = 0.0;   // stylised highlight (metal)
uniform float spec_size = 0.9;
uniform vec4 spec_color : source_color = vec4(1.0, 0.97, 0.9, 1.0);
uniform float rim_strength = 0.12;
uniform vec4 rim_color : source_color = vec4(1.0, 0.95, 0.82, 1.0);
uniform float wrap = 0.35;           // how far light wraps into the shadow side
uniform vec4 shade_color : source_color = vec4(0.55, 0.6, 0.85, 1.0);  // tint of the dark side

varying vec3 lpos;
varying vec3 lnrm;
varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	lpos = VERTEX;
	lnrm = NORMAL;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

vec3 triplanar(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 x = textureLod(albedo_tex, p.zy * tex_scale, tex_lod).rgb;
	vec3 y = textureLod(albedo_tex, p.xz * tex_scale, tex_lod).rgb;
	vec3 z = textureLod(albedo_tex, p.xy * tex_scale, tex_lod).rgb;
	return x * w.x + y * w.y + z * w.z;
}

void fragment() {
	vec3 c = color.rgb;
	if (tex_mode == 1) {
		c *= mix(vec3(1.0), triplanar(lpos, lnrm) * 1.6, tex_strength);
	} else if (tex_mode == 2) {
		c *= mix(vec3(1.0), triplanar(wpos, wnrm) * 1.6, tex_strength);
	} else if (tex_mode == 3) {
		c *= mix(vec3(1.0), textureLod(albedo_tex, UV * tex_scale, tex_lod).rgb * 1.6, tex_strength);
	}
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(luma), c, saturation);
	// Painted vertical gradient: darker at the base, lighter on top.
	float h = clamp((lpos.y - grad_bottom) / max(grad_top - grad_bottom, 0.001), 0.0, 1.0);
	c *= mix(1.0 - grad_strength, 1.0 + grad_strength * 0.35, h);
	// Brush variation.
	float n = texture(noise_tex, wpos.xz * 0.35 + vec2(wpos.y * 0.21)).r;
	c *= 1.0 + (n - 0.5) * noise_strength * 2.0;

	ALBEDO = clamp(c, 0.0, 1.0);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color.rgb * rim * rim_strength;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float d = smoothstep(-wrap, 1.0, ndl);
	vec3 lit = LIGHT_COLOR * ATTENUATION / PI;
	// Shadow side leans cool (painted ambient), lit side stays warm.
	DIFFUSE_LIGHT += lit * mix(shade_color.rgb * 0.35, vec3(1.0), d) * d;
	if (spec_strength > 0.0) {
		vec3 hv = normalize(VIEW + LIGHT);
		float s = smoothstep(spec_size, spec_size + 0.04, dot(NORMAL, hv));
		SPECULAR_LIGHT += spec_color.rgb * s * spec_strength * ATTENUATION * LIGHT_COLOR / PI;
	}
}

shader_type spatial;
render_mode diffuse_lambert_wrap, specular_schlick_ggx;
// Albion-like hand-painted surface under real lighting: flat painted colour
// with soft brush blotches, a painted dark-to-light gradient, a light top
// and darker underside (painted-in skylight), bright painted edges on the
// silhouette, optional moss on upward faces. Real sun, shadows and sky
// reflections still apply, so metal reads as metal without looking scanned.

uniform vec4 color : source_color = vec4(1.0);
uniform vec4 shade_tint : source_color = vec4(0.72, 0.74, 0.9, 1.0); // hue of the painted dark end
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform int tex_mode = 0;            // 0 none, 1 triplanar local, 2 triplanar world, 3 mesh UV
uniform float tex_scale = 1.0;
uniform float tex_lod = 2.0;
uniform float tex_strength = 1.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float brush = 0.12;          // painted blotches
uniform float brush_scale = 2.0;
uniform float grad_bottom = -0.25;   // local height of the dark end
uniform float grad_top = 0.25;
uniform float grad_strength = 0.3;
uniform float top_light = 0.18;      // brighter upward faces, darker undersides
uniform float edge = 0.25;           // painted bright rim
uniform vec4 edge_color : source_color = vec4(1.0, 0.96, 0.86, 1.0);
uniform float saturation = 1.08;
uniform float metallic = 0.0;
uniform float roughness = 0.75;
uniform float specular = 0.4;
uniform float moss = 0.0;
uniform vec4 moss_color : source_color = vec4(0.36, 0.52, 0.16, 1.0);
uniform float backlight = 0.0;       // light through thin cloth / leaves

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

float tri_noise(vec3 p, vec3 n) {
	vec3 w = pow(abs(n), vec3(3.0));
	w /= (w.x + w.y + w.z);
	return texture(noise_tex, p.zy).r * w.x + texture(noise_tex, p.xz).r * w.y + texture(noise_tex, p.xy).r * w.z;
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
	// Soft brush blotches, posterised a little so they read as paint.
	float n = tri_noise(wpos * brush_scale * 0.25, wnrm);
	float bl = smoothstep(0.35, 0.65, n);
	c *= 1.0 + (bl - 0.5) * brush * 2.0;
	// Painted gradient: the dark end leans towards a cool tint.
	float h = clamp((lpos.y - grad_bottom) / max(grad_top - grad_bottom, 0.001), 0.0, 1.0);
	vec3 dark = c * shade_tint.rgb * (1.0 - grad_strength);
	c = mix(dark, c * (1.0 + grad_strength * 0.25), h);
	// Painted skylight: light tops, darker undersides.
	c *= 1.0 + wnrm.y * top_light;
	// Moss on upward faces, broken by the brush noise.
	if (moss > 0.0) {
		float m = smoothstep(0.35, 0.75, wnrm.y + (n - 0.5) * 0.8) * moss;
		c = mix(c, moss_color.rgb * (0.85 + bl * 0.3), m);
	}
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(vec3(luma), c, saturation);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
	c = mix(c, edge_color.rgb * max(luma * 1.8, 0.35), clamp(fres * edge, 0.0, 1.0));
	ALBEDO = clamp(c, 0.0, 1.0);
	METALLIC = metallic;
	ROUGHNESS = clamp(roughness + (n - 0.5) * 0.2, 0.05, 1.0);
	SPECULAR = specular;
	BACKLIGHT = vec3(backlight) * c;
}

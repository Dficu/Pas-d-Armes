shader_type spatial;
// Tournament field ground: two grass textures broken up by noise, trampled and
// muddy where the wear mask says knights fight. World-space UVs, no tiling seams.

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass2_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass2_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D worn_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D mud_rough : hint_roughness_gray, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D wear_mask : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear, repeat_enable;
uniform sampler2D puddle_noise : filter_linear, repeat_enable;
uniform float grass_tile = 0.28;   // repeats per metre
uniform float mud_tile = 0.33;
uniform float calm = 0.9;          // mip bias: softer, less grainy detail
uniform vec3 tint = vec3(0.82, 0.82, 0.8);
uniform float normal_strength = 1.0;
uniform float field_size = 20.0;
uniform vec3 trampled_tint : source_color = vec3(1.0, 0.97, 0.85);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = wpos.xz * grass_tile;
	vec2 muv = wpos.xz / field_size + 0.5;
	float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	float wear = texture(wear_mask, clamp(muv, 0.001, 0.999)).r * inside;
	float n = texture(noise_tex, wpos.xz * 0.035).r;
	float n2 = texture(noise_tex, wpos.xz * 0.18 + 0.5).r;

	// Grass: two sets mixed by large noise, slight hue variation.
	float gmix = smoothstep(0.38, 0.62, n);
	vec3 g = mix(texture(grass_albedo, uv, calm).rgb, texture(grass2_albedo, uv * 0.83 + 0.31, calm).rgb, gmix);
	g *= mix(0.88, 1.08, n2);
	vec3 gn = mix(texture(grass_normal, uv, calm).rgb, texture(grass2_normal, uv * 0.83 + 0.31, calm).rgb, gmix);
	float gr = texture(grass_rough, uv, calm).r;

	// Trampled grass: thin, flattened turf before it gives way to mud.
	float tramp = smoothstep(0.12, 0.5, wear + (n2 - 0.5) * 0.3);
	vec2 tuv = wpos.xz * 0.3 + 0.17;
	g = mix(g, texture(worn_albedo, tuv, calm).rgb * trampled_tint, tramp);
	gn = mix(gn, texture(worn_normal, tuv, calm).rgb, tramp);
	gr = mix(gr, 0.9, tramp);

	vec2 muv2 = wpos.xz * mud_tile;
	vec3 mud = texture(mud_albedo, muv2, calm).rgb;
	float mud_h = texture(mud_rough, muv2, calm).r;
	// Height-aware blend: mud shows first in its low spots.
	float m = smoothstep(0.62, 0.82, wear + (n - 0.5) * 0.35 + (0.5 - mud_h) * 0.25);

	vec3 alb = mix(g, mud, m);
	vec3 nm = mix(gn, texture(mud_normal, muv2, calm).rgb, m);
	float rough = mix(gr, mud_h, m);

	// Puddles in the trodden mud: dark wet rim, then still reflective water.
	float pn = texture(puddle_noise, wpos.xz * 0.05).r + (0.5 - mud_h) * 0.12;
	float wet = smoothstep(0.6, 0.66, pn) * m;
	float water = smoothstep(0.66, 0.69, pn) * m;
	alb *= mix(1.0, 0.55, wet);
	rough = mix(rough, 0.35, wet);
	alb = mix(alb, alb * 0.35 + vec3(0.02, 0.025, 0.03), water);
	rough = mix(rough, 0.02, water);
	nm = mix(nm, vec3(0.5, 0.5, 1.0), water);

	ALBEDO = alb * tint;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), nm, normal_strength);
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.6, water);
}

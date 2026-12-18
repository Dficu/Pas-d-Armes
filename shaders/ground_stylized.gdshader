shader_type spatial;
render_mode diffuse_lambert_wrap;
// Albion-like painted ground: grass in crisp painted patches of several
// greens with brush streaks and clover tones, a trodden earth centre with a
// darker damp fringe and a lighter dusty rim, painted stones (light top, dark
// bottom), worn footpaths. Real light and shadows; no photo textures.

uniform sampler2D wear_mask : filter_linear, repeat_disable;
uniform sampler2D noise_big : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_fine : filter_linear_mipmap, repeat_enable;
uniform float field_size = 20.0;

uniform vec4 grass_dark : source_color = vec4(0.20, 0.36, 0.11, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.33, 0.50, 0.15, 1.0);
uniform vec4 grass_light : source_color = vec4(0.52, 0.64, 0.22, 1.0);
uniform vec4 grass_dry : source_color = vec4(0.62, 0.62, 0.30, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.36, 0.26, 0.17, 1.0);
uniform vec4 dirt : source_color = vec4(0.52, 0.39, 0.25, 1.0);
uniform vec4 dirt_light : source_color = vec4(0.67, 0.54, 0.37, 1.0);
uniform vec4 stone : source_color = vec4(0.47, 0.44, 0.4, 1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Sparse painted stones: returns (mask, shading) of the nearest stone.
vec2 stones(vec2 p, float density) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 best = vec2(0.0);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 o = vec2(float(x), float(y));
			vec2 h = hash2(cell + o);
			if (h.x > density) continue;
			vec2 c = o + 0.25 + h * 0.5 - f;
			float r = 0.07 + h.y * 0.1;
			vec2 e = c / vec2(r * 1.3, r);
			float d = length(e);
			if (d < 1.0) {
				// Light from the upper left, painted dark underside.
				float sh = clamp(0.75 + dot(-e, vec2(-0.5, -0.6)) * 0.45, 0.4, 1.15);
				best = vec2(smoothstep(1.0, 0.82, d), sh);
			}
		}
	}
	return best;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 muv = p / field_size + 0.5;
	float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	float wear = texture(wear_mask, clamp(muv, 0.001, 0.999)).r * inside;

	// Domain-warped noise gives brush-shaped patches.
	vec2 warp = vec2(texture(noise_big, p * 0.05).r, texture(noise_big, p * 0.05 + 0.37).r) - 0.5;
	vec2 q = p + warp * 2.5;
	float big = texture(noise_big, q * 0.03).r;
	float mid = texture(noise_big, q * 0.09 + 0.3).r;
	float fine = texture(noise_fine, p * 0.22).r;
	vec2 sp = vec2(p.x * 0.5 + p.y * 0.3, p.y * 1.4 - p.x * 0.7);
	float streak = texture(noise_fine, sp * 0.18).r;

	// Grass: three greens in crisp painted patches, dry yellow spots, streaks.
	float g = big * 0.55 + mid * 0.45 + (streak - 0.5) * 0.3;
	vec3 grass = mix(grass_dark.rgb, grass_mid.rgb, smoothstep(0.38, 0.44, g));
	grass = mix(grass, grass_light.rgb, smoothstep(0.56, 0.62, g + (fine - 0.5) * 0.25));
	grass = mix(grass, grass_dry.rgb, smoothstep(0.66, 0.7, mid + (fine - 0.5) * 0.3) * 0.7);
	grass *= 0.92 + fine * 0.16;

	// Trodden earth with painted bands of tone.
	float e = big * 0.45 + mid * 0.35 + fine * 0.2 + (streak - 0.5) * 0.15;
	vec3 earth = mix(dirt_dark.rgb, dirt.rgb, smoothstep(0.3, 0.38, e));
	earth = mix(earth, dirt_light.rgb, smoothstep(0.58, 0.64, e));

	// Wear edge: ragged, with a trampled yellow-green band, then a damp dark
	// fringe on the earth side and a dusty lighter rim further in.
	float w = wear + (fine - 0.5) * 0.35 + (mid - 0.5) * 0.25;
	float grass_amt = 1.0 - smoothstep(0.32, 0.4, w);
	vec3 trampled = mix(grass_dry.rgb, grass_mid.rgb, 0.4) * (0.9 + fine * 0.2);
	vec3 col = mix(earth, trampled, smoothstep(0.42, 0.34, w) * 0.85);
	col = mix(col, grass, grass_amt);
	float fringe = smoothstep(0.36, 0.42, w) * (1.0 - smoothstep(0.44, 0.56, w));
	col = mix(col, dirt_dark.rgb * 0.95, fringe * 0.45);

	// Painted stones, mostly on the earth.
	vec2 st = stones(p * 1.1, mix(0.0, 0.05, smoothstep(0.4, 0.7, w)));
	vec3 stone_c = stone.rgb * st.y * (0.9 + fine * 0.2);
	col = mix(col, stone_c, st.x * 0.85);

	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}

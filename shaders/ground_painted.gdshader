shader_type spatial;
// Hand-painted tournament ground: lush grass in painted colour patches and
// stroke-like streaks, a yellowed trampled ring, and a warm dirt centre with
// a soft lighter rim and painted pebbles. No photo textures.

uniform sampler2D wear_mask : filter_linear, repeat_disable;
uniform sampler2D noise_big : filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_fine : filter_linear_mipmap, repeat_enable;
uniform float field_size = 20.0;

uniform vec4 grass_dark : source_color = vec4(0.19, 0.38, 0.13, 1.0);
uniform vec4 grass_mid : source_color = vec4(0.28, 0.49, 0.16, 1.0);
uniform vec4 grass_light : source_color = vec4(0.42, 0.60, 0.20, 1.0);
uniform vec4 trampled : source_color = vec4(0.58, 0.56, 0.28, 1.0);
uniform vec4 dirt_dark : source_color = vec4(0.42, 0.29, 0.18, 1.0);
uniform vec4 dirt : source_color = vec4(0.58, 0.42, 0.26, 1.0);
uniform vec4 dirt_light : source_color = vec4(0.72, 0.56, 0.36, 1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 muv = p / field_size + 0.5;
	float inside = step(0.0, muv.x) * step(muv.x, 1.0) * step(0.0, muv.y) * step(muv.y, 1.0);
	float wear = texture(wear_mask, clamp(muv, 0.001, 0.999)).r * inside;

	float big = texture(noise_big, p * 0.035).r;
	float mid = texture(noise_big, p * 0.11 + 0.3).r;
	float fine = texture(noise_fine, p * 0.45).r;
	// Brush streaks: noise stretched along a diagonal.
	vec2 sp = vec2(p.x * 0.9 + p.y * 0.4, p.y * 2.6 - p.x * 1.1);
	float streak = texture(noise_fine, sp * 0.35).r;

	// Grass: posterised patches of three greens, blended softly.
	float g = big * 0.6 + mid * 0.4 + (streak - 0.5) * 0.25;
	vec3 grass = mix(grass_dark.rgb, grass_mid.rgb, smoothstep(0.3, 0.45, g));
	grass = mix(grass, grass_light.rgb, smoothstep(0.58, 0.72, g));
	grass *= 0.94 + fine * 0.12;

	// Trampled ring, then dirt with a lighter worn edge.
	float t = smoothstep(0.15, 0.4, wear + (mid - 0.5) * 0.3);
	vec3 col = mix(grass, mix(grass, trampled.rgb, 0.75), t);
	float dm = wear + (big - 0.5) * 0.35 + (streak - 0.5) * 0.12;
	float d = smoothstep(0.55, 0.62, dm);
	vec3 soil = mix(dirt.rgb, dirt_dark.rgb, smoothstep(0.6, 0.25, mid) * 0.6);
	soil = mix(soil, dirt_light.rgb, smoothstep(0.62, 0.8, fine) * 0.35);
	// Painted pebbles.
	float peb = smoothstep(0.78, 0.82, texture(noise_fine, p * 1.7 + 0.7).r);
	soil = mix(soil, dirt_light.rgb * 1.15, peb * 0.8);
	col = mix(col, soil, d);
	// Light rim where grass meets dirt.
	float rim = smoothstep(0.5, 0.56, dm) * (1.0 - d);
	col = mix(col, trampled.rgb * 1.12, rim * 0.6);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float d = smoothstep(-0.3, 1.0, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION / PI * mix(0.75, 1.0, d) * d;
}

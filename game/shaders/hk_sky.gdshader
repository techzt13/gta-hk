shader_type sky;

uniform vec4 sky_top_color : source_color = vec4(0.10, 0.14, 0.30, 1.0);
uniform vec4 sky_horizon_color : source_color = vec4(0.88, 0.44, 0.28, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.03, 0.04, 0.07, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.32, 0.22, 0.24, 1.0);
uniform vec4 cloud_lit_color : source_color = vec4(1.0, 0.66, 0.48, 1.0);
uniform vec4 cloud_shadow_color : source_color = vec4(0.24, 0.20, 0.34, 1.0);
uniform vec4 neon_horizon_color : source_color = vec4(0.75, 0.28, 0.64, 1.0);

uniform vec3 sun_direction = vec3(0.45, 0.12, -0.88);
uniform float day_blend : hint_range(0.0, 1.0) = 0.25;
uniform float dusk_blend : hint_range(0.0, 1.0) = 0.78;
uniform float night_factor : hint_range(0.0, 1.0) = 0.35;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float cloud_coverage : hint_range(0.1, 0.9) = 0.52;
uniform float cloud_speed : hint_range(0.0, 0.1) = 0.014;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float fbm4(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	mat2 rot = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		v += a * value_noise(p);
		p = rot * p * 2.05;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sdir = normalize(sun_direction);
	float sun_dot = max(dot(dir, sdir), 0.0);

	vec3 col;
	if (dir.y >= 0.0) {
		float zenith_t = pow(clamp(dir.y, 0.0, 1.0), 0.55);
		col = mix(sky_horizon_color.rgb, sky_top_color.rgb, zenith_t);

		// Warm solar/sunset horizon glow
		float glow_pow = mix(3.0, 8.0, day_blend);
		vec3 sun_glow = mix(vec3(1.0, 0.52, 0.24), vec3(1.0, 0.94, 0.84), day_blend);
		col += sun_glow * pow(sun_dot, glow_pow) * (0.55 + 0.55 * dusk_blend) * (1.0 - night_factor * 0.75) * (1.0 - rain_intensity * 0.6);

		// Crisp solar disk when sun is near or above horizon
		float sun_disk = smoothstep(0.9985, 0.9996, dot(dir, sdir)) * step(-0.08, sdir.y) * (1.0 - rain_intensity * 0.85);
		col += vec3(1.6, 1.3, 0.95) * sun_disk;

		// Starfield at night above the urban haze
		float star_grid = hash21(floor(dir.xz / max(dir.y + 0.25, 0.15) * 140.0));
		float star_vis = step(0.9965, star_grid) * smoothstep(0.15, 0.55, dir.y) * smoothstep(0.35, 0.95, night_factor) * (1.0 - rain_intensity);
		col += vec3(0.85, 0.90, 1.0) * star_vis * 1.1;

		// Drifting two-layer Hong Kong coastal clouds
		if (dir.y > 0.012) {
			float hor_fade = smoothstep(0.012, 0.18, dir.y);
			vec2 uv_low = dir.xz / (dir.y + 0.15) * 1.35 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.42);
			vec2 uv_high = dir.xz / (dir.y + 0.34) * 2.40 + vec2(TIME * cloud_speed * 1.55, -TIME * cloud_speed * 0.3);

			float n_low = fbm4(uv_low);
			float n_high = fbm4(uv_high);
			float cov = mix(cloud_coverage, 0.82, rain_intensity * 0.65);
			float density = smoothstep(1.0 - cov - 0.12, 1.0 - cov + 0.28, n_low * 0.68 + n_high * 0.32);

			// Backlit silver/pink-gold sunset rim + sunlit crest
			float rim = pow(sun_dot, 3.5) * (1.0 - density * 0.45) * (1.0 - night_factor * 0.8);
			vec3 c_base = mix(cloud_shadow_color.rgb, cloud_lit_color.rgb, clamp(n_low * 0.85 + rim * 0.75, 0.0, 1.0));
			c_base += vec3(1.0, 0.56, 0.42) * rim * (0.45 + 0.85 * dusk_blend) * (1.0 - rain_intensity * 0.7);
			c_base = mix(c_base, vec3(0.18, 0.20, 0.25), rain_intensity * 0.62);
			col = mix(col, c_base, density * hor_fade * 0.92);
		}

		// Hong Kong urban neon skyglow hugging the lower sky at dusk & night
		float neon_band = exp(-dir.y * 12.0) * smoothstep(0.15, 0.95, night_factor + dusk_blend * 0.45);
		col += neon_horizon_color.rgb * neon_band * 0.34;
	} else {
		float nadir_t = pow(clamp(-dir.y, 0.0, 1.0), 0.6);
		col = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, nadir_t);
	}

	COLOR = col;
}

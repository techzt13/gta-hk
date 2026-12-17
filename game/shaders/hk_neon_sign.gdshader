shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D sign_texture : source_color, hint_default_white;
uniform bool use_texture = false;

uniform vec4 neon_primary : source_color = vec4(1.0, 0.14, 0.52, 1.0);
uniform vec4 neon_secondary : source_color = vec4(0.12, 0.92, 1.0, 1.0);
uniform vec4 backing_color : source_color = vec4(0.05, 0.05, 0.07, 1.0);

uniform float emission_strength : hint_range(0.0, 16.0) = 6.5;
uniform float flicker_speed : hint_range(0.0, 25.0) = 7.5;
uniform float flicker_amount : hint_range(0.0, 1.0) = 0.18;
uniform float flicker_seed = 1.7;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void fragment() {
	vec3 sign_col = neon_primary.rgb;
	float tube_mask = 0.0;

	if (use_texture) {
		vec4 tex = texture(sign_texture, UV);
		sign_col = tex.rgb;
		tube_mask = tex.a * max(tex.r, max(tex.g, tex.b));
	} else {
		// Procedural Hong Kong vertical neon frame + Cantonese-style glyph bars
		vec2 p = UV;
		float outer_border = step(abs(p.x - 0.5), 0.46) * step(abs(p.y - 0.5), 0.47);
		float inner_cut = step(abs(p.x - 0.5), 0.40) * step(abs(p.y - 0.5), 0.43);
		float border_tube = outer_border * (1.0 - inner_cut);

		// Stylized vertical glyph blocks inside frame
		vec2 cell = floor(vec2(p.x * 4.0, p.y * 6.0));
		vec2 sub = fract(vec2(p.x * 4.0, p.y * 6.0));
		float stroke_h = (1.0 - smoothstep(0.10, 0.16, abs(sub.y - 0.5))) * step(0.18, sub.x) * step(sub.x, 0.82);
		float stroke_v = (1.0 - smoothstep(0.10, 0.16, abs(sub.x - 0.5))) * step(0.15, sub.y) * step(sub.y, 0.85);
		float glyph_pick = hash11(cell.x * 13.7 + cell.y * 31.3 + flicker_seed);
		float glyph_tube = clamp(stroke_h * step(0.30, glyph_pick) + stroke_v * step(0.45, fract(glyph_pick * 3.7)), 0.0, 1.0) * inner_cut;

		tube_mask = clamp(border_tube + glyph_tube, 0.0, 1.0);
		sign_col = mix(neon_primary.rgb, neon_secondary.rgb, border_tube);
	}

	// Electrical tube buzz/flicker
	float t_step = floor(TIME * flicker_speed + flicker_seed * 10.0);
	float rnd = hash11(t_step);
	float dip = smoothstep(0.84, 0.99, rnd) * flicker_amount;
	float flicker = 1.0 - dip;

	// Rim glow & rain-wet halo enhancement
	float fresnel = pow(1.0 - clamp(abs(dot(normalize(VIEW), NORMAL)), 0.0, 1.0), 2.2);
	float day_to_night = mix(0.35, 1.35, night_factor);
	float wet_halo = 1.0 + wetness * 0.35 + rain_intensity * 0.15;

	vec3 final_albedo = mix(backing_color.rgb, sign_col * 0.35, tube_mask);
	vec3 emission = sign_col * tube_mask * emission_strength * flicker * day_to_night * wet_halo;
	emission += sign_col * fresnel * (0.25 + 0.55 * wetness) * day_to_night * tube_mask;

	ALBEDO = final_albedo;
	METALLIC = mix(0.45, 0.05, tube_mask);
	ROUGHNESS = mix(mix(0.48, 0.12, wetness), 0.18, tube_mask);
	EMISSION = emission;
}

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 facade_tint : source_color = vec4(0.16, 0.22, 0.28, 1.0);
uniform vec4 mullion_color : source_color = vec4(0.08, 0.09, 0.11, 1.0);
uniform vec4 warm_room_color : source_color = vec4(1.0, 0.76, 0.44, 1.0);
uniform vec4 cool_room_color : source_color = vec4(0.68, 0.86, 1.0, 1.0);
uniform vec4 neon_room_color : source_color = vec4(0.95, 0.34, 0.72, 1.0);

uniform vec2 room_tiling = vec2(1.0, 1.0);
uniform float room_depth : hint_range(0.3, 2.0) = 0.85;
uniform float frame_thickness : hint_range(0.02, 0.2) = 0.075;
uniform float lit_probability : hint_range(0.0, 1.0) = 0.62;
uniform float emission_strength : hint_range(0.0, 5.0) = 1.95;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 tiled_uv = UV * room_tiling;
	vec2 cell_id = floor(tiled_uv);
	vec2 cell_uv = fract(tiled_uv);

	// Detect window frame/mullion border around each room cell
	float frame_x = step(cell_uv.x, frame_thickness) + step(1.0 - frame_thickness, cell_uv.x);
	float frame_y = step(cell_uv.y, frame_thickness * 1.15) + step(1.0 - frame_thickness * 1.15, cell_uv.y);
	float is_frame = clamp(frame_x + frame_y, 0.0, 1.0);

	// Analytical triplanar wall tangent basis from NORMAL (avoids vertex TANGENT/BINORMAL requirement)
	vec3 world_up_vs = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 ref_axis = abs(dot(NORMAL, world_up_vs)) > 0.98
		? normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz)
		: world_up_vs;
	vec3 wall_tangent = normalize(cross(ref_axis, NORMAL));
	vec3 wall_bitangent = normalize(cross(NORMAL, wall_tangent));
	vec3 view_ts = normalize(vec3(dot(VIEW, wall_tangent), dot(VIEW, wall_bitangent), dot(VIEW, NORMAL)));
	vec3 ray = normalize(vec3(-view_ts.x, -view_ts.y, -max(abs(view_ts.z), 0.14)));

	float tx = abs(ray.x) > 0.0001 ? ((ray.x > 0.0 ? 1.0 : 0.0) - cell_uv.x) / ray.x : 1e6;
	float ty = abs(ray.y) > 0.0001 ? ((ray.y > 0.0 ? 1.0 : 0.0) - cell_uv.y) / ray.y : 1e6;
	float tz = room_depth / max(-ray.z, 0.0001);
	float t_hit = min(min(tx, ty), tz);

	vec3 hit = vec3(cell_uv, 0.0) + ray * t_hit;

	// Deterministic per-room lighting & blinds variation
	float rnd_lit = hash21(cell_id + vec2(3.1, 7.7));
	float rnd_hue = hash21(cell_id + vec2(17.3, 11.9));
	float rnd_blind = hash21(cell_id + vec2(29.4, 5.2));

	float blind_cut = mix(0.25, 0.72, rnd_blind);
	float has_blinds = step(0.68, rnd_blind) * step(blind_cut, cell_uv.y);

	vec3 room_tint = mix(warm_room_color.rgb, cool_room_color.rgb, smoothstep(0.25, 0.75, rnd_hue));
	if (rnd_hue > 0.90) {
		room_tint = neon_room_color.rgb;
	}

	// Shade interior depth: ceiling brighter, floor/back wall graded
	float depth_shade = clamp(1.0 - (-hit.z / room_depth) * 0.45, 0.35, 1.0);
	float ceiling_boost = smoothstep(0.85, 1.0, hit.y) * 0.35;
	vec3 interior_col = room_tint * (depth_shade + ceiling_boost);

	// Subtle interior furniture silhouette on back wall
	float desk_band = step(hit.z, -room_depth * 0.85) * step(hit.y, 0.28);
	interior_col *= mix(1.0, 0.55, desk_band);

	float room_active = step(1.0 - lit_probability, rnd_lit) * (1.0 - has_blinds * 0.65);
	float night_glow = smoothstep(0.12, 0.88, night_factor) * room_active;

	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.5);
	vec3 glass_base = mix(facade_tint.rgb * (1.0 - 0.35 * night_factor), interior_col * 0.25, 0.35);
	vec3 albedo = mix(glass_base, mullion_color.rgb, is_frame);

	// Wet glass streaks boost specular response slightly during rain
	float wet_rough = mix(0.08, 0.04, wetness);
	float frame_rough = mix(0.62, 0.28, wetness);

	ALBEDO = albedo;
	METALLIC = mix(0.42, 0.75, is_frame);
	ROUGHNESS = mix(wet_rough, frame_rough, is_frame);
	SPECULAR = mix(0.85, 0.5, is_frame);
	EMISSION = interior_col * night_glow * emission_strength * (1.0 - is_frame) * (1.0 - fresnel * 0.35);
}

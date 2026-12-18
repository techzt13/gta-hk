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

uniform sampler2D glass_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D glass_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D glass_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D roof_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float is_roof = smoothstep(0.65, 0.78, abs(v_world_normal.y));

	vec2 tiled_uv = UV * room_tiling;
	vec2 cell_id = floor(tiled_uv);
	vec2 cell_uv = fract(tiled_uv);

	// Per-tower architectural glass tint variation seeded by world position
	float tower_seed = hash21(floor(v_world_pos.xz / 28.0));
	vec3 arch_tint = facade_tint.rgb;
	if (tower_seed < 0.25) {
		arch_tint = mix(facade_tint.rgb, vec3(0.12, 0.24, 0.34), 0.65);
	} else if (tower_seed < 0.50) {
		arch_tint = mix(facade_tint.rgb, vec3(0.16, 0.26, 0.25), 0.65);
	} else if (tower_seed < 0.75) {
		arch_tint = mix(facade_tint.rgb, vec3(0.24, 0.22, 0.20), 0.60);
	} else {
		arch_tint = mix(facade_tint.rgb, vec3(0.20, 0.26, 0.34), 0.60);
	}

	// Sample PBR curtain-wall texture (4 bays per tile -> 0.25 UV scale)
	vec2 glass_uv = tiled_uv * 0.25;
	vec3 g_alb = texture(glass_albedo_tex, glass_uv).rgb;
	vec2 g_nm = texture(glass_normal_tex, glass_uv).xy * 2.0 - 1.0;
	float g_rough = texture(glass_roughness_tex, glass_uv).r;

	// Detect window frame/mullion border around each room cell
	float frame_x = step(cell_uv.x, frame_thickness) + step(1.0 - frame_thickness, cell_uv.x);
	float frame_y = step(cell_uv.y, frame_thickness * 1.15) + step(1.0 - frame_thickness * 1.15, cell_uv.y);
	float is_frame = clamp(frame_x + frame_y, 0.0, 1.0);

	// Analytical triplanar wall tangent basis from NORMAL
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
	float rnd_lit = hash21(cell_id + vec2(3.1, 7.7) + floor(v_world_pos.xz / 28.0));
	float rnd_hue = hash21(cell_id + vec2(17.3, 11.9));
	float rnd_blind = hash21(cell_id + vec2(29.4, 5.2));

	float blind_cut = mix(0.25, 0.72, rnd_blind);
	float has_blinds = step(0.68, rnd_blind) * step(blind_cut, cell_uv.y);

	vec3 room_tint = mix(warm_room_color.rgb, cool_room_color.rgb, smoothstep(0.25, 0.75, rnd_hue));
	if (rnd_hue > 0.90) {
		room_tint = neon_room_color.rgb;
	}

	float depth_shade = clamp(1.0 - (-hit.z / room_depth) * 0.45, 0.35, 1.0);
	float ceiling_boost = smoothstep(0.85, 1.0, hit.y) * 0.35;
	vec3 interior_col = room_tint * (depth_shade + ceiling_boost);

	float desk_band = step(hit.z, -room_depth * 0.85) * step(hit.y, 0.28);
	interior_col *= mix(1.0, 0.55, desk_band);

	float room_active = step(1.0 - lit_probability, rnd_lit) * (1.0 - has_blinds * 0.65);
	float night_glow = smoothstep(0.10, 0.85, night_factor) * room_active;

	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 3.5);
	vec3 textured_glass = mix(arch_tint, g_alb * arch_tint * 2.4, 0.55) * (1.0 - 0.32 * night_factor);
	vec3 glass_base = mix(textured_glass, interior_col * 0.28, 0.32);
	vec3 wall_albedo = mix(glass_base, mullion_color.rgb * (0.7 + 0.6 * g_alb), is_frame);

	float wet_rough = mix(clamp(g_rough * 0.6, 0.05, 0.22), 0.03, wetness);
	float frame_rough = mix(0.54, 0.24, wetness);
	float wall_rough = mix(wet_rough, frame_rough, is_frame);
	float wall_metal = mix(0.46, 0.78, is_frame);
	float wall_spec = mix(0.88, 0.52, is_frame);
	vec3 wall_emission = interior_col * night_glow * emission_strength * (1.0 - is_frame) * (1.0 - fresnel * 0.35);
	vec3 wall_normal = normalize(NORMAL + wall_tangent * g_nm.x * 0.38 + wall_bitangent * g_nm.y * 0.38);

	// Horizontal roof override: weathered tar, gravel & HVAC units (NEVER windows)
	vec2 roof_uv = v_world_pos.xz * 0.055;
	vec3 r_alb = texture(roof_albedo_tex, roof_uv).rgb * mix(1.0, 0.68, wetness);
	vec2 r_nm = texture(roof_normal_tex, roof_uv).xy * 2.0 - 1.0;
	float r_rough = mix(texture(roof_roughness_tex, roof_uv).r, 0.16, wetness * 0.65);
	vec3 r_world_n = normalize(v_world_normal + vec3(r_nm.x * 0.45, 0.0, -r_nm.y * 0.45));
	vec3 roof_normal_vs = normalize((VIEW_MATRIX * vec4(r_world_n, 0.0)).xyz);

	ALBEDO = mix(wall_albedo, r_alb, is_roof);
	METALLIC = mix(wall_metal, 0.05, is_roof);
	ROUGHNESS = mix(wall_rough, r_rough, is_roof);
	SPECULAR = mix(wall_spec, 0.35, is_roof);
	EMISSION = wall_emission * (1.0 - is_roof);
	NORMAL = normalize(mix(wall_normal, roof_normal_vs, is_roof));
}

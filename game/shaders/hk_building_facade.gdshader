shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform int archetype_mode : hint_range(0, 2) = 0; // 0=Highrise, 1=Podium, 2=Lowrise Tong Lau
uniform vec4 base_tint : source_color = vec4(0.84, 0.83, 0.80, 1.0);
uniform vec4 alt_tint_a : source_color = vec4(0.74, 0.80, 0.78, 1.0);
uniform vec4 alt_tint_b : source_color = vec4(0.86, 0.76, 0.66, 1.0);
uniform vec4 window_tint : source_color = vec4(0.10, 0.14, 0.18, 1.0);
uniform vec4 warm_light_color : source_color = vec4(1.0, 0.78, 0.46, 1.0);
uniform vec4 cool_light_color : source_color = vec4(0.74, 0.90, 1.0, 1.0);
uniform vec4 shop_glow_color : source_color = vec4(1.0, 0.84, 0.56, 1.0);

uniform vec2 wall_uv_scale = vec2(0.5, 0.5);
uniform vec2 window_grid = vec2(1.0, 1.0);
uniform float shopfront_height : hint_range(0.0, 4.0) = 1.6;
uniform float lit_probability : hint_range(0.0, 1.0) = 0.54;
uniform float emission_strength : hint_range(0.0, 4.0) = 1.65;
uniform float ac_density : hint_range(0.0, 1.0) = 0.80;
uniform float weathering_strength : hint_range(0.0, 1.0) = 0.35;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D facade_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D facade_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D facade_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D shopfront_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D shopfront_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D shopfront_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D roof_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float is_roof = smoothstep(0.65, 0.78, abs(v_world_normal.y));

	// Per-building world-seeded architectural palette variation
	vec2 bld_seed = floor(v_world_pos.xz / 18.0);
	float pal_rnd = hash21(bld_seed);
	vec3 facade_tint = base_tint.rgb;
	if (pal_rnd < 0.34) {
		facade_tint = mix(base_tint.rgb, alt_tint_a.rgb, pal_rnd / 0.34);
	} else if (pal_rnd < 0.68) {
		facade_tint = mix(base_tint.rgb, alt_tint_b.rgb, (pal_rnd - 0.34) / 0.34);
	}

	// Sample upper-floor PBR material (mosaic tiles / commercial granite / plaster)
	vec2 wall_uv = UV * wall_uv_scale;
	vec3 f_alb = texture(facade_albedo_tex, wall_uv).rgb * facade_tint;
	vec2 f_nm = texture(facade_normal_tex, wall_uv).xy * 2.0 - 1.0;
	float f_rough = texture(facade_roughness_tex, wall_uv).r;

	// Tropical HK rain grime streak variation near top/bottom of wall segments
	float grime = hash21(vec2(floor(UV.x * 2.0), bld_seed.x)) * weathering_strength;
	f_alb *= (1.0 - grime * 0.25);

	// Procedural recessed apartment / office / tong lau window grid
	vec2 w_uv = UV * window_grid;
	vec2 w_cell = floor(w_uv);
	vec2 w_local = fract(w_uv);
	float w_rnd = hash21(w_cell + bld_seed);
	float w_hue = hash21(w_cell * 1.7 + vec2(9.1, 4.3));

	float wx_min = (archetype_mode == 1) ? 0.10 : 0.18;
	float wx_max = (archetype_mode == 1) ? 0.90 : 0.82;
	float wy_min = (archetype_mode == 1) ? 0.18 : 0.28;
	float wy_max = (archetype_mode == 1) ? 0.86 : 0.84;

	float in_win = step(wx_min, w_local.x) * step(w_local.x, wx_max) * step(wy_min, w_local.y) * step(w_local.y, wy_max);
	float is_frame = (step(wx_min - 0.04, w_local.x) * step(w_local.x, wx_max + 0.04) * step(wy_min - 0.04, w_local.y) * step(w_local.y, wy_max + 0.04)) * (1.0 - in_win);

	// Recessed AC condenser unit boxes under apartment windows (Highrise & Lowrise)
	float has_ac = step(1.0 - ac_density, hash21(w_cell + vec2(41.2, 13.7))) * step(0.1, float(archetype_mode != 1));
	float in_ac = has_ac * step(0.24, w_local.x) * step(w_local.x, 0.56) * step(0.06, w_local.y) * step(w_local.y, 0.25);
	float ac_grille = step(0.5, fract(w_local.x * 16.0));

	vec3 ac_col = mix(vec3(0.22, 0.24, 0.26), vec3(0.09, 0.10, 0.11), ac_grille * 0.6);
	vec3 win_col = window_tint.rgb * (0.75 + 0.35 * fract(w_local.y * 2.0));
	vec3 upper_alb = mix(f_alb, vec3(0.16, 0.17, 0.19), is_frame * 0.85);
	upper_alb = mix(upper_alb, win_col, in_win);
	upper_alb = mix(upper_alb, ac_col, in_ac);

	float upper_rough = mix(f_rough, 0.09, in_win);
	upper_rough = mix(upper_rough, 0.58, in_ac);
	float upper_metal = mix(0.06, 0.35, in_win);
	upper_metal = mix(upper_metal, 0.42, in_ac);

	// Upper window night lighting (never on frames or AC boxes)
	float win_lit = step(1.0 - lit_probability, w_rnd) * smoothstep(0.10, 0.85, night_factor);
	vec3 room_glow = mix(warm_light_color.rgb, cool_light_color.rgb, smoothstep(0.30, 0.75, w_hue));
	vec3 upper_emis = room_glow * win_lit * in_win * emission_strength * (0.75 + 0.25 * w_local.y);

	// Ground-floor HK Cantonese shopfront bays (arcade piers, awnings, fascia signs, bright display windows)
	float shop_mask = smoothstep(shopfront_height + 0.08, shopfront_height - 0.08, UV.y);
	float bay_v = clamp(1.0 - (UV.y / max(shopfront_height, 0.1)), 0.0, 1.0);
	vec2 shop_uv = vec2(UV.x * 0.22 + floor(pal_rnd * 4.0) * 0.25, bay_v);
	vec3 s_alb = texture(shopfront_albedo_tex, shop_uv).rgb;
	vec2 s_nm = texture(shopfront_normal_tex, shop_uv).xy * 2.0 - 1.0;
	float s_rough = texture(shopfront_roughness_tex, shop_uv).r;

	// Glow shopfront interior display windows (bay_v 0.34..0.85) and Cantonese fascia signs (0.08..0.24)
	float is_shop_win = step(0.34, bay_v) * step(bay_v, 0.85) * smoothstep(0.24, 0.05, s_rough);
	float is_fascia = step(0.07, bay_v) * step(bay_v, 0.24);
	float shop_night = mix(0.22, 1.15, smoothstep(0.04, 0.75, night_factor));
	vec3 shop_emis = (s_alb * shop_glow_color.rgb * is_shop_win * 1.45 + s_alb * is_fascia * 1.25) * shop_night;

	vec3 wall_alb = mix(upper_alb, s_alb, shop_mask) * mix(1.0, 0.74, wetness * 0.45);
	float wall_rough = mix(mix(upper_rough, s_rough, shop_mask), 0.18, wetness * 0.38);
	float wall_metal = mix(upper_metal, 0.18, shop_mask);
	vec3 wall_emis = mix(upper_emis, shop_emis, shop_mask);
	vec2 wall_nm = mix(f_nm * (1.0 - in_win * 0.85), s_nm, shop_mask);

	// Analytical wall tangent basis from NORMAL
	vec3 world_up_vs = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 ref_axis = abs(dot(NORMAL, world_up_vs)) > 0.98
		? normalize((VIEW_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz)
		: world_up_vs;
	vec3 wall_tangent = normalize(cross(ref_axis, NORMAL));
	vec3 wall_bitangent = normalize(cross(NORMAL, wall_tangent));
	vec3 wall_normal_vs = normalize(NORMAL + wall_tangent * wall_nm.x * 0.48 + wall_bitangent * wall_nm.y * 0.48);

	// Strict horizontal roof mask: dark tar, gravel & HVAC vents — NEVER windows
	vec2 roof_uv = v_world_pos.xz * 0.055;
	vec3 r_alb = texture(roof_albedo_tex, roof_uv).rgb * mix(1.0, 0.68, wetness);
	vec2 r_nm = texture(roof_normal_tex, roof_uv).xy * 2.0 - 1.0;
	float r_rough = mix(texture(roof_roughness_tex, roof_uv).r, 0.16, wetness * 0.65);
	vec3 r_world_n = normalize(v_world_normal + vec3(r_nm.x * 0.45, 0.0, -r_nm.y * 0.45));
	vec3 roof_normal_vs = normalize((VIEW_MATRIX * vec4(r_world_n, 0.0)).xyz);

	ALBEDO = mix(wall_alb, r_alb, is_roof);
	METALLIC = mix(wall_metal, 0.05, is_roof);
	ROUGHNESS = mix(wall_rough, r_rough, is_roof);
	SPECULAR = mix(0.55, 0.32, is_roof);
	EMISSION = wall_emis * (1.0 - is_roof);
	NORMAL = normalize(mix(wall_normal_vs, roof_normal_vs, is_roof));
}

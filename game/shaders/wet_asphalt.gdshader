shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 dry_asphalt_color : source_color = vec4(0.16, 0.17, 0.19, 1.0);
uniform vec4 wet_asphalt_color : source_color = vec4(0.055, 0.06, 0.07, 1.0);
uniform vec4 line_white_color : source_color = vec4(0.86, 0.87, 0.89, 1.0);
uniform vec4 line_yellow_color : source_color = vec4(0.76, 0.72, 0.58, 1.0);

uniform bool show_road_markings = true;
uniform float tex_scale : hint_range(0.02, 1.0) = 0.22;
uniform float puddle_scale : hint_range(0.02, 0.4) = 0.085;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.58;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.2;

uniform sampler2D asphalt_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D asphalt_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 world_pos;
varying vec3 world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float val = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		val += amp * value_noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return val;
}

vec2 rain_ripple_normal(vec2 xz, float t) {
	if (rain_intensity <= 0.01) {
		return vec2(0.0);
	}
	vec2 cell = floor(xz * 2.6);
	vec2 local = fract(xz * 2.6) - 0.5;
	float rnd = hash21(cell);
	float phase = fract(t * 2.2 + rnd);
	float dist = length(local);
	float radius = phase * 0.45;
	float ring = exp(-abs(dist - radius) * 32.0) * cos((dist - radius) * 52.0);
	float fade = (1.0 - phase) * smoothstep(0.48, 0.2, dist);
	vec2 dir = dist > 0.001 ? normalize(local) : vec2(0.0);
	return dir * ring * fade * rain_intensity * 0.24;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	float is_deck = step(0.65, world_normal.y);

	// Real 2K Poly Haven scanned asphalt PBR maps
	vec2 tex_uv = world_pos.xz * tex_scale;
	vec3 a_alb = texture(asphalt_albedo_tex, tex_uv).rgb;
	vec2 a_nm = texture(asphalt_normal_tex, tex_uv).xy * 2.0 - 1.0;
	float a_rough = texture(asphalt_roughness_tex, tex_uv).r;

	vec3 dry_col = a_alb * dry_asphalt_color.rgb * 2.6;
	vec3 wet_col = a_alb * wet_asphalt_color.rgb * 2.2;

	// World-space puddle mask scaled by wetness (only on upward road deck)
	float puddle_noise = fbm(world_pos.xz * puddle_scale);
	float puddle_thresh = mix(1.05, 1.0 - puddle_coverage, wetness);
	float puddle_mask = smoothstep(puddle_thresh, puddle_thresh + 0.14, puddle_noise) * smoothstep(0.08, 0.35, wetness) * is_deck;

	vec3 asphalt_col = mix(dry_col, wet_col, clamp(wetness * 0.85 + puddle_mask * 0.4, 0.0, 1.0));
	// Dark concrete retaining skirt edge when not upward road deck
	asphalt_col = mix(vec3(0.11, 0.115, 0.125), asphalt_col, is_deck);

	// Crisp narrow Hong Kong lane markings on upward deck only
	if (show_road_markings && is_deck > 0.5) {
		float center_stripe = (1.0 - smoothstep(0.004, 0.009, abs(UV.x - 0.5))) * step(0.48, fract(UV.y * 1.1));
		float curb_left = 1.0 - smoothstep(0.003, 0.006, abs(UV.x - 0.035));
		float curb_right = 1.0 - smoothstep(0.003, 0.006, abs(UV.x - 0.965));
		float curb_mask = clamp(curb_left + curb_right, 0.0, 1.0);
		float wear = mix(0.82, 0.58, wetness);
		asphalt_col = mix(asphalt_col, line_white_color.rgb * wear, center_stripe * 0.78);
		asphalt_col = mix(asphalt_col, line_yellow_color.rgb * wear * 0.75, curb_mask * 0.38);
	}

	// Normal perturbation from Poly Haven asphalt normal + rain ripples
	vec2 rip = rain_ripple_normal(world_pos.xz, TIME) * puddle_mask;
	vec3 deck_n_world = normalize(vec3(
		rip.x + a_nm.x * 0.35 * (1.0 - puddle_mask),
		1.0,
		rip.y - a_nm.y * 0.35 * (1.0 - puddle_mask)
	));
	vec3 final_n_world = normalize(mix(world_normal, deck_n_world, is_deck));
	NORMAL = normalize((VIEW_MATRIX * vec4(final_n_world, 0.0)).xyz);

	float base_rough = clamp(a_rough, 0.35, 0.95);
	float wet_rough = mix(base_rough, 0.22, wetness);
	float final_rough = mix(0.86, mix(wet_rough, 0.04, puddle_mask), is_deck);

	ALBEDO = asphalt_col * mix(1.0, 0.82, night_factor);
	METALLIC = mix(0.0, 0.08, puddle_mask);
	ROUGHNESS = final_rough;
	SPECULAR = mix(0.32, mix(0.45, 0.95, clamp(wetness * 0.6 + puddle_mask * 0.5, 0.0, 1.0)), is_deck);
}

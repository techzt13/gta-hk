shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 dry_asphalt_color : source_color = vec4(0.16, 0.17, 0.19, 1.0);
uniform vec4 wet_asphalt_color : source_color = vec4(0.055, 0.06, 0.07, 1.0);
uniform vec4 line_white_color : source_color = vec4(0.86, 0.87, 0.89, 1.0);
uniform vec4 line_yellow_color : source_color = vec4(0.92, 0.70, 0.16, 1.0);

uniform bool show_road_markings = true;
uniform float puddle_scale : hint_range(0.02, 0.4) = 0.085;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.58;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.2;

varying vec3 world_pos;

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
}

void fragment() {
	// Aggregate asphalt grain
	float grain = value_noise(world_pos.xz * 6.5) * 0.65 + value_noise(world_pos.xz * 24.0) * 0.35;
	vec3 dry_col = dry_asphalt_color.rgb * (0.85 + 0.30 * grain);
	vec3 wet_col = wet_asphalt_color.rgb * (0.88 + 0.22 * grain);

	// World-space puddle mask scaled by wetness
	float puddle_noise = fbm(world_pos.xz * puddle_scale);
	float puddle_thresh = mix(1.05, 1.0 - puddle_coverage, wetness);
	float puddle_mask = smoothstep(puddle_thresh, puddle_thresh + 0.14, puddle_noise) * smoothstep(0.08, 0.35, wetness);

	vec3 asphalt_col = mix(dry_col, wet_col, clamp(wetness * 0.85 + puddle_mask * 0.4, 0.0, 1.0));

	// Optional Hong Kong road markings from road ribbon UVs
	if (show_road_markings) {
		float center_stripe = (1.0 - smoothstep(0.012, 0.022, abs(UV.x - 0.5))) * step(0.42, fract(UV.y * 1.4));
		float curb_left = 1.0 - smoothstep(0.012, 0.020, abs(UV.x - 0.06));
		float curb_right = 1.0 - smoothstep(0.012, 0.020, abs(UV.x - 0.94));
		float yellow_mask = clamp(curb_left + curb_right, 0.0, 1.0);
		float wear = mix(0.9, 0.65, wetness);
		asphalt_col = mix(asphalt_col, line_white_color.rgb * wear, center_stripe * 0.85);
		asphalt_col = mix(asphalt_col, line_yellow_color.rgb * wear, yellow_mask * 0.85);
	}

	// Normal perturbation: subtle micro-grain on dry asphalt, smooth mirror + rain ripples in puddles
	vec2 rip = rain_ripple_normal(world_pos.xz, TIME) * puddle_mask;
	vec3 n_world = normalize(vec3(rip.x + (grain - 0.5) * 0.08 * (1.0 - puddle_mask), 1.0, rip.y + (grain - 0.5) * 0.08 * (1.0 - puddle_mask)));
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	float wet_rough = mix(0.78, 0.24, wetness);
	float final_rough = mix(wet_rough, 0.04, puddle_mask);

	ALBEDO = asphalt_col * mix(1.0, 0.82, night_factor);
	METALLIC = mix(0.0, 0.08, puddle_mask);
	ROUGHNESS = final_rough;
	SPECULAR = mix(0.45, 0.95, clamp(wetness * 0.6 + puddle_mask * 0.5, 0.0, 1.0));
}

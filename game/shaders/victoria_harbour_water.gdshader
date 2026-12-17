shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

uniform vec4 shallow_color : source_color = vec4(0.05, 0.24, 0.26, 1.0);
uniform vec4 deep_color : source_color = vec4(0.015, 0.06, 0.11, 1.0);
uniform vec4 foam_color : source_color = vec4(0.84, 0.90, 0.93, 1.0);
uniform vec4 night_skyline_tint : source_color = vec4(0.14, 0.19, 0.30, 1.0);

uniform float wave_amplitude : hint_range(0.0, 1.5) = 0.22;
uniform float wave_speed : hint_range(0.1, 4.0) = 1.15;
uniform float beer_factor : hint_range(0.05, 2.0) = 0.42;
uniform float foam_distance : hint_range(0.1, 4.0) = 1.15;
uniform float fresnel_power : hint_range(1.0, 8.0) = 4.5;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float wave_height(vec2 xz, float t) {
	float w1 = sin(xz.x * 0.14 + xz.y * 0.09 + t * 1.4) * 0.45;
	float w2 = cos(xz.x * -0.23 + xz.y * 0.19 + t * 1.9) * 0.30;
	float w3 = sin(xz.x * 0.47 - xz.y * 0.38 + t * 2.6) * 0.16;
	float w4 = cos(xz.x * 0.95 + xz.y * 0.88 - t * 3.1) * 0.09;
	return (w1 + w2 + w3 + w4) * wave_amplitude;
}

float rain_ripple_height(vec2 xz, float t) {
	if (rain_intensity <= 0.01) {
		return 0.0;
	}
	vec2 cell = floor(xz * 1.8);
	vec2 local = fract(xz * 1.8) - 0.5;
	float rnd = hash21(cell);
	float phase = fract(t * 1.8 + rnd);
	float dist = length(local);
	float radius = phase * 0.48;
	float ring = exp(-abs(dist - radius) * 28.0) * sin((dist - radius) * 45.0);
	float fade = (1.0 - phase) * smoothstep(0.5, 0.25, dist);
	return ring * fade * rain_intensity * 0.12;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME * wave_speed;
	float h = wave_height(wp.xz, t);
	VERTEX.y += h;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME * wave_speed;
	float eps = 0.22;
	float h_c = wave_height(world_pos.xz, t) + rain_ripple_height(world_pos.xz, TIME);
	float h_x = wave_height(world_pos.xz + vec2(eps, 0.0), t) + rain_ripple_height(world_pos.xz + vec2(eps, 0.0), TIME);
	float h_z = wave_height(world_pos.xz + vec2(0.0, eps), t) + rain_ripple_height(world_pos.xz + vec2(0.0, eps), TIME);

	// Detail micro-ripples in fragment normal
	float micro_x = sin(world_pos.x * 3.1 + world_pos.z * 2.4 + t * 3.7) * 0.035;
	float micro_z = cos(world_pos.x * 2.7 - world_pos.z * 3.3 - t * 3.2) * 0.035;
	vec3 world_n = normalize(vec3((h_c - h_x) / eps + micro_x, 1.0, (h_c - h_z) / eps + micro_z));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	// Linearize depth for Beer-Lambert coastal absorption & shoreline foam
	float depth_raw = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth_raw);
	vec4 view_p = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_p.xyz /= max(view_p.w, 0.0001);
	float water_depth = clamp((-view_p.z) - (-VERTEX.z), 0.0, 60.0);

	float absorb = 1.0 - exp(-water_depth * beer_factor);
	vec3 water_col = mix(shallow_color.rgb, deep_color.rgb, absorb);
	water_col = mix(water_col, water_col * 0.45 + night_skyline_tint.rgb * 0.35, night_factor);

	vec2 refract_uv = clamp(SCREEN_UV + world_n.xz * 0.015 * clamp(water_depth * 0.35, 0.0, 1.0), vec2(0.001), vec2(0.999));
	vec3 scene_col = texture(screen_tex, refract_uv).rgb;
	vec3 base_albedo = mix(scene_col, water_col, clamp(0.45 + absorb * 0.55, 0.0, 0.96));

	// Seawall shoreline foam + subtle wave-crest whitecaps
	float foam_noise = sin(world_pos.x * 1.4 + t * 1.8) * cos(world_pos.z * 1.3 - t * 1.5) * 0.5 + 0.5;
	float shore_foam = smoothstep(foam_distance, 0.05, water_depth) * (0.55 + 0.45 * foam_noise);
	float crest_foam = smoothstep(wave_amplitude * 0.65, wave_amplitude * 1.0, h_c) * 0.25;
	float foam_mask = clamp(shore_foam + crest_foam, 0.0, 1.0);

	float fresnel = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), fresnel_power);
	vec3 final_albedo = mix(base_albedo, foam_color.rgb * mix(1.0, 0.45, night_factor), foam_mask);
	final_albedo = mix(final_albedo, night_skyline_tint.rgb, fresnel * (0.25 + 0.45 * night_factor));

	ALBEDO = final_albedo;
	METALLIC = mix(0.08, 0.02, foam_mask);
	ROUGHNESS = mix(0.06 + rain_intensity * 0.12 + wetness * 0.02, 0.65, foam_mask);
	SPECULAR = 0.72;
	EMISSION = night_skyline_tint.rgb * fresnel * night_factor * 0.45;
	ALPHA = clamp(0.84 + absorb * 0.15 + foam_mask * 0.12, 0.80, 0.99);
}

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform bool is_seawall = false;
uniform vec4 curb_color : source_color = vec4(0.56, 0.56, 0.54, 1.0);
uniform float paving_uv_scale : hint_range(0.05, 1.0) = 0.45;
uniform float seawall_uv_scale : hint_range(0.05, 1.0) = 0.18;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D paving_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D paving_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D paving_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D seawall_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D seawall_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D seawall_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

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

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 alb;
	vec2 nm;
	float rough;

	if (is_seawall) {
		vec2 sw_uv = (v_world_pos.xz + vec2(v_world_pos.y * 0.4, 0.0)) * seawall_uv_scale;
		alb = texture(seawall_albedo_tex, sw_uv).rgb;
		nm = texture(seawall_normal_tex, sw_uv).xy * 2.0 - 1.0;
		rough = texture(seawall_roughness_tex, sw_uv).r;

		float waterline = 1.0 - smoothstep(0.6, 2.0, v_world_pos.y);
		alb *= mix(1.0, 0.56, waterline);
		rough = mix(rough, 0.14, clamp(waterline * 0.8 + wetness * 0.5, 0.0, 1.0));
	} else {
		float is_top = step(0.65, v_world_normal.y);
		// World-space XZ UVs (v_world_pos.xz * 0.45) with scanned Poly Haven concrete paving tiles
		vec2 pv_uv = v_world_pos.xz * paving_uv_scale;
		vec3 raw_alb = texture(paving_albedo_tex, pv_uv).rgb;
		float luma = dot(raw_alb, vec3(0.299, 0.587, 0.114));
		alb = mix(raw_alb, vec3(luma) * vec3(1.06, 1.06, 1.04), 0.72);
		nm = texture(paving_normal_tex, pv_uv).xy * 2.0 - 1.0;
		rough = texture(paving_roughness_tex, pv_uv).r;

		// Subtle world-space granite tile joints
		vec2 tile_f = fract(v_world_pos.xz * 0.9);
		float joint = 1.0 - step(0.05, tile_f.x) * step(0.05, tile_f.y);
		alb *= mix(1.0, 0.78, joint * 0.65 * is_top);

		// Dressed granite sidewalk curbs on top edges; darker concrete on downward curb skirt
		float curb_edge = max(1.0 - smoothstep(0.05, 0.13, UV.x), smoothstep(0.87, 0.95, UV.x)) * is_top;
		alb = mix(alb, curb_color.rgb, curb_edge * 0.75);
		alb = mix(vec3(0.28, 0.285, 0.29), alb, is_top);
		rough = mix(0.84, mix(rough, 0.62, curb_edge), is_top);

		float puddle = smoothstep(0.56, 0.78, value_noise(v_world_pos.xz * 0.14)) * wetness * is_top;
		alb *= mix(1.0, 0.68, clamp(wetness * 0.45 + puddle * 0.35, 0.0, 1.0));
		rough = mix(mix(rough, 0.25, wetness * 0.55 * is_top), 0.05, puddle * 0.85);
		nm *= (1.0 - puddle * 0.85) * is_top;
	}

	vec3 world_n = normalize(v_world_normal + vec3(nm.x * 0.40, 0.0, -nm.y * 0.40));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	ALBEDO = alb * mix(1.0, 0.86, night_factor);
	METALLIC = 0.02;
	ROUGHNESS = clamp(rough, 0.04, 0.98);
	SPECULAR = mix(0.40, 0.88, wetness);
}

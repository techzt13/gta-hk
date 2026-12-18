shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform bool is_seawall = false;
uniform vec4 curb_color : source_color = vec4(0.56, 0.56, 0.54, 1.0);
uniform float paving_uv_scale : hint_range(0.05, 1.0) = 0.28;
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
		vec2 pv_uv = v_world_pos.xz * paving_uv_scale;
		alb = texture(paving_albedo_tex, pv_uv).rgb;
		nm = texture(paving_normal_tex, pv_uv).xy * 2.0 - 1.0;
		rough = texture(paving_roughness_tex, pv_uv).r;

		// Dressed granite sidewalk curbs along ribbon edges (UV.x near 0 or 1)
		float curb_edge = max(1.0 - smoothstep(0.06, 0.15, UV.x), smoothstep(0.85, 0.94, UV.x));
		alb = mix(alb, curb_color.rgb, curb_edge * 0.82);
		rough = mix(rough, 0.62, curb_edge);

		float puddle = smoothstep(0.56, 0.78, value_noise(v_world_pos.xz * 0.14)) * wetness;
		alb *= mix(1.0, 0.66, clamp(wetness * 0.5 + puddle * 0.35, 0.0, 1.0));
		rough = mix(mix(rough, 0.25, wetness * 0.6), 0.05, puddle * 0.85);
		nm *= (1.0 - puddle * 0.85);
	}

	vec3 world_n = normalize(v_world_normal + vec3(nm.x * 0.45, 0.0, -nm.y * 0.45));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	ALBEDO = alb * mix(1.0, 0.86, night_factor);
	METALLIC = 0.02;
	ROUGHNESS = clamp(rough, 0.04, 0.98);
	SPECULAR = mix(0.40, 0.90, wetness);
}

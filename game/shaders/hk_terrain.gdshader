shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform float urban_elevation_m : hint_range(5.0, 45.0) = 22.0;
uniform float tex_scale_urban : hint_range(0.01, 0.5) = 0.14;
uniform float tex_scale_jungle : hint_range(0.01, 0.5) = 0.09;
uniform float tex_scale_cliff : hint_range(0.01, 0.5) = 0.11;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.72;

uniform float night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float rain_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

uniform sampler2D plaza_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaza_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaza_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D jungle_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D jungle_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D jungle_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D cliff_albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cliff_roughness_tex : hint_default_white, filter_linear_mipmap, repeat_enable;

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

void triplanar_sample(
	sampler2D alb_tex,
	sampler2D norm_tex,
	sampler2D rough_tex,
	vec3 pos,
	vec3 tri_w,
	float scale,
	out vec3 out_alb,
	out vec3 out_noff,
	out float out_rough
) {
	vec2 uv_xz = pos.xz * scale;
	vec2 uv_xy = pos.xy * scale;
	vec2 uv_zy = pos.zy * scale;

	out_alb = texture(alb_tex, uv_xz).rgb * tri_w.y
		+ texture(alb_tex, uv_xy).rgb * tri_w.z
		+ texture(alb_tex, uv_zy).rgb * tri_w.x;

	out_rough = texture(rough_tex, uv_xz).r * tri_w.y
		+ texture(rough_tex, uv_xy).r * tri_w.z
		+ texture(rough_tex, uv_zy).r * tri_w.x;

	vec2 nxz = texture(norm_tex, uv_xz).xy * 2.0 - 1.0;
	vec2 nxy = texture(norm_tex, uv_xy).xy * 2.0 - 1.0;
	vec2 nzy = texture(norm_tex, uv_zy).xy * 2.0 - 1.0;

	out_noff = vec3(nxz.x, 0.0, -nxz.y) * tri_w.y
		+ vec3(nxy.x, nxy.y, 0.0) * tri_w.z
		+ vec3(0.0, nzy.y, nzy.x) * tri_w.x;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	vec3 terrain_normal = normalize(v_world_normal);
	vec3 abs_n = abs(terrain_normal);
	vec3 tri_w = pow(abs_n, vec3(4.0));
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 0.0001);

	// Above the shore and plaza bands only the forest and rock layers contribute.
	// Default unused samples to the forest layer to keep the blends well-defined.
	vec3 jungle_alb;
	vec3 jungle_noff;
	float jungle_rough;
	// Break up repeating forest tiles with a continuous, low-frequency offset.
	vec3 forest_pos = v_world_pos;
	forest_pos.xz += 5.0 * vec2(value_noise(v_world_pos.xz * 0.037), value_noise(v_world_pos.zx * 0.041 + 17.0));
	triplanar_sample(jungle_albedo_tex, jungle_normal_tex, jungle_roughness_tex, forest_pos, tri_w, tex_scale_jungle, jungle_alb, jungle_noff, jungle_rough);

	vec3 plaza_alb = jungle_alb;
	vec3 plaza_noff = jungle_noff;
	float plaza_rough = jungle_rough;
	vec3 shore_alb = jungle_alb;
	vec3 shore_noff = jungle_noff;
	float shore_rough = jungle_rough;
	if (v_world_pos.y < urban_elevation_m + 2.0) {
		triplanar_sample(plaza_albedo_tex, plaza_normal_tex, plaza_roughness_tex, v_world_pos, tri_w, tex_scale_urban, plaza_alb, plaza_noff, plaza_rough);
	}
	if (v_world_pos.y < 3.0) {
		triplanar_sample(seawall_albedo_tex, seawall_normal_tex, seawall_roughness_tex, v_world_pos, tri_w, tex_scale_cliff, shore_alb, shore_noff, shore_rough);
	}
	vec3 cliff_alb;
	vec3 cliff_noff;
	float cliff_rough;
	triplanar_sample(cliff_albedo_tex, cliff_normal_tex, cliff_roughness_tex, v_world_pos, tri_w, tex_scale_cliff, cliff_alb, cliff_noff, cliff_rough);

	// Macro hillside canopy mottling & subtropical HK emerald grade on Poly Haven forest_ground_04
	float macro = value_noise(v_world_pos.xz * 0.015) * 0.65 + value_noise(v_world_pos.xz * 0.06) * 0.35;
	jungle_alb *= mix(vec3(0.28, 0.55, 0.25), vec3(0.55, 1.03, 0.49), macro);
	// Keep exposed ground between the sidewalk and podium neutral, even at dusk.
	plaza_alb = mix(vec3(dot(plaza_alb, vec3(0.299, 0.587, 0.114))), plaza_alb, 0.18);

	float slope = 1.0 - clamp(terrain_normal.y, 0.0, 1.0);
	float urban_mask = (1.0 - smoothstep(urban_elevation_m - 6.0, urban_elevation_m + 2.0, v_world_pos.y))
		* (1.0 - smoothstep(0.14, 0.30, slope));
	float cliff_mask = smoothstep(0.24, 0.46, slope);
	float shore_mask = 1.0 - smoothstep(0.8, 3.0, v_world_pos.y);

	vec3 base_alb = mix(jungle_alb, plaza_alb, urban_mask);
	vec3 base_noff = mix(jungle_noff, plaza_noff, urban_mask);
	float base_rough = mix(jungle_rough, plaza_rough, urban_mask);

	base_alb = mix(base_alb, cliff_alb, cliff_mask);
	base_noff = mix(base_noff, cliff_noff, cliff_mask);
	base_rough = mix(base_rough, cliff_rough, cliff_mask);

	base_alb = mix(base_alb, shore_alb * 0.72, shore_mask);
	base_noff = mix(base_noff, shore_noff, shore_mask);
	base_rough = mix(base_rough, min(shore_rough, 0.38), shore_mask);

	// Urban rain puddle gloss & damp darkening
	float puddle = smoothstep(0.55, 0.78, value_noise(v_world_pos.xz * 0.11)) * wetness * urban_mask;
	base_alb *= mix(1.0, 0.68, clamp(wetness * 0.55 + puddle * 0.35, 0.0, 1.0));
	base_rough = mix(base_rough, 0.06, puddle * 0.85);
	base_rough = mix(base_rough, max(base_rough * 0.55, 0.18), wetness * (1.0 - puddle));

	vec3 world_n = normalize(terrain_normal + base_noff * normal_strength * (1.0 - puddle * 0.8));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);

	ALBEDO = base_alb * mix(1.0, 0.85, night_factor);
	METALLIC = 0.02;
	ROUGHNESS = clamp(base_rough, 0.04, 0.98);
	SPECULAR = mix(0.35, 0.85, clamp(wetness * 0.5 + puddle * 0.5, 0.0, 1.0));
}

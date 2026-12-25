shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nor : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float grass_scale = 0.045;
uniform float rock_scale = 0.032;
uniform vec3 tint : source_color = vec3(0.96, 0.98, 0.92);

varying vec3 wpos;
varying vec3 vcol;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR.rgb;
}

void fragment() {
	vec2 uv_grass = wpos.xz * grass_scale;
	vec2 uv_rock = vec2(wpos.x * 0.65 + wpos.z * 0.35, wpos.z * 0.55 + wpos.y * 0.45) * rock_scale;
	vec3 g = texture(grass_tex, uv_grass).rgb;
	vec3 r = texture(rock_tex, uv_rock).rgb;
	float rockf = smoothstep(0.3, 0.8, vcol.r);
	float dirt = smoothstep(0.12, 0.72, vcol.g);
	vec3 col = mix(g, r * vec3(0.86, 0.81, 0.72), rockf);
	vec3 dirt_col = texture(rock_tex, uv_grass * 0.72 + vec2(0.37, 0.11)).rgb * vec3(1.12, 0.97, 0.78);
	col = mix(col, dirt_col, dirt * 0.94);
	float variation = 0.91 + 0.09 * sin(wpos.x * 0.17) * sin(wpos.z * 0.13);
	ALBEDO = col * variation * tint;
	ROUGHNESS = 0.95; METALLIC = 0.0; SPECULAR = 0.16;
	NORMAL_MAP = mix(texture(grass_nor, uv_grass).rgb, texture(rock_nor, uv_rock).rgb, rockf);
	NORMAL_MAP_DEPTH = 1.15;
}

shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform vec4 flag_color : source_color = vec4(0.6, 0.68, 0.68, 1.0);
uniform float wave_strength = 1.0;
uniform float glow = 0.2;

void vertex() {
	float d = UV.x;
	VERTEX.z += sin(TIME * 3.6 + UV.x * 7.2 + UV.y * 2.6) * 0.13 * d * wave_strength;
	VERTEX.y += cos(TIME * 2.1 + UV.x * 4.8) * 0.045 * d * wave_strength;
}

void fragment() {
	// Subtle woven cloth texture and a darker hem along the fly edge.
	float weave = 0.88 + 0.12 * sin(UV.y * 72.0 + UV.x * 12.0);
	float hem = smoothstep(0.92, 0.985, UV.x) * 0.25;
	ALBEDO = flag_color.rgb * weave * (1.0 - hem);
	ROUGHNESS = 0.84;
	METALLIC = 0.0;
	EMISSION = flag_color.rgb * glow;
	BACKLIGHT = flag_color.rgb * 0.25;
}

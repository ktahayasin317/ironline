shader_type canvas_item;

uniform vec2 player_uv = vec2(0.5, 0.5);
uniform float scan = 0.0;

void fragment() {
	vec2 uv = UV;
	vec3 col = texture(TEXTURE, uv).rgb;
	// A restrained scanline overlay gives the tactical map a field-terminal feel.
	float line = 0.96 + 0.04 * sin(uv.y * 850.0 + TIME * 2.0);
	col *= line;
	float vignette = smoothstep(0.78, 0.35, distance(uv, vec2(0.5)));
	COLOR = vec4(col * mix(0.6, 1.0, vignette), 1.0);
}

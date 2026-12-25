shader_type canvas_item;

uniform float radius = 0.385;
uniform vec2 center = vec2(0.5, 0.5);
uniform vec4 mask_color : source_color = vec4(0.004, 0.009, 0.012, 1.0);

void fragment() {
	// Aspect-corrected circle measured in fractions of screen height.
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	vec2 p = UV - center;
	p.x *= aspect;
	float d = length(p);
	float outside = smoothstep(radius - 0.0015, radius + 0.0025, d);
	COLOR = vec4(mask_color.rgb, mask_color.a * outside);
}

shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 from_center = abs(UV - vec2(0.5)) * 2.0;
	// Round the corners while keeping the central gameplay view clear.
	float edge = mix(max(from_center.x, from_center.y), length(from_center), 0.25);
	COLOR.a *= smoothstep(0.68, 1.0, edge);
}

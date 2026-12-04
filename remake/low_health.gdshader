shader_type canvas_item;
render_mode unshaded;

void fragment() {
	vec2 from_center = (UV - vec2(0.5)) * 2.0;
	COLOR.a *= smoothstep(0.55, 1.10, length(from_center));
}

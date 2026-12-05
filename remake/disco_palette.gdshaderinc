const vec3 DISCO_GROUT = vec3(0.035, 0.030, 0.055);

float disco_inset(vec2 tile_position) {
	vec2 inside = fract(tile_position);
	vec2 edge = min(inside, 1.0 - inside);
	float border = min(edge.x, edge.y);
	float aa = min(fwidth(border), 0.07);
	return smoothstep(0.045 - aa, 0.045 + aa + 0.001, border);
}

vec3 disco_color(vec2 tile, float phase_offset) {
	float cycle = dot(tile, vec2(0.19, 0.13)) + phase_offset;
	vec3 wave = 0.5 + 0.5 * cos(TAU * (cycle + vec3(0.0, 0.333333, 0.666667)));
	return vec3(0.035) + wave * wave * vec3(0.94, 0.80, 0.98);
}

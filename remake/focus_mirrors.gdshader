shader_type spatial;
render_mode unshaded;
void fragment() {
	vec2 grid = UV * vec2(44.0,24.0);
	vec2 cell = floor(grid);
	float facet = fract(sin(dot(cell,vec2(17.13,81.1)))*9712.3);
	vec3 facet_normal = normalize(NORMAL + vec3(dFdx(NORMAL) * (facet - 0.5)) * 3.0);
	float gleam = pow(max(dot(reflect(-VIEW, facet_normal), normalize(vec3(-0.4,0.65,0.7))), 0.0), 12.0);
	float shine = 0.57 + 0.46*facet + 1.8*gleam;
	vec2 inset = abs(fract(grid)-0.5);
	ALBEDO = mix(vec3(0.95,0.98,1.0)*shine,vec3(0.27,0.29,0.32),smoothstep(0.43,0.50,max(inset.x,inset.y)));
}

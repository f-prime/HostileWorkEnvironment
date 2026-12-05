shader_type spatial;
render_mode unshaded;
void fragment() {
	vec2 grid = UV * vec2(44.0,24.0);
	vec2 cell = floor(grid);
	float facet = fract(sin(dot(cell,vec2(17.13,81.1)))*9712.3);
	vec3 shine = 0.52 + 0.44*cos(cell.x*0.29 + cell.y*0.32 + facet*2.7 + vec3(0,1,2));
	vec2 inset = abs(fract(grid)-0.5);
	ALBEDO = mix(shine,vec3(0.19),smoothstep(0.43,0.50,max(inset.x,inset.y)));
}

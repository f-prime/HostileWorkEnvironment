shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

varying vec3 world;
void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}
void fragment() {
	// The bottom face covers the exact lethal tile, including all four corners.
	// On the vertical faces, tongues rise from that continuous bed of fire.
	float wave = 0.5 + 0.5*sin(world.x*5.2 + world.z*4.5 + sin(world.y*3.4-TIME*4.0));
	float heat = 0.5 + 0.5*sin(world.x*7.1-world.z*6.2-world.y*3.8+TIME*5.0);
	ALBEDO = mix(vec3(1.0,0.075,0.008),vec3(1.4,0.78,0.05),heat);
	ALPHA = (1.0-smoothstep(0.5+wave,1.8+wave,world.y))*0.92;
}

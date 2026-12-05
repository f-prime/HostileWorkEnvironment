shader_type spatial;
render_mode unshaded;

uniform int scene = -1;
uniform float clock = 0.0;
uniform bool gentle = false;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float oval(vec2 p, vec2 size) {
	return 1.0 - smoothstep(0.88, 1.0, length(p / size));
}

void fragment() {
	vec2 p = abs(face.y) > 0.5 ? world.xz : vec2(abs(face.x) > 0.5 ? world.z : world.x, world.y);
	vec2 seam = abs(fract(p / 2.0) - 0.5);
	float panel = 1.0 - smoothstep(0.486, 0.499, max(seam.x, seam.y));
	vec3 col = vec3(1.12);
	if (scene == 0) {
		col = mix(vec3(0.015, 0.18, 0.39), vec3(0.02, 0.64, 0.80), 0.5 + 0.5 * sin(p.y * 0.42));
		vec2 bubble = mod(p + vec2(0.15*sin(p.y + clock), -clock*0.7), vec2(2.7, 2.2)) - vec2(1.35, 1.1);
		col += vec3(0.35) * (1.0 - smoothstep(0.01, 0.035, abs(length(bubble) - 0.14)));
		vec2 fish = mod(p + vec2(clock * 1.2 + floor(p.y / 2.6)*1.4, 0.18*sin(p.x+clock)), vec2(4.8, 2.6)) - vec2(2.4, 1.3);
		float tail = step(0.34, fish.x) * step(fish.x, 0.65) * step(abs(fish.y), fish.x * 0.43);
		col = mix(col, vec3(1.0, 0.67, 0.17), max(tail, oval(fish, vec2(0.43, 0.19))));
		col *= 1.0 - oval(fish + vec2(0.23,-0.03),vec2(0.045));
		float branch = abs(sin(p.x*3.8 + p.y*2.0) + 0.5*sin(p.x*7.0-p.y*3.1));
		float coral = step(0.0,p.y) * step(p.y, 0.9 + 0.6*sin(p.x*2.2)) * (1.0-smoothstep(0.14,0.24,branch));
		col = mix(col, vec3(0.95,0.19,0.31),coral);
	} else if (scene == 2) {
		// Flash a narrow band across each panel; adjacent panels alternate.
		float panel_phase = mod(floor(p.x / 2.0) + floor(p.y / 2.0), 2.0) * 0.5;
		float sweep = fract(panel_phase + p.x*0.48 + p.y*0.23 - clock*6.0);
		float glint = smoothstep(0.0,0.035,sweep) * (1.0-smoothstep(0.055,0.10,sweep));
		float alternating = gentle ? panel_phase*2.0 : mod(panel_phase*2.0 + floor(clock*5.8),2.0);
		float base = mix(0.18,0.69,alternating);
		col = vec3(gentle ? base : mix(base,1.0-base,glint));
	} else if (scene == 3) {
		float heat = sin(p.x*2.2 + sin(p.y*2.0-clock*3.0)) + sin(p.x*3.9-p.y*1.4+clock);
		col = mix(vec3(0.13,0.008,0.015),vec3(1.25,0.18,0.006),smoothstep(-1.0,0.8,heat));
		col += vec3(0.85,0.45,0.04)*smoothstep(0.8,1.8,heat);
	} else if (scene == 5) {
		vec2 tile = floor(p*0.75);
		float check = mod(tile.x+tile.y,2.0);
		col = mix(vec3(0.68,0.57,0.39),vec3(0.84,0.76,0.58),check);
		if (abs(face.y)<0.5) {
			float stripe = mod(floor(p.y*1.5),4.0);
			if (p.y>1.1 && p.y<3.2) {
				col = stripe < 1.0 ? vec3(0.12,0.31,0.63) : (stripe < 2.0 ? vec3(0.9,0.64,0.10) : vec3(0.70,0.14,0.16));
			}
		} else if (world.y>9.0) {
			vec2 light = abs(fract(p/vec2(4.0,3.0))-0.5);
			col = mix(vec3(0.69,0.63,0.49),vec3(1.4,1.34,1.1),step(light.x,0.33)*step(light.y,0.10));
		}
	} else if (scene == 4) {
		// Staggered rows of pixel spectators, with heads bobbing above team shirts.
		vec2 seat = vec2(p.x / 0.85 + 0.5*floor(p.y),p.y);
		float fan = fract(sin(dot(floor(seat),vec2(45.1,78.3)))*2342.7);
		vec2 q = floor(fract(seat)*16.0)/16.0 - vec2(0.5,0.52+0.06*sin(clock*4.0+fan*20.0));
		col = mix(vec3(0.045,0.032,0.10),mix(vec3(0.13,0.36,0.78),vec3(0.8,0.16,0.19),fan),oval(q+vec2(0.0,0.39),vec2(0.39,0.33)));
		col = mix(col,mix(vec3(0.49,0.27,0.16),vec3(1.0,0.77,0.50),fan),oval(q,vec2(0.20,0.22)));
	}
	ALBEDO = col * mix(0.68, 1.0, panel);
}

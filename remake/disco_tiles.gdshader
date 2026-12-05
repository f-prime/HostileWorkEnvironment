shader_type spatial;
#include "res://remake/disco_palette.gdshaderinc"

uniform bool animate_tiles = true;

varying vec2 tile_position;
varying vec3 part_origin;

void vertex() {
	// The arena batches unit boxes at different sizes. Size the grid in metres
	// and fit whole tiles to each face so the rows end cleanly at tread edges.
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	vec3 point = VERTEX + vec3(0.5);
	vec2 face_size;
	vec2 face_position;
	if (abs(NORMAL.y) > 0.5) {
		face_size = size.xz;
		face_position = point.xz;
	} else if (abs(NORMAL.z) > 0.5) {
		face_size = size.xy;
		face_position = point.xy;
	} else {
		face_size = size.zy;
		face_position = point.zy;
	}
	tile_position = face_position * max(vec2(1.0), floor(face_size / 0.42 + vec2(0.5)));
	part_origin = MODEL_MATRIX[3].xyz;
}

void fragment() {
	float inset = disco_inset(tile_position);
	float offset = dot(floor(part_origin * 2.0), vec3(0.07, 0.17, 0.11));
	vec3 color = disco_color(floor(tile_position), offset + (animate_tiles ? TIME * 0.24 : 0.0));
	ALBEDO = mix(DISCO_GROUT, color, inset);
	EMISSION = color * inset * (animate_tiles ? 0.9 : 0.32);
	ROUGHNESS = 0.45;
}

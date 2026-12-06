shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "fracture.gdshaderinc"

uniform vec3 edge_color : source_color = vec3(1.0, 0.72, 0.35);
// Circumferential repeats, local height multiplier, and height offset.
uniform vec3 projection = vec3(8.0, 0.86, 0.49);
instance uniform float fracture = 0.0;
instance uniform bool lens_raised = false;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float rim = 0.0;
	float core = 0.0;
	if (fracture > 0.0) {
		float turn = atan(local_position.x, local_position.z) / TAU + 0.5;
		float band = turn * projection.x;
		float column = floor(band);
		vec2 point = vec2(fract(band), local_position.y * projection.y + projection.z);
		if (mod(column, 2.0) > 0.5) {
			point.x = 1.0 - point.x;
		}
		float variation = sin(column * 1.87);
		point.y = (point.y - 0.5) / mix(0.58, 1.0, fracture) + 0.5 + 0.10 * variation;
		float split = fracture_distance(point, fracture * (0.84 + 0.15 * variation), variation * 0.42);
		float width = mix(0.012, 0.024, fracture);
		rim = fracture_line(split, width + (lens_raised ? 0.008 : 0.0));
		core = fracture_line(split, width * 0.47);
	}
	vec3 edge = lens_raised ? mix(edge_color, vec3(0.73, 1.0, 0.60), 0.55) : edge_color;
	ALBEDO = mix(edge * 1.15, vec3(0.07, 0.017, 0.026), core);
	ALPHA = rim;
}

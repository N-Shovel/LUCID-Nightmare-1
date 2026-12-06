shader_type spatial;
render_mode unshaded, shadows_disabled;

#include "fracture.gdshaderinc"

instance uniform float fracture = 0.0;
instance uniform bool lens_raised = false;

void fragment() {
	float pane_index = floor(UV.x * 8.0);
	vec2 pane = vec2(fract(UV.x * 8.0), UV.y);
	float grazing = pow(1.0 - abs(dot(normalize(NORMAL), VIEW)), 2.0);
	// A cool reflection makes the panes read against both the flame and the dusk sky.
	float sheen = 1.0 - smoothstep(0.02, 0.075, abs(pane.x - 0.22 - pane.y * 0.16));
	vec3 glass = mix(vec3(0.20, 0.31, 0.36), vec3(0.63, 0.76, 0.82), max(sheen, grazing));
	float opacity = 0.18 + 0.23 * grazing + 0.16 * sheen;

	if (fracture > 0.0) {
		// Mirror alternating panes so the splits vary around the head.
		if (mod(pane_index, 2.0) > 0.5) {
			pane.x = 1.0 - pane.x;
		}
		float variation = 0.40 * sin(pane_index * 1.87);
		float split = fracture_distance(pane, fracture * (0.83 + variation * 0.4), variation);
		float rim = fracture_line(split, lens_raised ? 0.037 : 0.026);
		float core = fracture_line(split, 0.013);
		vec3 edge_color = lens_raised ? vec3(0.85, 1.0, 0.73) : vec3(1.0, 0.71, 0.41);
		glass = mix(glass, edge_color, rim);
		glass = mix(glass, vec3(0.10, 0.046, 0.032), core);
		opacity = max(opacity, rim * 0.74 + core * 0.24);
	}
	ALBEDO = glass;
	ALPHA = opacity;
}

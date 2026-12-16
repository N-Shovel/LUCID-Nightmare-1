// Match the twelve paper folds on Mote's gift. The glass is clear at the aim point.
shader_type canvas_item;

uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D frame : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 shade_color : source_color = vec4(0.05, 0.03, 0.08, 0.88);
uniform vec4 edge_color : source_color = vec4(0.25, 0.79, 1.0, 0.64);

void fragment() {
	// Use the shorter screen dimension so the fox and charm stay inside the view.
	vec2 size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 p = (UV - 0.5) * size / min(size.x, size.y);
	p /= 1.0 + (1.0 - amount) * 0.35;
	vec4 paper = texture(frame, p + 0.5);

	// Project onto the nearest side of the dodecagon in dream_lens.svg.
	vec2 q = abs(p);
	float d = max(max(q.x, q.y), max(dot(q, vec2(0.8660254, 0.5)), dot(q, vec2(0.5, 0.8660254))));
	float edge = smoothstep(0.353, 0.420, d);
	float glow = edge * edge * (0.92 + 0.08 * sin(TIME * 1.8));
	vec4 glass = vec4(edge_color.rgb, edge_color.a * glow);
	vec4 base = mix(glass, shade_color, smoothstep(0.420, 0.424, d));

	// Composite the translucent glints over the glass before fading the whole lens.
	float alpha = paper.a + base.a * (1.0 - paper.a);
	vec3 rgb = mix(base.rgb * base.a, paper.rgb, paper.a);
	COLOR = vec4(rgb / max(alpha, 0.0001), alpha * amount);
}

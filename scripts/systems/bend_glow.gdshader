// Glow drawn on top of anything you can Bend while you aim at it.
// Brightest at the silhouette edges (a "rim"), pulsing gently, added on top of
// the object's normal look (used as a material_overlay by bendable.gd).
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back;

uniform vec4 glow_color : source_color = vec4(1.0, 0.72, 0.3, 1.0);

void fragment() {
	// Fresnel: 0 when the surface faces you, 1 at grazing angles (the edges).
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	float pulse = 0.75 + 0.25 * sin(TIME * 6.0);
	ALBEDO = glow_color.rgb * (0.25 + rim * 1.2) * pulse;
}

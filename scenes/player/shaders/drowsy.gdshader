// Drowsiness screen effect: blur + a dark purple vignette that closes in.
// `strength` goes 0 -> 1 (the HUD sets it from the Drowsiness bar).
shader_type canvas_item;

// The rendered game image behind this ColorRect. The mipmaps give cheap blur.
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.1, 0.04, 0.16, 1.0);

void fragment() {
	vec2 uv = SCREEN_UV;
	// Slow "breathing" so heavy drowsiness feels like eyelids drooping.
	float s = strength * (0.9 + 0.1 * sin(TIME * 1.6));
	float dist = distance(uv, vec2(0.5));

	// Blur more toward the edges of the screen.
	float blur_level = s * 3.5 * (0.35 + dist);
	vec3 color = textureLod(screen_texture, uv, blur_level).rgb;

	// Vignette: the dark ring starts further in as strength rises.
	float inner = 0.55 - 0.35 * s;
	float darkness = smoothstep(inner, inner + 0.35, dist) * min(1.0, s * 1.5);
	COLOR = vec4(mix(color, tint.rgb, darkness), 1.0);
}

// Screen ripple played when a dream error is noticed: a ring of distortion that
// expands out from the crosshair. The HUD animates `progress` from 0 to 1.
shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float amplitude = 0.015;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 offset = uv - vec2(0.5);
	// Stretch x by the aspect ratio so the ring is a circle, not an oval.
	float aspect = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x;
	float dist = length(vec2(offset.x * aspect, offset.y));

	float radius = progress * 1.3;
	// A thin band around the ring's radius, fading as it grows.
	float wave = exp(-pow((dist - radius) * 14.0, 2.0)) * (1.0 - progress);
	vec2 direction = offset / max(length(offset), 0.0001);
	vec3 color = texture(screen_texture, uv - direction * wave * amplitude).rgb;
	// Slight golden brightening along the ring.
	color += vec3(0.25, 0.18, 0.05) * wave;
	COLOR = vec4(color, 1.0);
}

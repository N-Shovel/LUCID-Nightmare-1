shader_type spatial;
// Clear fountain water. We look THROUGH it at the tiled floor: the picture behind is
// bent by two drifting ripple maps plus rings spreading from where the jet lands,
// tinted a little, and the surface on top reflects the lamps like glass.
render_mode blend_mix, depth_draw_always, cull_back, specular_schlick_ggx;

uniform vec3 tint : source_color = vec3(0.62, 0.86, 0.9);
// 1 = glass-clear, 0 = fully tinted.
uniform float clarity : hint_range(0.0, 1.0) = 0.7;
uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap, repeat_enable;
// Ripple repeats per metre.
uniform float ripple_scale = 0.9;
// How hard the rings from the jet tilt the surface.
uniform float ring_strength = 0.5;
// How far the ripples bend the floor seen through the water (screen fraction).
uniform float refraction = 0.025;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

void fragment() {
	vec2 uv = local_xz * ripple_scale;
	vec3 a = texture(ripple_a, uv + TIME * vec2(0.035, 0.02)).rgb;
	vec3 b = texture(ripple_b, uv * 1.6 - TIME * vec2(0.02, 0.04)).rgb;
	vec3 normal_map = mix(a, b, 0.5);

	// Rings: a sine wave moving outward from the middle, fading with distance.
	float d = length(local_xz);
	float ring = cos(d * 26.0 - TIME * 5.0) * exp(-d * 1.6) * ring_strength;
	normal_map.xy += normalize(local_xz + 0.0001) * ring * 0.5;
	NORMAL_MAP = normal_map;

	// The floor behind, shifted by the ripples. It is already lit, so it goes into
	// EMISSION (ALBEDO black) and the surface adds only its reflections on top.
	vec2 bend = (normal_map.xy * 2.0 - 1.0) * refraction;
	vec3 behind = textureLod(screen, SCREEN_UV + bend, 0.0).rgb;
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fresnel = pow(1.0 - facing, 4.0);
	EMISSION = behind * mix(tint, vec3(1.0), clarity) * (1.0 - fresnel * 0.7);
	ALBEDO = vec3(0.0);
	ROUGHNESS = 0.04;
	SPECULAR = 0.6;
	ALPHA = 1.0;
}

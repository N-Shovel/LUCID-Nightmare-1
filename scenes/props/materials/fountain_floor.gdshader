shader_type spatial;
// The basin floor under the fountain water: tiles with moving caustic light, the
// bright wobbly web that sunlight (here lamplight) makes through a rippling surface.

uniform sampler2D tiles : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D tiles_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 tile_tint : source_color = vec3(0.55, 0.78, 0.82);
// Metres per texture repeat.
uniform float tile_size = 0.6;
uniform vec3 caustic_color : source_color = vec3(0.55, 0.85, 1.0);
uniform float caustic_strength = 0.5;

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

// Warped grid lines: each pass bends the grid a little more with time, and the
// places where sin(x) * sin(y) is near zero become thin bright lines.
float caustic(vec2 p, float t) {
	vec2 q = p;
	float lines = 0.0;
	for (int i = 0; i < 3; i++) {
		q += vec2(sin(q.y * 1.7 + t), cos(q.x * 1.5 - t * 0.8)) * 0.45;
		lines += 1.0 - smoothstep(0.0, 0.25, abs(sin(q.x) * sin(q.y)));
	}
	return lines / 3.0;
}

void fragment() {
	vec2 uv = local_xz / tile_size;
	ALBEDO = texture(tiles, uv).rgb * tile_tint;
	NORMAL_MAP = texture(tiles_normal, uv).rgb;
	ROUGHNESS = 0.35;
	EMISSION = caustic_color * caustic(local_xz * 7.0, TIME * 1.1) * caustic_strength;
}

shader_type spatial;
// The Lamplighter's phase-1 shield: a heat-haze bubble. Clear in the middle,
// a bright rim where you see it edge-on, slow bands of light rolling upward
// and a faint hex lattice. Each snuffed lantern fractures the whole shell.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec4 rim_color : source_color = vec4(1.0, 0.55, 0.15, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform float rim_power = 2.5;
uniform float strength = 1.6;
uniform int crack_level = 0;
// 0-1, set briefly when a new crack appears.
uniform float flash = 0.0;

varying vec3 obj_pos;

void vertex() {
	obj_pos = VERTEX;
}

// Distance to the nearest hex edge (0 on an edge), on a 2D grid.
float hex_edge(vec2 p) {
	p *= vec2(1.0, 1.1547);
	vec2 a = mod(p, vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	vec2 b = mod(p + vec2(0.5, 0.866), vec2(1.0, 1.732)) - vec2(0.5, 0.866);
	vec2 c = dot(a, a) < dot(b, b) ? a : b;
	c = abs(c);
	return 0.5 - max(dot(c, normalize(vec2(1.0, 1.732))), c.x);
}

vec3 hash3(vec3 p) {
	p = vec3(dot(p, vec3(127.1, 311.7, 74.7)), dot(p, vec3(269.5, 183.3, 246.1)), dot(p, vec3(113.5, 271.9, 124.6)));
	return fract(sin(p) * 43758.5453);
}

// Near 0 on the borders between Voronoi cells: a web of shard edges.
float shard_edges(vec3 x) {
	vec3 n = floor(x);
	vec3 f = fract(x);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int k = -1; k <= 1; k++)
	for (int j = -1; j <= 1; j++)
	for (int i = -1; i <= 1; i++) {
		vec3 g = vec3(float(i), float(j), float(k));
		vec3 r = g + hash3(n + g) - f;
		float d = dot(r, r);
		if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
	}
	return sqrt(d2) - sqrt(d1);
}

float cracks(vec3 dir) {
	if (crack_level == 0) {
		return 0.0;
	}
	// Sample in 3D so the back, poles and longitude seam have the same detail.
	// Keep the large shards in place as finer fractures grow out of their edges.
	vec3 p = dir + 0.017 * sin(dir.yzx * 19.0 + dir.zxy * 7.0)
			+ 0.006 * sin(dir.zxy * 51.0);
	float damage = float(crack_level) - flash;
	float edge = shard_edges(p * 2.6);
	float width = 0.012 + 0.013 * damage;
	float aa = min(0.035, fwidth(edge) * 0.5);
	float lines = (1.0 - smoothstep(0.0, width + aa, edge)) * (0.18 + 0.18 * damage);
	if (crack_level >= 2) {
		float fine = shard_edges(p * 5.8 + 7.3);
		float reach = max(damage - 1.0, 0.0);
		float branches = 1.0 - smoothstep(0.0, 0.22 * reach + 0.001, edge);
		float thin = 1.0 - smoothstep(0.0, 0.038 + min(0.05, fwidth(fine) * 0.5), fine);
		lines = max(lines, thin * branches * reach * 0.42);
	}
	return lines;
}

void fragment() {
	// Back faces (inside of the bubble) are dimmer, so it reads as a shell.
	float facing = abs(dot(NORMAL, VIEW));
	float rim = pow(1.0 - facing, rim_power);
	vec3 dir = normalize(obj_pos);
	float lon = atan(dir.x, dir.z);
	float lat = dir.y;
	float bands = 0.5 + 0.5 * sin(lat * 9.0 - TIME * 1.6 + sin(lon * 3.0 + TIME * 0.7));
	bands = pow(bands, 6.0);
	float hex = 1.0 - smoothstep(0.0, 0.06, hex_edge(vec2(lon * 2.2, lat * 5.0)));
	float shimmer = 0.5 + 0.5 * sin(TIME * 2.3 + lon * 4.0 + lat * 6.0);
	float glow = rim * 1.2 + bands * 0.18 + hex * shimmer * (0.08 + rim * 0.5);
	glow *= FRONT_FACING ? 1.0 : 0.45;
	glow *= 1.0 + flash * 1.5;
	float crack = cracks(dir) * (FRONT_FACING ? 1.0 : 0.15);
	ALBEDO = mix(rim_color.rgb, core_color.rgb, bands * 0.6) * glow * strength
			+ crack * vec3(1.0, 0.82, 0.52) * (2.0 + flash * 4.0);
}

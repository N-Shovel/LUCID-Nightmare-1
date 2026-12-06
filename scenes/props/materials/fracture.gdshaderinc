// A jagged main split with shorter branches, shared by the glass and the Dusk Lantern.
float split_segment(vec2 point, vec2 start, vec2 end, float end_width) {
	vec2 along = end - start;
	float t = clamp(dot(point - start, along) / max(dot(along, along), 0.00001), 0.0, 1.0);
	return distance(point, start + t * along) / mix(1.0, end_width, t);
}

float fracture_distance(vec2 point, float spread, float variation) {
	vec2 a = vec2(0.60, 0.12);
	vec2 b = vec2(0.44, 0.36);
	vec2 c = vec2(0.56, 0.51);
	vec2 d = vec2(0.40, 0.72);
	vec2 e = vec2(0.51, 0.90);
	a.x += 0.30 * variation;
	c.x -= 0.14 * variation;
	d.x += 0.40 * variation;
	e.x += 0.22 * variation;
	float split = min(split_segment(point, b, a, 0.35), split_segment(point, b, c, 1.0));
	split = min(split, split_segment(point, c, d, 0.85));
	split = min(split, split_segment(point, d, e, 0.30));

	vec2 fork = mix(b, vec2(0.27, 0.49), spread);
	split = min(split, split_segment(point, b, fork, 0.65));
	split = min(split, split_segment(point, fork, mix(b, vec2(0.17, 0.47), spread), 0.28));
	fork = mix(c, vec2(0.73, 0.57), spread);
	split = min(split, split_segment(point, c, fork, 0.70));
	split = min(split, split_segment(point, fork, mix(c, vec2(0.83, 0.73), spread), 0.32));
	return split;
}

float fracture_line(float distance_to_split, float width) {
	float edge = max(fwidth(distance_to_split) * 0.65, 0.001);
	return 1.0 - smoothstep(width - edge, width + edge, distance_to_split);
}

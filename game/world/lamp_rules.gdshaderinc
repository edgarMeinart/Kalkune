// Made by tools/lamp_rules.mjs from k16_meta.json and kvartal.json. Do not edit.
const float OFF20 = 648.0;
const vec4 STAIRS18[5] = {vec4(82.18, 87.308, 16.882, 19.71), vec4(84.59, 89.521, 33.575, 36.283), vec4(86.99, 92.222, 49.461, 52.308), vec4(89.37, 94.689, 65.429, 68.366), vec4(100.729, 103.491, -0.728, 5.44)};
const vec4 STAIRS14[3] = {vec4(-13.935, -8.195, -59.718, -56.508), vec4(-13.964, -8.195, -43.746, -40.536), vec4(-13.959, -8.195, -27.753, -24.543)};
const vec4 BODY18[7] = {vec4(83.3, 10.184, 91.92, 26.344), vec4(85.71, 26.302, 94.24, 42.905), vec4(88.11, 42.863, 96.59, 58.915), vec4(90.49, 58.882, 99.11, 74.995), vec4(103.771, -1.9, 110.57, 10.68), vec4(100.673, -0.662, 103.575, 10.68), vec4(93.98, 0.291, 100.449, 8.76)};
const vec4 BODY14[4] = {vec4(-11.79, -66.25, -1.099, -17.95), vec4(-13.915, -59.646, -12.39, -57.826), vec4(-13.944, -43.666, -12.39, -41.846), vec4(-13.939, -27.613, -12.39, -25.793)};
const vec3 BODY_LO = vec3(0.3, -2.4, 0.3);
const vec3 BODY_HI = vec3(63.7, 13.7, 9.5);

vec2 lamp_ids(ivec2 at) {
	vec4 c = floor(texelFetch(lamp_grid, at, 0) * 255.0 + 0.5);
	return vec2(c.r + c.g * 256.0, c.b + c.a * 256.0);
}

// The 2 lamps (row of lamp_data + 1, 0 = none) that shine on the game point p with the normal n. yard = the open air.
vec2 lamp_cell(vec3 p, vec3 n, out bool yard) {
	yard = true;
	p += n * 0.005;      // a door or a ceiling lies exactly on the border of 2 cells: without it each pixel took another room
	// The zones are data and no code: tables and boxes in each program took NVIDIA a tenth of the first visit. A square of the ground
	// knows its zones: a loop over all 43 for each pixel took 50 of 70 ms in the open country in Firefox.
	if (lamp_places > 0) {
		ivec2 square = ivec2(floor((p.xz - vec2(-51.0, -411.0)) / 10.0));
		if (square.x >= 0 && square.y >= 0 && square.x < 39 && square.y < 44) {
			vec2 some = texelFetch(lamp_data, ivec2(10, square.y * 39 + square.x), 0).xy;
			int last = 1716 + 4 * int(some.y);
			for (int i = 1716 + 4 * int(some.x); i < last; i += 4) {
				vec4 place = texelFetch(lamp_data, ivec2(10, i), 0), size = texelFetch(lamp_data, ivec2(10, i + 1), 0);
				vec2 d = p.xz + n.xz * size.w - place.xy, q = vec2(d.x * place.z + d.y * place.w, d.y * place.z - d.x * place.w);
				if (q.x < 0.0 || q.y < 0.0 || q.x >= size.x || q.y >= size.y) continue;
				vec4 cuts = texelFetch(lamp_data, ivec2(10, i + 2), 0);
				if (p.y > cuts.z) continue;
				ivec3 grid = ivec3(texelFetch(lamp_data, ivec2(10, i + 3), 0).xyz);
				ivec2 c = ivec2(q * size.z);
				vec2 ids = lamp_ids(ivec2(grid.x + c.y, grid.y + c.x + ((p.y > cuts.x ? 1 : 0) + (p.y > cuts.y ? 1 : 0)) * grid.z));
				if (ids.x + ids.y > 0.5) { yard = false; return ids; }
			}
		}
	}
	if (lamp_places == 1) return vec2(0.0);
	vec2 q = p.xz, g = (q - -0.2) * 20.0, ab = vec2(0.0);
	float shift = 0.0, y = p.y;
	bool own = (g.x >= 0.0 && g.x < 1288.0 && g.y >= 0.0 && g.y < 204.0);
	if (!own) {      // house 20: the point in the frame of house 16
		vec3 f = vec3((p.x - 100.6) * 0.75471 - (p.z - 115.5) * 0.65606, p.y - 0.98, (p.x - 100.6) * 0.65606 + (p.z - 115.5) * 0.75471);
		q = f.xz;
		y = f.y;
		g = (q - -0.2) * 20.0;
		own = (g.x >= 0.0 && g.x < 1288.0 && g.y >= 0.0 && g.y < 204.0);
		shift = OFF20;
	}
	if (own) {
		yard = q.y < 0.16 || q.y > 9.64 || q.x < 0.16 || q.x > 63.84;
		if (y < 13.9) {
			float xw = mod(q.x, 16.0);
			bool stair = xw > 6.4 && xw < 9.6 && q.y < 4.9;
			float row = stair ? clamp(floor((y + 0.6) / 2.8) + 1.0, 0.0, 6.0) : (y < -0.11 ? 0.0 : min(6.0, floor((y + 0.11) / 2.8) + 1.0));
			ab = lamp_ids(ivec2(int(g.x), int(g.y) + int(row) * 204));
			ab += shift * step(vec2(0.5), ab);
		}
		return ab;
	}
	vec2 w = p.xz;
	g = (w - vec2(81.6, -2.4)) * 10.0;
	if (g.x >= 0.0 && g.x < 295.0 && g.y >= 0.0 && g.y < 779.0) {      // house 18
		bool stair = false;
		for (int i = 0; i < 5; i++) {
			vec4 r = STAIRS18[i];
			if (p.x > r.x && p.x < r.y && p.z > r.z && p.z < r.w) stair = true;
		}
		int row = (p.y >= (stair ? 0.188 : 0.718) ? 1 : 0) + (p.y >= (stair ? 3.028 : 3.483) ? 1 : 0) + (p.y >= (stair ? 5.788 : 6.293) ? 1 : 0);
		ab = lamp_ids(ivec2(1288 + int(g.y), int(g.x) + row * 295));
		yard = ab.x + ab.y < 0.5;
		if (ab.x > 65534.5 || p.y >= 9.158) ab = vec2(0.0);
		return ab;
	}
	g = (w - vec2(-14.444, -66.75)) * 10.0;
	if (g.x >= 0.0 && g.x < 151.0 && g.y >= 0.0 && g.y < 493.0) {      // house 14
		bool stair = false;
		for (int i = 0; i < 3; i++) {
			vec4 r = STAIRS14[i];
			if (p.x > r.x && p.x < r.y && p.z > r.z && p.z < r.w) stair = true;
		}
		int row = (p.y >= (stair ? -1.808 : -0.943) ? 1 : 0) + (p.y >= (stair ? 1.367 : 1.857) ? 1 : 0) + (p.y >= (stair ? 4.167 : 4.657) ? 1 : 0) + (p.y >= (stair ? 6.967 : 7.457) ? 1 : 0) + (p.y >= (stair ? 9.767 : 10.257) ? 1 : 0);
		ab = lamp_ids(ivec2(2067 + int(g.y), int(g.x) + row * 151));
		yard = ab.x + ab.y < 0.5;
		if (ab.x > 65534.5 || p.y >= 13.047) ab = vec2(0.0);
		return ab;
	}
	vec3 s = p + n * 0.07;      // the garages: their walls are thinner than a cell
	g = (s.xz - vec2(-92.57, -206.125)) * 10.0;
	if (g.x >= 0.0 && g.x < 1151.0 && g.y >= 0.0 && g.y < 1228.0) {
		vec2 c = lamp_ids(ivec2(2560 + int(g.y), int(g.x)));
		if (c.x > 0.5 && s.y < c.y * 0.001 - 10.0) {
			ab.x = c.x;
			yard = false;
		}
	}
	return ab;
}

// The part of the segment from a to b in the box: (t of the entry, t of the exit).
vec2 lamp_span(vec3 a, vec3 b, vec3 lo, vec3 hi) {
	vec3 d = b - a;
	d = mix(d, vec3(1e-4), lessThan(abs(d), vec3(1e-4)));
	vec3 t0 = (lo - a) / d, t1 = (hi - a) / d, tn = min(t0, t1), tf = max(t0, t1);
	return vec2(max(max(tn.x, tn.y), tn.z), min(min(tf.x, tf.y), tf.z));
}
// The body of a house is between the light a and the surface b. A light in a house hides nothing behind that house.
bool lamp_behind(vec3 a, vec3 b) {
	vec2 s = lamp_span(a, b, BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;
	s = lamp_span(vec3((a.x - 100.6) * 0.75471 - (a.z - 115.5) * 0.65606, a.y - 0.98, (a.x - 100.6) * 0.65606 + (a.z - 115.5) * 0.75471), vec3((b.x - 100.6) * 0.75471 - (b.z - 115.5) * 0.65606, b.y - 0.98, (b.x - 100.6) * 0.65606 + (b.z - 115.5) * 0.75471), BODY_LO, BODY_HI);
	if (s.x < s.y && s.x > 0.0 && s.x < 1.0) return true;
	s = lamp_span(a, b, vec3(83.3, -1.662, -1.9), vec3(110.57, 9.118, 74.995));      // house 18
	if (s.x < s.y && s.x < 1.0 && s.y > 0.0) {
		bool into = false;
		for (int i = 0; i < 7; i++) {
			vec4 r = BODY18[i];
			s = lamp_span(a, b, vec3(r.x, -1.662, r.y), vec3(r.z, 9.118, r.w));
			if (s.x >= s.y) continue;
			if (s.x <= 0.0 && s.y > 0.0) {      // the light is in the house
				into = false;
				break;
			}
			if (s.x < 1.0) into = true;
		}
		if (into) return true;
	}
	s = lamp_span(a, b, vec3(-13.944, -3.483, -66.25), vec3(-1.099, 13.807, -17.95));      // house 14
	if (s.x < s.y && s.x < 1.0 && s.y > 0.0) {
		bool into = false;
		for (int i = 0; i < 4; i++) {
			vec4 r = BODY14[i];
			s = lamp_span(a, b, vec3(r.x, -3.483, r.y), vec3(r.z, 13.807, r.w));
			if (s.x >= s.y) continue;
			if (s.x <= 0.0 && s.y > 0.0) {      // the light is in the house
				into = false;
				break;
			}
			if (s.x < 1.0) into = true;
		}
		if (into) return true;
	}
	return false;
}

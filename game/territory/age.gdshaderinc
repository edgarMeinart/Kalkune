// The age of the walls and the roofs of the town: damp over the ground, streaks under the eaves, dirt, fallen plaster, peeled paint, moss, rust.
// `packed` = CUSTOM0.x of an outside wall (web/src/territory/age.js): the material + 256 x the ground at the house (1/8 m, modulo 32 m) + 65536 x
// the height of its eaves over it (1/8 m); 0 = a house of which nothing is known. All of it follows from the place: each page shows the same.
// The streaks under the windows are faces of their own in the layer `decal` (`stain`): only the worker knows where a window is.

const int AGE_PLASTER = 10, AGE_BRICK = 11, AGE_BOARDS = 12, AGE_BOARDS_UP = 13, AGE_LOG = 14, AGE_CONCRETE = 15, AGE_ROOF = 16, AGE_ROOF_METAL = 17;
const float AGE_REPEAT = 89.0;       // m: the noise has too few bits far from the origin

// Two octaves on turned grids: one upright grid shows as rows and blocks.
float age_noise(vec2 p) {
	vec2 a = vec2(0.8 * p.x - 0.6 * p.y, 0.6 * p.x + 0.8 * p.y), b = vec2(0.28 * p.x + 0.96 * p.y, 0.28 * p.y - 0.96 * p.x) * 2.17 + 17.0;
	return 0.6 * env_value(a) + 0.4 * env_value(b);
}

void town_age(vec3 at, vec3 n, float packed, int kind, float away, inout vec3 c, inout float rough, inout float metal) {
	float ground = mod(floor(packed / 256.0), 256.0) / 8.0, eaves = floor(packed / 65536.0) / 8.0;
	float h = eaves > 0.0 ? mod(at.y - ground + 8.0, 32.0) - 8.0 : 3.0, under = eaves > 0.0 ? eaves - h : 3.0;
	float seed = fract(ground * 7.31 + eaves * 3.17 + 0.37), old = 0.25 + 0.75 * seed, near = 1.0 - smoothstep(30.0, 80.0, away);
	if (n.y < 0.3) {
		vec2 p = vec2(mod(dot(at.xz, normalize(vec2(-n.z, n.x) + 1e-5)), AGE_REPEAT), at.y);
		float large = age_noise(p * 0.27 + seed * 50.0), middle = age_noise(p * 1.1 + 7.0), fine = mix(0.5, age_noise(p * 6.1), near);
		float run = mix(0.5, 0.55 * env_value(vec2(p.x * 9.7 + 0.5 * middle, p.y * 0.35) + 3.0) + 0.45 * env_value(vec2(p.x * 2.6, p.y * 0.2) + 9.0), 0.4 + 0.6 * near);
		// dirt in large clouds, and rain that ran down the whole wall
		c *= 1.0 - 0.26 * old * smoothstep(0.3, 0.85, large) - 0.14 * old * smoothstep(0.5, 0.8, run);
		if (kind == AGE_PLASTER) {
			// plaster that fell off: most of it over the ground and under the eaves. The bricks behind it show
			float weak = 0.44 * large + 0.34 * middle + 0.22 * fine, holds = 0.70 - 0.1 * old - 0.09 * (1.0 - smoothstep(0.2, 1.3, h)) - 0.04 * exp(-max(under, 0.0) * 2.0);
			float gone = smoothstep(holds, holds + 0.014, weak), rim = smoothstep(holds - 0.035, holds, weak) * (1.0 - gone);
			if (gone > 0.0) {
				vec2 q = p / vec2(0.26, 0.077);
				q.x += 0.5 * mod(floor(q.y), 2.0);
				vec2 f = fract(q);
				float joint = mix(0.25, 1.0 - step(0.05, f.x) * step(0.16, f.y), near);
				vec3 brick = (seed > 0.55 ? vec3(0.36, 0.33, 0.28) : vec3(0.29, 0.115, 0.065)) * (0.75 + 0.5 * env_hash2(floor(q)));
				c = mix(c, mix(brick, vec3(0.30, 0.28, 0.25), joint) * (0.7 + 0.5 * fine), gone);
				rough = mix(rough, 0.95, gone);
			}
			c *= 1.0 - 0.4 * rim;
			// a few thin cracks
			c *= 1.0 - 0.45 * near * (1.0 - smoothstep(0.003, 0.014, abs(age_noise(p * 0.8 + 0.2 * fine + 31.0) - 0.5))) * smoothstep(0.5, 0.62, large);
		} else if (kind == AGE_BOARDS || kind == AGE_BOARDS_UP) {
			// the paint peels along the grain, first where the rain comes: the wood behind it is grey
			float grain = env_value(kind == AGE_BOARDS ? p * vec2(1.7, 31.0) : p * vec2(31.0, 1.7));
			float gone = smoothstep(0.0, 0.07, 0.45 * middle + 0.35 * mix(0.5, grain, near) + 0.2 * large - (0.66 - 0.12 * old - 0.08 * (1.0 - smoothstep(0.3, 1.6, h))));
			c = mix(c, vec3(0.20, 0.18, 0.155) * (0.6 + 0.8 * grain), 0.85 * gone);
			rough = mix(rough, 0.95, gone);
		} else if (kind == AGE_CONCRETE) c *= 1.0 - 0.2 * old * smoothstep(0.45, 0.8, middle);
		// dark under the eaves, with tongues of their own length; on a gable it ends soon above them
		c *= 1.0 - 0.55 * old * (under > 0.0 ? exp(-under * (0.9 + 5.0 * (1.0 - smoothstep(0.3, 0.75, run)))) : exp(under * 5.0)) * (0.55 + 0.45 * middle);
		// damp rises from the ground and ends in a ragged line, with salt on it and green below; the lowest hand has the mud of the rain
		float line = 0.22 + 1.3 * old * large * large * (kind == AGE_BOARDS || kind == AGE_BOARDS_UP || kind == AGE_LOG ? 0.6 : 1.0), ragged = h + 0.22 * (fine - 0.5) + 0.25 * (middle - 0.5);
		float damp = 1.0 - smoothstep(line * 0.6, line * 1.1, ragged);
		c *= mix(vec3(1.0), vec3(0.54, 0.55, 0.49), 0.85 * damp);
		if (kind <= AGE_BRICK) c = mix(c, vec3(0.50, 0.48, 0.44), 0.3 * exp(-pow((ragged - line * 1.15) / 0.06, 2.0)) * smoothstep(0.45, 0.6, middle));
		c = mix(c, vec3(0.070, 0.080, 0.030), 0.65 * damp * smoothstep(0.42, 0.62, middle) * (0.35 + 0.65 * clamp(n.z, 0.0, 1.0)));
		c = mix(c, vec3(0.115, 0.092, 0.068), (1.0 - smoothstep(0.02, 0.38, h)) * (0.3 + 0.5 * fine));
	} else {
		vec2 p = mod(at.xz, AGE_REPEAT), down = normalize(n.xz + 1e-5);
		float large = age_noise(p * 0.35 + seed * 50.0), middle = age_noise(p * 2.3 + 5.0), fine = mix(0.5, age_noise(p * 11.0), near);
		float run = 0.5 * env_value(vec2(dot(p, vec2(-down.y, down.x)) * 7.3 + 0.6 * middle, dot(p, down) * 0.5)) + 0.5 * env_value(vec2(dot(p, vec2(-down.y, down.x)) * 2.1, dot(p, down) * 0.3) + 4.0), low = eaves > 0.0 ? 1.0 - smoothstep(0.0, 2.4, h - eaves) : 0.3;
		float much = 0.34 * large + 0.36 * middle + 0.3 * fine;
		c *= 1.0 - 0.32 * old * smoothstep(0.42, 0.75, run);
		if (kind == AGE_ROOF) {      // moss: where the sun does not dry it (+z is the north side), and low on the slope
			float moss = smoothstep(0.0, 0.09, much - (0.66 - 0.08 * old - 0.055 * clamp(n.z * 2.0, -0.6, 1.0) - 0.05 * low));
			c = mix(c, mix(vec3(0.045, 0.052, 0.020), vec3(0.125, 0.118, 0.048), smoothstep(0.3, 0.7, fine)), 0.8 * moss);
			c = mix(c, vec3(0.40, 0.39, 0.31), 0.45 * near * smoothstep(0.80, 0.9, env_value(p * 13.0)) * smoothstep(0.45, 0.6, middle) * (1.0 - moss));      // lichen
			rough = mix(rough, 1.0, moss);
		} else {
			float rust = smoothstep(0.0, 0.12, much - (0.64 - 0.08 * old - 0.05 * low));
			rust = max(rust, 0.6 * smoothstep(0.58, 0.8, run) * old);
			c = mix(c, vec3(0.155, 0.068, 0.032) * (0.65 + 0.7 * fine), 0.85 * rust);
			rough = mix(rough, 0.95, rust);
			metal *= 1.0 - rust;
		}
	}
}

shader_type spatial;
render_mode cull_disabled, skip_vertex_transform, ambient_light_disabled, specular_disabled;
// The blades of the lawn (grass.js of the old game): opaque triangles, all work in the vertex shader. Far from the eye there are
// fewer blades, each one wider. A blade has a rank: it grows from the ground where the density passes its rank, so no blade pops.
// CUSTOM0 = x, z in the patch, rank, turn; CUSTOM1 = side, height 0..1, hash of the clump, hash of the blade.
#define LEAF_SHADE 0.0
#include "res://plants/leaf.gdshaderinc"
#include "res://world/holes.gdshaderinc"

const float SPAN = 160.0, FULL = 3.0;
const vec3 REACH = vec3(6.0, 20.0, 48.0), PART = vec3(1.0, 0.3333333, 0.1);
uniform highp sampler2D field : filter_linear, repeat_disable;
uniform vec3 baked;                       // the middle of the map (x, z), its base height (y)
uniform vec4 pressed[4];                  // the vehicles near the eye: x, z, the direction of the nose
uniform vec3 bare[8];                     // holes of the dead near the eye: x, z, the radius without blades
uniform int bare_count = 0;
uniform vec3 soil = vec3(0.1);            // the mean colour of the ground material (linear)
uniform vec2 lift = vec2(1.6, 1.15);      // the tone near and at the end of the range, against SSAO
varying vec3 own;

float keep(float d) {
	return d < FULL ? 1.0 : d < REACH.x ? mix(1.0, PART.y, (d - FULL) / (REACH.x - FULL)) : d < REACH.y ? mix(PART.y, PART.z, (d - REACH.x) / (REACH.y - REACH.x))
		: max(0.0, mix(PART.z, 0.0, (d - REACH.y) / (REACH.z - REACH.y)));
}

void vertex() {
	own = soft = vec3(0.0);
	leaf_sun = vec3(0.0);
	mist = vec4(0.0);
	back = 0.0;
	POSITION = vec4(2.0, 2.0, 2.0, 1.0);
	vec2 corner = MODEL_MATRIX[3].xz;
	float h0 = env_hash(corner * 0.25);
	vec2 p = CUSTOM0.xy - 2.0;            // one of 8 symmetries: the patches do not repeat
	if (fract(h0 * 7.0) > 0.5) p.x = -p.x;
	if (fract(h0 * 13.0) > 0.5) p = p.yx;
	if (fract(h0 * 29.0) > 0.5) p.y = -p.y;
	vec2 xz = corner + 2.0 + p, st = (xz - baked.xz) / SPAN + 0.5;
	vec4 g = textureLod(field, st, 0.0);
	if (g.a >= 0.9 && g.r > 0.0 && g.r < 1.0) {      // 0 and 1 = the ground is out of the range of the map: its height is not known
		vec3 root = vec3(xz.x, baked.y + 21.98 - g.r * 72.0, xz.y), eye = CAMERA_POSITION_WORLD;
		float d = distance(root, eye), k = keep(d), thin = k * g.g, cover = 0.0;
		float grow = clamp((thin - CUSTOM0.z) / (0.25 * thin + 1e-4), 0.0, 1.0);
		for (int i = 0; i < 4; i++) {
			vec2 q = xz - pressed[i].xy;
			if (abs(dot(q, pressed[i].zw)) < 2.1 && abs(q.x * pressed[i].w - q.y * pressed[i].z) < 0.9) grow = 0.0;
		}
		for (int i = 0; i < bare_count; i++) if (distance(xz, bare[i].xy) < bare[i].z) grow = 0.0;
		if (crater_on > 0.5 && crater_at(xz).g > 0.02) grow = 0.0;      // no blades in a crater
		if (grow > 0.0) {
			float t = CUSTOM1.y, clump = fract(CUSTOM1.z + h0), rnd = CUSTOM1.w;
			vec3 wx = textureLod(env_noise, (xz - NOISE_BOX.xy) * NOISE_BOX.zw, 0.0).rgb;
			float tall = mix(0.10, 0.42, g.b) * (0.6 + 0.8 * clump) * (0.75 + 0.5 * rnd) * (0.75 + 0.5 * wx.g) * grow;
			float px = 2.0 / abs(PROJECTION_MATRIX[1][1]) / VIEWPORT_SIZE.y;
			float wide = max(mix(0.012, 0.016, g.b) * pow(1.0 / max(k, 0.02), 0.7), 1.5 * px * d) * grow;      // at least 1.5 pixels
			float a = CUSTOM0.w * 6.2832;
			vec2 s = vec2(cos(a), sin(a)), face = vec2(-s.y, s.x), right = normalize(INV_VIEW_MATRIX[0].xz);
			s = normalize(mix(s, right * (dot(s, right) < 0.0 ? -1.0 : 1.0), 0.5));      // never seen on its edge
			// a front that travels downwind, with a lean
			float ph = dot(xz, env_wind.xy) * 0.35 - env_state.x * 1.6;
			float bend = env_wind.z * (0.5 + 0.35 * sin(ph) + 0.15 * sin(ph * 2.7 + clump * 6.28) + 0.12 * sin(env_state.x * 5.0 + rnd * 40.0));
			vec2 off = face * (0.2 + 0.7 * rnd * rnd) + env_wind.xy * bend * 0.55;
			vec3 pos = root;
			pos.xz += off * tall * t * t + s * CUSTOM1.x * wide * 0.5;
			pos.y += tall * t * (1.0 - 0.25 * t * min(dot(off, off), 1.0));
			// the colour of the ground below (env_surface: the same rules), darker at the root
			vec3 color = env_meadow(xz, mix(soil * vec3(0.74, 0.72, 0.46), vec3(0.20, 0.16, 0.055), smoothstep(0.32, 0.78, wx.r + (clump - 0.5) * 0.35) * 0.8));
			float mac = 0.65 * env_value(xz * 0.09 + vec2(0.0, root.y * 0.21)) + 0.35 * env_value(xz.yx * 0.31 + root.y * 0.47 + 17.0);
			float far = smoothstep(REACH.y, REACH.z - 2.0, d);
			color = mix(color, vec3(0.30, 0.235, 0.10), (1.0 - far) * g.b * t * smoothstep(0.35, 1.0, fract(rnd * 7.0)) * 0.7);      // dry tips in tall grass
			color *= (1.0 + 0.4 * (mac - 0.5)) * (1.0 - 0.29 * env_state.z) * mix(lift.x * mix(0.8, 1.35, t) * (0.85 + 0.3 * rnd), lift.y, far);
			own = color;
			vec3 lamp = color * lamp_yard(root + vec3(0.0, 0.1, 0.0)) * 0.318310;
			float top = max(lamp.r, max(lamp.g, lamp.b));
			if (top > 0.6) lamp *= (0.6 + 0.6 * (1.0 - exp((0.6 - top) / 0.6))) / top;
			soft = leaf_sky(1.0) + lamp / max(color, vec3(1e-4));
			leaf_sun = vec3(mix(max(env_sun.y, 0.0), 0.5, 0.3 * t));
			vec4 v = VIEW_MATRIX * vec4(pos, 1.0);
			mist = env_fog_at(pos, eye, -v.z);
			VERTEX = (VIEW_MATRIX * vec4(root + vec3(0.0, 0.15, 0.0), 1.0)).xyz;      // one place in the shadow map for the blade
			NORMAL = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
			POSITION = PROJECTION_MATRIX * v;
		}
	}
}

void fragment() { LEAF_OUTPUT(own, soft) }

// The particles of FxParticles. The GPU moves them: an instance has only its start, and the way with drag and gravity
// has a closed form. `look` = FxParticles.Look: 0 = a mist that the fog of the engine takes, 1 = they shine, 2 = the flames of a blast,
// 3 = its smoke and dust. All but the first are one shader: each blending and each program is a render pipeline more (docs/modules.md).
#include "res://fx/books.gdshaderinc"
#include "res://fx/colors.gdshaderinc"
#include "res://world/bank.gdshaderinc"

#ifdef MIST
const int look = 0;
#else
uniform int look = 1;
#endif
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float now = 0.0;
uniform vec3 ambient = vec3(1.0);
uniform vec3 wind = vec3(0.0);      // m/s: the air takes smoke along, as much as it brakes it

varying flat vec4 color;
varying flat float book;
varying flat float softness;
varying vec2 at;
varying vec4 frames;
varying flat float mixed;
varying flat float eaten;           // what a cloud lost: its thin parts go first, so it ends in rags and not as a pale picture
varying float depth;
varying float bank;                // the part of the fog of an ambush before it

// 7 bits for the root of each channel, 3 bits for a power of 2 (FxParticles.pack)
vec3 unpack(float x) {
	uint u = uint(x + 0.5);
	vec3 c = vec3(float((u >> 17u) & 127u), float((u >> 10u) & 127u), float((u >> 3u) & 127u)) / 127.0;
	return c * c * exp2(float(u & 7u));
}

const float LEAST = 0.0005;        // of the light or the opacity: less is no step of the picture
const float VEIL = 14.0;           // no book: a soft veil, and many of them are one column without an edge
float veil_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float veil_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(veil_hash(i), veil_hash(i + vec2(1.0, 0.0)), f.x), mix(veil_hash(i + vec2(0.0, 1.0)), veil_hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	bool cloud = look >= 2;
	vec3 v0 = MODEL_MATRIX[0].xyz, one = MODEL_MATRIX[1].xyz, two = MODEL_MATRIX[2].xyz, p = MODEL_MATRIX[3].xyz;
	float age = now - one.x, t = age / one.y;
	vec2 corner = VERTEX.xy;
	if (age < 0.0 || t >= 1.0) {
		VERTEX = vec3(0.0);
		POSITION = vec4(0.0, 0.0, -2.0, 1.0);
	} else {
		int kind = int(COLOR.x + 0.5), tile = kind & 31;
		bool hold = (kind & 32) != 0, fixed_axis = (kind & 64) != 0, soft_life = (kind & 128) != 0;
		float drag = COLOR.y, fall = COLOR.z * 9.81, stretch = COLOR.w;
		float moved = cloud ? age : min(age, INSTANCE_CUSTOM.z);       // it lies after that
		vec3 v = v0;
		if (!fixed_axis) {
			if (drag > 0.001) {
				vec3 end = vec3(0.0, -fall / drag, 0.0);
				if (look == 3) end += wind * (abs(INSTANCE_CUSTOM.z) - 1.0);
				float e = exp(-drag * moved);
				p += (v0 - end) * (1.0 - e) / drag + end * moved;
				v = (v0 - end) * e + end;
			} else {
				p += v0 * moved - vec3(0.0, 0.5 * fall * moved * moved, 0.0);
				v = v0 - vec3(0.0, fall * moved, 0.0);
			}
		}
		book = tile >= 16 && tile < 31 ? float(tile - 16) : -1.0;
		vec3 c0 = unpack(one.z);
		float size, alpha, turn;
		vec2 q = vec2(corner.x + 0.5, 0.5 - corner.y);
		vec4 pair = vec4(0.0);        // a varying cannot be an `out` argument
		float blend = 0.0;
		if (cloud) {
			size = two.x + (two.y - two.x) * (book == 0.0 ? pow(t, 0.6) : sqrt(t));
			// a flipbook thins out by itself: it fades later than a disc; a puff comes in in 0.15 s, the fireball shows first
			float from = INSTANCE_CUSTOM.y;
			alpha = INSTANCE_CUSTOM.w * (book < 0.0 ? 1.0 - t : (1.0 - t * t) * min(1.0, age * (book == 1.0 && from == 0.0 ? 6.5 : 20.0)));
			c0 = mix(c0, unpack(two.z), look == 3 ? 1.0 - pow(1.0 - t, 13.0) : t);      // the light of the fire leaves its smoke soon
			turn = INSTANCE_CUSTOM.x;
			q.x = 0.5 + corner.x * sign(INSTANCE_CUSTOM.z);
			if (book == VEIL) {
				// it stands upright, for the flame is below it; only its wisps turn
				alpha = INSTANCE_CUSTOM.w * smoothstep(0.0, 0.1, t) * pow(1.0 - t, 1.3);
				c0 = mix(unpack(one.z), unpack(two.z), sqrt(t));      // the light of the flame ends soon
				float s = sin(turn), c = cos(turn);
				pair = vec4(mat2(vec2(c, s), vec2(-s, c)) * corner * 3.4 + vec2(turn * 31.0, from * 57.0 - age * 0.35), corner);
				turn = 0.0;
			} else if (book >= 0.0) open_book(book, from + (1.0 - from) * t, q, pair, blend);
		} else {
			size = two.x + (two.y - two.x) * sqrt(t);
			alpha = INSTANCE_CUSTOM.w * (soft_life ? 4.0 * t * (1.0 - t) : hold ? min(1.0, (1.0 - t) / 0.1) : book >= 0.0 ? 1.0 - t * t : 1.0 - t);
			turn = tile == 8 ? 0.0 : INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y * moved;
			if (tile == 9) {      // a leaf sways and turns over, until it lies
				float sway = INSTANCE_CUSTOM.x + moved * 2.3;
				p += vec3(sin(sway), 0.0, cos(sway * 0.8)) * 0.28;
				corner.y *= moved < age ? 0.4 : 0.25 + 0.75 * abs(cos(moved * 3.1 + INSTANCE_CUSTOM.x));
			}
		}
		bank = env_bank_at(p, CAMERA_POSITION_WORLD);
		vec3 view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
		float len = fixed_axis ? stretch : stretch > 0.0 && moved >= age ? 1.002 + stretch * length(v) : 1.0;
		vec2 off;
		if (len > 1.001) {
			// the long side of a sprite (the u of the atlas) goes along the axis
			vec2 a = (VIEW_MATRIX * vec4(normalize(v + vec3(1e-6)), 0.0)).xy;
			float l = length(a);
			vec2 d = l > 1e-4 ? a / l : vec2(0.0, 1.0);
			vec2 k = corner;
			if (cloud) k = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
			off = d * k.y * size * mix(1.0, len, l) + vec2(d.y, -d.x) * k.x * size;
			q = vec2(corner.y + 0.5, 0.5 - corner.x);
		} else {
			float s = sin(turn), c = cos(turn);
			off = mat2(vec2(c, s), vec2(-s, c)) * corner * size;
		}
		if (!cloud && book >= 0.0) open_book(book, t, q, pair, blend);
		view.xy += off;
		frames = pair;
		mixed = blend;
		eaten = look == 1 || look == 2 || book < 1.0 ? 0.0 : 0.55 * t * t;
		depth = -view.z;
		softness = size;
		color = vec4(c0, alpha);
		at = book >= 0.0 || tile == 31 ? q : (q + vec2(float(tile % 4), float(tile / 4))) * 0.25;
		VERTEX = view;
		NORMAL = vec3(0.0, 0.0, 1.0);
		POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	}
}

void fragment() {
	// two thirds of a frame of a book are empty: such a pixel ends before it reads the depth and mixes nothing into the picture
	vec3 s = vec3(0.0);
	if (book >= 0.0 && book != VEIL) {
		s = read_book(frames, mixed);
		if (eaten > 0.0) {
			float left = clamp((s.z - eaten) / (1.0 - eaten), 0.0, 1.0);
			s.y *= left / max(s.z, 0.01);
			s.z = left;
		}
		if (max(s.x, max(s.y, s.z)) * max(1.0, max(color.r, max(color.g, color.b))) * max(1.0, color.a) < LEAST) discard;
	}
	float world = texture(depth_texture, SCREEN_UV).r;
	vec4 behind = INV_PROJECTION_MATRIX * vec4(vec3(SCREEN_UV, world) * 2.0 - 1.0, 1.0);
	float room = -behind.z / behind.w - depth;       // m between the particle and what is behind it. Below 0 nothing of it shows, so the depth test takes nothing away
	if (look >= 2) {
		vec3 light;       // the light that it adds; a = the part of the background that it covers
		float a;
		if (book < 0.0) {        // a disc of light: a hot centre, a soft edge
			float r = length(at - 0.5) * 2.0;
			float k = color.a * exp(-7.0 * r * r) * (1.0 - smoothstep(0.6, 1.0, r));
			light = to_srgb_step(color.rgb * k);
			a = 0.0;
		} else if (book == VEIL) {
			float fall = max(0.0, 1.0 - 4.0 * dot(frames.zw, frames.zw)), n = 0.65 * veil_noise(frames.xy) + 0.35 * veil_noise(frames.xy * 2.7 + 5.3);
			a = color.a * fall * fall * smoothstep(0.22, 0.78, n + 0.12 * fall) * smoothstep(0.2, 1.2, depth);
			light = to_srgb(color.rgb * ambient * (1.0 - 0.9 * frames.w) * (0.25 + 1.3 * n)) * a;
	} else {
			// hot clumps and cooler gaps; the soot of the fireball is near black
			if (look == 2)
			light = to_srgb((heat_color(s.x) * (s.x * s.x * smoothstep(0.05, 0.6, s.z)) * color.rgb + vec3(0.05, 0.042, 0.036) * ambient * (0.3 * s.z + s.y)) * color.a);
			else light = to_srgb(color.rgb * ambient * (0.3 + 0.7 * s.y / max(s.z, 0.02))) * s.z * color.a;
			a = s.z * color.a;
	}
	float soft = clamp(room / max(look == 2 ? 0.2 : 0.4, 0.2 * softness), 0.0, 1.0);
	ALBEDO = (light * (1.0 - bank) + to_srgb(env_bank_color.rgb) * a * bank) * soft;
	ALPHA = a * soft;
	} else {
	vec4 texel;
	if (book >= 0.0) {
		texel = look == 1 ? vec4(heat_color(s.x), s.x) : vec4(vec3(0.3 + 0.7 * s.y / max(s.z, 0.02)), s.z);      // white smoke, lit from above
	} else {
		texel = texture(atlas, at);
		texel.rgb = to_linear(texel.rgb);
	}
	if (look == 1) {
		float a = texel.a * color.a * clamp(room / 0.05, 0.0, 1.0);
		ALBEDO = to_srgb_step(texel.rgb * color.rgb * a) * (1.0 - bank);
		ALPHA = 0.0;      // premultiplied: it covers nothing
	} else {
		ALBEDO = to_srgb(mix(texel.rgb * color.rgb * 0.6 * ambient, env_bank_color.rgb, bank));
		ALPHA = min(1.0, texel.a * color.a) * clamp(room / 0.15, 0.0, 1.0);
	}
	}
}

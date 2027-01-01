// Module `environment`: the light of the sky, the fog, rain, wet surfaces, leaves, the lawn of October (autumn.js of the
// old game). The globals `env_*` come from environment.gd. All colours of the functions `env_*` are linear.
#ifndef WEATHER_INC
#define WEATHER_INC
#include "res://world/depth.gdshaderinc"

global uniform vec3 env_sun;              // the direction to the sun, at night to the moon
global uniform vec3 env_sun_color;        // its irradiance
global uniform vec3 env_sky_up;           // the mean light of the sky on a surface that looks up, to the side, down
global uniform vec3 env_sky_side;
global uniform vec3 env_sky_down;
global uniform vec3 env_hemi_up;          // the light that no mirror shows (hemisphere and ambient light), over PI
global uniform vec3 env_hemi_down;
global uniform vec3 env_horizon;
global uniform vec4 env_fog;              // density, 1 / height, scatter toward the sun, the height where it begins
global uniform vec4 env_state;            // seconds, rain 0..1, wet 0..1, night 0..1
global uniform vec4 env_wind;             // direction x, z, strength
global uniform sampler2D env_noise : repeat_enable, filter_linear_mipmap;     // the lawn, the leaves, the puddles (weatherNoise.js)

#include "res://world/bank.gdshaderinc"
#ifndef WX_FROM_VERTEX                    // else the shader has these numbers as varyings: many materials in one mesh
uniform vec4 wx_a = vec4(0.0);            // macro tone, wet, puddles, leaves
uniform vec4 wx_b = vec4(0.0);            // lawn, a road with small puddles, the vertex colour is paint, dust
uniform float wx_part = 1.0;              // the part of the mirror of the sky: 0.35 on the finishes and the curtains of a room
#endif
// the dry places: rectangles x0, z0, x1, z1 and the height of the roof; the last one in the frame of house 20
uniform vec4 env_dry[36];
uniform float env_dry_top[36];
uniform int env_dry_count = 0;
uniform vec4 env_dry20 = vec4(1e6, 1e6, 1.0, 0.0);
uniform float env_dry20_up = 0.0;

const float BOOST = 8.0;                 // environment.gd BOOST: the picture is stored brighter. The EXPOSURE of Godot is not this number
varying vec3 lit_base;                    // for light.gdshaderinc: the light of the surface before its lights with shadows
varying float lit_clear;                  // and what the fog leaves of the light

const vec4 NOISE_BOX = vec4(-200.0, -100.0, 0.00245098, 0.00367647);

// the twins of the conversions in the renderer: ALBEDO and EMISSION of Compatibility are sRGB
vec3 env_linear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 env_srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }

float env_hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float env_value(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	// env_hash of the 4 corners at once: the driver has less to compile, and this is in each material 20 times
	vec4 x = fract(vec2(i.x, i.x + 1.0).xyxy * 123.34), y = fract(vec2(i.y, i.y + 1.0).xxyy * 456.21), d = x * (x + 45.32) + y * (y + 45.32);
	vec4 h = fract((x + d) * (y + d));
	vec2 row = mix(h.xz, h.yw, f.x);
	return mix(row.x, row.y, f.y);
}
// env_hash of whole numbers repeats in rows: the leaves lay on a grid
float env_hash2(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }

// The meadows and fallows of the territory are no carpet: stands of dead straw where nobody mowed, darker hollows that stay damp.
// They are 15 to 120 m large, so a player sees them from a hill and from a tower. The site keeps its lawns. The blades use it too.
vec3 env_meadow(vec2 p, vec3 color) {
	float much = smoothstep(0.0, 60.0, max(abs(p.x - 32.0) - 272.0, abs(p.y) - 240.0));
	if (much == 0.0) return color;
	float rank = 0.60 * env_value(p * 0.016 + vec2(7.3, 2.1)) + 0.40 * env_value(p.yx * 0.055 + 19.0), low = env_value(p * 0.0085 + 31.0);
	color = mix(color, vec3(0.375, 0.285, 0.125), much * 0.64 * smoothstep(0.46, 0.64, rank));
	return color * (1.0 - much * vec3(0.52, 0.34, 0.44) * smoothstep(0.50, 0.76, low));
}

bool env_is_dry(vec3 p) {
	if (env_dry_count == 0) return false;
	for (int i = 0; i < env_dry_count; i++) {
		vec4 b = env_dry[i];
		if (p.x > b.x && p.x < b.z && p.z > b.y && p.z < b.w && p.y < env_dry_top[i]) return true;
	}
	vec2 d = p.xz - env_dry20.xy;
	vec2 q = vec2(d.x * env_dry20.z - d.y * env_dry20.w, d.x * env_dry20.w + d.y * env_dry20.z);
	vec4 b = env_dry[0];
	return q.x > b.x && q.x < b.z && q.y > b.y && q.y < b.w && p.y < env_dry_top[0] + env_dry20_up;
}

// The light of the sky on a normal (game axes): what a mirror shows (`part` of it) and the soft rest.
vec3 env_ambient(vec3 n, float part) {
	vec3 sky = n.y > 0.0 ? mix(env_sky_side, env_sky_up, n.y) : mix(env_sky_side, env_sky_down, -n.y);
	return sky * part + mix(env_hemi_down, env_hemi_up, 0.5 + 0.5 * n.y);
}

// The height fog at the game point `at`, and the bank of an ambush over it; a = the part of the fog.
vec4 env_fog_at(vec3 at, vec3 eye, float depth) {
	float hc = eye.y - env_fog.w, hp = at.y - env_fog.w, dh = hp - hc, ec = exp(-hc * env_fog.y);
	float k = env_fog.x * (abs(dh) > 0.01 ? (ec - exp(-hp * env_fog.y)) / (dh * env_fog.y) : ec);
	vec3 c = env_horizon + env_sun_color * 0.5 * env_fog.z * pow(max(dot(normalize(at - eye), env_sun), 0.0), 8.0);
	float far = 1.0 - exp(-k * k * depth * depth), bank = env_bank_at(at, eye), both = 1.0 - (1.0 - far) * (1.0 - bank);
	if (bank > 0.0) c = (c * far * (1.0 - bank) + env_bank_color.rgb * bank) / both;
	return vec4(c, both);
}

// one leaf per cell: an ellipse with a random angle and a random autumn colour; the wind leaves them in drifts
float env_leaf(vec2 p, float scale, float density, inout vec3 col) {
	vec2 q = mat2(vec2(0.848, 0.530), vec2(-0.530, 0.848)) * mod(p, 1024.0) * scale;
	q.x += 7.0 * env_hash2(vec2(floor(q.y), 5.0));
	density *= 0.35 + 1.3 * env_value(p * 0.9 + 31.0);
	vec2 c = floor(q), f = fract(q);
	vec2 ctr = vec2(env_hash2(c + 3.1), env_hash2(c + 7.7)) * 0.6 + 0.2;
	float a = env_hash2(c + 11.3) * 6.2832;
	vec2 d = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a))) * (f - ctr);
	d.y *= 1.9;
	float m = step(1.0 - density, env_hash2(c)) * (1.0 - smoothstep(0.16, 0.21, length(d)));
	float t = env_hash2(c + 1.3);
	vec3 lc = t < 0.35 ? vec3(0.42, 0.11, 0.02) : t < 0.7 ? vec3(0.60, 0.34, 0.03) : t < 0.88 ? vec3(0.17, 0.07, 0.02) : vec3(0.52, 0.42, 0.06);
	col = mix(col, lc, m);
	return m;
}

#ifdef DRIVE_WEAR
// The worn drive at house 16 and its turn at house 18 (tools/make_drive_wear.py of the old repository): 32 pixels in a metre.
uniform bool drive_on = false;
uniform sampler2D drive_wear : filter_linear_mipmap_anisotropic, repeat_disable;
void env_drive(vec3 at, float edge, inout vec3 color, inout float rough, inout float low, inout vec3 bump) {
	vec2 p = at.xz;
	bool side = p.y > 2.0;
	vec2 uv = (side ? p.yx + vec2(-2.0, -46.0) : p + vec2(27.0, 14.0)) / vec2(112.0, 36.0);
	vec2 lo = side ? vec2(62.0, 2.0) : vec2(-27.0, -14.0), hi = side ? vec2(82.0, 85.0) : vec2(85.0, 2.0);
	vec2 border = min(p - lo, hi - p);
	float mask = smoothstep(0.0, 1.8, min(border.x, border.y));
	float tint = smoothstep(0.0, 1.8, min(border.x, side ? hi.y - p.y : p.y - lo.y));
	if (!side && p.y > -1.0 && p.x < 62.0) tint *= smoothstep(0.0, 3.0, 2.0 - p.y);
	float walk = smoothstep(77.9, 78.05, p.x) * smoothstep(-3.0, -1.0, p.y);      // the walk at house 18 has the finish of its pads
	tint *= 1.0 - walk;
	mask *= 1.0 - walk;
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	if (tint <= 0.0) return;
	float w = textureGrad(drive_wear, uv, dx, dy).r;
	float cut = 1.0 - smoothstep(0.04, 0.42, w), paint = smoothstep(0.66, 0.94, w), grit = env_value(p * 33.0);
	float shoulder = 1.0 - smoothstep(0.0, 0.19, edge);
	float moss = shoulder * smoothstep(0.41, 0.77, env_value(p * 1.9) + (grit - 0.5) * 0.5);
	vec3 surface = color * vec3(1.59, 1.32, 1.03) + vec3(0.032, 0.026, 0.018) * (0.50 + grit);
	surface *= 1.0 + mask * (clamp(w * 2.3 - 1.17, -0.75, 0.38) - cut * 0.05);
	surface += mask * vec3(0.17, 0.138, 0.099) * smoothstep(0.69, 0.94, grit) * (0.45 + cut * 0.6 + shoulder);
	surface = mix(surface, vec3(0.078, 0.070, 0.030) * (0.55 + grit), 0.74 * moss);
	surface = mix(surface, vec3(0.48, 0.45, 0.38) * (0.72 + 0.44 * grit), paint * mask);
	color = mix(color, surface, tint);
	rough = mix(rough, 0.96 - 0.19 * paint, mask * 0.8);
	low += mask * (0.29 * cut - 0.09 * paint);
	vec2 texel = 1.0 / vec2(3584.0, 1152.0);
	vec2 slope = min(w, 0.48) - min(vec2(textureGrad(drive_wear, uv + vec2(texel.x, 0.0), dx, dy).r, textureGrad(drive_wear, uv + vec2(0.0, texel.y), dx, dy).r), vec2(0.48));
	slope = (side ? slope.yx : slope) * (1.65 * mask);
	bump += vec3(slope.x, 0.0, slope.y);
}
#endif

#ifdef WX_PAVING
#include "res://world/paving.gdshaderinc"
#endif

// What the place and the weather do to a surface: the large tone, the lawn, the borders of the ground (vertex colour:
// red = the distance to the border, green above red = dust or sand, blue = its kind), leaves, water. `at`, `normal` in the
// game axes; `bump` = a tilt for the normal. Returns the part of standing water: there the normal map does not show.
float env_surface(vec3 at, vec3 normal, vec4 vertex_color, bool has_color, inout vec3 color, inout float rough, inout float metal, inout vec3 bump) {
	if (ONLY_DEPTH) return 0.0;
	float shine = 0.42;      // what is left of the roughness of a wet surface
#ifdef WX_PAVING
	float px = max(length(fwidth(at.xz)) * 0.5, 0.0005);      // before all branches
	if (wx_pave.y > 0.0) shine = 0.85;      // wet earth and gravel do not shine: far away they looked like asphalt
	bool tar = has_color && wx_pave.x > 0.5;
#else
	const bool tar = false;
#endif
	bool paint = wx_b.z > 0.5, dusty = has_color && wx_b.w > 0.5, edge = has_color && !paint;
	if (tar) color *= vertex_color.r * vec3(1.0, min(vertex_color.g / max(vertex_color.r, 0.01), 1.0), 0.80);      // its blue is no colour, but the wear
	else if (dusty) color *= vec3(vertex_color.r, min(vertex_color.gb, vertex_color.rr));
	else if (has_color && !edge) color *= vertex_color.rgb;
	if (wx_a == vec4(0.0) && wx_b.x == 0.0) return 0.0;
	bool outside = !env_is_dry(at);
	vec3 w = wx_b.x > 0.5 || wx_a.w > 0.0 || wx_a.z > 0.0 ? texture(env_noise, (at.xz - NOISE_BOX.xy) * NOISE_BOX.zw).rgb : vec3(0.0);
	float up = clamp(normal.y, 0.0, 1.0), steep = 1.0 - abs(normal.y);
	float streak = 0.0;
	if (outside && steep > 0.02) streak = env_value(vec2((at.x + at.z) * 5.5, at.y * 0.22));
	if (wx_a.x > 0.0 && outside) {
		// no two tiles of a facade or of the ground are the same; dry grime runs down the walls
		float mac = 0.65 * env_value(at.xz * 0.09 + vec2(0.0, at.y * 0.21)) + 0.35 * env_value(at.zx * 0.31 + at.y * 0.47 + 17.0);
		color *= 1.0 + 2.0 * wx_a.x * (mac - 0.5);
		color *= 1.0 - 0.5 * wx_a.x * steep * smoothstep(0.6, 0.95, streak);
	}
	if (wx_b.x > 0.5) color = env_meadow(at.xz, mix(color * vec3(0.74, 0.72, 0.46), vec3(0.20, 0.16, 0.055), smoothstep(0.32, 0.78, w.r) * 0.8));
	float sand = 0.0;
#ifdef WX_PAVING
	if (tar) env_old_tar(at.xz, clamp(1.0 - vertex_color.b / max(vertex_color.r, 0.02), 0.0, 1.0), px, color);
	else if (wx_pave.y > 0.0) env_loose(at.xz, wx_pave.y, px, color);
#endif
	if (dusty) {
		float much = max(vertex_color.g - vertex_color.r, 0.0) / max(1.0 - vertex_color.r, 0.05);
		if (much > 0.01) {
			vec2 q = mod(at.xz, 89.0);
			float kind = clamp((vertex_color.b - vertex_color.r) / max(vertex_color.g - vertex_color.r, 0.002), 0.0, 1.0);
			float grit = env_value(q * 31.0), lay = 0.42 * env_value(at.xz * 1.7) + 0.33 * env_value(at.xz * 5.3 + 3.0) + 0.25 * env_value(q * 13.0);
			vec3 soil = kind < 0.5 ? mix(vec3(0.225, 0.150, 0.092), vec3(0.300, 0.192, 0.108), kind * 2.0) : mix(vec3(0.300, 0.192, 0.108), vec3(0.360, 0.256, 0.160), kind * 2.0 - 1.0);
			soil *= 0.74 + 0.30 * env_value(q * 7.0) + 0.24 * env_value(at.xz * 0.7 + 11.0);
			float film = 0.55 * smoothstep(0.10, 0.75, much + 0.5 * (lay - 0.5)), bed = smoothstep(0.58, 0.80, much + 1.1 * (lay - 0.5));
			sand = max(film, bed);
			color = mix(color, soil, sand);
			color = mix(color, vec3(0.43, 0.36, 0.28), 0.6 * smoothstep(0.80, 0.90, grit) * smoothstep(0.08, 0.45, much + 0.7 * (lay - 0.5)));
			rough = mix(rough, 1.0, sand);
		}
	}
	if (edge || dusty) {
		float near = 1.0 - smoothstep(0.0, 0.3, vertex_color.r);
		float rag = 0.7 * env_value(at.xz * 4.7) + 0.3 * env_value(at.xz * 13.0);
		// a shoulder of a road: sand under grass that thins out
		float verge = wx_b.x > 0.5 ? clamp((vertex_color.g - vertex_color.r) / max(1.0 - vertex_color.r, 0.02), 0.0, 1.0) : 0.0;
		if (verge > 0.01) {
			vec2 q = mod(at.xz, 89.0);      // the noise has too few bits for fine grain far from the origin
			float tuft = 0.40 * env_value(at.xz * 1.3) + 0.35 * env_value(at.xz * 4.1 + 3.0) + 0.25 * env_value(q * 11.0);
			sand = smoothstep(0.40, 0.62, 1.0 - vertex_color.r + 1.15 * (tuft - 0.5)) * smoothstep(0.0, 0.35, verge);
			float grit = env_value(q * 31.0), wear = env_value(at.xz * 0.7 + 11.0), pale = smoothstep(0.64, 0.86, verge);
			vec3 soil = mix(vec3(0.225, 0.150, 0.092), vec3(0.352, 0.250, 0.158), pale) * (0.72 + 0.36 * wear + 0.24 * env_value(q * 7.0));
			soil = mix(soil, vec3(0.43, 0.36, 0.28), mix(0.35, 0.75, pale) * smoothstep(0.70, 0.86, grit));
			soil = mix(soil, vec3(0.10, 0.085, 0.065), 0.55 * smoothstep(0.74, 0.90, env_value(q * 17.0 + 5.0)));
			color = mix(color, soil, sand);
		}
		if (wx_b.x > 0.5) color = mix(color, vec3(0.13, 0.11, 0.08), (1.0 - smoothstep(0.0, 0.2, verge)) * 0.8 * smoothstep(0.35, 0.65, 0.9 * near + 0.6 * (rag - 0.5)));
		else color *= 1.0 - 0.35 * smoothstep(0.5, 0.8, 0.8 * near + 0.5 * (rag - 0.5));
	}
#ifdef DRIVE_WEAR
	if (drive_on) env_drive(at, vertex_color.r, color, rough, w.b, bump);
#endif
	float leaves = 0.0;
	if (wx_a.w > 0.0 && up > 0.7 && outside) {
		float dens = wx_a.w * smoothstep(0.28, 0.8, w.g);
		if (dens > 0.0) {
			leaves += env_leaf(at.xz, 4.3, dens * 0.55, color);
			leaves += env_leaf(at.xz + 0.37, 7.1, dens * 0.45, color);
		}
	}
	float puddle = 0.0, wet_all = env_state.z;
	if (outside && wx_a.y > 0.0) {
		// rain streaks below sills and joints, rising damp near the ground
		float damp = 1.0 - smoothstep(-0.9, 0.45, at.y);
		float wet = wx_a.y * wet_all * clamp(0.42 + 0.58 * up + 0.55 * smoothstep(0.55, 0.95, streak) * steep + 0.6 * damp, 0.0, 1.0);
		color *= 1.0 - 0.36 * wet;
		rough *= mix(1.0, shine, wet);
		float deep = smoothstep(0.3, 0.8, wet_all);
		if (up > 0.95 && deep > 0.0) {
			if (sand > 0.4) puddle = smoothstep(0.66, 0.71, 0.55 * env_value(at.xz * 0.45) + 0.45 * env_value(at.xz * 1.6 + 7.0)) * 0.7 * sand * deep;      // hollows of the wheels
			// the bare edge of a lawn holds the puddle of the ground beside it: without it the water ended in a straight line there
			float low = edge && wx_b.x > 0.5 ? 1.0 - smoothstep(0.05, 0.3, vertex_color.r) : wx_a.z;
			if (low > 0.0) {
				// a road has puddles of 1 to 2 m where it is low; the lawns and yards have patches of 20 m
				float pn = wx_b.y > 0.5 ? 0.62 * env_value(at.xz * 0.33) + 0.38 * env_value(at.xz * 1.1 + 7.0) - 0.04 - 0.12 * (1.0 - low) : w.b + 0.22 * env_value(at.xz * 1.9);
				puddle = max(puddle, smoothstep(0.64, 0.69, pn) * low * (1.0 - min(leaves, 1.0) * 0.7) * deep);
			}
			rough = mix(rough, 0.025, puddle);
		}
	}
	if (puddle > 0.0) {
		// standing water: a mirror of the sky over a dark bottom, with the rings of the rain
		color = mix(color, vec3(0.3), puddle);
		metal = mix(metal, 0.5, puddle);
		vec2 rp = at.xz * 2.6, rc = floor(rp);
		vec2 dv = fract(rp) - (vec2(env_hash(rc), env_hash(rc + 17.0)) * 0.6 + 0.2);
		float ph = fract(env_state.x * 0.9 + env_hash(rc + 5.0)), r = length(dv);
		float ring = sin((r - ph * 0.42) * 75.0) * (1.0 - ph) * (1.0 - smoothstep(0.0, 0.07, abs(r - ph * 0.42)));
		vec2 g = dv / max(r, 1e-4) * ring * 0.22 * puddle * env_state.y;
		bump = bump * (1.0 - puddle) + vec3(g.x, 0.0, g.y);
	}
	return puddle;
}

// The short form with an sRGB colour, for a shader that has only a colour and a roughness.
void weather(vec3 at, vec3 normal, inout vec3 color, inout float roughness) {
	vec3 c = env_linear(color), bump = vec3(0.0);
	float metal = 0.0;
	env_surface(at, normal, vec4(1.0), false, c, roughness, metal, bump);
	color = env_srgb(c);
}

// The normal with the relief of a normal map (its red and green), for a mesh without tangents. `vertex`, `n` in the view axes.
vec3 env_relief(vec3 n, vec3 vertex, vec2 uv, vec2 grain, float depth) {
	if (ONLY_DEPTH) return n;
	vec3 p0 = dFdx(vertex), p1 = dFdy(vertex);
	vec2 t0 = dFdx(uv), t1 = dFdy(uv), g = grain * 2.0 - 1.0;
	float side = dot(cross(p0, p1), n) < 0.0 ? -1.0 : 1.0;
	vec3 q1 = cross(p1, n), q0 = cross(n, p0);
	vec3 t = (q1 * t0.x + q0 * t1.x) * side, b = (q1 * t0.y + q0 * t1.y) * side;
	float most = max(dot(t, t), dot(b, b));
	if (most == 0.0) return n;
	most = inversesqrt(most);
	return normalize((t * g.x - b * g.y) * most * depth + n * sqrt(max(0.0, 1.0 - dot(g, g))));
}

// The outputs of a lit surface. Before it: NORMAL (view axes). `sky` = the part of the sky that the room sees, `lamp` = the
// light of the lamps from the surface (linear). RADIANCE with a black colour takes a part of the mirror of the sky away.
#define ENV_OUTPUT(at, color, rough, metal, sky, lamp) if (!ONLY_DEPTH) { \
	vec3 out_color = color, out_lamp = lamp; float out_sky = sky; \
	vec3 out_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz; \
	vec3 out_ambient = env_ambient(out_normal, wx_part) * out_sky; \
	vec4 out_fog = env_fog_at(at, CAMERA_POSITION_WORLD, -VERTEX.z); \
	ALBEDO = env_srgb(out_color); EMISSION = env_srgb(out_lamp); ROUGHNESS = rough; METALLIC = metal; \
	IRRADIANCE = vec4(out_ambient, 1.0); RADIANCE = vec4(0.0, 0.0, 0.0, 1.0 - out_sky * wx_part); FOG = out_fog; \
	lit_base = mix(out_lamp + out_ambient * out_color * (1.0 - metal), out_fog.rgb, out_fog.a); \
	lit_clear = 1.0 - out_fog.a; }
#endif

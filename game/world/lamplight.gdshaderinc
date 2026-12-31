// Module `lamps`: the light of the lamps and of the short lights that does not come from a Light3D (lights.js of the old
// game). A grid (lamp_grid) tells which 2 lamps shine on a point: no light goes through a wall, and no shader has a count
// of lights. Define LAMP_FIXTURE for a part of a lamp, OWN_HANDS for what the own player holds: all its lamp light comes
// from here, because in the shadow map of a real lamp the own body stands in the middle of the gun. All colours of the functions `lamp_*` are linear.
#ifndef LAMPLIGHT_INC
#define LAMPLIGHT_INC

global uniform highp sampler2D lamp_grid : filter_nearest, repeat_disable;
// a row for each lamp: 0 place and range, 1 light, 2 reflected light and the sky of the room. From column 3 on other lists: 3 and 4
// the lamps of the yard (place and range, light), 5 to 7 the short lights (place and range, light and where it is, its rooms).
// Column 8 of a lamp: its light with the part that a real light gives. Column 9: a map of the yard, the 4 lamps (row + 1) that reach a
// square: a pixel asked all 34 lamps before, which was 20 ms of a frame on a Mac. Column 10: the zones of the quarter (`zoneTable` in web/src/lamps.js)
global uniform highp sampler2D lamp_data : filter_nearest, repeat_disable;
global uniform vec4 lamp_count;           // lamps of the roads, short lights, 1 = the lamps are there and 2 = one of the yard is lit, the row of the first lamp of the roads

// 0 = the 7 houses and the garages, 1 = only the quarter at Jubilejas iela, 2 = both: a surface that can be in each place
uniform int lamp_places = 2;
#include "res://world/depth.gdshaderinc"
#include "res://world/lamp_rules.gdshaderinc"

#ifdef LAMP_FIXTURE
const float LAMP_CAP = 1.0;
#else
const float LAMP_CAP = 1.2;
#endif
#ifdef OWN_HANDS
const float FLASH_CAP = 0.6;              // the flame is 0.4 m from the hands: with the cap of the world their edges were white lines at each shot
#else
const float FLASH_CAP = 24.0;             // a surface at a flash does not burn out
#endif

#ifndef REAL_LAMPS
#define REAL_LAMPS 1.0                    // 0 = the lights with a shadow leave this surface out, as NO_REAL_LAMPS, for a shader that has a uniform for it
#endif

#ifdef OWN_HANDS
varying vec3 own_eye;                     // the eye of the player: his body is a column below it

// What the own body leaves of the light that comes to `at` along `l` (to the lamp).
float own_shade(vec3 at, vec3 l) {
	vec2 from = at.xz - own_eye.xz;
	float t = clamp(-dot(from, l.xz) / max(dot(l.xz, l.xz), 1e-4), 0.0, 1.0);
	return max(smoothstep(0.1, 0.26, length(from + l.xz * t)), smoothstep(0.0, 0.2, at.y + l.y * t - own_eye.y));
}
#endif

// The lamps of the yard near a point (YARD_AT … in lamps.gd): row + 1, 0 = none.
vec4 yard_lamps(vec3 p) {
	ivec2 c = ivec2(floor((p.xz - vec2(-24.0, -260.0)) / 8.0));
	return lamp_count.z < 1.5 || c.x < 0 || c.y < 0 || c.x >= 44 || c.y >= 48 ? vec4(0.0) : texelFetch(lamp_data, ivec2(9, c.y * 44 + c.x), 0);
}

float lamp_fall(float d2, float range) {
	float q = clamp(1.0 - d2 * d2 / (range * range * range * range), 0.0, 1.0);
	return q * q / max(d2, 0.01);
}

// The mirror of a light on a surface (GGX, as three.js).
vec3 lamp_shine(vec3 l, vec3 n, vec3 v, float nl, float a2, vec3 f0) {
	vec3 h = normalize(l + v);
	float nh = max(dot(n, h), 0.0), nv = max(dot(n, v), 1e-3), d = nh * nh * (a2 - 1.0) + 1.0;
	vec3 f = f0 + (1.0 - f0) * pow(1.0 - clamp(dot(l, h), 0.0, 1.0), 5.0);
	return f * (a2 / (3.14159 * d * d) * 0.5 / (nl * sqrt(a2 + (1.0 - a2) * nv * nv) + nv * sqrt(a2 + (1.0 - a2) * nl * nl) + 1e-4));
}

// The light that a surface sends from the lamps. `at`, `face` (the normal of the triangle), `n` (with its relief) and `v` (to the
// eye) in the game axes. `sky` = the part of the sky that the room sees, 1 outside.
vec3 lamp_surface(vec3 at, vec3 face, vec3 n, vec3 v, vec3 color, float rough, float metal, out float sky) {
	sky = 1.0;
	if (ONLY_DEPTH) return vec3(0.0);
	if (lamp_count.z < 0.5) return vec3(0.0);
	// a pixel over a sharp bend has many mirrors: without this (three.js `geometryRoughness`) it is a white dot
	vec3 turn = max(abs(dFdx(face)), abs(dFdy(face)));
	rough = min(max(rough, 0.0525) + max(max(turn.x, turn.y), turn.z), 1.0);
	bool outside;
	vec2 ab = lamp_cell(at, face, outside);
	bool any_lamp = ab.x + ab.y > 0.5;
	vec3 soft = vec3(0.0), diffuse = vec3(0.0), shine = vec3(0.0), f0 = mix(vec3(0.04), color, metal);
	float a = max(rough * rough, 0.002), a2 = a * a, room_sky = 0.0;
	bool open = !any_lamp && outside && (lamp_count.z > 1.5 || lamp_count.x > 0.5);      // by day no lamp of the yard and the roads is lit
	vec4 yard = open ? yard_lamps(at) : vec4(0.0);
	int cap = open ? 6 + int(lamp_count.x) : 2, end = cap + 1 + int(lamp_count.y);
	for (int i = any_lamp ? 0 : 2; i < end; i++) {
		if (i == cap) {
			// above half of the cap the light rises more and more slowly to it
			vec3 seen = diffuse * color * 0.318310;
			float top = max(max(seen.r, seen.g), seen.b), knee = 0.5 * LAMP_CAP;
			if (top > knee) diffuse *= (knee + knee * (1.0 - exp((knee - top) / knee))) / top;
#ifdef LAMP_FIXTURE
			shine = min(shine, vec3(LAMP_CAP));
#endif
			continue;
		}
		vec4 s;
		vec3 c;
		int row;
		bool on = false, air = false, flash = i > cap;
		if (i < 2) {
			float id = i == 0 ? ab.x : ab.y;
			if (id < 0.5) continue;
			row = int(id) - 1;
			vec4 back = texelFetch(lamp_data, ivec2(2, row), 0);
			soft += back.rgb;
			room_sky = max(room_sky, back.a);
			s = texelFetch(lamp_data, ivec2(0, row), 0);
#ifdef OWN_HANDS
			c = texelFetch(lamp_data, ivec2(8, row), 0).rgb * own_shade(at, s.xyz - at);
#else
			c = texelFetch(lamp_data, ivec2(1, row), 0).rgb;
#endif
			on = c.r + c.g + c.b > 0.0;
		} else {
			row = flash ? i - cap - 1 : i < 6 ? int(yard[i - 2]) - 1 : i - 6 + int(lamp_count.w);
			if (row < 0) continue;
			s = texelFetch(lamp_data, ivec2(flash ? 5 : 3, row), 0);
		}
		vec3 l = s.xyz - at;
		float d2 = dot(l, l);
		if (d2 >= s.w * s.w) continue;
		if (flash) {
			// a short light shines only in its own rooms
			vec4 light_at = texelFetch(lamp_data, ivec2(6, i - cap - 1), 0), rooms = texelFetch(lamp_data, ivec2(7, i - cap - 1), 0);
			if (any_lamp) on = (ab.x > 0.5 && any(equal(rooms, vec4(ab.x)))) || (ab.y > 0.5 && any(equal(rooms, vec4(ab.y))));
			else if (outside) air = mod(light_at.w, 2.0) > 0.5;
			else on = mod(light_at.w, 4.0) > 1.5;
			float w = 1.0 - d2 * d2 / (s.w * s.w * s.w * s.w);
			c = light_at.rgb * (w * w / max(d2, 0.04));
			c /= 1.0 + max(c.r, max(c.g, c.b)) / (light_at.w > 3.5 ? min(6.0, FLASH_CAP) : FLASH_CAP);      // a torch is a point 1.5 m before the eye: a person at 2 m was 0.5 m from it, and his dark coat was white
		} else {
			if (i >= 2) {
				vec4 out_light = texelFetch(lamp_data, ivec2(4, row), 0);
#ifdef OWN_HANDS
				c = out_light.rgb * own_shade(at, l);
#elif defined(NO_REAL_LAMPS)
				c = out_light.rgb;      // the lights with a shadow leave this surface out (Site.LAYER_FAR)
#else
				c = out_light.rgb * (1.0 - out_light.a * REAL_LAMPS);
#endif
				air = true;
			}
			c *= lamp_fall(d2, s.w);
		}
		if (air) on = !lamp_behind(s.xyz, at);
		if (!on) continue;
		l = normalize(l);
		float nl = dot(n, l);
#ifndef LAMP_THIN
		nl *= smoothstep(0.0, 0.08, dot(face, l));      // the relief of a face that looks away from the lamp takes no light: bright scratches on dark beams
#endif
#ifdef LAMP_THIN
		nl = nl < 0.0 ? -0.75 * nl : nl;      // a thin cloth lets the light through
#endif
		if (nl <= 0.0) continue;
		diffuse += c * nl;
		shine += c * nl * lamp_shine(l, n, v, nl, a2, f0);
	}
	if (any_lamp) sky = room_sky;
	return (diffuse + soft) * color * (1.0 - metal) * 0.318310 + shine;
}

// The light of the yard lamps and of the flashes in the open air at a point, for a thin blade or a leaf: half of it from the side.
vec3 lamp_yard(vec3 p) {
	vec3 sum = vec3(0.0);
	vec4 yard = yard_lamps(p);
	int outs = 4 + int(lamp_count.x), end = outs + int(lamp_count.y);
	for (int i = 0; i < end; i++) {
		bool flash = i >= outs;
		int j = flash ? i - outs : i < 4 ? int(yard[i]) - 1 : i - 4 + int(lamp_count.w);
		if (j < 0) continue;
		vec4 s = texelFetch(lamp_data, ivec2(flash ? 5 : 3, j), 0);
		vec3 l = s.xyz - p;
		float d2 = dot(l, l), r2 = s.w * s.w;
		if (d2 >= r2) continue;
		vec4 c = texelFetch(lamp_data, ivec2(flash ? 6 : 4, j), 0);
		if ((flash && mod(c.w, 2.0) < 0.5) || lamp_behind(s.xyz, p)) continue;
		float q = 1.0 - d2 * d2 / (r2 * r2);
		c.rgb *= q * q / max(d2, flash ? 0.04 : 0.01);
		if (flash) c.rgb /= 1.0 + max(c.r, max(c.g, c.b)) / (c.w > 3.5 ? min(6.0, FLASH_CAP) : FLASH_CAP);
		sum += c.rgb * mix(max(l.y, 0.0) / sqrt(max(d2, 1e-4)), 0.5, 0.4);
	}
	return sum;
}

// The short form for a shader that has only a place, a normal and an sRGB colour: the light as EMISSION (sRGB).
vec3 lamplight(vec3 at, vec3 normal, vec3 color) {
	float sky;
	vec3 c = color * (color * (color * 0.305306011 + 0.682171111) + 0.012522878);
	c = lamp_surface(at, normal, normal, normal, c, 1.0, 0.0, sky);
	return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0));
}
#endif

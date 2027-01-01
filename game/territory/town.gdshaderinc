// The materials of the territory (materials.gd writes the head of each shader: one of the LAYER_* and what it needs).
// A mesh holds many materials: CUSTOM0.x = the number of the material, a column of `table`; CUSTOM0.y = the number of the
// room or of the pane + KEEP where no hole cuts the surface.
#define WX_FROM_VERTEX
#if defined(GROUND) || defined(SCISSOR)
// The colours of these layers write their depth, and no draw call for the depth comes before them (web/src/shaders.js): one render pipeline less for each.
const bool OWN_DEPTH = true;
#endif
varying flat vec4 wx_a;              // the numbers of the weather of a material (weather.gdshaderinc)
varying flat vec4 wx_b;
varying flat float wx_part;
#ifdef LAYER_SOLID
#define WX_PAVING
varying flat vec2 wx_pave;           // old asphalt, loose stones (paving.gdshaderinc); 0, 0 = neither: all but some materials of the ground
// The interiors (0) and the walls outside (2) are one shader: each shader of its own costs three render pipelines (docs/modules.md, "Rules of the
// shaders"). The ground of a tile (1) has its own, with a constant: when one program read the crater map and had `solid` as a uniform, the driver of NVIDIA
// drew nothing with it (OpenGL ES). Its program also has no rooms.
#ifdef GROUND
const int solid = 1;
#else
uniform int solid = 0;
uniform bool leaf = false;           // a leaf of a door: its room comes with the instance. No shader of its own, which took NVIDIA 2 s of a first visit
#endif
#define REAL_LAMPS (solid == 2 ? 0.0 : 1.0)      // of the walls outside a lamp with a shadow leaves out all (Site.SEEN_OUTSIDE)
#endif
#ifdef LAYER_PANE
// The clear things without a picture are one shader too: the panes of the detailed houses (0), the windows of the far ones (1), the film of the lake (2).
uniform int pane_kind = 0;
#define REAL_LAMPS (pane_kind == 0 ? 1.0 : 0.0)
#endif
#include "res://world/holes.gdshaderinc"
#include "res://world/texels.gdshaderinc"
#include "res://world/lamplight.gdshaderinc"
#include "res://world/weather.gdshaderinc"
#ifdef LAYER_SHRUB
#include "res://plants/veil.gdshaderinc"
#endif
#if defined(LAYER_SOLID) && !defined(GROUND) && defined(WEATHER_INC)
#include "res://territory/age.gdshaderinc"
#endif

const int KEEP = 524288;
const int ROOM_PAIRS = 256;          // rooms in a row of `rooms`, two texels for each

uniform vec3 town_time = vec3(14.5, 0.0, 0.0);      // hour, day, night 0..1
varying vec3 game_at;
varying vec3 game_normal;
varying flat vec4 base;              // colour (linear), roughness
varying flat vec4 more;              // metal, strength of the normal map, flags (1 packed roughness, 2 lamp, 4 vertex colour), kind of the ground
varying flat vec4 maps;              // albedo: array, layer; normal: array, layer
varying flat float part;
varying flat float base_house;

#ifdef USES_MAPS
uniform sampler2D table : filter_nearest, repeat_disable;
uniform sampler2DArray albedo_256 : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray normal_256 : filter_linear_mipmap_anisotropic, repeat_enable;
#ifdef LAYER_SOLID
uniform sampler2D signs : filter_linear_mipmap_anisotropic, repeat_enable;
#endif
#endif
#ifndef USES_MAPS
uniform vec4 own_base = vec4(1.0);
uniform vec4 own_more = vec4(0.0);
uniform vec4 own_a = vec4(0.0);
uniform vec4 own_b = vec4(0.0);
uniform float own_part = 1.0;
#endif
#ifdef HAS_MAP
uniform sampler2D map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 color = vec4(1.0);      // linear
#endif
#ifdef USES_ROOMS
uniform sampler2D rooms : filter_nearest, repeat_disable;      // (place of the lamp, its power), (its light on all sides, the sky); a sky below 0 = the interior is loaded
#endif
#ifdef LAYER_FIXTURE
uniform float emissive = 0.0;
#endif
#ifdef LAYER_PANE
uniform sampler2D panes : filter_nearest, repeat_disable;
#endif
#if defined(CUT) || defined(LAYER_DECAL)      // a streak under a window goes with its wall
uniform vec4 cut_holes[32];
uniform int cut_count = 0;
#endif
#ifdef LAYER_CABLE
uniform int felled[8];               // bits: the spans whose post lies
#endif
#ifdef LAYER_FAR
varying flat vec2 storeys;
#endif
#if defined(LAYER_WIRE) || defined(LAYER_CABLE)
varying float pale;
#endif

#ifndef WEATHER_INC
// without the module `environment`
vec3 env_linear(vec3 c) { return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878); }
vec3 env_srgb(vec3 c) { return max(1.055 * pow(max(c, vec3(0.0)), vec3(0.416666667)) - 0.055, vec3(0.0)); }
#endif

float dt_hash(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float dt_noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(dt_hash(i), dt_hash(i + vec3(1, 0, 0)), f.x), mix(dt_hash(i + vec3(0, 1, 0)), dt_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(dt_hash(i + vec3(0, 0, 1)), dt_hash(i + vec3(1, 0, 1)), f.x), mix(dt_hash(i + vec3(0, 1, 1)), dt_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

#include "res://territory/windows.gdshaderinc"

// the crushed bed of a cover that a blast throws over the ground (TONES of ground.js)
vec3 crater_tone(float kind) {
	const vec3 TONES[7] = { vec3(0.062, 0.044, 0.031), vec3(0.15, 0.137, 0.12), vec3(0.27, 0.222, 0.16), vec3(0.3, 0.262, 0.21), vec3(0.36, 0.335, 0.3), vec3(0.16, 0.145, 0.125), vec3(0.3, 0.235, 0.15) };
	return TONES[clamp(int(kind + 0.5), 0, 6)];
}

ivec2 room_texel(float number) {
	int r = int(number + 0.5) & (KEEP - 1);
	return ivec2((r & (ROOM_PAIRS - 1)) * 2, r / ROOM_PAIRS);
}

void vertex() {
#ifdef USES_MAPS
	int m = int(CUSTOM0.x + 0.5) & 255;      // an outside wall has the heights of its house above it (age.gdshaderinc)
	base = texelFetch(table, ivec2(m, 0), 0);
	more = texelFetch(table, ivec2(m, 1), 0);
	maps = texelFetch(table, ivec2(m, 2), 0);
	wx_a = texelFetch(table, ivec2(m, 3), 0);
	wx_b = texelFetch(table, ivec2(m, 4), 0);
	vec3 last = texelFetch(table, ivec2(m, 5), 0).xyz;
	wx_part = last.x;
#ifdef LAYER_SOLID
	wx_pave = last.yz;
#endif
#else
	base = own_base;
	more = own_more;
	maps = vec4(0.0);
	wx_a = own_a;
	wx_b = own_b;
	wx_part = own_part;
#endif
	part = CUSTOM0.y;
	base_house = CUSTOM0.x;
#if defined(LAYER_SOLID) && !defined(GROUND)      // a shader that writes VERTEX has a depth program of its own (`plainDepth` in passes.js)
	if (solid == 2 && (int(more.z + 0.5) & 2) == 2 && COLOR.a < 0.5) VERTEX = vec3(0.0);      // the glass of a lamp that lies
#endif
#if defined(ROOM_OF_INSTANCE)
	part = INSTANCE_CUSTOM.x + 1024.0 * INSTANCE_CUSTOM.y + float(KEEP);
#elif defined(LAYER_SOLID) && !defined(GROUND)
	if (leaf) part = INSTANCE_CUSTOM.x + 1024.0 * INSTANCE_CUSTOM.y + float(KEEP);      // no hole cuts a leaf: it stands or it is gone
#endif
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
#ifdef LAYER_FAR
	storeys = CUSTOM0.zw;
#endif
#ifdef LAYER_CABLE
	int span = int(CUSTOM0.y + 0.5) - 1;
	if (span >= 0 && span < 256 && (felled[span / 32] >> (span % 32) & 1) == 1) {
		VERTEX = vec3(0.0);
		NORMAL = vec3(0.0);
	}
#endif
#if defined(LAYER_WIRE) || defined(LAYER_CABLE)
	// a ribbon or a cable is at least one pixel wide; its normals point from the axis to the edge
	float least = 0.6 * 2.0 / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y) * distance(CAMERA_POSITION_WORLD, game_at);
	VERTEX += NORMAL * max(0.0, least - 0.008);
	pale = min(1.0, sqrt(0.008 / max(least, 0.001)));      // what is wider than in reality is paler: a far wire goes away in the air
	NORMAL = vec3(0.0, 1.0, 0.0);
	game_normal = NORMAL;
#endif
#if defined(LAYER_SOLID) && !defined(GROUND)
	// the board behind a window goes when the interior is there
	if (solid == 0 && more.w == -2.0 && texelFetch(rooms, room_texel(part) + ivec2(1, 0), 0).a < 0.0) VERTEX = vec3(0.0);
#endif
#ifdef LAYER_DECAL
	// a decal lies in the plane of the road: drawn a little nearer to the camera, at the same place of the picture, it does not flicker
	float away = distance(game_at, CAMERA_POSITION_WORLD);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(mix(game_at, CAMERA_POSITION_WORLD, min(0.004 + 0.01 / max(away, 0.1), 0.05)), 1.0);
#endif
}

void fragment() {
	vec4 texel = vec4(1.0);
	vec3 bend = vec3(0.0, 0.0, 1.0);
	float rough = base.w, metal = more.x;
	int flags = int(more.z + 0.5);
	vec2 dx = dFdx(UV), dy = dFdy(UV);
#ifdef USES_MAPS
	int from = int(maps.x + 0.5);
	// each picture is read at each pixel: in a branch the gradients are not defined
	vec3 near = texel_near(UV, vec2(256.0));
	vec4 picture = retro_texels > 0.0 ? RETRO_LAYER(albedo_256, UV, maps.y) : texture(albedo_256, vec3(near.xy, maps.y), near.z);
	vec3 relief = (retro_texels > 0.0 ? RETRO_LAYER(normal_256, UV, maps.w) : texture(normal_256, vec3(near.xy, maps.w), near.z)).rgb;
	if (from == 1) texel = picture;
#ifdef LAYER_SOLID
	vec4 sign_picture = texture(signs, TEXEL_AT(signs, UV).xy, TEXEL_AT(signs, UV).z);      // also in the retro look: a player reads them
	if (from == 2) texel = sign_picture;
#endif
	from = int(maps.z + 0.5);
	if (from > 0) {
		vec3 n = relief;
		bend = n * 2.0 - 1.0;
		if ((flags & 1) == 1) {      // the blue channel has the roughness
			bend.z = sqrt(max(0.0, 1.0 - dot(bend.xy, bend.xy)));
			rough = clamp(rough * 2.0 * n.b, 0.03, 1.0);
		}
		bend.xy *= vec2(more.y, -more.y);
	}
#endif
	float alpha = 1.0;
#ifdef HAS_MAP
	texel = SMOOTH_TEXELS(map, UV);
#ifdef COVERAGE
	// the cards keep their leaves far away: more alpha for each mip level
	vec2 size = fwidth(UV * vec2(textureSize(map, 0)));
	texel.a *= 1.0 + max(0.0, log2(max(max(size.x, size.y), 1e-6))) * COVERAGE;
#endif
	alpha = texel.a * color.a;
	texel.rgb = env_linear(texel.rgb) * color.rgb;
#else
	texel.rgb = env_linear(texel.rgb) * base.rgb;
#endif
#ifdef LAYER_DECAL
	// A streak under a window (web/src/territory/age.js): no picture, its `uv` is the place in it + 10 down, `part` a number of its own.
	bool stain = UV.y > 9.0;
	if (stain) {
		for (int i = 0; i < cut_count; i++) if (distance(game_at, cut_holes[i].xyz) < cut_holes[i].w) discard;
		vec2 q = vec2(UV.x, clamp(UV.y - 10.0, 0.0, 1.0));
		float across = mod(dot(game_at.xz, vec2(-game_normal.z, game_normal.x)), 89.0), side = min(q.x, 1.0 - q.x);
		float run = mix(smoothstep(0.35, 0.8, env_value(vec2(across * 15.0 + part, game_at.y * 0.6))), 0.4, smoothstep(20.0, 60.0, -VERTEX.z));
		alpha = (0.55 * run + 0.5 * exp(-side * side * 130.0)) * pow(1.0 - q.y, 1.4) * smoothstep(0.0, 0.05, side) * (0.45 + 0.55 * fract(part * 0.618));
		texel.rgb = fract(part * 0.381) > 0.8 ? vec3(0.130, 0.062, 0.030) : vec3(0.050, 0.046, 0.038);
		rough = 0.95;
	}
#endif
	vec3 c = texel.rgb, glow = vec3(0.0), bump = vec3(0.0), smooth_normal = NORMAL;
	float sky = 1.0, broken = 10.0;
#ifdef LAYER_DECAL
	float cover = 0.0;
	if (!stain && dug(game_at, 0.45, cover)) discard;
#endif
#ifdef GROUND
	float cover = 0.0;
	if (OWN_DEPTH && dug(game_at, 0.45, cover)) discard;      // in its shadow too: else the ground over a crater keeps the sun out
#endif
#ifdef LAYER_SHRUB
	float cover = 0.0;
	if (dug(game_at, 1.2, cover)) discard;
	if (!IN_SHADOW_PASS && dither(FRAGCOORD.xy) < veil(VERTEX)) discard;
#endif
#ifdef CUT
#ifdef LAYER_PANE
	if (pane_kind == 0 && part < float(KEEP)) {
#else
	if (part < float(KEEP)) {
#endif
		for (int i = 0; i < cut_count; i++) broken = min(broken, distance(game_at, cut_holes[i].xyz) - cut_holes[i].w);
		if (abs(game_normal.y) > 0.7) broken += 0.35;      // a floor is cut only so far inside the sphere
		if (broken < 0.4) {
			broken += 0.16 * (dt_noise(game_at * 9.0) - 0.5);
			if (broken < 0.0) discard;
		}
	}
#endif
#ifdef LAYER_PANE
	if (pane_kind == 0) {
		int pane = int(part + 0.5) & (KEEP - 1);
		if (texelFetch(panes, ivec2(pane & 511, pane / 512), 0).r > 0.5) {
			vec2 e = min(UV, 1.0 - UV);      // splinters stay in the frame
			float along = e.x < e.y ? UV.y : UV.x;
			float n = abs(fract(along * 5.0 + dt_hash(vec3(float(pane), 3.0, e.x < e.y ? 1.0 : 2.0))) - 0.5) * dt_hash(vec3(float(pane), floor(along * 5.0), 7.0));
			if (min(e.x, e.y) > 0.02 + 0.3 * n) discard;
		}
		c = vec3(0.202, 0.301, 0.352);
		alpha = 0.32;
		rough = 0.05;
	} else if (pane_kind == 2) {
		c = vec3(0.738, 0.807, 0.823);
		alpha = 0.45;
		rough = 0.35;
	} else {
		float seed, lit = window_lit(base_house, mod(part, 64.0), floor(part / 64.0), seed);
		c = lit > 0.0 ? mix(vec3(0.254, 0.352, 0.392), window_glow(seed), 0.6) : vec3(0.254, 0.352, 0.392);
		alpha = lit > 0.0 ? 0.92 : 0.3;
		rough = 0.05;
		glow = window_glow(seed) * 2.5 * lit * (0.55 + 0.45 * smoothstep(0.3, 0.75, UV.y));
	}
#endif
#ifdef LAYER_FAR
	c *= COLOR.rgb;
	// the windows of a far house by rule: UV = metres along the facade and up, UV2 = its length and the distance of the windows
	if (UV2.y > 0.1 && storeys.x > 0.1) {
		float bays = max(1.0, floor(UV2.x / UV2.y + 0.5)), wide = UV2.x / bays, window = floor(UV.x / wide), u = fract(UV.x / wide);
		float storey = floor((UV.y - 0.3) / storeys.x), v = UV.y - 0.3 - storey * storeys.x;
		if (storey >= 0.0 && storey < storeys.y && u > 0.35 && u < 0.65 && v > 0.9 && v < 2.3) {
			float seed, lit = window_lit(part, window, storey, seed);
			c = lit > 0.0 ? window_glow(seed) * 0.7 : vec3(0.227, 0.259, 0.275);
			glow = window_glow(seed) * 2.0 * lit;
		}
	}
#endif
#ifndef LAYER_PANE
	if (bend.z < 1.0) {
		// the tangents from the screen (three.js `getTangentFrame`)
		vec3 q0 = dFdx(VERTEX), q1 = dFdy(VERTEX), n1 = cross(q1, NORMAL), n0 = cross(NORMAL, q0);
		vec3 t = n1 * dx.x + n0 * dy.x, b = n1 * dx.y + n0 * dy.y;
		float d = max(dot(t, t), dot(b, b));
		if (d > 0.0) NORMAL = normalize((t * bend.x + b * bend.y) * inversesqrt(d) + NORMAL * bend.z);
	}
#endif
	vec3 out_up = normalize(game_normal);
	vec4 paint = COLOR;
#if defined(LAYER_SOLID) && !defined(GROUND) && defined(WEATHER_INC)
	if (solid == 2 && more.w <= -10.0) {
		c *= COLOR.rgb;      // the paint first: what fell off has no paint
		town_age(game_at, out_up, base_house, int(0.5 - more.w), -VERTEX.z, c, rough, metal);
		paint = vec4(1.0);
	}
#endif
#ifdef WEATHER_INC
	float puddle = env_surface(game_at, out_up, paint, (flags & 4) == 4, c, rough, metal, bump);
	if (puddle > 0.0) NORMAL = normalize(mix(NORMAL, smooth_normal, puddle));
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(bump, 0.0)).xyz);
#else
	if ((flags & 4) == 4) c *= COLOR.rgb;
#endif
#if defined(LAYER_DECAL) || defined(LAYER_SHRUB)
	c = mix(c, thrown(game_at, crater_tone(more.w)), cover);
#endif
#ifdef GROUND
	c = mix(c, thrown(game_at, crater_tone(more.w)), cover);
#endif
#ifdef CUT
	if (broken < 0.5) {
		if (!FRONT_FACING) {      // the broken core of the wall
			float n = dt_noise(game_at * 6.0);
			c = mix(vec3(0.20, 0.075, 0.045), vec3(0.24, 0.215, 0.185), smoothstep(0.45, 0.6, n)) * (0.6 + 0.6 * dt_noise(game_at * 31.0));
			rough = 1.0;
		} else c *= mix(0.25, 1.0, smoothstep(0.0, 0.4, broken));
	}
#endif
	if ((flags & 2) == 2 && (town_time.x >= 16.6667 || town_time.x < 7.3333)) glow += vec3(1.0, 0.945, 0.8) * 3.0 * town_time.z;
	vec3 light = lamplight(game_at, out_up, c);
#ifdef LAYER_FIXTURE
	glow = texel.rgb * emissive;
#endif
#ifdef USES_ROOMS
#ifdef LAYER_SOLID
	if (solid == 0)
#endif
	{
		// The lamp of the room of the surface: its light does not go through walls.
		ivec2 at = room_texel(part);
		vec4 lamp = texelFetch(rooms, at, 0), back = texelFetch(rooms, at + ivec2(1, 0), 0);
		sky = abs(back.a);
		float top = max(back.r, max(back.g, back.b));
		if (top > 0.0) {
			vec3 way = lamp.xyz - game_at, world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
			float d = length(way), window = clamp(1.0 - pow(d / 9.0, 4.0), 0.0, 1.0);
			vec3 e = back.rgb / top * (lamp.w * max(dot(world_normal, way / max(d, 1e-4)), 0.0) * window * window / max(d * d, 0.01));
			float m = max(e.r, max(e.g, e.b));
			if (m > 1.9) e *= (1.9 + 1.9 * (1.0 - exp((1.9 - m) / 1.9))) / m;
			light += c * (back.rgb + e) * 0.318310;
			if (more.w == -2.0) glow += c * back.rgb / top * 1.3;      // the lit board behind a window
		}
	}
#endif
	light += glow;
#ifdef WEATHER_INC
	ENV_OUTPUT(game_at, c, rough, metal, sky, light)
#else
	ALBEDO = env_srgb(c);
	EMISSION = env_srgb(light);
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = sky;
#endif
#ifdef SCISSOR
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = OWN_DEPTH ? SCISSOR : 1.0;
#elif defined(BLENDS)
#if defined(LAYER_WIRE) || defined(LAYER_CABLE)
	alpha *= pale;
#endif
	ALPHA = alpha;
#endif
}
#ifdef WEATHER_INC
#include "res://world/light.gdshaderinc"
#endif

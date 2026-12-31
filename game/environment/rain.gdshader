shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Rain streaks and snow flakes in a box round the camera (makePrecipitation of autumn.js). No drop falls under a roof.
#include "res://world/weather.gdshaderinc"

const vec3 BOX = vec3(46.0, 22.0, 46.0);
uniform vec3 fall;                        // the way that the drops fell since the start: their speed changes with the weather
uniform vec3 speed;
uniform float len = 0.0;
uniform float strength = 0.0;
uniform float snow = 0.0;
uniform float part = 1.0;                 // the part of the drops
uniform float day = 1.0;
uniform vec4 row[76];                     // the turned roofs: middle, axis
uniform vec4 row_size[76];                // half length, half depth, the height of the roof
varying float alpha;

bool in_row(vec3 p) {
	for (int i = 0; i < 76; i++) {
		vec2 d = p.xz - row[i].xy, a = row[i].zw;
		if (abs(dot(d, a)) < row_size[i].x && abs(dot(d, vec2(-a.y, a.x))) < row_size[i].y && p.y < row_size[i].z) return true;
	}
	return false;
}

void vertex() {
	vec3 base = CAMERA_POSITION_WORLD - BOX * 0.5;
	vec3 p = base + mod(VERTEX * BOX + fall - base, BOX);
	bool inside = UV.y > part || env_is_dry(p - vec3(0.0, 0.45, 0.0)) || in_row(p);      // the same answer for both ends
	p -= speed * len * UV.x;
	vec4 v = VIEW_MATRIX * vec4(p, 1.0);
	alpha = strength * (1.0 - smoothstep(5.0, 22.0, -v.z));
	POSITION = inside ? vec4(2.0, 2.0, 2.0, 1.0) : PROJECTION_MATRIX * v;
}

void fragment() {
	ALBEDO = env_srgb(mix(env_horizon * 1.15, vec3(day), snow));
	ALPHA = alpha;
}

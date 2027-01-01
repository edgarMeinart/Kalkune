shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Light shafts from the low sun (RaysShader of autumn.js): the sky on the way from the pixel to the sun.
uniform sampler2D depth : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec2 sun = vec2(0.5);
uniform float strength = 0.0;
uniform vec3 tint = vec3(0.8, 0.704, 0.56);      // of the sun now: red when it is low

void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }

void fragment() {
	if (textureLod(depth, SCREEN_UV, 0.0).r > 0.5) discard;      // the own hands and gun (first_person.gdshaderinc) are nearer than all air
	vec2 delta = (sun - SCREEN_UV) / 40.0;
	vec2 uv = SCREEN_UV + delta * fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float acc = 0.0, w = 1.0;
	for (int i = 0; i < 40; i++) {
		if (uv.x >= 0.0 && uv.x <= 1.0 && uv.y >= 0.0 && uv.y <= 1.0) acc += step(textureLod(depth, uv, 0.0).r, 0.00001) * w;
		w *= 0.965;
		uv += delta;
	}
	// wide and weak, and a strong part near the sun: what the air throws forward
	float away = length((SCREEN_UV - sun) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0)), fall = (1.0 - smoothstep(0.0, 1.3, away)) * 0.7 + 0.9 * exp(-7.0 * away * away);
	ALBEDO = tint * pow(acc / 24.0, 1.4) * strength * fall;
}

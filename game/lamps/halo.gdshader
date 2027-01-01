shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The halos round the lit lamps in fog and rain at night, and the red light of the mast: COLOR = the light. Alpha 0.75 = the cone of light under
// a street lamp: as wide as the x axis, as high as the y axis, its lamp at the top.
uniform float level = 1.0;                 // the red light comes up slowly
varying vec3 light;
varying flat float cone;
void vertex() {
	vec4 v = VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0);
	light = level * COLOR.rgb * (COLOR.a > 0.5 ? smoothstep(0.6, 2.0, -v.z) : 1.0);
	cone = COLOR.a > 0.7 && COLOR.a < 0.8 ? 1.0 : 0.0;
	if (cone > 0.5) v.xyz += vec3(1.0, 0.0, 0.0) * VERTEX.x * length(MODEL_MATRIX[0].xyz) + (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz * (VERTEX.y - 0.5) * length(MODEL_MATRIX[1].xyz);
	else v.xy += VERTEX.xy * length(MODEL_MATRIX[0].xyz);
	POSITION = PROJECTION_MATRIX * v;
}
void fragment() {
	float r = 2.0 * length(UV - 0.5);
	float a = r < 0.15 ? mix(1.0, 0.6, r / 0.15) : r < 0.45 ? mix(0.6, 0.12, (r - 0.15) / 0.3) : mix(0.12, 0.0, min(1.0, (r - 0.45) / 0.55));
	float edge = 1.0 - smoothstep(0.95, 1.0, r);
	if (cone > 0.5) {
		float down = UV.y, side = abs(UV.x - 0.5) * 2.0 / mix(0.06, 1.0, down);
		a = exp(-2.2 * side * side) * (1.0 - smoothstep(0.75, 1.0, side)) * pow(1.0 - down, 1.3) / mix(0.35, 1.0, down);
		edge = 1.0;
	}
	ALBEDO = max(1.055 * pow(light * a, vec3(0.416666667)) - 0.055, vec3(0.0)) * edge;
}

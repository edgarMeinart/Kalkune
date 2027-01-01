// The flipbooks of fx/blasts.webp and, with its own books, fx/flames.webp (tools/flames.py): 0 = a fireball (8 x 4 frames, the top half), 1 = a puff of smoke (4 x 4, bottom left),
// 2 = a burst of dust (4 x 4, bottom right). A texel has sqrt(heat, light x opacity, opacity).
uniform sampler2D volumes : filter_linear_mipmap, repeat_disable;

vec2 book_uv(float book, float frame, vec2 q) {
	float cols = book < 0.5 ? 8.0 : 4.0;
	vec2 corner = book < 0.5 ? vec2(0.0) : vec2(book < 1.5 ? 0.0 : 0.5, 0.5);
	return corner + (vec2(mod(frame, cols), floor(frame / cols)) + q) * 0.125;
}
// The uv of the 2 frames of the part `t` of the life, and their blend.
void open_book(float book, float t, vec2 q, out vec4 uv2, out float mixed) {
	float last = book < 0.5 ? 31.0 : 15.0, f = clamp(t, 0.0, 1.0) * last, f0 = floor(f);
	uv2 = vec4(book_uv(book, f0, q), book_uv(book, min(f0 + 1.0, last), q));
	mixed = f - f0;
}
vec3 read_book(vec4 uv2, float mixed) {
	vec3 s = mix(texture(volumes, uv2.xy).rgb, texture(volumes, uv2.zw).rgb, mixed);
	return s * s;
}
// The colour (linear) of a flame of the heat h: dark red at the edge, deep orange, yellow white in the core.
vec3 heat_color(float h) {
	vec3 c = mix(vec3(0.3, 0.01, 0.0), vec3(0.8, 0.1, 0.0), smoothstep(0.0, 0.3, h));
	c = mix(c, vec3(1.0, 0.3, 0.01), smoothstep(0.3, 0.6, h));
	c = mix(c, vec3(1.0, 0.5, 0.06), smoothstep(0.6, 0.85, h));
	return mix(c, vec3(1.0, 0.72, 0.3), smoothstep(0.85, 1.0, h));
}

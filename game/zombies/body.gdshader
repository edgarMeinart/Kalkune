shader_type spatial;
render_mode cull_disabled, specular_occlusion_disabled;
// BODY: a zombie of the MultiMesh of its look: INSTANCE_CUSTOM.x = its row of `state`, y = the earth on it 0..1, z = the eyes shine so much more,
// w = the level of its detail.
// STUMP: the end of a torn limb: INSTANCE_CUSTOM = the row of the body, the number of the cut, the radius. PIECE: a torn part that flies or lies.
// One shader for the three: another one is three render pipelines more (docs/modules.md, "Rules of the shaders").
#include "res://zombies/light.gdshaderinc"
#include "res://zombies/skin.gdshaderinc"

uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D glow_map : source_color, filter_linear_mipmap, repeat_enable;
uniform float glow = 0.0;
uniform bool distant_weights = false;
uniform float cutoff = 0.5;
const int BODY = 0, STUMP = 1, PIECE = 2;
uniform int form = 0;
uniform int holders[5];           // the bone that carries the stump of each cut
uniform vec3 ends[5];             // the way of the limb over the stump, in the rest pose

varying vec3 game_at;
varying vec3 game_normal;
varying vec3 rest_at;
varying flat int body_row;
varying vec4 cut_at;             // of a piece: its place in the pose of its death; w = 1: another piece has it
varying flat ivec2 body_cut;     // the row of its cuts, 0 = whole; its parts
varying flat vec2 body_soil;     // the earth on it, how much more the eyes shine

// The local saw uses the same head joint and cut as the other bodies.
// UV2 holds metres along the guide plus one, and the cutter's radius.
// Return the two coordinates on the guide and the angle of the link.
const float SAW_BAR = 0.571, SAW_RADIUS = 0.070, SAW_BEND = PI * SAW_RADIUS;
const float SAW_LAP = 2.0 * (SAW_BAR + SAW_BEND);
uniform vec3 jaw_motion = vec3(0.0);  // contact row, seconds per row, maximum gape in radians
uniform bool moving_chain = false;

// Seconds from the contact row in the same clip blend as the head.
// The brief clamp is followed by a much smaller opening and a settle.
float jaw_at(vec4 pose) {
	float t = (mix(pose.x, pose.y, pose.z) - jaw_motion.x) * jaw_motion.y;
	return jaw_motion.z * (smoothstep(-0.409, -0.127, t) - 1.63 * smoothstep(-0.105, 0.0, t)
			+ 0.86 * smoothstep(0.062, 0.223, t) - 0.23 * smoothstep(0.223, 0.473, t));
}

vec3 cutter_at(float d, float r) {
	if (d < SAW_BAR) return vec3(d, r, 0.0);
	if (d < SAW_BAR + SAW_BEND) {
		float a = (d - SAW_BAR) / SAW_RADIUS;
		return vec3(SAW_BAR + r * sin(a), r * cos(a), a);
	}
	if (d < 2.0 * SAW_BAR + SAW_BEND) return vec3(2.0 * SAW_BAR + SAW_BEND - d, -r, PI);
	float a = PI + (d - 2.0 * SAW_BAR - SAW_BEND) / SAW_RADIUS;
	return vec3(r * sin(a), r * cos(a), a);
}

void vertex() {
	body_soil = vec2(0.0);
	body_cut = ivec2(0);
	cut_at = vec4(0.0);
	if (form == BODY) {
		Body body = body_of(int(INSTANCE_CUSTOM.x + 0.5));
		ivec4 bone = ivec4(CUSTOM0 + 0.5);
		vec4 weight = CUSTOM1;
		// Only older packs need to drop bones here. The worker now does this once, after testing how the skin moves.
		if (!distant_weights && INSTANCE_CUSTOM.w > 0.5) {
			float top = max(max(weight.x, weight.y), max(weight.z, weight.w));
			weight *= step(vec4(INSTANCE_CUSTOM.w > 1.5 ? top : min(0.2, top)), weight);
		}
		weight /= max(dot(weight, vec4(1.0)), 0.001);
		mat4 m = mat4(0.0), posed = mat4(0.0);
		int part = 0;
		float most = 0.0;
		for (int i = 0; i < 4; i++) {      // a loop: 4 calls are 4 copies for the driver, 0.6 s of work
			if (weight[i] > 0.0) {
				mat4 one = posed_of(body, bone[i]);
				m += thrown_of(body, bone[i], one) * weight[i];
				if (body.cut > 0) posed += one * weight[i];
				if (weight[i] > most) {
					most = weight[i];
					part = info[bone[i]] & 15;
				}
			}
		}
		if (((moving_chain && body.hit.w < 0.5) || jaw_motion.z > 0.0) && UV2.x > 0.5) {
			float a;
			if (moving_chain) {
				float d = UV2.x - 1.0;
				vec3 before = cutter_at(d, UV2.y);
				vec3 after = cutter_at(mod(d + fract(TIME * 1.25) * SAW_LAP, SAW_LAP), UV2.y);
				vec2 guide = normalize(vec2(0.481, 0.877));
				VERTEX.yz += guide * (after.x - before.x) + vec2(guide.y, -guide.x) * (after.y - before.y);
				a = after.z - before.z;
			} else {
				a = mix(jaw_at(body.a), jaw_at(body.b), body.a.w);
			}
			mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			if (!moving_chain) {
				vec2 radius = UV2 - vec2(1.0, 0.0);
				VERTEX.yz += turn * radius - radius;
			}
			NORMAL.yz = turn * NORMAL.yz;
			TANGENT.yz = turn * TANGENT.yz;
			BINORMAL.yz = turn * BINORMAL.yz;
		}
		rest_at = VERTEX;
		body_row = body.row;
		if (body.cut > 0) {
			vec4 what = texelFetch(state, ivec2(0, body.cut), 0);
			body_cut = ivec2(body.cut, int(what.x + 0.5));
			cut_at = vec4((posed * vec4(VERTEX, 1.0)).xyz, ((body_cut.y >> part) & 1) == 1 ? 0.0 : 1.0);
			for (int i = 0; i < int(what.y + 0.5); i++) {      // behind a plane: the edge of the piece needs its true place
				vec4 plane = texelFetch(state, ivec2(1 + i, body.cut), 0);
				if (dot(plane.xyz, cut_at.xyz) < plane.w) cut_at.w = 0.0;
			}
		}
		body_soil = INSTANCE_CUSTOM.yz;
		VERTEX = (m * vec4(VERTEX, 1.0)).xyz;
		NORMAL = normalize(mat3(m) * NORMAL);
		TANGENT = normalize(mat3(m) * TANGENT);
		BINORMAL = normalize(mat3(m) * BINORMAL);
	} else if (form == STUMP) {
		int cut = int(INSTANCE_CUSTOM.y + 0.5);
		vec3 up = ends[cut], side = normalize(abs(up.y) < 0.9 ? cross(up, vec3(0.0, 1.0, 0.0)) : cross(up, vec3(1.0, 0.0, 0.0)));
		mat3 turn = mat3(side, up, cross(side, up));
		mat4 m = bone_of(body_of(int(INSTANCE_CUSTOM.x + 0.5)), holders[cut]);
		VERTEX = (m * vec4(joints[cut] + turn * (VERTEX * INSTANCE_CUSTOM.z), 1.0)).xyz;
		NORMAL = normalize(mat3(m) * (turn * NORMAL));
	}
	game_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	game_normal = mat3(MODEL_MATRIX) * NORMAL;
}

float grain_of(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	vec4 h = fract(sin(vec4(0.0, 57.0, 113.0, 170.0) + dot(i, vec3(1.0, 57.0, 113.0))) * 43758.5453), k = fract(sin(vec4(1.0, 58.0, 114.0, 171.0) + dot(i, vec3(1.0, 57.0, 113.0))) * 43758.5453);
	vec4 x = mix(h, k, f.x);
	return mix(mix(x.x, x.y, f.y), mix(x.z, x.w, f.y), f.z);
}

// The inside of a body at `p`: skin, fat, muscle, bone, and what lies in the chest, the belly and the head. `out_of` = radii to its middle.
vec3 flesh_at(vec3 p, int row, int count, out float out_of, out float high) {
	vec3 along = vec3(0.0, 1.0, 0.0), side = vec3(0.0);
	float kind = 0.0, bone = 0.0, thick = 0.1;
	out_of = 9.0;
	for (int i = 0; i < count; i++) {
		vec4 a = texelFetch(state, ivec2(21 + 2 * i, row), 0), b = texelFetch(state, ivec2(22 + 2 * i, row), 0);
		vec3 way = b.xyz - a.xyz, d = p - a.xyz - way * clamp(dot(p - a.xyz, way) / max(dot(way, way), 0.0001), 0.0, 1.0);
		float far = length(d) / a.w;
		if (far < out_of) {
			out_of = far;
			side = d;
			along = way;
			kind = floor(b.w);
			bone = fract(b.w);
			thick = a.w;
		}
	}
	float fine = grain_of(p * 420.0), broad = grain_of(p * 70.0), d = length(side);
	// bundles of muscle with pale skin between them
	float fibre = grain_of(p * 170.0 + 3.0 * broad);
	vec3 color = mix(vec3(0.17, 0.007, 0.006), vec3(0.36, 0.028, 0.020), fibre * 0.7 + fine * 0.3);
	color = mix(color, vec3(0.42, 0.17, 0.12), smoothstep(0.50, 0.42, abs(fibre - 0.5) * 6.0 + 0.36) * 0.6);
	high = fibre;
	float rim = out_of + 0.12 * (broad - 0.5);
	if (kind > 2.5) {                      // the head: the brain in its skull
		float fold = abs(sin(p.x * 210.0 + 9.0 * broad) * sin(p.y * 190.0 + 7.0 * grain_of(p * 95.0)));
		color = mix(color, mix(vec3(0.24, 0.045, 0.04), vec3(0.50, 0.27, 0.22), smoothstep(0.1, 0.6, fold)), step(rim, 0.70));
		color = mix(color, vec3(0.62, 0.50, 0.34) * (0.75 + 0.35 * fine), step(0.70, rim) * step(rim, 0.82));
		high = mix(high, fold, step(rim, 0.70));
	} else if (kind > 1.5) {               // the belly: bowels
		vec3 q = p * 62.0 + 2.2 * vec3(broad, grain_of(p * 40.0 + 7.0), broad);
		float tube = abs(sin(q.x + 1.7 * sin(q.z)) * cos(q.z + 1.3 * sin(q.x * 0.7)));
		vec3 inside = mix(vec3(0.10, 0.006, 0.008), vec3(0.46, 0.17, 0.13), smoothstep(0.08, 0.55, tube));
		color = mix(color, inside, step(rim, 0.74));
		high = mix(high, tube, step(rim, 0.74));
	} else if (kind > 0.5) {               // the chest: lungs and heart behind the ribs
		vec3 inside = mix(vec3(0.075, 0.004, 0.007), vec3(0.33, 0.055, 0.055), smoothstep(0.25, 0.75, grain_of(p * 34.0) + 0.3 * (fine - 0.5)));
		color = mix(color, inside, step(rim, 0.68));
		float rib = step(0.25, sin(atan(side.x, side.z) * 9.0 + p.y * 30.0));
		color = mix(color, vec3(0.60, 0.48, 0.33) * (0.7 + 0.4 * fine), rib * step(0.70, rim) * step(rim, 0.86));
	}
	if (bone > 0.0) {
		vec3 white = mix(vec3(0.30, 0.055, 0.04), vec3(0.66, 0.55, 0.40) * (0.8 + 0.3 * fine), smoothstep(0.42, 0.56, d / bone));
		float is_bone = smoothstep(1.06, 0.94, d / bone + 0.12 * (broad - 0.5));
		color = mix(color, white, is_bone);
		high = mix(high, 0.8, is_bone);
	}
	// yellow fat under the skin
	color = mix(color, vec3(0.52, 0.32, 0.12) * (0.7 + 0.5 * fine), smoothstep(0.87, 0.93, rim));
	color *= vec3(0.78, 0.62, 0.60);        // blood stands on all of it
	return mix(color, vec3(0.035, 0.004, 0.004), smoothstep(1.10, 1.35, out_of));
}

void fragment() {
	bool face_of_cut = false;
	vec3 surface = normalize(game_normal), inner = vec3(0.0);
	float edge = 9.0;
	if (body_cut.x > 0) {
		vec4 what = texelFetch(state, ivec2(0, body_cut.x), 0);
		int planes = int(what.y + 0.5), at = -1;
		float enters = 0.0;
		vec3 normal = vec3(0.0);
		if (cut_at.w > 0.5) discard;
		for (int i = 0; i < planes; i++) {
			vec4 plane = texelFetch(state, ivec2(1 + i, body_cut.x), 0), now = texelFetch(state, ivec2(5 + i, body_cut.x), 0);
			float d = dot(plane.xyz, cut_at.xyz) - plane.w, eye = dot(now.xyz, CAMERA_POSITION_WORLD) - now.w;
			if (d < 0.0) discard;
			edge = min(edge, d);
			// the eye looks through this plane: what it would see of the inside of the skin is the face of the cut
			float t = eye / min(eye - d, -0.0001);
			if (eye < 0.0 && t > enters) {
				enters = t;
				normal = now.xyz;
				at = i;
			}
		}
		if (at >= 0) {
			vec4 a = texelFetch(state, ivec2(9 + 3 * at, body_cut.x), 0), b = texelFetch(state, ivec2(10 + 3 * at, body_cut.x), 0), c = texelFetch(state, ivec2(11 + 3 * at, body_cut.x), 0);
			vec4 p = vec4(mix(CAMERA_POSITION_WORLD, game_at, enters), 1.0);
			float out_of, high;
			inner = flesh_at(vec3(dot(a, p), dot(b, p), dot(c, p)), body_cut.x, int(what.z + 0.5), out_of, high);
			face_of_cut = out_of < 1.0 || !FRONT_FACING && out_of < 1.7;
			if (face_of_cut) {
				vec3 rough = vec3(high - grain_of(p.xyz * 170.0 + 5.0), 0.0, high - grain_of(p.zyx * 170.0));
				surface = normalize(-normal + 0.35 * rough);
			}
		}
	}
	vec4 texel = SMOOTH_TEXELS(albedo_map, UV);
	if (texel.a < cutoff && !face_of_cut) discard;
	vec4 orm = SMOOTH_TEXELS(orm_map, UV);
	vec3 color = PAINT(texel.rgb);
	float roughness = orm.g, metallic = orm.b, wet = 0.0;
	for (int i = 0; i < 8 && form == BODY; i++) {
		vec4 wound = texelFetch(state, ivec2(4 + i, body_row), 0);
		if (wound.w <= 0.0) break;
		vec3 d = rest_at - wound.xyz;
		float r = length(d) / wound.w;
		r += 0.28 * sin(d.x * 190.0 + float(i)) * sin(d.y * 170.0) + 0.2 * sin(d.z * 230.0 + d.y * 90.0);
		// the blood runs down
		r = min(r, max(abs(d.x) * 5.0 / wound.w, max(d.y, -d.y / 4.0) / wound.w));
		float s = 1.0 - smoothstep(0.55, 1.0, r);
		color = mix(color, r < 0.3 ? vec3(0.012, 0.001, 0.001) : vec3(0.09, 0.006, 0.004), s);
		wet = max(wet, s);
	}
	if (face_of_cut) {
		color = inner;
		metallic = 0.0;
		roughness = 0.17;
		wet = 1.0;
	} else if (edge < 0.12) {               // the edge of the skin: torn, and blood runs from it
		float ragged = grain_of(cut_at.xyz * 90.0);
		float s = smoothstep(0.012 + 0.10 * ragged * ragged, 0.004 + 0.05 * ragged * ragged, edge);
		color = mix(color, mix(vec3(0.30, 0.03, 0.02), vec3(0.07, 0.004, 0.003), smoothstep(0.002, 0.007, edge)), s);
		wet = max(wet, s);
	}
	roughness = mix(roughness, face_of_cut ? 0.17 : 0.22, wet);
	if (body_soil.x > 0.0 && !face_of_cut) {
		// earth lies on what looks up, and in patches on the rest
		float grain = texture(orm_map, UV * 5.0).g, patch_ = 0.5 + 0.25 * sin(rest_at.x * 31.0 + rest_at.y * 17.0) + 0.25 * sin(rest_at.z * 37.0 - rest_at.y * 23.0);
		float lies = smoothstep(0.55, 0.75, body_soil.x * (0.55 + 0.35 * normalize(game_normal).y) + 0.4 * patch_ * body_soil.x + 0.25 * (grain - 0.5));
		color = mix(color, vec3(0.060, 0.040, 0.025) * (0.6 + 0.8 * grain), lies * 0.9);
		roughness = mix(roughness, 0.95, lies);
		metallic *= 1.0 - lies;
	}
	vec3 shine = face_of_cut ? vec3(0.0) : PAINT(texture(glow_map, UV).rgb) * glow * (1.0 + body_soil.y);
	if (face_of_cut) NORMAL = normalize(mat3(VIEW_MATRIX) * surface);
#define GRAIN (face_of_cut ? vec3(0.5, 0.5, 1.0) : SMOOTH_TEXELS(normal_map, UV).rgb)
#define FACE (face_of_cut && !FRONT_FACING ? -surface : surface)
#include "res://zombies/lit.gdshaderinc"
}

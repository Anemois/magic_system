shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Magic with a will of its own: a hooded wisp with two eyes and a tail that
// follows it. It looks along -Z. INSTANCE_CUSTOM: x how fast it moves, y how much
// of it is left, z state, w seed (blinks and sways).

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

varying vec3 obj;
varying flat int state;
varying flat float seed;
varying flat float left_over;
varying flat float anger;

void vertex() {
	float fast = INSTANCE_CUSTOM.x;
	left_over = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	anger = fract(INSTANCE_CUSTOM.w);
	seed = floor(INSTANCE_CUSTOM.w);
	obj = VERTEX;
	float t = TIME * 3.0 + seed;
	float tail = clamp(-VERTEX.y + 0.15, 0.0, 1.6);
	float hood = clamp(VERTEX.y - 0.55, 0.0, 1.0);
	VERTEX.x += sin(t - tail * 3.0) * 0.26 * tail + sin(t * 1.3) * 0.25 * hood;
	VERTEX.z += tail * tail * (0.25 + 0.75 * fast) + cos(t * 0.8 - tail * 2.0) * 0.14 * tail + hood * (0.5 + 0.6 * fast);
	float wild = state == 1 || state == 3 || state == 6 ? 0.22 : 0.09;
	VERTEX += NORMAL * (vnoise(vec2(atan(VERTEX.z, VERTEX.x) * 2.0, VERTEX.y * 3.0 - TIME * 4.0) + seed) - 0.5) * wild * (0.4 + tail + hood);
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float flow = vnoise(vec2(atan(obj.z, obj.x) * 1.5 + seed, obj.y * 2.6 - TIME * 2.4));
	float torn = -obj.y - 0.55 - flow * 0.9;
	if (torn > 0.0) {
		discard;
	}
	float heat = facing * 0.75 + (flow - 0.5) * 0.6 + obj.y * 0.18;
	vec3 c = mix(DARK_C[state] * 1.15, LIGHT_C[state] * 0.85, smoothstep(0.42, 0.45, heat));
	c = mix(c, LIGHT_C[state] + vec3(0.5), smoothstep(0.86, 0.90, heat));
	// A dark face with two eyes
	vec2 f = vec2(obj.x / 0.46, (obj.y - 0.22) / 0.40);
	if (obj.z < 0.0 && dot(f, f) < 1.0) {
		c = DARK_C[state] * 0.10 + vec3(0.012, 0.006, 0.02);
		float blink = step(0.05, fract(TIME * 0.23 + seed * 0.37));
		vec2 e = vec2(abs(obj.x) - 0.17, obj.y - 0.24 - (0.10 - abs(obj.x) * 0.55) * anger * -1.0);
		float open = mix(0.13, 0.085, anger) * blink + 0.012;
		if (length(e / vec2(0.075, open)) < 1.0) {
			c = LIGHT_C[state] * 1.3 + vec3(1.1);
		}
	}
	ALBEDO = c * mix(0.6, 1.0, left_over);
}

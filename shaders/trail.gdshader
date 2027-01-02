shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The tail of a comet, one piece from the head to its thin end, along the way it really
// came. The columns of the transform are four places on that way: 3 the head, 0, 1 and 2
// further and further back. UV: along and across. UV2.x: 0 the tail, 1 and 2 threads that
// wind round it. INSTANCE_CUSTOM: x how wide, y power 0 to 1, z state, w speed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying float along;
varying float across;
varying float metres;
varying flat float power;
varying flat float speed;
varying flat int state;
varying flat float thread;
varying float near;

vec3 bend(vec3 a, vec3 b, vec3 c, vec3 d, float u) {      // goes through all four
	float x = u * 3.0;
	float l0 = (x - 1.0) * (x - 2.0) * (x - 3.0) / -6.0;
	float l1 = x * (x - 2.0) * (x - 3.0) / 2.0;
	float l2 = x * (x - 1.0) * (x - 3.0) / -2.0;
	float l3 = x * (x - 1.0) * (x - 2.0) / 6.0;
	return a * l0 + b * l1 + c * l2 + d * l3;
}

void vertex() {
	float wide = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	speed = INSTANCE_CUSTOM.w;
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	thread = UV2.x;
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 b = MODEL_MATRIX[0].xyz;
	vec3 c = MODEL_MATRIX[1].xyz;
	vec3 d = MODEL_MATRIX[2].xyz;
	float long = distance(a, b) + distance(b, c) + distance(c, d);
	metres = along * long;
	vec3 p = bend(a, b, c, d, along);
	vec3 way = bend(a, b, c, d, along + 0.02) - p;
	way /= max(length(way), 0.0001);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	vec3 side = normalize(cross(way + vec3(0.0001, 0.0, 0.0), eye));
	float w = wide * 1.20 * pow(1.0 - along, 0.95);
	if (state == 3) {
		float jag = floor(TIME * 20.0);
		p += side * (vnoise(vec2(metres * 4.0, jag + thread * 9.0)) - 0.5) * wide * 2.2 * smoothstep(0.0, 0.2, along);
	}
	if (thread > 0.5) {
		vec3 up = cross(side, way);
		float turn = metres * (state == 0 ? 2.6 : 5.0) - TIME * speed * 0.8 + thread * PI;
		p += (side * cos(turn) + up * sin(turn)) * wide * (0.70 + 0.35 * along) * smoothstep(0.0, 0.12, along);
		w = 0.042 * wide / 0.3 * (1.0 - along);
	}
	near = smoothstep(0.8, 3.0, length(eye));
	p += side * across * w * near;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	vec3 c;
	float a = 0.0;
	if (thread > 0.5) {
		c = mix(BODY[state], BRIGHT[state], step(d, 0.5)) * (1.0 - along) * (0.4 + 0.6 * power);
	} else {
		float run = metres - TIME * speed * 0.85;      // it stays behind while the head flies on
		float n = vnoise(vec2(run * 1.7, across * 1.6)) * 0.6 + vnoise(vec2(run * 4.4, across * 3.4 + 9.0)) * 0.4;
		bool calm = state == 0 || state == 2 || state == 5;
		float f = 1.0 - d - along * 0.50 + (n - 0.5) * (calm ? 0.45 : 0.95) * smoothstep(0.0, 0.12, along);
		f -= smoothstep(0.75, 1.0, along) * 0.4;
		float solid = smoothstep(0.10, 0.14, f);
		c = mix(DEEP[state] * 1.3, BODY[state], smoothstep(0.24, 0.27, f));
		c = mix(c, BRIGHT[state], smoothstep(0.48, 0.52, f - along * 0.28));
		c = mix(c, HEART[state], smoothstep(0.80, 0.84, f - along * 0.70));
		if (state == 2) {                        // splinters in the frost
			c = mix(c, HEART[2], step(0.90, vnoise(vec2(run * 11.0, across * 7.0))));
		}
		float clear = calm ? 0.55 : 0.92;
		a = solid * clear * (1.0 - 0.6 * along);
		c *= solid * (1.0 - 0.45 * along) * (calm ? 0.75 : 1.0);
		if (state == 3) {
			a *= 0.25;
		}
	}
	ALBEDO = c * near;
	ALPHA = a * near;
}

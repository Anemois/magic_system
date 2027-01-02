shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A shower of sparks in one mesh. Every spark finds its own way from its luck and the
// time: it flies, falls, bounces twice and cools down. NORMAL is the way it goes, COLOR
// holds four numbers of luck. With `inward` they come together instead.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform vec4 lean = vec4(0.0, 1.0, 0.0, 0.3);     // where they go, and how much together
instance uniform float progress = 0.0;
instance uniform float seconds = 1.5;
instance uniform float force = 9.0;
instance uniform float fall = 9.0;
instance uniform float seed = 0.0;
instance uniform float big = 1.0;
instance uniform float share = 1.0;      // how many of them
instance uniform vec4 tint = vec4(1.0, 1.0, 1.0, -1.0);     // a colour of its own, if w is not below 0
instance uniform float magic = 1.0;
instance uniform float inward = 0.0;     // from how far away

varying float age;
varying flat float flick;
varying float across;

void vertex() {
	vec4 luck = COLOR;
	float t = progress * seconds;
	float a = seed;
	vec3 way = vec3(NORMAL.x * cos(a) - NORMAL.z * sin(a), NORMAL.y, NORMAL.x * sin(a) + NORMAL.z * cos(a));
	vec3 from = MODEL_MATRIX[3].xyz;
	vec3 p;
	vec3 v;
	float thick = 1.0;
	if (inward > 0.0) {                          // round and in, faster and faster
		float late = luck.y * 0.35;
		float k = clamp((progress - late) / 0.62, 0.0, 1.0);
		float r = inward * (0.45 + 0.75 * luck.x) * (1.0 - k * k);
		float turn = 1.7 * k * k;
		vec3 side = normalize(cross(way, vec3(0.2, 1.0, 0.1)));
		vec3 dir = way * cos(turn) + side * sin(turn);
		vec3 next = way * cos(turn + 0.10) + side * sin(turn + 0.10);
		p = from + dir * r;
		v = (next * r * 0.93 - dir * r) * 40.0 * (0.4 + k);
		age = 0.42 * (1.0 - k);
		thick = smoothstep(0.0, 0.25, k) * step(k, 0.985) * 0.8;
	} else {
		age = t / (seconds * (0.28 + 0.72 * luck.y));
		way = normalize(way + lean.xyz * lean.w);
		float fast = force * (0.22 + 0.78 * luck.x * luck.x);
		const float DRAG = 1.3;
		float held = exp(-DRAG * t);
		p = from + way * (0.05 + fast * (1.0 - held) / DRAG) - vec3(0.0, 0.5 * fall * t * t, 0.0);
		v = way * fast * held - vec3(0.0, fall * t, 0.0);
		if (p.y < 0.03 && fall > 0.0) {          // up again, lower, and once more
			float under = 0.03 - p.y;
			float high = 0.22 + 0.25 * luck.z;
			float hop = abs(sin(min(under * 1.6, TAU * 0.5) * 1.0)) * high * exp(-under * 0.7);
			p.y = 0.03 + hop * step(under, 1.96);
			v = vec3(v.x * 0.5, 2.0 * cos(under * 1.6) * high * 3.0 * step(under, 1.96), v.z * 0.5);
		}
		thick = step(age, 1.0) * (1.0 - age * age);
	}
	float speed = max(length(v), 0.05);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	float near = smoothstep(1.2, 4.2, length(eye));      // no needles in your eyes
	float s = big * (0.45 + 1.0 * luck.z) * max(1.0, length(eye) / 6.0) * near * thick * step(luck.w, share);
	vec3 side = normalize(cross(v / speed + vec3(0.0001, 0.0, 0.0), eye));
	p += (v / speed * VERTEX.y * (0.08 + min(speed, 12.0) * 0.062) + side * VERTEX.x * 0.050) * s;
	flick = 0.8 + 0.2 * sin(luck.w * 40.0 + t * 45.0);
	across = VERTEX.x;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	vec3 c = tint.w < 0.0 ? cooling(clamp(int(magic + 0.5), 0, 7), age) : tint.rgb * mix(2.2, 0.5, smoothstep(0.05, 0.8, age));
	ALBEDO = c * flick;
}

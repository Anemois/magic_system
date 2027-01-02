shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A torrent of magic from the hands to wherever it ends: a white thread in a torn stream,
// with strands that wind round it. Lightning has no stream: it is many strokes that never
// stand still. UV: along and across. UV2.x: 0 the light round it, 1 the stream, 2 and up
// the strands. The columns of the transform are data: 3 where it starts, 2 the way to its
// end. INSTANCE_CUSTOM: x radius, y strength, z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying float metres;
varying float across;
varying float ends;
varying flat float strip;
varying flat float power;
varying flat float seed;
varying flat int state;

vec3 jag(float m, float k, float wide) {
	vec3 j = vec3(vnoise(vec2(m * 1.3, k)), vnoise(vec2(m * 1.3, k + 31.0)), vnoise(vec2(m * 1.3, k + 67.0))) - 0.5;
	j += (vec3(vnoise(vec2(m * 4.3, k)), vnoise(vec2(m * 4.3, k + 31.0)), vnoise(vec2(m * 4.3, k + 67.0))) - 0.5) * 0.45;
	return j * wide;
}

vec3 path(float u, vec3 a, vec3 way, float long, float radius, vec3 eye) {
	float m = u * long;
	float pin = smoothstep(0.0, 0.9, m) * smoothstep(0.0, 0.9, long - m);
	pin *= clamp(distance(a + way * m, eye) / 6.0, 0.25, 1.0);      // calmer near your eyes
	vec3 x = normalize(cross(way, vec3(0.05, 1.0, 0.03)));
	vec3 y = cross(x, way);
	if (state == 3) {
		float main_beat = floor(TIME * 17.0) * 7.3 + seed;
		if (strip < 1.5) {
			return a + way * m + jag(m, main_beat, 0.55) * pin;
		}
		float beat = floor(TIME * (15.0 + strip) + strip * 0.37) * 5.1 + strip * 19.0 + seed;
		if (strip < 3.5) {                       // whole strokes next to the main one
			return a + way * m + jag(m, beat, 1.0) * pin;
		}
		float s0 = hash11(beat) * 0.85 * long;   // and branches that leave it
		vec3 from = a + way * s0 + jag(s0, main_beat, 0.55) * smoothstep(0.0, 0.9, s0) * smoothstep(0.0, 0.9, long - s0);
		vec3 off = normalize(way * 0.8 + any_way(beat + 3.0));
		float reach = 0.6 + 1.3 * hash11(beat + 9.0);
		return from + (off * reach + jag(u * reach * 2.0, beat, 0.9)) * u;
	}
	if (strip < 1.5) {
		return a + way * m + (x * sin(m * 2.0 - TIME * 22.0) + y * cos(m * 1.7 - TIME * 19.0)) * radius * 0.10 * pin;
	}
	float tight = 2.0 + 1.6 * hash11(strip);
	float t = m * tight - TIME * (15.0 + 5.0 * hash11(strip + 4.0)) + strip * 2.4;
	float r = radius * (0.95 + 0.75 * hash11(strip + 8.0)) * (1.0 + 0.6 * smoothstep(1.5, 0.0, long - m));
	return a + way * m + (x * cos(t) + y * sin(t)) * r * smoothstep(0.0, 0.7, m);
}

void vertex() {
	float radius = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	strip = UV2.x;
	across = UV.y * 2.0 - 1.0;
	vec3 a = MODEL_MATRIX[3].xyz;
	vec3 way = MODEL_MATRIX[2].xyz;
	float long = max(length(way), 0.01);
	way /= long;
	float u = UV.x;
	metres = u * long;
	ends = smoothstep(0.0, 0.35, metres);
	vec3 p = path(u, a, way, long, radius, CAMERA_POSITION_WORLD);
	vec3 q = path(u + 0.012, a, way, long, radius, CAMERA_POSITION_WORLD);
	bool whole = strip < 1.5 || (state == 3 && strip < 3.5);
	vec3 side = normalize(cross(whole ? way : q - p + vec3(0.0001), CAMERA_POSITION_WORLD - p));      // seen from behind, a jag would turn it over
	float near = clamp(distance(p, CAMERA_POSITION_WORLD) / 7.0, 0.2, 1.0);
	float w;
	if (strip < 0.5) {
		w = radius * (state == 3 ? 2.4 : 4.0) * mix(0.3, 1.0, near);
	} else if (strip < 1.5) {
		w = radius * (state == 3 ? 0.58 * mix(0.5, 1.0, near) : 1.55) * mix(0.35, 1.0, smoothstep(0.0, 0.8, metres)) * (0.86 + 0.28 * vnoise(vec2(metres * 1.8 - TIME * 19.0, seed)));
		w *= 1.0 + 0.8 * smoothstep(1.0, 0.0, long - metres);      // it splashes where it ends
	} else if (state == 3) {
		w = (strip < 3.5 ? 0.060 * (0.5 + 0.8 * vnoise(vec2(metres * 2.0, strip + TIME * 9.0))) : 0.050 * (1.0 - u)) * near;
	} else {
		w = radius * 0.17 * smoothstep(0.25, 0.6, vnoise(vec2(metres * 0.9 - TIME * 9.0, strip * 9.0)));
	}
	w *= mix(0.22, 1.0, smoothstep(0.5, 5.0, distance(p, CAMERA_POSITION_WORLD)));      // when you are its end you must still see
	p += side * across * w;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	vec3 c;
	float a = 0.0;
	if (strip < 0.5) {
		float f = exp(-d * d * 5.0) * (1.0 - d);
		c = BODY[state] * f * (state == 3 ? 0.26 * (0.55 + 0.45 * hash11(floor(TIME * 17.0))) : 0.34);
	} else if (strip < 1.5) {
		if (state == 3) {
			c = mix(BODY[3], BRIGHT[3], step(d, 0.62));
			c = mix(c, HEART[3], step(d, 0.40));
			a = 1.0;
		} else {
			float run = metres - TIME * 17.0;
			float n = vnoise(vec2(run * 1.1, across * 1.7 + seed)) * 0.6 + vnoise(vec2(run * 3.1 - TIME * 4.0, across * 4.0)) * 0.4;
			float f = 1.0 - d + (n - 0.5) * 0.95;
			a = smoothstep(0.14, 0.18, f);
			c = tones(state, f, 0.30, 0.54, 0.84);
			c *= a;
		}
	} else {
		c = mix(BODY[state], state == 3 ? mix(BRIGHT[3], HEART[3], 0.3) : BRIGHT[state], step(d, 0.45));
	}
	ALBEDO = c * ends * power;
	ALPHA = a * ends;
}

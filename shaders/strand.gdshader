shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// The life round a heart, as thin strips that always turn their flat side to you.
// Lightning snaps outwards and back, fire throws loops like a sun, mana drifts by in slow
// ribbons, slivers of ice stand round their star. More power, more of them.
// UV: along and across. UV2.x: which strip, 0 to 1. INSTANCE_CUSTOM: x how much is shown,
// y power 0 to 1, z state, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying float along;
varying float across;
varying flat int state;
varying float glow;

vec3 path(float u, float id, int s, float key, float beat, float power) {
	if (s == 3 || s == 7) {
		float k = key + beat * 17.3;
		vec3 a = any_way(k);
		vec3 b = any_way(k + 5.1);
		vec3 jag = vec3(vnoise(vec2(u * 7.0, k)), vnoise(vec2(u * 7.0, k + 31.0)), vnoise(vec2(u * 7.0, k + 67.0))) - 0.5;
		jag += (vec3(vnoise(vec2(u * 19.0, k)), vnoise(vec2(u * 19.0, k + 31.0)), vnoise(vec2(u * 19.0, k + 67.0))) - 0.5) * 0.45;
		if (hash11(k + 2.0) < 0.55) {            // out and gone
			return a * (0.30 + u * (1.0 + 1.5 * power) * (0.6 + 0.8 * hash11(k + 3.0))) + (b * 0.5 * u + jag * 1.0) * u;
		}
		float high = 0.75 + (0.35 + 0.8 * power) * sin(u * PI);      // and back to the knot
		return normalize(mix(a, normalize(a + b * 1.1), u) + 0.001) * high + jag * 0.85 * sin(u * PI);
	}
	if (s == 1 || s == 6) {                      // a loop of fire that rises, leans and falls back
		float life = fract(beat);
		float k = key + floor(beat) * 11.7;
		vec3 a = any_way(k);
		vec3 b = normalize(a + any_way(k + 4.0) * 0.75);
		float high = sin(life * PI) * (0.35 + 0.65 * power) * (0.6 + 0.7 * hash11(k + 1.0));
		vec3 p = normalize(mix(a, b, u)) * (0.92 + high * sin(u * PI));
		p.y += 0.35 * life * sin(u * PI);
		if (s == 6) {
			p += (vec3(vnoise(vec2(u * 8.0, k + floor(TIME * 18.0))), vnoise(vec2(u * 8.0, k + 40.0 + floor(TIME * 18.0))), 0.5) - 0.5) * 0.5 * sin(u * PI);
		}
		return p;
	}
	float turn = key * 2.7;
	vec3 x = normalize(vec3(cos(turn), 0.45 * sin(key * 5.0), sin(turn)));
	vec3 y = normalize(cross(x, vec3(0.2, 0.35, 1.0)));
	if (s == 2) {                                // slivers standing off from the star
		float a = id * TAU + TIME * 0.45 + key;
		vec3 way = vec3(cos(a), 0.55 * sin(a * 2.0 + key), sin(a));
		vec3 tip = normalize(way + 0.35 * any_way(key));
		return way * (1.55 + 0.12 * sin(TIME * 1.6 + key)) + tip * (u - 0.5) * (0.35 + 0.35 * power);
	}
	float quick = s == 5 ? 2.2 : (s == 4 ? 1.1 : 0.75);
	float a = u * (s == 5 ? 2.0 : 2.6) + TIME * quick + key;
	float r = 1.22 + 0.22 * hash11(key) + 0.16 * sin(a * 2.0 + key);
	vec3 p = (x * cos(a) + y * sin(a)) * r;
	return p + cross(x, y) * 0.28 * sin(a * 1.5 + key * 3.0) + (s == 4 ? vec3(0.0, u * 0.7, 0.0) : vec3(0.0));
}

void vertex() {
	float power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	float seed = INSTANCE_CUSTOM.w;
	float id = UV2.x;
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	float key = id * 41.0 + seed;
	float radius = length(MODEL_MATRIX[0].xyz);
	vec3 centre = MODEL_MATRIX[3].xyz;
	float far = distance(centre, CAMERA_POSITION_WORLD);
	radius *= mix(0.22, 1.0, smoothstep(0.5, 1.5, far));
	bool bolt = state == 3 || state == 7;
	float beat = bolt ? floor(TIME * (13.0 + 5.0 * hash11(key)) + key) : (burns(state) ? TIME * (0.9 + 0.7 * hash11(key)) + key : 0.0);
	float share = (state == 0 ? 0.16 + 0.34 * power : (state == 2 ? 0.25 + 0.55 * power : (state == 3 ? 0.30 + 0.70 * power : (state == 7 ? 0.25 + 0.35 * power : 0.30 + 0.60 * power)))) * INSTANCE_CUSTOM.x;
	float shown = step(bolt ? hash11(key + beat * 3.0) : hash11(id * 91.0 + 0.3), share);
	mat3 turned = mat3(1.0);
	vec3 p = centre + turned * path(along, id, state, key, beat, power) * radius;
	vec3 q = centre + turned * path(along + 0.03, id, state, key, beat, power) * radius;
	vec3 side = normalize(cross(q - p + vec3(0.0001, 0.0, 0.0), CAMERA_POSITION_WORLD - p));
	float w = sin(along * PI);
	glow = 1.0;
	if (bolt) {
		bool gone = hash11(key + beat * 17.3 + 2.0) < 0.55;
		w = gone ? pow(1.0 - along, 0.7) : pow(w, 0.4);
		w *= 0.060 + 0.045 * hash11(key + beat);
	} else if (burns(state)) {
		float life = fract(beat);
		w *= 0.15 * sin(life * PI);
		glow = 1.0 - life;
	} else if (state == 2) {
		w = (1.0 - abs(along * 2.0 - 1.0)) * 0.055;
		glow = 0.7 + 1.6 * step(0.86, fract(TIME * 0.5 + hash11(key) * 5.0));
	} else {
		w *= state == 0 ? 0.075 : (state == 5 ? 0.12 : 0.10);
	}
	p += side * across * w * radius * shown;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	vec3 c;
	if (state == 3 || state == 7) {
		c = mix(BODY[3] * 0.9, HEART[3], step(d, 0.42));
	} else if (burns(state)) {
		c = mix(BODY[state], BRIGHT[state], step(d, 0.55 * glow)) * (0.35 + 0.65 * glow);
	} else if (state == 2) {
		c = mix(BODY[2], BRIGHT[2], step(across, 0.0)) * glow;
	} else {
		float fade = sin(along * PI);
		c = mix(BODY[state], BRIGHT[state], step(d, 0.45)) * fade * (state == 4 ? 0.35 : 0.85);
	}
	ALBEDO = c;
}

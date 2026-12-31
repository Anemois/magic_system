shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Magic lying on the floor, and the ring around things that sense.
// INSTANCE_CUSTOM: x look (0 to 7 state, 8 ring, 9 slow time, 10 fast time), y strength, w seed.

#include "toon_light.gdshaderinc"

const vec3 LIGHT_C[9] = vec3[](vec3(0.35, 0.85, 1.6), vec3(2.2, 1.2, 0.25), vec3(0.9, 1.3, 1.4), vec3(1.7, 1.2, 2.5), vec3(0.8, 0.8, 0.9), vec3(0.45, 0.95, 1.30), vec3(2.5, 1.0, 1.9), vec3(2.0, 1.5, 3.0), vec3(0.55, 1.5, 0.45));
const vec3 DARK_C[9] = vec3[](vec3(0.03, 0.10, 0.6), vec3(1.1, 0.10, 0.01), vec3(0.12, 0.45, 0.75), vec3(0.22, 0.05, 0.7), vec3(0.25, 0.26, 0.4), vec3(0.015, 0.13, 0.36), vec3(1.0, 0.04, 0.5), vec3(0.03, 0.10, 0.36), vec3(0.2, 0.7, 0.2));

varying flat int look;
varying flat float strength;
varying flat float seed;

void vertex() {
	look = clamp(int(INSTANCE_CUSTOM.x + 0.5), 0, 10);
	strength = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	if (look == 8) {
		float beat = fract(TIME * 0.9 + seed);
		float line = smoothstep(0.05, 0.03, abs(r - 0.95)) * step(0.35, fract(a * 4.0 / PI + TIME * 0.2));
		float wave = smoothstep(0.05, 0.02, abs(r - beat * 0.93)) * (1.0 - beat);
		ALBEDO = LIGHT_C[8];
		ALPHA = max(line * 0.75, wave * 0.8) * strength;
	} else if (look > 8) {                       // twelve marks and rings, like a clock running wrong
		float speed = look == 9 ? 0.10 : 1.6;
		float marks = step(0.90, r) * step(r, 0.99) * step(0.72, fract((a / TAU + TIME * speed * 0.16) * 12.0));
		float hand = smoothstep(0.035, 0.02, abs(sin(a - TIME * speed * 2.4)) * r) * step(0.0, cos(a - TIME * speed * 2.4)) * step(r, 0.86);
		float rings = smoothstep(0.03, 0.012, abs(fract(r * 3.0 - TIME * speed * 0.6) - 0.5) * 0.33) * step(r, 0.88) * (1.0 - r * 0.6);
		ALBEDO = look == 9 ? vec3(0.40, 0.55, 1.5) : vec3(2.2, 1.7, 0.45);
		ALPHA = max(max(marks * 0.9, hand * 0.7), rings * 0.55) * strength * step(r, 1.0);
	} else {
		float moving = look == 2 || look == 5 ? 0.0 : TIME;
		float n = vnoise(vec2(a * 2.5 + seed, seed)) * 0.5 + vnoise(p * 5.0 + vec2(seed, moving * 0.9)) * 0.5;
		float shape = 1.0 - r + (n - 0.5) * 0.55;
		float mask = smoothstep(0.14, 0.17, shape);
		float rim = 1.0 - smoothstep(0.24, 0.27, shape);
		float veins = step(0.60, vnoise(p * (look == 2 ? 9.0 : 6.0) + vec2(moving * 0.7, seed)));
		if (look == 5) {                         // rings spreading over a puddle
			veins = step(0.93, sin(r * 15.0 - TIME * 2.2 + n * 3.0)) * step(r, 0.85);
			rim *= 0.6;
		} else if (look == 7) {                  // lightning crawling over it
			vec2 q = p * 4.0 + floor(TIME * 11.0) * 3.7 + seed;
			veins = step(abs(vnoise(q) - 0.5), 0.045);
		}
		ALBEDO = mix(DARK_C[look], LIGHT_C[look], max(rim, veins));
		ALPHA = mask * 0.85 * strength;
	}
}

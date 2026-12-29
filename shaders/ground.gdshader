shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Magic lying on the floor, and the ring around things that sense.
// INSTANCE_CUSTOM: x look (0 to 4 state, 5 ring), y strength, w seed.

#include "toon_light.gdshaderinc"

const vec3 LIGHT_C[6] = vec3[](vec3(0.35, 0.85, 1.6), vec3(2.2, 1.2, 0.25), vec3(0.9, 1.3, 1.4), vec3(1.7, 1.2, 2.5), vec3(0.8, 0.8, 0.9), vec3(0.55, 1.5, 0.45));
const vec3 DARK_C[6] = vec3[](vec3(0.03, 0.10, 0.6), vec3(1.1, 0.10, 0.01), vec3(0.12, 0.45, 0.75), vec3(0.22, 0.05, 0.7), vec3(0.25, 0.26, 0.4), vec3(0.2, 0.7, 0.2));

varying flat int look;
varying flat float strength;
varying flat float seed;

void vertex() {
	look = clamp(int(INSTANCE_CUSTOM.x + 0.5), 0, 5);
	strength = INSTANCE_CUSTOM.y;
	seed = INSTANCE_CUSTOM.w;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	if (look == 5) {
		float beat = fract(TIME * 0.9 + seed);
		float line = smoothstep(0.05, 0.03, abs(r - 0.95)) * step(0.35, fract(a * 4.0 / PI + TIME * 0.2));
		float wave = smoothstep(0.05, 0.02, abs(r - beat * 0.93)) * (1.0 - beat);
		ALBEDO = LIGHT_C[5];
		ALPHA = max(line * 0.75, wave * 0.8) * strength;
	} else {
		float moving = look == 2 ? 0.0 : TIME;
		float n = vnoise(vec2(a * 2.5 + seed, seed)) * 0.5 + vnoise(p * 5.0 + vec2(seed, moving * 0.9)) * 0.5;
		float shape = 1.0 - r + (n - 0.5) * 0.55;
		float mask = smoothstep(0.14, 0.17, shape);
		float rim = 1.0 - smoothstep(0.24, 0.27, shape);
		float veins = step(0.60, vnoise(p * (look == 2 ? 9.0 : 6.0) + vec2(moving * 0.7, seed)));
		ALBEDO = mix(DARK_C[look], LIGHT_C[look], max(rim, veins));
		ALPHA = mask * 0.85 * strength;
	}
}

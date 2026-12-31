shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Loose magic rolling along the floor: a curling crest that breaks into claws.
// The mesh is a sheet: x from -1 to 1 across, y from 0 to 1 up, -Z is forward.
// INSTANCE_CUSTOM: x age, y strength, z state, w seed.

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

varying flat int state;
varying flat float seed;
varying flat float power;
varying vec2 at;

void vertex() {
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	float born = smoothstep(0.0, 0.25, INSTANCE_CUSTOM.x);
	at = VERTEX.xy;
	float arch = sqrt(max(1.0 - at.x * at.x, 0.0));
	float lick = vnoise(vec2(at.x * 4.0 + seed, TIME * 3.0)) * 0.35;
	float high = arch * (0.75 + lick) * born;
	float up = at.y;
	VERTEX.y = up * high;
	VERTEX.z = at.x * at.x * 0.75 + (1.0 - up) * 0.25 - up * up * (0.55 + 0.25 * sin(TIME * 5.0 + at.x * 6.0 + seed)) * arch;
}

void fragment() {
	float flow = vnoise(vec2(at.x * 5.0 + seed, at.y * 3.0 - TIME * 3.2)) * 0.55 + vnoise(vec2(at.x * 13.0 - seed, at.y * 6.0 - TIME * 5.5)) * 0.45;
	float claws = at.y - 0.62 - 0.42 * (flow - 0.35);
	claws += 0.8 * (1.0 - smoothstep(1.0, 3.2, length(VERTEX)));      // not before your eyes
	if (claws > 0.12 || abs(at.x) > 0.90 + 0.10 * flow) {
		discard;
	}
	float bands = flow + at.y * 0.35;
	vec3 c = mix(DARK_C[state], LIGHT_C[state] * 0.75, smoothstep(0.50, 0.53, bands));
	c = mix(c, LIGHT_C[state] + vec3(0.35), smoothstep(0.02, 0.05, claws));             // foam, embers, sparks
	c = mix(c, DARK_C[state] * 0.6, smoothstep(0.14, 0.10, at.y) * 0.6);
	if (state == 3 || state == 7) {
		c = mix(c, vec3(2.4, 2.0, 3.0), step(abs(vnoise(at * vec2(6.0, 4.0) + floor(TIME * 14.0) * 3.1) - 0.5), 0.04));
	}
	ALBEDO = c * power;
}

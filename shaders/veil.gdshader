shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Magic standing up from the ground, as a pillar or a wall. The mesh is an open
// tube. INSTANCE_CUSTOM: x age, y strength, z state, w seed.

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

varying flat int state;
varying flat float seed;
varying flat float solid;
varying float up;

void vertex() {
	solid = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	up = VERTEX.y;
	float born = smoothstep(0.0, 0.3, INSTANCE_CUSTOM.x);
	born += 0.25 * sin(born * PI);
	VERTEX.y *= born;
	VERTEX.xz *= 1.0 + 0.14 * sin(TIME * 4.0 + up * 6.0 + UV.x * TAU * 2.0 + seed) * up + (state == 5 ? 0.25 * (1.0 - up) * (1.0 - up) : 0.0);
}

void fragment() {
	float a = UV.x * TAU;
	float rise = state == 5 ? -2.6 : 3.4;        // water falls back, everything else climbs
	vec2 round_uv = vec2(cos(a) * 1.9 + seed, sin(a) * 1.9);
	float n = vnoise(vec2(round_uv.x * 2.0, up * 3.0 - TIME * rise + round_uv.y * 2.0)) * 0.6 + vnoise(vec2(round_uv.y * 5.0, up * 7.0 - TIME * rise * 1.6 + round_uv.x * 4.0)) * 0.4;
	float keep = n - mix(0.52, 0.30, solid) - 0.55 * smoothstep(0.45, 1.0, up);
	if (keep < 0.0) {
		discard;
	}
	vec3 c = mix(DARK_C[state], LIGHT_C[state], smoothstep(0.15, 0.17, keep));
	c = mix(c, DARK_C[state] * 0.55, 1.0 - smoothstep(0.015, 0.03, keep));
	if (state == 3 || state == 7) {
		c = mix(c, vec3(2.6, 2.2, 3.2), step(abs(vnoise(vec2(a * 2.0, up * 5.0) + floor(TIME * 15.0) * 2.7) - 0.5), 0.05));
	}
	ALBEDO = c * (FRONT_FACING ? 1.0 : 0.55);
}

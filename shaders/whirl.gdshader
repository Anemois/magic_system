shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// A tornado: torn bands of colour running up a funnel. Cut out, not blended, so
// it gets ink outlines like everything else. INSTANCE_CUSTOM: x spin, y how
// solid, z state, w seed.

#include "toon_light.gdshaderinc"

const vec3 LIGHT_C[8] = vec3[](vec3(0.45, 0.85, 1.6), vec3(2.2, 1.35, 0.30), vec3(0.95, 1.35, 1.45), vec3(1.8, 1.25, 2.6), vec3(1.05, 1.07, 1.2), vec3(0.6, 1.15, 1.5), vec3(2.6, 1.2, 2.1), vec3(1.0, 0.9, 1.9));
const vec3 DARK_C[8] = vec3[](vec3(0.035, 0.12, 0.75), vec3(1.25, 0.13, 0.012), vec3(0.09, 0.38, 0.72), vec3(0.30, 0.08, 0.95), vec3(0.30, 0.32, 0.5), vec3(0.02, 0.20, 0.58), vec3(1.1, 0.05, 0.6), vec3(0.10, 0.085, 0.34));

varying flat float spin;
varying flat float solid;
varying flat int state;
varying flat float seed;
varying float up;

void vertex() {
	spin = INSTANCE_CUSTOM.x;
	solid = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	up = VERTEX.y;
	float t = TIME * 2.4 + seed;
	float lean = up * up;
	VERTEX.x += sin(t + up * 3.2) * 0.20 * lean;
	VERTEX.z += cos(t * 0.8 + up * 2.7) * 0.20 * lean;
	VERTEX.xz *= 1.0 + 0.09 * sin(t * 3.0 + up * 11.0);
}

void fragment() {
	float turn = UV.x * TAU;
	float flow = turn + spin * TIME * 7.5 + up * 5.0 * sign(spin);
	vec2 around = vec2(cos(flow), sin(flow));
	float n = vnoise(vec2(around.x * 1.1 + 5.0, up * 6.0 - TIME * 1.6 + around.y * 1.1 + seed)) * 0.6
			+ vnoise(vec2(around.y * 2.4 + 9.0, up * 13.0 - TIME * 2.6 + around.x * 2.0)) * 0.4;
	float keep = n - mix(0.60, 0.43, solid) - 0.30 * smoothstep(0.72, 1.0, up) - 0.12 * smoothstep(0.1, 0.0, up);
	if (keep < 0.0) {
		discard;
	}
	vec3 c = mix(DARK_C[state], LIGHT_C[state], smoothstep(0.17, 0.185, keep));
	c = mix(c, DARK_C[state] * 0.55, 1.0 - smoothstep(0.02, 0.035, keep));
	ALBEDO = c * (FRONT_FACING ? 1.0 : 0.5);
}

shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Two threads of light that wind round the path of a spell. The mesh is flat: u
// runs along the path (+Z, away from travel), v across, UV2.x says which thread.
// INSTANCE_CUSTOM: x length in metres, y brightness, z state, w seed.

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

varying flat float power;
varying flat int state;
varying float along;
varying float across;
varying flat float seed;

vec3 path(float u, float which, float long, int s, float t) {
	float grow = smoothstep(0.0, 0.18, u) * (1.0 + 0.7 * u);
	float a = u * long * (s == 3 ? 6.5 : 3.6) - t * (s == 5 || s == 2 ? 5.0 : 11.0) + which * PI + seed;
	float r = grow;
	if (s == 3 || s == 7) {                      // jagged
		r *= 0.6 + 0.9 * vnoise(vec2(u * long * 7.0, floor(t * 18.0) * 3.0 + which * 9.0));
	}
	return vec3(cos(a) * r, sin(a) * r, u);
}

void vertex() {
	float long = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	vec3 p = path(along, UV2.x, long, state, TIME);
	vec3 q = path(along + 0.02, UV2.x, long, state, TIME);
	vec3 at = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 next = (MODEL_MATRIX * vec4(q, 1.0)).xyz;
	vec3 side = normalize(cross(next - at + vec3(0.0001), CAMERA_POSITION_WORLD - at));
	float thick = 0.045 * (1.0 - 0.75 * along) * length(MODEL_MATRIX[0].xyz) / 0.3;
	at += side * across * min(thick, 0.09);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(at, 1.0);
}

void fragment() {
	float fade = 1.0 - smoothstep(0.35, 1.0, along + 0.25 * vnoise(vec2(along * 9.0 - TIME * 6.0, seed)));
	vec3 c = mix(LIGHT_C[state] * 0.8, vec3(1.0) + LIGHT_C[state], step(abs(across), 0.35));
	ALBEDO = c * fade * power * step(abs(across), 0.92);
}

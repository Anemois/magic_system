shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Magic streaming out of the hands: a hot thread inside a churning tube. The tube
// runs along -Z from 0 to 1. INSTANCE_CUSTOM: x length in metres, y strength,
// z state, w seed.

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

varying flat float long;
varying flat float power;
varying flat int state;
varying flat float seed;
varying float along;

void vertex() {
	long = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	along = -VERTEX.z * long;
	float jag = state == 3 || state == 6 ? 0.55 : 0.2;
	float swell = vnoise(vec2(along * 1.6 - TIME * 16.0, seed)) * jag + 0.10 * sin(along * 5.0 - TIME * 30.0);
	VERTEX.xy *= (0.72 + swell) * mix(0.45, 1.0, smoothstep(0.0, 0.8, along));
	if (state == 3) {                            // lightning does not go straight
		float step_t = floor(TIME * 26.0) * 5.0;
		float pin = smoothstep(0.0, 1.0, along) * smoothstep(0.0, 1.0, long - along);
		VERTEX.x += (vnoise(vec2(along * 1.9, step_t + seed)) - 0.5) * 1.5 * pin;
		VERTEX.y += (vnoise(vec2(along * 1.9, step_t + seed + 40.0)) - 0.5) * 1.5 * pin;
	}
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float a = UV.x * TAU;
	float churn = vnoise(vec2(along * 2.2 - TIME * 22.0, sin(a) * 1.6 + seed)) * 0.6 + vnoise(vec2(along * 5.0 - TIME * 34.0, cos(a) * 2.6)) * 0.4;
	float heat = facing + (churn - 0.5) * 0.9 + (state == 3 ? 0.14 : 0.0);
	vec3 c = mix(DARK_C[state] * 1.2, LIGHT_C[state], smoothstep(0.52, 0.56, heat));
	c = mix(c, vec3(1.0) * 2.4 + LIGHT_C[state], smoothstep(0.92, 0.96, heat));
	if (state == 5 || state == 2) {
		c = mix(c, LIGHT_C[state] * 1.3, step(0.66, churn) * 0.8);
	}
	if (facing + churn * 0.35 < 0.30) {
		discard;
	}
	ALBEDO = c * power;
}

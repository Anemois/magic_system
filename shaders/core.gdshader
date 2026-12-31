shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The body of a spell: a round head that smears into a ragged tail. All spells
// share one draw call. INSTANCE_CUSTOM: x tail length in radii, y brightness,
// z state, w seed.

#include "toon_light.gdshaderinc"

const vec3 HOT[8] = vec3[](vec3(0.75, 0.93, 1.0), vec3(1.0, 0.89, 0.48), vec3(0.85, 1.0, 1.0), vec3(1.0, 0.93, 1.0), vec3(1.0, 1.0, 1.0), vec3(0.75, 1.0, 1.0), vec3(1.0, 0.95, 1.0), vec3(0.90, 0.80, 1.0));
const vec3 MID[8] = vec3[](vec3(0.073, 0.42, 1.0), vec3(1.0, 0.342, 0.013), vec3(0.24, 0.72, 0.95), vec3(0.62, 0.28, 1.0), vec3(0.55, 0.58, 0.75), vec3(0.05, 0.42, 0.82), vec3(1.0, 0.22, 0.60), vec3(0.20, 0.18, 0.46));
const vec3 EDGE[8] = vec3[](vec3(0.022, 0.055, 0.83), vec3(0.85, 0.024, 0.007), vec3(0.05, 0.26, 0.62), vec3(0.16, 0.035, 0.72), vec3(0.22, 0.24, 0.42), vec3(0.01, 0.12, 0.45), vec3(0.62, 0.02, 0.38), vec3(0.06, 0.05, 0.21));

varying float n_back;
varying vec3 obj;
varying flat float tail;
varying flat float power;
varying flat float seed;
varying flat int state;

void vertex() {
	tail = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	state = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 7);
	seed = INSTANCE_CUSTOM.w;
	float t = TIME + seed;
	// Local +Z points backwards, away from travel.
	n_back = clamp(VERTEX.z * 0.5 + 0.5, 0.0, 1.0);
	float swirl = atan(VERTEX.y, VERTEX.x);
	float lick = vnoise(vec2(swirl * 1.9 + 9.0, t * 5.0 - n_back * 2.0));
	float lick2 = vnoise(vec2(swirl * 3.8 + 3.0, t * 9.0 - n_back * 3.0));
	bool wild = state == 3 || state == 6;
	float jump = wild ? 0.55 : (state == 5 ? 0.15 : (state == 7 ? 0.5 : 0.24));
	float shake = (vnoise(VERTEX.xy * (wild ? 4.5 : 2.5) + t * (wild ? 17.0 : (state == 7 ? 2.0 : 6.0))) - 0.5) * jump;
	VERTEX *= 1.0 + shake;
	VERTEX.xy *= mix(1.0, 0.62, n_back * min(tail, 1.0));
	VERTEX.z += pow(n_back, 2.2) * tail * (0.35 + lick + 0.5 * lick2);
	obj = VERTEX;
	VERTEX *= mix(0.22, 1.0, smoothstep(0.5, 1.7, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // what circles you must not hide the fight
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = (TIME + seed) * 3.2;
	float churn = vnoise(obj.xy * 3.4 + vec2(0.0, obj.z * 2.0 - t)) * 0.6 + vnoise(obj.yz * 6.0 - t * 1.4) * 0.4;
	float heat = facing * 0.95 + (churn - 0.5) * 0.7 - n_back * 0.13 * min(tail, 1.6);
	heat -= state == 5 ? 0.24 : 0.0;
	heat += state == 3 ? -0.10 : (state == 7 ? step(0.80, fract(t * 0.37 + vnoise(obj.xy * 2.0))) * 0.6 : 0.0);   // storms flash
	vec3 c = mix(EDGE[state] * 1.25, MID[state] * 1.7, smoothstep(0.36, 0.39, heat));
	c = mix(c, HOT[state] * 2.5, smoothstep(0.70, 0.73, heat));
	if (state == 3) {                            // sparks crawl over it
		float jag = floor(TIME * 18.0) * 3.1 + seed;
		float vein = min(abs(vnoise(obj.xy * 3.0 + jag) - 0.5), abs(vnoise(obj.yz * 4.5 - jag) - 0.5));
		c = mix(c, vec3(2.4, 2.1, 3.2), 1.0 - smoothstep(0.02, 0.05, vein));
	}
	ALBEDO = c * power;
}

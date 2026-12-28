shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// The body of a fireball: a round head that smears into a ragged tail.

#include "toon_light.gdshaderinc"

uniform vec3 hot : source_color = vec3(1.0, 0.95, 0.72);
uniform vec3 mid : source_color = vec3(1.0, 0.62, 0.12);
uniform vec3 edge : source_color = vec3(0.93, 0.17, 0.08);

instance uniform float tail = 0.0;      // length of the tail, in radii
instance uniform float power = 1.0;     // brightness

varying float n_back;
varying vec3 obj;

void vertex() {
	// Local +Z points backwards, away from travel.
	n_back = clamp(VERTEX.z * 0.5 + 0.5, 0.0, 1.0);
	float swirl = atan(VERTEX.y, VERTEX.x);
	float lick = vnoise(vec2(swirl * 1.9 + 9.0, TIME * 5.0 - n_back * 2.0));
	float lick2 = vnoise(vec2(swirl * 3.8 + 3.0, TIME * 9.0 - n_back * 3.0));
	float shake = (vnoise(VERTEX.xy * 2.5 + TIME * 6.0) - 0.5) * 0.24;
	VERTEX *= 1.0 + shake;
	VERTEX.xy *= mix(1.0, 0.62, n_back * min(tail, 1.0));
	VERTEX.z += pow(n_back, 2.2) * tail * (0.35 + lick + 0.5 * lick2);
	obj = VERTEX;
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float t = TIME * 3.2;
	float churn = vnoise(obj.xy * 3.4 + vec2(0.0, obj.z * 2.0 - t)) * 0.6 + vnoise(obj.yz * 6.0 - t * 1.4) * 0.4;
	float heat = facing * 0.95 + (churn - 0.5) * 0.7 - n_back * 0.42 * min(tail, 1.6);
	vec3 c = mix(edge * 1.25, mid * 1.7, smoothstep(0.36, 0.39, heat));
	c = mix(c, hot * 2.5, smoothstep(0.70, 0.73, heat));
	ALBEDO = c * power;
}

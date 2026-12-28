// Shared cartoon lighting. Lights land in flat steps with thin soft edges,
// so a fireball paints rings of light that sweep across the room.

float steps_of(float v, float count) {
	float s = v * count;
	return (floor(s) + smoothstep(0.86, 1.0, fract(s))) / count;
}

vec3 toon_diffuse(vec3 n, vec3 l, float atten, bool directional, vec3 light_color) {
	float facing = dot(n, l);
	if (directional) {
		return light_color * smoothstep(0.02, 0.08, facing) * smoothstep(0.35, 0.6, atten) / PI;
	}
	float wrapped = clamp(facing * 0.75 + 0.25, 0.0, 1.0);
	float v = steps_of(sqrt(clamp(atten * wrapped, 0.0, 1.0)), 6.0);
	return light_color * v * v / PI;
}

float hash12(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x),
			mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

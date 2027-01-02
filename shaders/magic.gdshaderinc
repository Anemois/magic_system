// What all magic has in common. Needs toon_light.gdshaderinc before it.
// Every kind has four tones, by SpellBody.State: raw, fire, ice, bolt, steam, water,
// plasma, storm. HEART is only for the hottest spot, or everything turns white.
const vec3 HEART[8] = vec3[](vec3(1.5, 2.3, 3.0), vec3(3.0, 2.2, 1.0), vec3(1.9, 2.7, 3.0), vec3(2.9, 2.6, 3.5), vec3(1.7, 1.75, 1.9), vec3(1.5, 2.5, 2.8), vec3(3.4, 2.5, 3.1), vec3(2.5, 2.3, 3.3));
const vec3 BRIGHT[8] = vec3[](vec3(0.38, 1.00, 2.1), vec3(1.95, 0.80, 0.085), vec3(0.62, 1.45, 1.75), vec3(1.55, 0.90, 2.9), vec3(0.95, 0.98, 1.15), vec3(0.35, 1.20, 1.60), vec3(2.5, 0.85, 1.85), vec3(0.95, 0.70, 2.3));
const vec3 BODY[8] = vec3[](vec3(0.06, 0.34, 1.35), vec3(1.35, 0.235, 0.018), vec3(0.09, 0.55, 1.05), vec3(0.58, 0.20, 1.80), vec3(0.46, 0.49, 0.70), vec3(0.03, 0.42, 0.95), vec3(1.45, 0.10, 0.85), vec3(0.22, 0.15, 0.80));
const vec3 DEEP[8] = vec3[](vec3(0.012, 0.055, 0.50), vec3(0.50, 0.022, 0.012), vec3(0.012, 0.11, 0.46), vec3(0.11, 0.02, 0.52), vec3(0.16, 0.17, 0.33), vec3(0.008, 0.09, 0.38), vec3(0.46, 0.008, 0.36), vec3(0.045, 0.03, 0.22));

// White, then its colour, then deep, then gone. Everything that is thrown off cools so.
vec3 cooling(int s, float age) {
	vec3 c = mix(HEART[s] * 1.15, BRIGHT[s], smoothstep(0.02, 0.25, age));
	c = mix(c, BODY[s] * 1.1, smoothstep(0.42, 0.72, age));
	return mix(c, DEEP[s], smoothstep(0.75, 0.97, age));
}

// Three flat tones and the heart, with thin soft edges.
vec3 tones(int s, float heat, float a, float b, float c) {
	vec3 x = mix(DEEP[s], BODY[s], smoothstep(a, a + 0.03, heat));
	x = mix(x, BRIGHT[s], smoothstep(b, b + 0.03, heat));
	return mix(x, HEART[s], smoothstep(c, c + 0.04, heat));
}

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	return fract(p * (p + p));
}

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x), mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x), mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// A way in any direction, always the same one for the same number.
vec3 any_way(float s) {
	float y = hash11(s * 7.13 + 1.7) * 2.0 - 1.0;
	float a = hash11(s * 3.71 + 9.2) * TAU;
	return vec3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y));
}

bool zaps(int s) {
	return s == 3 || s == 6 || s == 7;
}

bool burns(int s) {
	return s == 1 || s == 6;
}

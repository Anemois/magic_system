// What magic did to the floor, and how far it climbs up whatever stands there.
// Needs toon_light.gdshaderinc. x burnt, y frost, z charge.

global uniform sampler2D scar_map : filter_linear, repeat_disable;

vec3 scars_at(vec2 xz) {
	return texture(scar_map, xz / vec2(27.0, 49.0) + 0.5).rgb;
}

// Changes the colour of a surface and returns the light it gives. `q` are metres
// along the surface, `gap` is how far it is to the next seam.
vec3 scarred(inout vec3 c, vec3 scar, vec2 q, float gap) {
	vec3 light = vec3(0.0);
	if (scar.x > 0.02) {
		float n = vnoise(q * 1.7) * 0.6 + vnoise(q * 5.3) * 0.4;
		float burnt = smoothstep(0.10, 0.22, scar.x - n * 0.30);
		c = mix(c, vec3(0.035, 0.022, 0.05), burnt * 0.92);
		float hot = smoothstep(0.42, 1.0, scar.x);
		float crack = 1.0 - smoothstep(0.02, 0.075, abs(vnoise(q * 2.6 + 9.0) - 0.5) + 0.12 * (1.0 - hot));
		crack = max(crack, 1.0 - smoothstep(0.0, 0.05, gap));
		float beat = 0.75 + 0.25 * sin(TIME * 3.0 + n * 14.0);
		light += (vec3(1.9, 0.34, 0.03) * crack * hot + vec3(1.2, 0.10, 0.01) * smoothstep(0.86, 1.0, scar.x) * step(0.4, n)) * burnt * beat * 1.4;
	}
	if (scar.y > 0.02) {
		float n = vnoise(q * 2.3 + 3.0) * 0.55 + vnoise(q * 7.0) * 0.45;
		float edge = scar.y - n * 0.62;
		float frost = smoothstep(0.05, 0.09, edge);
		float fern = 1.0 - smoothstep(0.03, 0.09, abs(vnoise(q * vec2(4.0, 9.0) + vnoise(q * 3.0) * 3.0) - 0.5));
		float line = frost * (1.0 - smoothstep(0.09, 0.15, edge));
		vec3 ice = mix(vec3(0.30, 0.52, 0.74), vec3(0.80, 0.93, 1.0), max(fern * 0.8, step(0.60, n)));
		c = mix(c, ice, frost * 0.86);
		float glint = step(0.985, hash12(floor(q * 26.0))) * step(0.5, fract(TIME * 0.7 + hash12(floor(q * 26.0) + 4.0) * 7.0));
		light += (vec3(0.10, 0.24, 0.34) * frost * (0.35 + 0.65 * fern) + vec3(0.35, 0.85, 1.1) * line * 0.7 + vec3(1.2, 1.5, 1.7) * glint * frost) * smoothstep(0.0, 0.6, scar.y);
	}
	if (scar.z > 0.02) {
		vec2 w = q * 2.1 + floor(TIME * 13.0) * 3.7;
		float vein = 1.0 - smoothstep(0.015, 0.05, abs(vnoise(w) - 0.5));
		vein = max(vein, (1.0 - smoothstep(0.0, 0.06, gap)) * step(0.45, vnoise(q * 0.8 + floor(TIME * 9.0) * 5.1)));
		light += vec3(1.1, 0.62, 2.6) * vein * smoothstep(0.05, 0.5, scar.z) * 1.5;
	}
	return light;
}

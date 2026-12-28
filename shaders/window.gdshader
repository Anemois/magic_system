shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, fog_disabled;
// Stained glass with a huge moon behind it.

#include "toon_light.gdshaderinc"

uniform float brightness = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float petal = floor((a / TAU + 0.5) * 12.0);
	float ring = r < 0.30 ? 0.0 : (r < 0.66 ? 1.0 : 2.0);
	float h = hash12(vec2(petal, ring) + 3.0);
	vec3 glass = mix(vec3(0.10, 0.34, 0.72), vec3(0.32, 0.16, 0.62), h);
	glass = mix(glass, vec3(0.05, 0.62, 0.70), step(0.72, h));
	glass = mix(glass, vec3(0.86, 0.50, 0.26), step(0.93, h) * step(0.5, ring));
	float moon = 1.0 - smoothstep(0.47, 0.475, length(p - vec2(0.10, -0.08)));
	float crater = step(0.66, vnoise(p * 6.0 + 4.0)) * moon;
	vec3 c = glass * (0.55 + 0.35 * vnoise(p * 3.0 + vec2(TIME * 0.03, 0.0)));
	c = mix(c, mix(vec3(0.80, 0.95, 1.0), glass * 1.8, 0.25) * 1.75, moon);
	c = mix(c, c * 0.78, crater);
	ALBEDO = c * brightness;
}

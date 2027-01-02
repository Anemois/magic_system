shader_type canvas_item;
// The edges of the screen show what is happening to you.

uniform float hurt = 0.0;
uniform float burn = 0.0;
uniform float frost = 0.0;
uniform float wet = 0.0;
uniform float fall = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = max(abs(p.x), abs(p.y));
	edge = mix(edge, length(p) * 0.75, 0.4);
	float border = min((1.0 - abs(p.x)) * 1.78, 1.0 - abs(p.y));      // how far it is to the edge, the same all round
	float n = noise(UV * vec2(16.0, 9.0) + vec2(0.0, TIME * 2.2));
	float ice = noise(UV * vec2(30.0, 17.0)) * 0.6 + noise(UV * vec2(70.0, 40.0)) * 0.4;
	float flame = (0.015 + 0.075 * n) * burn - border;      // how deep inside the flames, from their tips
	float rime = smoothstep(-0.01, 0.02, (0.01 + 0.11 * ice) * frost - border) * frost;
	float drip = smoothstep(-0.01, 0.03, 0.08 * noise(UV * vec2(40.0, 6.0) - vec2(0.0, TIME * 0.8)) * wet - border) * wet;
	float red = smoothstep(1.05 - 0.55 * hurt, 1.15, edge) * hurt;
	vec4 c = vec4(0.0);
	c = mix(c, vec4(0.15, 0.4, 0.95, 1.0), drip * 0.45);
	vec3 fire = mix(vec3(0.62, 0.05, 0.03), vec3(0.95, 0.28, 0.04), step(0.018, flame));
	fire = mix(fire, vec3(1.0, 0.68, 0.18), step(0.045, flame));
	c = mix(c, vec4(fire, 1.0), smoothstep(0.0, 0.006, flame) * (0.25 + 0.45 * burn));
	c = mix(c, vec4(0.75, 0.93, 1.0, 1.0), rime * 0.55);
	c = mix(c, vec4(0.95, 0.08, 0.06, 1.0), red * 0.7);
	COLOR = mix(c, vec4(0.09, 0.02, 0.09, 1.0), fall * 0.72);
}

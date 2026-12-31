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
	float n = noise(UV * vec2(16.0, 9.0) + vec2(0.0, TIME * 2.2));
	float ice = noise(UV * vec2(30.0, 17.0)) * 0.6 + noise(UV * vec2(70.0, 40.0)) * 0.4;
	float flame = smoothstep(0.98 - 0.26 * n * burn, 1.02 - 0.22 * n * burn, edge) * burn;
	float rime = smoothstep(0.98 - 0.32 * ice * frost, 1.03 - 0.26 * ice * frost, edge) * frost;
	float drip = smoothstep(0.93 - 0.2 * noise(UV * vec2(40.0, 6.0) - vec2(0.0, TIME * 0.8)), 1.02, edge) * wet;
	float red = smoothstep(1.05 - 0.55 * hurt, 1.15, edge) * hurt;
	vec4 c = vec4(0.0);
	c = mix(c, vec4(0.15, 0.4, 0.95, 1.0), drip * 0.45);
	c = mix(c, vec4(1.0, 0.45 + 0.3 * n, 0.12, 1.0), flame * 0.75);
	c = mix(c, vec4(0.75, 0.93, 1.0, 1.0), rime * 0.8);
	c = mix(c, vec4(0.95, 0.08, 0.06, 1.0), red * 0.7);
	COLOR = mix(c, vec4(0.09, 0.02, 0.09, 1.0), fall * 0.72);
}

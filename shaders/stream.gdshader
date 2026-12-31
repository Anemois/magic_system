shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// Mana drawn out of the floor and round a mage into their hands. It never stops
// while they hold something; how much shows is up to `strength`. The node stands at
// the hands. COLOR: luck.

instance uniform vec4 tint = vec4(0.5, 1.0, 2.0, 1.0);
instance uniform float strength = 0.0;
instance uniform float floor_y = -1.3;   // the floor, seen from the hands

varying flat float bright;

vec3 path(vec4 luck, float u, float wide) {
	float a = luck.z * TAU + u * (2.5 + 2.5 * luck.x) + luck.w * 9.0;
	float r = wide * (0.45 + 0.55 * luck.w) * pow(1.0 - u, 1.4);
	float y = mix(floor_y + 0.05 + 0.5 * luck.y * luck.y, 0.0, pow(u, 1.7));
	return vec3(cos(a) * r, y, sin(a) * r);
}

void vertex() {
	vec4 luck = COLOR;
	float u = fract(TIME * (0.45 + 0.55 * luck.x) * (0.8 + 0.7 * strength) + luck.y * 7.0);
	float wide = 1.3 + 2.4 * strength;
	vec3 hands = MODEL_MATRIX[3].xyz;
	vec3 p = hands + path(luck, u, wide);
	vec3 v = path(luck, min(u + 0.03, 1.0), wide) - path(luck, u, wide);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	float near = smoothstep(0.5, 2.4, length(eye));
	float s = step(luck.w * 0.98 + 0.02, strength * 1.05) * smoothstep(0.0, 0.15, u) * (1.0 - smoothstep(0.90, 1.0, u)) * near;
	vec3 side = normalize(cross(v + vec3(0.0001, 0.0, 0.0), eye));
	p += v * (VERTEX.y * 2.2) * s + side * VERTEX.x * 0.030 * s * (0.6 + 0.8 * luck.z);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
	bright = 0.35 + 0.65 * u;
}

void fragment() {
	ALBEDO = tint.rgb * bright;
}

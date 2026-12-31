shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Splinters of ice that fly, tumble, lie where they fall and melt. COLOR: luck,
// UV2: which way each one goes.

#include "toon_light.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 3.0;
instance uniform float force = 7.0;
instance uniform float seed = 0.0;
instance uniform float big = 1.0;

varying vec3 world_n;

mat3 turned(vec3 axis, float a) {
	float c = cos(a);
	float s = sin(a);
	mat3 m = mat3(vec3(0.0, axis.z, -axis.y), vec3(-axis.z, 0.0, axis.x), vec3(axis.y, -axis.x, 0.0));
	return mat3(1.0) * c + outerProduct(axis, axis) * (1.0 - c) + m * s;
}

void vertex() {
	vec4 luck = COLOR;
	float t = progress * seconds;
	float a = UV2.x * TAU + seed;
	float up = UV2.y;
	vec3 v = vec3(cos(a), 0.0, sin(a)) * force * (0.25 + 0.75 * luck.x) * sqrt(1.0 - up * up) + vec3(0.0, up * force * (0.5 + 0.6 * luck.y), 0.0);
	float start = max(MODEL_MATRIX[3].y, 0.05);
	float lands = (v.y + sqrt(v.y * v.y + 22.0 * start)) / 11.0;
	float fly = min(t, lands);
	float slide = max(t - lands, 0.0);
	vec3 p = MODEL_MATRIX[3].xyz + v * fly;
	p.y = max(start + v.y * fly - 5.5 * fly * fly, 0.04);
	p.xz += v.xz * 0.22 * (1.0 - exp(-slide * 5.0)) * 0.6;
	mat3 m = turned(normalize(vec3(luck.z - 0.5, luck.w, luck.y - 0.5) + 0.01), fly * (6.0 + 16.0 * luck.z) + luck.w * 6.0);
	float s = big * (0.45 + 0.9 * luck.w) * smoothstep(0.0, 0.02, progress) * (1.0 - smoothstep(0.55 + 0.4 * luck.x, 1.0, progress));
	s *= mix(0.12, 1.0, smoothstep(0.6, 3.0, distance(p, CAMERA_POSITION_WORLD)));
	p += m * VERTEX * s;
	world_n = m * NORMAL;
	NORMAL = (VIEW_MATRIX * vec4(world_n, 0.0)).xyz;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float lit = dot(normalize(world_n), normalize(vec3(0.35, 0.8, 0.45))) * 0.5 + 0.5;
	float band = floor(lit * 4.0) / 3.0;
	ALBEDO = mix(vec3(0.05, 0.24, 0.62), vec3(0.42, 0.86, 1.05), clamp(band, 0.0, 1.0)) + vec3(0.9, 1.1, 1.2) * smoothstep(0.90, 0.94, lit);
}

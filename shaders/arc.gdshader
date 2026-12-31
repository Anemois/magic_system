shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// One lightning stroke between two points. The strip runs from u = 0 to 1.

#include "toon_light.gdshaderinc"

instance uniform vec3 from = vec3(0.0);
instance uniform vec3 to = vec3(0.0, 1.0, 0.0);
instance uniform float progress = 0.0;
instance uniform float width = 0.1;
instance uniform float seed = 0.0;

varying float across;
varying float along;

vec3 point(float u) {
	vec3 dir = to - from;
	float len = length(dir);
	vec3 side = normalize(cross(dir, vec3(0.13, 1.0, 0.07)));
	vec3 up = normalize(cross(side, dir));
	float jag = floor(TIME * 24.0) * 7.0 + seed;
	float pin = sin(u * PI);
	float a = (vnoise(vec2(u * 9.0, jag)) - 0.5) * 0.9 + (vnoise(vec2(u * 23.0, jag + 3.0)) - 0.5) * 0.45;
	float b = (vnoise(vec2(u * 9.0, jag + 50.0)) - 0.5) * 0.9 + (vnoise(vec2(u * 23.0, jag + 70.0)) - 0.5) * 0.45;
	return from + dir * u + (side * a + up * b) * pin * min(0.42 * len, 1.5);
}

void vertex() {
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	vec3 p = point(along);
	vec3 d = point(min(along + 0.02, 1.0)) - point(max(along - 0.02, 0.0));
	vec3 side = normalize(cross(d + vec3(0.0001), CAMERA_POSITION_WORLD - p));
	float near = clamp(distance(p, CAMERA_POSITION_WORLD) / 4.5, 0.15, 1.0);      // not a wall of light in your eyes
	p += side * across * width * near * (1.0 - progress * 0.7);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	float cut = step(progress * 1.2 - 0.35, vnoise(vec2(along * 14.0, seed)));
	vec3 c = vec3(0.62, 0.34, 1.0) * 1.5 * step(d, 0.95) + vec3(1.0, 0.95, 1.0) * 3.0 * step(d, 0.38);
	ALBEDO = c * cut;
}

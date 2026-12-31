shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// Lightning with branches, in one mesh. UV: along and across. UV2.x: 0 for the main
// stroke, else which branch. UV2.y: where along the main stroke it leaves.

#include "toon_light.gdshaderinc"

instance uniform vec3 from = vec3(0.0);
instance uniform vec3 to = vec3(0.0, 1.0, 0.0);
instance uniform float progress = 0.0;
instance uniform float width = 0.1;
instance uniform float seed = 0.0;
instance uniform float forks = 1.0;      // 0 none, 1 all of them

varying float across;
varying float along;
varying flat float branch;

vec3 stroke(vec3 a, vec3 b, float u, float s, float wild) {
	vec3 dir = b - a;
	float len = length(dir);
	vec3 side = normalize(cross(dir, vec3(0.13, 1.0, 0.07)) + vec3(0.0001));
	vec3 up = normalize(cross(side, dir));
	float jag = floor(TIME * 22.0) * 7.0 + s;
	float pin = sin(u * PI);
	float x = (vnoise(vec2(u * 6.0, jag)) - 0.5) + (vnoise(vec2(u * 17.0, jag + 3.0)) - 0.5) * 0.55 + (vnoise(vec2(u * 41.0, jag + 5.0)) - 0.5) * 0.22;
	float y = (vnoise(vec2(u * 6.0, jag + 50.0)) - 0.5) + (vnoise(vec2(u * 17.0, jag + 70.0)) - 0.5) * 0.55 + (vnoise(vec2(u * 41.0, jag + 90.0)) - 0.5) * 0.22;
	return a + dir * u + (side * x + up * y) * pin * min(wild * len, 2.2);
}

vec3 point(float u, float leaves) {
	if (branch < 0.5) {
		return stroke(from, to, u, seed, 0.34);
	}
	float s = seed + branch * 13.7;
	float slow = s;
	vec3 start = stroke(from, to, leaves, seed, 0.34);
	float len = length(to - from);
	vec3 off = vec3(hash12(vec2(slow, 1.0)), hash12(vec2(slow, 2.0)), hash12(vec2(slow, 3.0))) - 0.5;
	vec3 end = start + (normalize(to - from) * 0.55 + normalize(off + 0.001) * 0.85) * len * (0.14 + 0.26 * hash12(vec2(slow, 4.0)));
	end.y = max(end.y, 0.03);
	vec3 p = stroke(start, end, u, s, 0.40);
	return mix(start, p, step(0.001, u));
}

void vertex() {
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	branch = UV2.x;
	vec3 p = point(along, UV2.y);
	vec3 d = point(min(along + 0.02, 1.0), UV2.y) - point(max(along - 0.02, 0.0), UV2.y);
	vec3 side = normalize(cross(d + vec3(0.0001), CAMERA_POSITION_WORLD - p));
	float near = clamp(distance(p, CAMERA_POSITION_WORLD) / 7.0, 0.06, 1.0);      // not a wall of light in your eyes
	float w = width * near * (branch < 0.5 ? 1.0 : 0.55 * (1.0 - along * 0.75) * step(branch / 9.0, forks));
	p += side * across * w * 3.2 * (1.0 - progress * 0.6);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	float flick = 0.55 + 0.45 * step(0.35, hash12(vec2(floor(TIME * 30.0), seed)));
	flick = progress < 0.18 ? 1.0 : flick;
	float cut = step(progress * 1.25 - 0.45, vnoise(vec2(along * 14.0, seed + branch)));
	float fade = 1.0 - smoothstep(0.35, 1.0, progress);
	vec3 c = vec3(0.42, 0.20, 1.0) * exp(-d * d * 6.0) * 0.75 * (1.0 - d);
	c += vec3(0.75, 0.45, 1.0) * 1.7 * step(d, 0.26) * cut + vec3(1.0, 0.95, 1.0) * 4.0 * step(d, 0.11) * cut;
	ALBEDO = c * flick * (0.35 + 0.65 * fade);
}

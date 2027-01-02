shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Lightning with branches, in one mesh. It strikes, flickers once in a new place, and
// leaves a thin violet thread in the air that falls apart. UV: along and across. UV2.x: 0
// for the main stroke, 10 for the light round it, else which branch. UV2.y: where along
// the main stroke it leaves.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform vec3 from = vec3(0.0);
instance uniform vec3 to = vec3(0.0, 1.0, 0.0);
instance uniform float progress = 0.0;
instance uniform float width = 0.1;
instance uniform float seed = 0.0;
instance uniform float forks = 1.0;      // 0 none, 1 all of them

varying float across;
varying float along;
varying flat float branch;
varying flat float fresh;

vec3 stroke(vec3 a, vec3 b, float u, float s, float wild) {
	vec3 dir = b - a;
	float len = length(dir);
	vec3 side = normalize(cross(dir, vec3(0.13, 1.0, 0.07)) + vec3(0.0001));
	vec3 up = normalize(cross(side, dir));
	float pin = sin(u * PI);
	float x = (vnoise(vec2(u * 5.0, s)) - 0.5) + (vnoise(vec2(u * 15.0, s + 3.0)) - 0.5) * 0.55 + (vnoise(vec2(u * 38.0, s + 5.0)) - 0.5) * 0.24;
	float y = (vnoise(vec2(u * 5.0, s + 50.0)) - 0.5) + (vnoise(vec2(u * 15.0, s + 70.0)) - 0.5) * 0.55 + (vnoise(vec2(u * 38.0, s + 90.0)) - 0.5) * 0.24;
	return a + dir * u + (side * x + up * y) * pin * min(wild * len, 2.2);
}

vec3 point(float u, float leaves, float s) {
	if (branch < 0.5 || branch > 9.5) {
		return stroke(from, to, u, s, 0.34);
	}
	float k = s + branch * 13.7;
	vec3 start = stroke(from, to, leaves, s, 0.34);
	float len = length(to - from);
	vec3 end = start + (normalize(to - from) * 0.60 + any_way(k) * 0.80) * len * (0.14 + 0.26 * hash11(k + 4.0));
	end.y = max(end.y, 0.03);
	return mix(start, stroke(start, end, u, k, 0.40), step(0.001, u));
}

void vertex() {
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	branch = UV2.x;
	float strike = step(0.22, progress);
	float s = seed + strike * 9.0;
	float since = progress < 0.22 ? progress / 0.22 : (progress - 0.22) / 0.78;
	fresh = progress < 0.22 ? 1.0 - 0.7 * smoothstep(0.35, 1.0, since) : 0.85 * (1.0 - smoothstep(0.0, 0.42, since));
	vec3 p = point(along, UV2.y, s);
	vec3 d = point(min(along + 0.02, 1.0), UV2.y, s) - point(max(along - 0.02, 0.0), UV2.y, s);
	vec3 side = normalize(cross(d + vec3(0.0001), CAMERA_POSITION_WORLD - p));
	float near = clamp(distance(p, CAMERA_POSITION_WORLD) / 7.0, 0.06, 1.0);      // not a wall of light in your eyes
	near *= mix(0.15, 1.0, smoothstep(0.5, 3.2, distance(p, CAMERA_POSITION_WORLD)));      // struck yourself, you must still see
	float w = width * near;
	if (branch > 9.5) {
		w *= 7.0 * fresh;
	} else if (branch < 0.5) {
		w *= (1.35 - 0.75 * along) * mix(0.35, 1.25, fresh) * (0.75 + 0.5 * vnoise(vec2(along * 9.0, s)));
	} else {
		w *= 0.62 * (1.0 - along) * step(branch / 9.0, forks) * mix(0.3, 1.0, fresh);
	}
	p += side * across * w;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	vec3 c;
	if (branch > 9.5) {
		c = BODY[3] * exp(-d * d * 5.0) * (1.0 - d) * 0.45 * fresh;
	} else {
		c = mix(BODY[3], mix(BODY[3] * 1.3, HEART[3] * 1.2, smoothstep(0.10, 0.40, fresh)), step(d, 0.50));
		float gone = step(smoothstep(0.35, 1.0, progress) * 1.2 - 0.15, vnoise(vec2(along * 26.0, seed + branch)));      // the thread falls apart
		c *= gone * mix(0.55 * (1.0 - smoothstep(0.5, 1.0, progress)), 1.0, smoothstep(0.0, 0.2, fresh));
	}
	ALBEDO = c;
}

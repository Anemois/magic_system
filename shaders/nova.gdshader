shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Lightning that goes off: strokes from one point in every direction, each with a branch.
// They strike three times in different places, and what they leave glows on for a moment.
// UV: along and across. UV2: which stroke 0 to 1, and 1 for a branch.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seconds = 0.4;
instance uniform float seed = 0.0;

const float PULL = 0.045;

varying float across;
varying float along;
varying flat float fresh;

vec3 stroke(float u, float k, float reach) {
	vec3 a = any_way(k);
	a.y = a.y * 0.75 + 0.12;
	vec3 b = any_way(k + 5.1);
	vec3 jag = vec3(vnoise(vec2(u * 6.0, k)), vnoise(vec2(u * 6.0, k + 31.0)), vnoise(vec2(u * 6.0, k + 67.0))) - 0.5;
	jag += (vec3(vnoise(vec2(u * 17.0, k)), vnoise(vec2(u * 17.0, k + 31.0)), vnoise(vec2(u * 17.0, k + 67.0))) - 0.5) * 0.45;
	return a * u * reach + (b * 0.35 * u + jag * 0.75) * reach * u;
}

vec3 place(float u, float k, float reach, bool branch) {
	if (!branch) {
		return stroke(u, k, reach);
	}
	float leaves = 0.25 + 0.45 * hash11(k + 1.0);
	return stroke(leaves, k, reach) + stroke(u, k + 50.0, reach * 0.42);
}

void vertex() {
	float t = progress * seconds;
	float id = UV2.x;
	bool branch = UV2.y > 0.5;
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	float since = max(t - PULL, 0.0);
	float strike = floor(since / 0.075);
	strike = min(strike, 2.0);
	float k = id * 47.0 + seed + strike * 13.3;
	float reach = (0.65 + 0.55 * hash11(k + 2.0)) * (0.80 + 0.12 * strike);
	float shown = step(hash11(k + 6.0), 1.0 - 0.30 * strike) * step(PULL, t);
	float local = since - strike * 0.075;
	fresh = 1.0 - smoothstep(0.0, 0.16 + 0.10 * hash11(k + 8.0), local);
	float out_ = smoothstep(0.0, 0.022, local);
	vec3 centre = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 p = centre + place(along * out_, k, reach, branch) * size;
	vec3 q = centre + place(along * out_ + 0.03, k, reach, branch) * size;
	p.y = max(p.y, 0.03);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	vec3 side = normalize(cross(q - p + vec3(0.0001), eye));
	float w = (branch ? 0.050 : 0.085) * pow(1.0 - along, 0.8) * (0.35 + 0.65 * fresh) * clamp(length(eye) / 6.0, 0.08, 1.0) * mix(0.12, 1.0, smoothstep(0.5, 3.2, length(eye)));
	p += side * across * w * shown * (0.6 + 0.4 * size);
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	float d = abs(across);
	vec3 c = mix(BODY[3], mix(BRIGHT[3], HEART[3], smoothstep(0.3, 0.6, fresh)), step(d, 0.45));
	ALBEDO = c * fresh * fresh;
}

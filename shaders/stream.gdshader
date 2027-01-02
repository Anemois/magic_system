shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A strong spell draws mana to itself: a few long threads that wind in from round the
// mage's hands. The node stands at the hands. UV: along and across. UV2.x: which thread.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

instance uniform float strength = 0.0;
instance uniform float magic = 0.0;

varying float along;
varying float across;
varying float shine;

vec3 path(float u, float k) {                // 0 far out, 1 in the hands
	float a = k * 2.4 + u * (1.6 + 1.2 * hash11(k)) + TIME * 0.25;
	float r = (0.9 + 0.8 * strength) * (0.55 + 0.45 * hash11(k + 1.0)) * pow(1.0 - u, 1.3);
	float y = (hash11(k + 2.0) * 1.5 - 0.9) * pow(1.0 - u, 1.6);
	return vec3(cos(a) * r, y, sin(a) * r);
}

void vertex() {
	float k = UV2.x * 12.0 + 1.0;
	along = UV.x;
	across = UV.y * 2.0 - 1.0;
	vec3 hands = MODEL_MATRIX[3].xyz;
	vec3 p = hands + path(along, k);
	vec3 q = hands + path(along + 0.03, k);
	vec3 eye = CAMERA_POSITION_WORLD - p;
	vec3 side = normalize(cross(q - p + vec3(0.0001, 0.0, 0.0), eye));
	float run = fract(TIME * (0.55 + 0.5 * hash11(k + 3.0)) + hash11(k + 4.0));      // a gleam that runs inwards
	shine = smoothstep(0.32, 0.0, abs(along - run * 1.4 + 0.2)) * step(UV2.x, strength) * smoothstep(1.0, 0.85, along);
	p += side * across * 0.013 * shine * smoothstep(0.5, 1.4, length(eye));
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p, 1.0);
}

void fragment() {
	int s = clamp(int(magic + 0.5), 0, 7);
	ALBEDO = mix(BODY[s], BRIGHT[s], step(abs(across), 0.5)) * shine * 0.8;
}

shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// Magic that shoots up from where something went off: a pillar of flame, a ring of
// fire running outwards, or a crown of water. An open tube, eaten away by noise.

#include "toon_light.gdshaderinc"
#include "state_colors.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seed = 0.0;
instance uniform float kind = 0.0;       // 0 pillar, 1 ring, 2 crown
instance uniform float magic = 1.0;      // SpellBody.State

varying float up;
varying float near;

void vertex() {
	up = VERTEX.y;
	float a = UV.x * TAU;
	float out_ = 1.0 - pow(1.0 - progress, 3.0);
	float r;
	float h;
	if (kind < 0.5) {
		r = (0.30 + 0.55 * out_) * (1.0 - 0.85 * up + 0.55 * up * up * out_) * (1.0 + 0.22 * sin(a * 3.0 + up * 5.0 - TIME * 9.0 + seed));
		h = up * (0.25 + 0.95 * out_) * (0.45 + 0.75 * vnoise(vec2(cos(a) * 2.2 + seed, sin(a) * 2.2 + TIME * 3.0))) + progress * 0.25 * up;
		a += up * 1.8 + progress * 1.4;
	} else if (kind < 1.5) {
		r = 0.15 + 0.95 * out_ + 0.22 * up * out_;
		h = up * (0.20 + 0.55 * sin(min(progress * 1.6, 1.0) * PI)) * (0.7 + 0.5 * vnoise(vec2(a * 3.0 + seed, TIME * 6.0)));
	} else {
		r = 0.25 + 0.55 * out_ + 0.55 * up * out_;
		h = up * sin(progress * PI) * (0.65 + 0.55 * abs(sin(a * 4.5 + seed)));
	}
	VERTEX = vec3(cos(a) * r, h, sin(a) * r);
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	near = smoothstep(0.6, 2.6, distance(at, CAMERA_POSITION_WORLD));
}

void fragment() {
	int s = clamp(int(magic + 0.5), 0, 7);
	float a = UV.x * TAU;
	float rise = kind > 1.5 ? 1.5 : 4.5;
	float n = vnoise(vec2(cos(a) * 3.0 + seed, up * 3.4 - TIME * rise + sin(a) * 3.0)) * 0.6 + vnoise(vec2(sin(a) * 7.0, up * 8.0 - TIME * rise * 1.6 + cos(a) * 6.0)) * 0.4;
	float keep = n + 0.30 - 0.62 * up - 0.95 * smoothstep(0.25, 1.0, progress) - (1.0 - near);
	if (keep < 0.06) {
		discard;
	}
	vec3 c = mix(DARK_C[s] * 1.15, LIGHT_C[s] * vec3(0.95, 0.62, 0.7), smoothstep(0.17, 0.20, keep));
	c = mix(c, LIGHT_C[s] * 1.15, smoothstep(0.36, 0.39, keep));
	c = mix(c, LIGHT_C[s] * 1.3 + 0.5, smoothstep(0.62, 0.66, keep));
	ALBEDO = c * (FRONT_FACING ? 1.0 : 0.7);
}

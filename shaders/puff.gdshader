shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Hard-edged billboards for flames, smoke, frost and steam. They are eaten away
// by noise as they age instead of fading, which keeps the drawn look.
// INSTANCE_CUSTOM: x angle, y age, z which look, w seed.

#include "toon_light.gdshaderinc"

const int FLAME = 0;
const int SMOKE = 1;

const vec3 INNER[9] = vec3[](vec3(2.10, 1.48, 0.33), vec3(0.15, 0.10, 0.34), vec3(0.75, 1.10, 1.15), vec3(1.05, 1.05, 1.15), vec3(0.55, 1.15, 2.0), vec3(1.9, 1.35, 2.6), vec3(0.55, 1.1, 1.5), vec3(2.6, 1.8, 2.5), vec3(0.21, 0.15, 0.58));
const vec3 OUTER[9] = vec3[](vec3(1.35, 0.14, 0.008), vec3(0.030, 0.018, 0.095), vec3(0.10, 0.36, 0.55), vec3(0.42, 0.44, 0.60), vec3(0.05, 0.18, 1.1), vec3(0.42, 0.12, 1.2), vec3(0.03, 0.22, 0.58), vec3(1.5, 0.09, 0.72), vec3(0.022, 0.016, 0.085));
const float POINTED[9] = float[](0.8, 0.0, 0.0, 0.0, 0.35, 0.5, 0.0, 0.8, 0.0);
const float OPACITY[9] = float[](1.0, 0.92, 0.55, 0.62, 0.8, 0.9, 0.8, 1.0, 0.92);
const float RISE[9] = float[](2.0, 0.5, 0.4, 0.9, 1.2, 3.0, 0.3, 3.0, 0.6);

varying float age;
varying float seed;
varying flat int look;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	look = clamp(int(INSTANCE_CUSTOM.z + 0.5), 0, 8);
	seed = INSTANCE_CUSTOM.w;
	float size = length(MODEL_MATRIX[0].xyz);
	size *= mix(0.18, 1.0, smoothstep(0.5, 3.2, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // a blast in your face must not hide the fight
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 spin = mat4(vec4(cos(a), -sin(a), 0, 0), vec4(sin(a), cos(a), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m * spin * mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	float pointed = POINTED[look];
	float rise = RISE[look];
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float top = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
	float width = mix(1.0, 1.15 - top * 0.95, pointed);
	vec2 q = vec2(p.x / max(width, 0.05), p.y * mix(1.0, 0.92, pointed));
	float body = 1.0 - length(q);
	float n = vnoise(p * 2.3 + vec2(seed, seed * 0.7 - TIME * rise)) * 0.65
			+ vnoise(p * 5.1 + vec2(-seed, -TIME * rise * 1.7)) * 0.35;
	float shape = body + (n - 0.5) * 0.85 - age * age * 0.95;
	float aa = fwidth(shape) + 0.02;
	float mask = smoothstep(0.12, 0.12 + aa, shape);
	float core = smoothstep(0.42, 0.42 + aa, shape - age * 0.25);
	vec3 c = mix(OUTER[look], INNER[look], core) * COLOR.rgb;
	if (look == SMOKE) {
		vec3 lit = mix(vec3(3.4, 1.5, 0.75), vec3(1.25, 0.85, 0.95), smoothstep(0.0, 0.22, age));
		c *= mix(lit, vec3(0.75, 0.8, 1.05), smoothstep(0.22, 1.0, age));
	}
	ALBEDO = c;
	ALPHA = mask * OPACITY[look] * COLOR.a;
}

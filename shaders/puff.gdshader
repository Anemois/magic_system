shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// Small flames on whoever burns, and thin wisps that you can see through. Nothing big or
// solid: that would hide the fight. They are eaten away by noise as they age.
// INSTANCE_CUSTOM: x angle, y age, z 0 flame or 1 wisp, w seed.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying float age;
varying float seed;
varying flat float wisp;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	wisp = INSTANCE_CUSTOM.z;
	seed = INSTANCE_CUSTOM.w;
	float size = length(MODEL_MATRIX[0].xyz);
	size *= mix(0.18, 1.0, smoothstep(0.5, 3.2, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // not before your eyes
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 spin = mat4(vec4(cos(a), -sin(a), 0, 0), vec4(sin(a), cos(a), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m * spin * mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	p.y = -p.y;
	float rise = mix(2.0, 0.6, wisp);
	float n = vnoise(p * 2.3 + vec2(seed, seed * 0.7 - TIME * rise)) * 0.65 + vnoise(p * 5.1 + vec2(-seed, -TIME * rise * 1.7)) * 0.35;
	if (wisp > 0.5) {
		float shape = 0.85 - length(p) + (n - 0.5) * 1.6 - age * 0.8;
		ALBEDO = vec3(0.60, 0.62, 0.85) * COLOR.rgb;
		ALPHA = smoothstep(0.0, 0.35, shape) * 0.22 * COLOR.a * (1.0 - age);
	} else {
		float top = clamp(p.y * 0.5 + 0.5, 0.0, 1.0);
		vec2 q = vec2(p.x / max(1.15 - top * 0.95, 0.05), p.y * 0.92);
		float shape = 1.0 - length(q) + (n - 0.5) * 0.85 - age * age * 0.95;
		ALBEDO = tones(1, shape - age * 0.2, 0.10, 0.36, 0.72) * COLOR.rgb;
		ALPHA = smoothstep(0.12, 0.15, shape);
	}
}

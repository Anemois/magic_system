shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Hard-edged billboard used for flames and smoke. It is eaten away by noise as
// it ages instead of fading, which keeps the drawn look and is cheap to blend.

#include "toon_light.gdshaderinc"

uniform vec3 inner : source_color = vec3(1.0, 0.86, 0.42);
uniform vec3 outer : source_color = vec3(1.0, 0.36, 0.07);
uniform float inner_boost = 2.1;
uniform float outer_boost = 1.35;
uniform float pointed = 0.8;            // 1 flame, 0 round puff
uniform float opacity = 1.0;
uniform float rise = 2.0;

varying float age;
varying float seed;

void vertex() {
	float a = INSTANCE_CUSTOM.x;
	age = INSTANCE_CUSTOM.y;
	seed = float(INSTANCE_ID % 97) * 3.71;
	float size = length(MODEL_MATRIX[0].xyz);
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	mat4 spin = mat4(vec4(cos(a), -sin(a), 0, 0), vec4(sin(a), cos(a), 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m * spin * mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
}

void fragment() {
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
	ALBEDO = mix(outer * outer_boost, inner * inner_boost, core) * COLOR.rgb;
	ALPHA = mask * opacity * COLOR.a;
}

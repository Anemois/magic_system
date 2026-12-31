shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
// The first instant of an explosion: a jagged comic-book star.

#include "toon_light.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seed = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.50, 0.10, 1.0);

void vertex() {
	float size = length(MODEL_MATRIX[0].xyz);
	size *= mix(0.15, 1.0, smoothstep(0.6, 4.0, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // a blast in your face must not hide the fight
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * size, INV_VIEW_MATRIX[1] * size, INV_VIEW_MATRIX[2] * size, MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float a = atan(p.y, p.x) / TAU * 13.0 + seed;
	float spike = pow(abs(fract(a) - 0.5) * 2.0, 1.6) * mix(0.45, 1.0, hash12(vec2(floor(a), seed)));
	float reach = (0.30 + 0.70 * spike) * (1.0 - progress * 0.55);
	float r = length(p);
	float outer = step(r, reach);
	float inner = step(r, reach * 0.62);
	float hole = step(progress * 0.75 - 0.2, r);
	ALBEDO = (tint.rgb * outer * 2.2 + mix(tint.rgb, vec3(1.0, 0.95, 0.85), 0.8) * inner * 4.0) * hole;
}

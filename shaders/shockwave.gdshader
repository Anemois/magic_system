shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;

#include "toon_light.gdshaderinc"

instance uniform vec4 tint : source_color = vec4(1.0, 0.55, 0.18, 1.0);
instance uniform float progress = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float front = 0.98 * (1.0 - pow(1.0 - progress, 3.0));
	float thick = 0.34 * (1.0 - progress);
	float n = vnoise(vec2(a * 4.5, progress * 6.0)) * 0.7 + vnoise(vec2(a * 11.0, 3.0)) * 0.3;
	float band = smoothstep(front - thick * (0.4 + n), front - thick * (0.4 + n) + 0.03, r) * (1.0 - smoothstep(front - 0.02, front, r));
	band *= step(progress * 1.05, 0.35 + n * 0.75);
	ALBEDO = tint.rgb * band * 3.2;
}

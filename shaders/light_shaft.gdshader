shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled, fog_disabled;
// A flat sheet that stands in for volumetric light.

#include "toon_light.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.35, 0.62, 1.0);
uniform float strength = 0.10;
uniform float seed = 0.0;

void fragment() {
	float side = smoothstep(0.0, 0.28, UV.x) * (1.0 - smoothstep(0.72, 1.0, UV.x));
	float along = smoothstep(0.0, 0.10, UV.y) * (1.0 - smoothstep(0.35, 1.0, UV.y));
	float bands = 0.55 + 0.45 * vnoise(vec2(UV.x * 7.0 + seed * 9.0 + TIME * 0.05, seed));
	ALBEDO = tint * side * along * bands * strength;
}

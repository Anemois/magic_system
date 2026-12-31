shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Ice: flat facets that catch an invented light, with bright edges.

#include "toon_light.gdshaderinc"

varying vec3 world_n;
varying flat float power;

void vertex() {
	world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	power = INSTANCE_CUSTOM.y;
	VERTEX *= mix(0.22, 1.0, smoothstep(0.5, 1.7, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // not in your eyes
}

void fragment() {
	float lit = dot(world_n, normalize(vec3(0.35, 0.8, 0.45))) * 0.5 + 0.5;
	float band = floor(lit * 4.0) / 3.0;
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	vec3 c = mix(vec3(0.03, 0.16, 0.52), vec3(0.20, 0.66, 0.95), clamp(band, 0.0, 1.0));
	c = mix(c, vec3(0.85, 1.0, 1.0) * 1.7, smoothstep(0.92, 0.96, lit) + 0.6 * smoothstep(0.72, 0.78, edge));
	ALBEDO = c * power;
}

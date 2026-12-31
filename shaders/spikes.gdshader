shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Ice that shoots up out of the floor, stands for a while and sinks away. UV.x says
// how late each spike comes, UV.y how high up it is, UV2 where its foot is.

#include "toon_light.gdshaderinc"

instance uniform float progress = 0.0;
instance uniform float seed = 0.0;

varying vec3 world_n;
varying float up;

void vertex() {
	float late = UV.x * 0.05;
	float k = smoothstep(late, late + 0.022, progress);
	k += 0.35 * sin(clamp((progress - late) / 0.05, 0.0, 1.0) * PI) * k;
	k *= 1.0 - smoothstep(0.72 + UV.x * 0.15, 0.98, progress);
	vec3 foot = vec3(UV2.x, 0.0, UV2.y);
	VERTEX = foot + (VERTEX - foot) * vec3(mix(0.4, 1.0, k), k, mix(0.4, 1.0, k)) - vec3(0.0, 0.25 * (1.0 - min(k, 1.0)), 0.0);
	up = UV.y;
	world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	float lit = dot(world_n, normalize(vec3(0.35, 0.6, 0.55))) * 0.5 + 0.5;
	float band = floor(lit * 4.0) / 3.0;
	vec3 c = mix(vec3(0.03, 0.17, 0.52), vec3(0.24, 0.70, 0.96), clamp(band, 0.0, 1.0));
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	c = mix(c, vec3(0.85, 1.0, 1.0) * 1.5, smoothstep(0.90, 0.94, lit) + 0.55 * smoothstep(0.74, 0.80, edge));
	c = mix(c, vec3(0.75, 0.92, 1.0), 0.55 * smoothstep(0.75, 1.0, up));
	c += vec3(0.25, 0.9, 1.3) * (1.0 - smoothstep(0.0, 0.22, progress)) * (1.0 - up) * 1.2;      // light from below while it is new
	ALBEDO = c;
}

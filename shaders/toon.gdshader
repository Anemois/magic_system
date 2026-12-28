shader_type spatial;
render_mode cull_back;
// Main material. Albedo comes from vertex colour; vertex alpha is how much it glows.

#include "toon_light.gdshaderinc"

uniform vec3 sky_tint : source_color = vec3(0.42, 0.44, 0.74);
uniform vec3 ground_tint : source_color = vec3(0.16, 0.08, 0.26);
uniform float fill = 0.30;
uniform float rim = 0.5;
uniform float glow_boost = 3.0;

instance uniform vec4 flash : source_color = vec4(1.0, 0.5, 0.2, 0.0);

void fragment() {
	vec3 world_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 ambient = mix(ground_tint, sky_tint, steps_of(world_n.y * 0.5 + 0.5, 3.0));
	EMISSION = COLOR.rgb * ambient * fill + COLOR.rgb * COLOR.a * glow_boost + flash.rgb * flash.a;
}

void light() {
	DIFFUSE_LIGHT += toon_diffuse(NORMAL, LIGHT, ATTENUATION, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float catch_light = smoothstep(0.62, 0.7, edge) * smoothstep(-0.1, 0.35, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * catch_light * ATTENUATION * rim / PI;
}

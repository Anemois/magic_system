shader_type spatial;
render_mode cull_disabled;
// Banners, cloak hems and the scarf. Vertex colour alpha says how freely a point moves.

#include "toon_light.gdshaderinc"

uniform vec3 sky_tint : source_color = vec3(0.42, 0.44, 0.74);
uniform float fill = 0.42;
uniform float speed = 1.6;
uniform float amount = 0.10;
uniform float rim = 0.7;

global uniform vec4 blast_wind;          // xyz where, w strength

instance uniform vec4 flash : source_color = vec4(1.0, 0.5, 0.2, 0.0);
instance uniform vec4 dye : source_color = vec4(0.6, 0.1, 0.1, 0.0);     // colours a mage's clothes

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float free = COLOR.a;
	vec3 push = w - blast_wind.xyz;
	float gust = blast_wind.w * exp(-dot(push, push) * 0.015);
	vec3 sway = vec3(sin(TIME * speed + w.y * 1.7 + w.z), 0.0, cos(TIME * speed * 0.8 + w.y * 2.1 + w.x)) * amount;
	sway += normalize(push + vec3(0.0, 0.001, 0.0)) * gust * (0.6 + 0.4 * sin(TIME * 23.0 + w.y * 6.0));
	VERTEX += (inverse(MODEL_MATRIX) * vec4(sway * free * free, 0.0)).xyz;
}

void fragment() {
	vec3 c = mix(COLOR.rgb, dye.rgb * (0.25 + 1.6 * dot(COLOR.rgb, vec3(0.3, 0.5, 0.2))), dye.a);
	ALBEDO = c;
	SPECULAR = 0.0;
	EMISSION = c * sky_tint * fill + flash.rgb * flash.a;
}

void light() {
	DIFFUSE_LIGHT += toon_diffuse(NORMAL, LIGHT, ATTENUATION, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.62, 0.7, edge) * smoothstep(-0.1, 0.35, dot(NORMAL, LIGHT)) * ATTENUATION * rim / PI;
}

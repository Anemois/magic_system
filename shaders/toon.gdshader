shader_type spatial;
render_mode cull_back;
// Main material. Albedo comes from vertex colour; vertex alpha is how much it glows.

#include "toon_light.gdshaderinc"
#include "scars.gdshaderinc"
#include "air_glow.gdshaderinc"

uniform vec3 sky_tint : source_color = vec3(0.42, 0.44, 0.74);
uniform vec3 ground_tint : source_color = vec3(0.16, 0.08, 0.26);
uniform float fill = 0.30;
uniform float rim = 0.5;
uniform float glow_boost = 3.0;

global uniform vec4 open_view;           // xz the mage, w 1 when the camera is up high, y the same for columns

instance uniform vec4 flash : source_color = vec4(1.0, 0.5, 0.2, 0.0);
instance uniform vec4 dye : source_color = vec4(0.6, 0.1, 0.1, 0.0);     // colours a mage's clothes

// From up high the hall makes way: UV.x says how (HallPlan.Part), UV2 where a
// column stands. Shadows stay as they were, so the light does not jump.
varying vec3 world_pos;

void vertex() {
	int part = int(UV.x + 0.5);
	if (part > 0 && open_view.y > 0.0 && !IN_SHADOW_PASS) {
		if (part == 1) {
			VERTEX.y += 9.0 * open_view.w;
		} else if (part == 2) {
			vec2 eye = CAMERA_POSITION_WORLD.xz;
			vec2 way = open_view.xz - eye;
			float t = clamp(dot(UV2 - eye, way) / max(dot(way, way), 0.01), 0.0, 1.0);
			float gap = distance(UV2, eye + way * t);
			float wide = mix(3.6, 1.5, t);        // things close to the camera cover more
			float sink = (1.0 - smoothstep(wide, wide + 0.9, gap)) * open_view.y;
			VERTEX.y = min(VERTEX.y, mix(9.6, 1.1, sink));
		} else {
			VERTEX.x = sign(VERTEX.x) * mix(abs(VERTEX.x), 12.75, open_view.w);
		}
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 world_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 c = mix(COLOR.rgb, dye.rgb * (0.25 + 1.6 * dot(COLOR.rgb, vec3(0.3, 0.5, 0.2))), dye.a * (1.0 - COLOR.a));
	vec3 glow = c * 2.2 * air_from_below(world_pos, world_n);
	if (world_pos.y < 4.5) {                 // what lies on the floor climbs up from there
		vec3 scar = scars_at(world_pos.xz + world_n.xz * 0.35);
		if (scar.x + scar.y + scar.z > 0.02) {
			vec2 q = vec2(abs(world_n.x) > abs(world_n.z) ? world_pos.z : world_pos.x, world_pos.y);
			glow += scarred(c, max(scar - world_pos.y * vec3(0.55, 0.26, 0.24), 0.0), q, 1.0);
		}
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 ambient = mix(ground_tint, sky_tint, steps_of(world_n.y * 0.5 + 0.5, 3.0));
	EMISSION = c * ambient * fill + COLOR.rgb * COLOR.a * glow_boost + flash.rgb * flash.a + glow;
}

void light() {
	DIFFUSE_LIGHT += toon_diffuse(NORMAL, LIGHT, ATTENUATION, LIGHT_IS_DIRECTIONAL, LIGHT_COLOR);
	float edge = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float catch_light = smoothstep(0.62, 0.7, edge) * smoothstep(-0.1, 0.35, dot(NORMAL, LIGHT));
	DIFFUSE_LIGHT += LIGHT_COLOR * catch_light * ATTENUATION * rim / PI;
}

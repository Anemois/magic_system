shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// One blade of ice, for walls, teeth and frozen feet. UV.x: how high up, UV.y: across a
// side. INSTANCE_CUSTOM: x 0 to 1 how fresh it is, y brightness.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying vec3 world_n;
varying flat float fresh;
varying flat float power;

void vertex() {
	world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	fresh = INSTANCE_CUSTOM.x;
	power = INSTANCE_CUSTOM.y;
	VERTEX *= mix(0.22, 1.0, smoothstep(0.5, 1.5, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // not in your eyes
}

void fragment() {
	float lit = dot(normalize(world_n), normalize(vec3(0.35, 0.6, 0.55))) * 0.5 + 0.5;
	float heat = floor(lit * 3.0 + 0.3) / 3.0 * 0.55 + UV.x * 0.30 + fresh * (1.0 - UV.x) * 0.8;
	vec3 c = tones(2, heat, 0.26, 0.62, 1.05);
	c = mix(c, BRIGHT[2], smoothstep(0.38, 0.43, abs(UV.y - 0.5)) * (0.45 + 0.5 * UV.x));
	float veins = abs(vnoise(vec2(world_n.x * 6.0 + UV.x * 2.0, UV.x * 9.0)) - 0.5);
	c = mix(c, BODY[2] * 1.2, step(veins, 0.03) * 0.6);
	ALBEDO = c * power;
}

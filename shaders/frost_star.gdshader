shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled;
// Ice: a star of crystal with a light inside it. Every facet is flat, its edges shine,
// and now and then one of them throws the light back hard.
// UV.x: how far out along its needle. COLOR: where in its triangle. INSTANCE_CUSTOM: y power.

#include "toon_light.gdshaderinc"
#include "magic.gdshaderinc"

varying vec3 world_n;
varying flat float power;

void vertex() {
	world_n = normalize(mat3(MODEL_MATRIX) * NORMAL);
	power = INSTANCE_CUSTOM.y;
	VERTEX *= mix(0.22, 1.0, smoothstep(0.5, 1.5, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD)));      // not in your eyes
}

void fragment() {
	float lit = dot(normalize(world_n), normalize(vec3(0.35, 0.8, 0.45))) * 0.5 + 0.5;
	float inner = 1.0 - smoothstep(0.10, 0.62 + 0.20 * power, UV.x);      // the light in the middle shines through
	float heat = floor(lit * 3.0 + 0.35) / 3.0 * 0.62 + inner * 0.55;
	vec3 c = tones(2, heat, 0.24, 0.56, 1.02);
	float edge = smoothstep(0.09, 0.05, min(COLOR.r, COLOR.g));
	c = mix(c, BRIGHT[2] * 1.15, edge * 0.85);
	vec3 r = reflect(-VIEW, NORMAL);
	float beam = dot(r, normalize(vec3(sin(TIME * 0.9), 0.75, cos(TIME * 0.9))));
	c = mix(c, HEART[2], smoothstep(0.94, 0.95, beam));      // a hard glint
	ALBEDO = c;
}

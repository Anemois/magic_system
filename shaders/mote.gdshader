shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// One spark of mana in the air. It is as big as the air here is rich.

global uniform sampler2D air_map : filter_linear, repeat_disable;
global uniform vec4 air_room;

varying float bright;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec4 luck = INSTANCE_CUSTOM;
	float t = TIME * (0.25 + 0.3 * luck.x) + luck.y * 40.0;
	at += vec3(sin(t), 0.55 * sin(t * 0.7 + luck.z * 9.0), cos(t * 0.8 + luck.w * 5.0)) * 0.7;
	float mana = textureLod(air_map, (at.xz - air_room.xy) * air_room.zw, 0.0).r;
	float size = smoothstep(0.06 + 0.5 * luck.z, 0.5 + 0.7 * luck.z, mana) * (0.55 + 0.6 * luck.w);
	bright = 0.65 + 0.35 * sin(TIME * (1.5 + 2.0 * luck.x) + luck.y * 30.0);
	vec4 seen = VIEW_MATRIX * vec4(at, 1.0);
	float near = smoothstep(0.5, 1.6, -seen.z);      // not in your eyes
	seen.xy += VERTEX.xy * size * near;
	POSITION = PROJECTION_MATRIX * seen;
}

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float star = 1.0 - smoothstep(0.25, 0.55, p.x + p.y + p.x * p.y * 5.0);
	float halo = exp(-dot(p, p) * 5.0) * 0.35;
	ALBEDO = vec3(0.32, 0.62, 1.0) * (star * 1.4 + halo) * bright;
	ALPHA = clamp(star + halo, 0.0, 1.0);
}

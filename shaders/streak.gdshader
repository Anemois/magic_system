shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Sparks and needles: thin diamonds that lie along their speed and face you.

varying float age;

void vertex() {
	age = INSTANCE_CUSTOM.y;
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 along = MODEL_MATRIX[1].xyz;
	vec3 eye = CAMERA_POSITION_WORLD - at;
	vec3 side = normalize(cross(along + vec3(0.0001, 0.0, 0.0), eye)) * length(MODEL_MATRIX[0].xyz);
	float near = mix(0.12, 1.0, smoothstep(0.8, 3.8, length(eye)));      // no needles in your eyes
	vec3 world = at + (along * VERTEX.y + side * VERTEX.x) * near;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
}

void fragment() {
	ALBEDO = COLOR.rgb * (1.0 - 0.45 * smoothstep(0.4, 1.0, age));
	ALPHA = COLOR.a;
}

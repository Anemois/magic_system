shader_type spatial;
render_mode unshaded, shadows_disabled;
// Small coloured beads that show which words shaped a spell.

void vertex() {
	VERTEX *= smoothstep(0.9, 5.0, distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) + (length(MODEL_MATRIX[0].xyz) < 0.03 ? 4.0 : 0.0));      // those of a spell in your hands are small anyway
}

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = COLOR.rgb * mix(0.45, 1.25, step(0.45, facing)) + vec3(0.9) * step(0.95, facing);
}

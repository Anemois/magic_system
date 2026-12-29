shader_type spatial;
render_mode unshaded, shadows_disabled;
// Small coloured beads that show which words shaped a spell.

void fragment() {
	float facing = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	ALBEDO = COLOR.rgb * mix(0.45, 1.25, step(0.45, facing)) + vec3(0.9) * step(0.95, facing);
}

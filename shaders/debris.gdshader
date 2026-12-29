shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled;
// Rubble and loose pages. Lit by a fixed guess, because there are many of them.

void vertex() {
	if (INSTANCE_CUSTOM.z > 0.5) {      // a sheet of paper, slightly bent
		VERTEX *= vec3(0.72, 1.0, 0.02);
		VERTEX.z += VERTEX.y * VERTEX.y * 0.35;
	}
}

void fragment() {
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	ALBEDO = COLOR.rgb * (0.55 + 0.45 * step(0.1, n.y));
}

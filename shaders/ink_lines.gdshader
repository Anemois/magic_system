shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;
// Ink outlines for the whole picture in one pass, found from depth and normals.

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.035, 0.02, 0.085);
uniform float thickness = 1.25;
uniform float strength = 0.92;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float dist_at(vec2 uv, mat4 inv_proj) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

vec3 normal_at(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

void fragment() {
	float scale = thickness * max(VIEWPORT_SIZE.y / 1080.0, 0.6);
	vec2 px = scale / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	float d = dist_at(uv, INV_PROJECTION_MATRIX);
	float l = dist_at(uv - vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float r = dist_at(uv + vec2(px.x, 0.0), INV_PROJECTION_MATRIX);
	float u = dist_at(uv - vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	float b = dist_at(uv + vec2(0.0, px.y), INV_PROJECTION_MATRIX);
	// Second difference: flat surfaces cancel out, even at steep angles.
	float bend = max(abs(l + r - 2.0 * d), abs(u + b - 2.0 * d)) / max(d, 0.1);
	float by_depth = smoothstep(0.018, 0.045, bend);

	vec3 n = normal_at(uv);
	float turn = max(1.0 - dot(n, normal_at(uv + px * vec2(1.0, 0.0))), 1.0 - dot(n, normal_at(uv + px * vec2(0.0, 1.0))));
	float by_normal = smoothstep(0.25, 0.5, turn) * 0.75;

	float fade = 1.0 - smoothstep(14.0, 34.0, d) * 0.75;
	ALBEDO = ink;
	ALPHA = max(by_depth, by_normal) * strength * fade;
}

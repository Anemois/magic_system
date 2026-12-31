shader_type canvas_item;
render_mode blend_sub, unshaded;
// Takes a little off the floor's memory.

uniform vec3 less = vec3(0.0);

void fragment() {
	COLOR = vec4(less, 1.0);
}

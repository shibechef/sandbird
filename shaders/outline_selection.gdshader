shader_type spatial;
render_mode unshaded, ambient_light_disabled, cull_disabled;

uniform vec3 current_color = vec3(0.8, .4, 0.95);

void fragment() {
	ALBEDO = current_color;
}

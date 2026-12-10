shader_type spatial;
// cull_disabled and depth_test_disabled are important for mimicing a canvas item shader
// as the stencil buffer is only supported for spatial shaders
render_mode unshaded, fog_disabled, ambient_light_disabled, cull_disabled, depth_test_disabled;

stencil_mode read, compare_not_equal, 1;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
uniform float progress = 0.0;
uniform float brightness = 0.6;

void vertex() {
	POSITION = vec4(VERTEX, 1.0);
}

void fragment() {
	float current_brightness = 1.0 + (brightness - 1.0) * progress;
	ALBEDO = texture(screen_texture, SCREEN_UV).xyz * current_brightness;
}
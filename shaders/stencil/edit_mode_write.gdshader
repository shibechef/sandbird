shader_type spatial;

render_mode cull_disabled, depth_test_inverted;

stencil_mode write, compare_always, 1;

void fragment() {
	ALPHA = 0.0;
}
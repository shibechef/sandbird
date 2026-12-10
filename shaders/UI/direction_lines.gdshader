shader_type spatial;
render_mode unshaded, ambient_light_disabled, cull_disabled;

uniform vec3 x_color;
uniform vec3 y_color;
uniform vec3 z_color;
uniform vec3 dimensions = vec3(5.0);

void fragment() {
	vec3 pos = vec4(INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).rgb;
	vec3 offset = pos - NODE_POSITION_WORLD;
	float dist = distance(pos, NODE_POSITION_WORLD);
	
	vec4 col = vec4(0.0);
	
	col = offset.x > dimensions.x ? vec4(x_color, 1.0) : col;
	col = offset.x < -dimensions.x ? vec4(x_color, 1.0) : col;
	col = offset.y > dimensions.y ? vec4(y_color, 1.0) : col;
	col = offset.y < -dimensions.y ? vec4(y_color, 1.0) : col;
	col = offset.z > dimensions.z ? vec4(z_color, 1.0) : col;
	col = offset.z < -dimensions.z ? vec4(z_color, 1.0) : col;
		
	ALBEDO = col.rgb;
	ALPHA = clamp(col.a * (-1.0 / 2000.0 + 200.0 / dist), 0.0, 1.0);
}

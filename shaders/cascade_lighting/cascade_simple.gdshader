shader_type spatial;
render_mode unshaded;

// https://www.shadertoy.com/view/mtlBzX
// https://www.shadertoy.com/view/M3ycWt
// https://www.shadertoy.com/view/X3XfRM
// https://www.shadertoy.com/view/wfyyDz
// https://jason.today/rc

global uniform sampler2DArray cascade_text_array; 
uniform sampler2D color_palette_tex; 
global uniform sampler3D chunk_lookup;
global uniform vec3 chunk_offset;
const int chunk_size = 96;
const int cascades = 2;
varying vec3 normal;

void vertex() {
	// NORMAL in fragment and vertex are different values
	normal = normalize(NORMAL);
}

int face_num_from_normal(vec3 vert_normal) {
	vec3 abs_normal = abs(vert_normal);
	float biggest_axis = max(max(abs_normal.x, abs_normal.y), abs_normal.z);
	
	int dir_num = 0;
	dir_num += vert_normal.x == biggest_axis ? 1 : 0;
	dir_num += vert_normal.y == biggest_axis ? 3 : 0;
	dir_num += vert_normal.z == biggest_axis ? 5 : 0;
	dir_num += vert_normal.x == -biggest_axis ? 0 : 0;
	dir_num += vert_normal.y == -biggest_axis ? 2 : 0; 
	dir_num += vert_normal.z == -biggest_axis ? 4 : 0;

	return dir_num;
}

void fragment() {
	vec3 pos = vec4(INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).rgb;
	int text_size = textureSize(cascade_text_array, 0).x;
	float size_ratio = pow(2.0, float(2.0 / 3.0));
	
	int dir_num = face_num_from_normal(normal); 
	
	ivec3 voxel_pos = ivec3(pos + normal / 1000.0);
	vec3 chunk_pos = floor(vec3(voxel_pos) / 96.0) + vec3(0.5);
	chunk_pos /= vec3(textureSize(chunk_lookup, 0));
	float chunk_index = texture(chunk_lookup, chunk_pos).r;
	ivec3 local_pos = voxel_pos %= 96;
	
	int index = local_pos.x + local_pos.y * chunk_size + local_pos.z * chunk_size * chunk_size;
	index *= 6;
	vec3 total = vec3(0.0);
	vec2 invocation_pos = vec2(float((index + dir_num) % text_size), floor(float(index + dir_num) / float(text_size)));
	invocation_pos += 0.5;
	vec4 radiance_color = texture(cascade_text_array, vec3(invocation_pos / float(text_size), chunk_index));
	vec4 next_cascade_color = vec4(0.0);	
		
	// sample the actual texture for it's color
	float palette_text_size = float(textureSize(color_palette_tex, 0).x);
	vec4 material_color = texture(color_palette_tex, vec2(UV.x / palette_text_size, 0.0));
	
	ALBEDO = vec3(0.0);
	ALBEDO += radiance_color.rgb / 2.0;
	ALBEDO = vec3(fract(chunk_index * 113.322), fract(chunk_index * 41.757), fract(26.168 * chunk_index)) / 3.0 + vec3(chunk_index) / 12.0;

	//ALBEDO = radiance_color.rgb / 2.0 + material_color.rgb / 1.2;
}

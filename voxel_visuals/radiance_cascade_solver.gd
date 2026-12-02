extends Node
class_name RadianceCascadeSolver

var hierarchy: Hierarchy
var palette_manager: ColorPaletteManager

var voxel_input_uniform: RDUniform
var output_text: Texture2DArrayRD = Texture2DArrayRD.new()

var compute_shader = load("res://shaders/compute/radiance_cascades.glsl")
var material: ShaderMaterial = load("res://materials/cascade_simple.tres")

var vox_text_format: RDTextureFormat
var radiance_text_format: RDTextureFormat
var col_text_format: RDTextureFormat
var copying_col_text_format: RDTextureFormat
var copying_vox_text_format: RDTextureFormat
var ray_dir_text_format: RDTextureFormat
var ray_dot_text_format: RDTextureFormat
var radiance_inbetweens_text_format: RDTextureFormat
var chunk_lookup_text_format: RDTextureFormat

var vox_text_RID: RID
var radiance_text_RID: RID
var col_text_RID: RID
var copying_col_text_RID: RID
var copying_vox_text_RID: RID
var ray_dir_text_RID: RID
var ray_dot_text_RID: RID
var radiance_inbetweens_text_RID: RID
var radiance_inbetweens2_text_RID: RID
var nearby_chunk_buffer_RID: RID

var chunk_texture_lookup: Dictionary[Vector3i, int]
var col_id_to_index_lookup: Dictionary[int, int]
var missing_colors: Array[int] = []
var missing_chunks: Array[int] = []

var min_chunk_bound: Vector3i
var max_chunk_bound: Vector3i
var chunk_lookup_text_RID: RID

var voxel_uniform: RDUniform
var radiance_uniform: RDUniform
var col_uniform: RDUniform
var ray_dir_uniform: RDUniform
var ray_dot_uniform: RDUniform
var radiance_inbetweens_uniform: RDUniform
var radiance_inbetweens2_uniform: RDUniform
var nearby_chunks_uniform: RDUniform

var rd: RenderingDevice
var radiance_shader_spirv: RDShaderSPIRV
var radiance_shader_RID: RID
var dir_light_shader_spirv: RDShaderSPIRV
var dir_light_shader_RID: RDShaderSPIRV

var text_size: int = 2304
var chunk_size: int = 96
var cascades: int = 4
var initial_rays: int = 6
var initial_ray_length: int = 4

var display_debug: bool = false

func _ready():
	#test_shit_math()
	hierarchy = get_node("%Hierarchy")
	palette_manager = get_node("%ColorPaletteManager")
		
	for i in 65536:
		missing_colors.append(i)
	var chunks: int = 8
	for chunk in chunks:
		missing_chunks.append(chunk)
	rd = RenderingServer.get_rendering_device()
	setup_text_formats(chunks)
	create_ray_dir_texture()
	create_ray_dot_texture()
	match_compute_material_buffers(chunks)
	setup_compute_materials(chunks)

func setup_compute_materials(chunks: int) -> void:
	radiance_shader_spirv = compute_shader.get_spirv()
	radiance_shader_RID = rd.shader_create_from_spirv(radiance_shader_spirv)
	
	vox_text_RID = rd.texture_create(vox_text_format, RDTextureView.new())
	col_text_RID = rd.texture_create(col_text_format, RDTextureView.new())
	copying_col_text_RID = rd.texture_create(copying_col_text_format, RDTextureView.new())	
	copying_vox_text_RID = rd.texture_create(copying_vox_text_format, RDTextureView.new())	
	radiance_inbetweens_text_RID = rd.texture_create(radiance_inbetweens_text_format, RDTextureView.new())	
	radiance_inbetweens2_text_RID = rd.texture_create(radiance_inbetweens_text_format, RDTextureView.new())	
	nearby_chunk_buffer_RID = rd.storage_buffer_create(64*4)

	voxel_uniform = RDUniform.new()	
	voxel_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	voxel_uniform.add_id(vox_text_RID)
	
	radiance_uniform = RDUniform.new()	
	radiance_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	radiance_uniform.add_id(radiance_text_RID)
	
	col_uniform = RDUniform.new()
	col_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	col_uniform.add_id(col_text_RID)
	
	radiance_inbetweens_uniform = RDUniform.new()
	radiance_inbetweens_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	radiance_inbetweens_uniform.add_id(radiance_inbetweens_text_RID)
	radiance_inbetweens2_uniform = RDUniform.new()
	radiance_inbetweens2_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	radiance_inbetweens2_uniform.add_id(radiance_inbetweens2_text_RID)
	
	nearby_chunks_uniform = RDUniform.new()
	nearby_chunks_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	nearby_chunks_uniform.add_id(nearby_chunk_buffer_RID)
		
	var cascade_bytes = PackedFloat32Array()
	cascade_bytes.resize(text_size * text_size * 4)
	cascade_bytes.fill(0.0) 
	var bytes: PackedByteArray = cascade_bytes.to_byte_array() 
	for chunk in chunks:
		rd.texture_update(radiance_text_RID, chunk, bytes)
	
	for chunk in 8:
		rd.texture_update(radiance_inbetweens_text_RID, chunk, bytes)
	for chunk in 8:
		rd.texture_update(radiance_inbetweens2_text_RID, chunk, bytes)

func compute_radiance_texture(from_pos: Vector3, to_pos: Vector3) -> void:	
	var uniform_set_0_RID := rd.uniform_set_create([voxel_uniform], radiance_shader_RID, 0)
	var uniform_set_1_RID := rd.uniform_set_create([radiance_uniform], radiance_shader_RID, 1)
	var uniform_set_2_RID := rd.uniform_set_create([col_uniform], radiance_shader_RID, 2)
	var uniform_set_3_RID := rd.uniform_set_create([ray_dir_uniform], radiance_shader_RID, 3)
	var uniform_set_4_RID := rd.uniform_set_create([ray_dot_uniform], radiance_shader_RID, 4)
	var uniform_set_5_RID := rd.uniform_set_create([radiance_inbetweens_uniform], radiance_shader_RID, 5)
	var uniform_set_6_RID := rd.uniform_set_create([radiance_inbetweens2_uniform], radiance_shader_RID, 6)
	var uniform_set_7_RID := rd.uniform_set_create([nearby_chunks_uniform], radiance_shader_RID, 7)
	
	var max_relative_chunk_size := Vector3(
		1.0 if (cascades - 1) % 3 == 0 else 0.5,
		.25 if (cascades - 1) % 3 == 2 else 1.0,
		1.0 if (cascades - 1) % 3 == 0 else 0.5
	)
	max_relative_chunk_size /= float(1 << 2 * int(floor(float((cascades - 1)) / 3.0)))
	
	var chunk_width: int = roundi(pow(float(text_size*text_size) / 6.0, 1.0/3.0))
	var start: Vector3 = floor(from_pos * max_relative_chunk_size) / max_relative_chunk_size
	var end: Vector3 = ceil(to_pos * max_relative_chunk_size) / max_relative_chunk_size
	var base_dimensions: Vector3i = end - start
	var invocations: int = base_dimensions.x * base_dimensions.y * base_dimensions.z * initial_rays
	var groups_sqrt: int = ceili(sqrt(float(invocations)) / 8.0)
	
	var nearby_chunks: PackedInt32Array
	var starting_chunk: Vector3i = get_chunk((Vector3i(start)))
	for z in range(-1, 3):
		for y in range(-1, 3):
			for x in range(-1, 3):
				var chunk: Vector3i = starting_chunk + Vector3i(x, y, z)
				var chunk_index = 0
				if chunk_texture_lookup.has(chunk):
					chunk_index = chunk_texture_lookup[chunk]
				else:
					chunk_index = -1
				nearby_chunks.append(chunk_index)
	
	rd.buffer_update(nearby_chunk_buffer_RID, 0, 64*4, nearby_chunks.to_byte_array())
	
	for cascade in range(cascades - 1, -1, -1):
		#if cascade % 2 == 0:
			#rd.texture_clear(radiance_inbetweens_text_RID, Color(0.0, 0.0, 0.0, 0.0), 0, 1, 0, 8)
		#else:
			#rd.texture_clear(radiance_inbetweens2_text_RID, Color(0.0, 0.0, 0.0, 0.0), 0, 1, 0, 8)
		
		var push_constant: PackedByteArray
		push_constant.resize(32)
		push_constant.encode_s32(0, initial_rays << (cascade * 2))
		push_constant.encode_s32(4, initial_rays << ((cascade + 1) * 2))
		push_constant.encode_s32(8, initial_ray_length)
		push_constant.encode_s32(12, chunk_width)
		push_constant.encode_s32(16, cascade)
		push_constant.encode_s32(20, cascades)
		push_constant.encode_s32(24, invocations)

		var vec_array := PackedVector4Array()
		vec_array.append(Vector4(start.x, start.y, start.z, 0.0))
		vec_array.append(Vector4(base_dimensions.x, base_dimensions.y, base_dimensions.z, 0.0))
		push_constant.append_array(vec_array.to_byte_array())
		
		push_constant.resize(64)
		
		var compute_list := rd.compute_list_begin()
		var pipeline_RID := rd.compute_pipeline_create(radiance_shader_RID)
		rd.compute_list_bind_compute_pipeline(compute_list, pipeline_RID)
		
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_0_RID, 0)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_1_RID, 1)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_2_RID, 2)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_3_RID, 3)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_4_RID, 4)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_5_RID, 5)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_6_RID, 6)
		rd.compute_list_bind_uniform_set(compute_list, uniform_set_7_RID, 7)
		rd.compute_list_set_push_constant(compute_list, push_constant, push_constant.size())
		
		rd.compute_list_dispatch(compute_list, groups_sqrt, groups_sqrt, 1)
		rd.compute_list_add_barrier(compute_list)
		rd.compute_list_end()
					
	rd.free_rid(uniform_set_0_RID)
	
	if display_debug:
		display_debug_visuals()


	#var col_arr: PackedColorArray = rd.texture_get_data(radiance_text_RID, chunk).to_color_array()

				
## skip moving data through CPU from compute to material by using buffer
## https://github.com/godotengine/godot-proposals/issues/6989#issuecomment-2770544670
func match_compute_material_buffers(chunks: int) -> void:	
	radiance_text_RID = rd.texture_create(radiance_text_format, RDTextureView.new())
	
	var text_arr := Texture2DArrayRD.new()
	text_arr.texture_rd_rid = radiance_text_RID
	RenderingServer.global_shader_parameter_set("cascade_text_array", text_arr)
	
func update_voxel_text(position: Vector3i, voxel: VoxelData) -> void:
	var cols: PackedByteArray
	cols.resize(12)
	
	if voxel == null:
		for i in 6:
			cols.encode_u16(i * 2, 0)
	elif voxel.face_colors.size() == 1:
		var color_id: int = voxel.face_colors[0]
		if !col_id_to_index_lookup.has(color_id):
			add_color(color_id, palette_manager.get_color_from_id(color_id).color)
		var index: int = col_id_to_index_lookup[color_id]
		for i in 6:
			cols.encode_u16(i * 2, index)
	else:
		for i in 6:
			var color_id: int = voxel.face_colors[i]
			if !col_id_to_index_lookup.has(color_id):
				add_color(color_id, palette_manager.get_color_from_id(color_id).color)
			var index: int = col_id_to_index_lookup[color_id]
			cols.encode_u16(i * 2, index)
			
	var chunk_pos: Vector3i = get_chunk(position)
	if !chunk_texture_lookup.has(chunk_pos):
		add_chunk(chunk_pos)
	var chunk_num: int = chunk_texture_lookup[chunk_pos]
	position = position % chunk_size
	
	var voxel_index: int = position.x + position.y * chunk_size + position.z * chunk_size * chunk_size
	voxel_index *= 6
	var text_coords := Vector3(voxel_index % text_size, floor(float(voxel_index) / float(text_size)), 0.0)
	rd.texture_update(copying_vox_text_RID, 0, cols)
	rd.texture_copy(copying_vox_text_RID, vox_text_RID, Vector3.ZERO, text_coords, Vector3(6.0, 1.0, 1.0), 0, 0, 0, chunk_num)

func get_ray_direction(ray_index: int, rays: int, rays_per_face_axis: int) -> Vector3:
	var direction: Vector3
	
	var face: int = int(floor(6.0 * float(ray_index) / float(rays)));
	var face_offset: float = 0.5 / rays_per_face_axis;
	var ray_axis_1: float = -1.0 + 2.0 * (face_offset + float(ray_index % int(rays_per_face_axis)) / rays_per_face_axis);
	var ray_axis_2: float = -1.0 + 2.0 * (face_offset + float(ray_index % int(rays_per_face_axis * rays_per_face_axis)) / rays_per_face_axis / rays_per_face_axis);
	
	match face:
		0:
			direction = Vector3(1.0, ray_axis_1, ray_axis_2)
		1:
			direction = Vector3(-1.0, ray_axis_1, ray_axis_2)
		2:
			direction = Vector3(ray_axis_1, 1.0, ray_axis_2)
		3:
			direction = Vector3(ray_axis_1, -1.0, ray_axis_2)
		4:
			direction = Vector3(ray_axis_1, ray_axis_2, 1.0)
		5:
			direction = Vector3(ray_axis_1, ray_axis_2, -1.0)
	
	direction = direction.normalized()
	
	return direction

func create_ray_dir_texture() -> void:
	ray_dir_text_RID = rd.texture_create(ray_dir_text_format, RDTextureView.new())
	ray_dir_uniform = RDUniform.new()	
	ray_dir_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	ray_dir_uniform.add_id(ray_dir_text_RID)
	
	var max_rays: int = initial_rays << 2 * (cascades - 1)
	## skip first cascade as you only look upwards
	for cascade in cascades:
		var angles: PackedVector4Array
		var rays: int = initial_rays << (2 * cascade)
		var rays_per_face_axis: int = 1 << cascade;
		for ray in max_rays:
			if ray < rays:
				var angle: Vector3 = get_ray_direction(ray, rays, rays_per_face_axis)
				angles.append(Vector4(angle.x, angle.y, angle.z, 0.0));
			else:
				angles.append(Vector4(0.0, 0.0, 0.0, 0.0))

		var bytes: PackedByteArray = angles.to_byte_array()
		rd.texture_update(ray_dir_text_RID, cascade, bytes)
	
func create_ray_dot_texture() -> void:
	ray_dot_text_RID = rd.texture_create(ray_dot_text_format, RDTextureView.new())
	ray_dot_uniform = RDUniform.new()	
	ray_dot_uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	ray_dot_uniform.add_id(ray_dot_text_RID)
	
	var max_rays_line: int = int(float((initial_rays << (2 * (cascades - 1))) * .5))	
	var max_rays_total: int = max_rays_line * (initial_rays << 2 * (cascades - 2))

	for cascade in cascades - 1:
		var pairs: PackedVector2Array

		var rays_lower: int = initial_rays << 2 * cascade
		var rays_upper: int = initial_rays << 2 * (cascade + 1)
		var rays_per_face_axis_lower: int = 1 << cascade;
		var rays_per_face_axis_upper: int = 1 << (cascade + 1);
		var rays_half_upper: int = int(float(rays_upper) / 2.0)
		for ray in rays_lower:
			var local_pairs: Array = []
			var angle_1: Vector3 = get_ray_direction(ray, rays_lower, rays_per_face_axis_lower)
			
			for ray_2 in rays_upper:
				var angle_2: Vector3 = get_ray_direction(ray_2, rays_upper, rays_per_face_axis_upper)
				var dot: float = angle_1.dot(angle_2)
				local_pairs.append([ray_2, dot]);
			
			local_pairs.sort_custom(func(a, b): return a[1] > b[1])
			
			for n in max_rays_line:
				if n < rays_half_upper:
					pairs.append(Vector2(local_pairs[n][0], local_pairs[n][1]))
				else:
					pairs.append(Vector2.ZERO)
		
		pairs.resize(max_rays_total)

		var bytes: PackedByteArray = pairs.to_byte_array()
		rd.texture_update(ray_dot_text_RID, cascade, bytes)

func solve_global_lights() -> void:
	## for every chunk figure out what chunks it will need to calculate into the sun
	## every chunk will just do an AABB line test starting at each corner,
	## against every other chunk's AABB
	## should definitely use the same size as voxel text data to avoid conversion
	## could probably just do "compute shader, find the next linked voxel"
	## this fits well in the compute shader format,
	## as each voxel is just looking for the next chain rather than the whole chain
	## it should start at the highest chain of voxels, set itself to sun color,
	## then go along a slice of the biggest directional axis. 
	## so if the sun is mostly +y, go along a +y slice of invocations for the chunk
	## if transparency is <1, cut it, and the next will use what's left
	return

func setup_text_formats(chunks: int) -> void:
	vox_text_format = RDTextureFormat.new()
	vox_text_format.format = RenderingDevice.DATA_FORMAT_R16_UINT
	vox_text_format.width = text_size
	vox_text_format.height = text_size
	vox_text_format.array_layers = chunks
	vox_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	vox_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
		
	radiance_text_format = RDTextureFormat.new()
	radiance_text_format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	radiance_text_format.width = text_size
	radiance_text_format.height = text_size
	radiance_text_format.array_layers = chunks
	radiance_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	radiance_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT + \
	## FOR DEBUGGING
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	
	col_text_format = RDTextureFormat.new()
	col_text_format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	col_text_format.width = 256
	col_text_format.height = 256
	col_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D
	col_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT

	copying_col_text_format = RDTextureFormat.new()
	copying_col_text_format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	copying_col_text_format.width = 1
	copying_col_text_format.height = 1
	copying_col_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D
	copying_col_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	
	copying_vox_text_format = RDTextureFormat.new()
	copying_vox_text_format.format = RenderingDevice.DATA_FORMAT_R16_UINT
	copying_vox_text_format.width = 6
	copying_vox_text_format.height = 1
	copying_vox_text_format.array_layers = 1
	copying_vox_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	copying_vox_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	
	var max_rays: int = initial_rays << (2 * (cascades - 1))
	var lower_max_rays: int = initial_rays << (2 * (cascades - 2))
	
	## alpha is wasted but R11G11B10 seems bad
	ray_dir_text_format = RDTextureFormat.new()
	ray_dir_text_format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	ray_dir_text_format.width = max_rays
	ray_dir_text_format.height = 1
	ray_dir_text_format.array_layers = cascades
	ray_dir_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	ray_dir_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	
	## a lot of wasted texture space on smaller cascades,
	## but its still so tiny.
	ray_dot_text_format = RDTextureFormat.new()
	ray_dot_text_format.format = RenderingDevice.DATA_FORMAT_R32G32_SFLOAT
	ray_dot_text_format.width = int(float(max_rays) / 2.0) 
	ray_dot_text_format.height = lower_max_rays
	ray_dot_text_format.array_layers = cascades - 1
	ray_dot_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	ray_dot_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	
	radiance_inbetweens_text_format = RDTextureFormat.new()
	radiance_inbetweens_text_format.format = RenderingDevice.DATA_FORMAT_R32G32B32A32_SFLOAT
	radiance_inbetweens_text_format.width = text_size
	radiance_inbetweens_text_format.height = text_size
	radiance_inbetweens_text_format.array_layers = 8
	radiance_inbetweens_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_2D_ARRAY
	radiance_inbetweens_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT + \
	## FOR DEBUGGING
	RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	
	chunk_lookup_text_format = RDTextureFormat.new()
	chunk_lookup_text_format.format = RenderingDevice.DATA_FORMAT_R32_SFLOAT
	chunk_lookup_text_format.texture_type = RenderingDevice.TEXTURE_TYPE_3D
	chunk_lookup_text_format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT + \
	RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT + \
	RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT
	
func display_debug_visuals() -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = ArrayMesh.new()
	
	## can't easily get the data for higher cascades right now
	var cascade: int = 0
	var rays: int = 6 << (cascade * 2)
	var rays_per_face_axis: int = 1 << cascade
	
	var vertices: PackedVector3Array
	var colors: PackedColorArray
	
	for chunk in chunk_texture_lookup:
		var chunk_id: int = chunk_texture_lookup[chunk]
		var byte_data: PackedByteArray = rd.texture_get_data(radiance_text_RID, chunk_id)
		var color_data: PackedColorArray = byte_data.to_color_array()
		
		for i in 6*96*96*96:
			var ray_index: int = i % rays
			var pos: Vector3 = test_position_sampling(i, cascade) + Vector3(chunk) * 96.0
			var offset: Vector3 = get_ray_direction(ray_index, rays, rays_per_face_axis)
			
			var col: Color = color_data[i]
			col *= .4
			col.a = sqrt(col.r + col.g + col.b)
			if col.a < .1:
				continue
			else:
				col.a = max(.5, col.a)
		
			vertices.append(pos)
			vertices.append(pos - offset * .4)
			
			colors.append(col)
			colors.append(col)
		
	var mesh_arrays: Array = [] 
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
	mesh_arrays[Mesh.ARRAY_COLOR] = colors
	
	mesh_instance.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, mesh_arrays)
	mesh_instance.mesh.surface_set_material(0, load("res://materials/literally_vert_color.tres"))
	mesh_instance.name = "john_debug"
	get_node("%Hierarchy").add_child(mesh_instance)
	
func test_shit_math() -> void:
	var tested_indices: Array[int] = [
	0, 1, 5, 48*24-1, 48*24, 48*24+1, 48*24*2, 48*24*3, 6*96*96*96-1
	]
		
	for cascade in cascades:
		## higher ray count results in proportionally lower sample points to maintain text size
		## 6 * 2^(3*cascade) makes simple cube to sphere mapping impossible
		## 6 * 2^(6*cascade) is too big of a leap per cascade but allows the simple mapping
		## 6 * 2^(2*cascade) is a small leap, allows sphere mapping, 
		## but the sample points are not spaced by a whole number in all 3 directions like the others
		var current_rays: int = initial_rays << (cascade * 2)
		var sample_points: int = int(float(text_size * text_size) / float(current_rays))

		var positions: Array[Vector3]
		for index in tested_indices:
			var pos = test_position_sampling(index, cascade)
			if !positions.has(pos):
				positions.append(pos)
			continue
			var invocation := Vector2i(index % text_size, floori(float(index) / float(text_size)))
			var voxel_index: int = (invocation.x + invocation.y * text_size)
			
			var ray_index: int = voxel_index % current_rays
			var rays_per_face_axis: int = 1 << cascade
			var offset: Vector3 = get_ray_direction(ray_index, current_rays, rays_per_face_axis)

func test_position_sampling(index: int, cascade: int) -> Vector3:
	var invocation := Vector2i(index % text_size, floori(float(index) / float(text_size)))
			
	## reconstruct voxel pos from invocation
	var voxel_index: int = invocation.x + invocation.y * text_size
	voxel_index = int(float(voxel_index) / 6.0 / float(1 << 2 * cascade))
		
	var chunk_size_f := float(chunk_size)
	## basically it goes 96x96x96, 48x96x48, 48x24x48, 24x24x24...
	## to shrink down 4x every cascade to keep up with the rays going up 4x
	var eff_chunk_size := Vector3(
		chunk_size_f if cascade % 3 == 0 else chunk_size_f / 2.0,
		chunk_size_f / 4.0 if cascade % 3 == 2 else chunk_size_f,
		chunk_size_f if cascade % 3 == 0 else chunk_size_f / 2.0
	)
	eff_chunk_size /= float(1 << 2 * int(floor(float(cascade) / 3.0)))
	
	var sample_center := Vector3(.5, .5, .5) * chunk_size_f / eff_chunk_size
	var sample_pos := Vector3(
		voxel_index % int(eff_chunk_size.x),
		floori(voxel_index % int(eff_chunk_size.x * eff_chunk_size.y) / eff_chunk_size.x),
		floori(voxel_index % int(eff_chunk_size.x * eff_chunk_size.y * eff_chunk_size.z) / eff_chunk_size.x / eff_chunk_size.y)
	)
	sample_pos *= Vector3(chunk_size_f, chunk_size_f, chunk_size_f) / eff_chunk_size
					
	sample_pos = sample_pos + sample_center
	
	return sample_pos

func add_chunk(coords: Vector3i) -> void:
	var chunk_num: int = missing_chunks.pop_back()
	chunk_texture_lookup[coords] = chunk_num
	try_update_chunk_bounds()

func remove_chunk(coords: Vector3i) -> void:
	var chunk_num: int = chunk_texture_lookup[coords]
	missing_chunks.append(chunk_num)
	chunk_texture_lookup.erase(chunk_num)
	try_update_chunk_bounds()

func try_update_chunk_bounds() -> void:
	var old_min: Vector3i = min_chunk_bound
	var old_max: Vector3i = max_chunk_bound
	
	for chunk in chunk_texture_lookup:
		min_chunk_bound.x = min(chunk.x, min_chunk_bound.x)
		min_chunk_bound.y = min(chunk.y, min_chunk_bound.y)
		min_chunk_bound.z = min(chunk.z, min_chunk_bound.z)
		max_chunk_bound.x = max(chunk.x, max_chunk_bound.x)
		max_chunk_bound.y = max(chunk.y, max_chunk_bound.y)
		max_chunk_bound.z = max(chunk.z, max_chunk_bound.z)

	var dimensions: Vector3i = max_chunk_bound - min_chunk_bound + Vector3i.ONE

	if old_min != min_chunk_bound or old_max != max_chunk_bound or dimensions == Vector3i.ONE:
		var chunk_text := Texture3DRD.new()
		chunk_lookup_text_format.width = dimensions.x
		chunk_lookup_text_format.height = dimensions.y
		chunk_lookup_text_format.depth = dimensions.z
		chunk_lookup_text_RID = rd.texture_create(chunk_lookup_text_format, RDTextureView.new())
		chunk_text.texture_rd_rid = chunk_lookup_text_RID
		RenderingServer.global_shader_parameter_set("chunk_offset", min_chunk_bound)
		RenderingServer.global_shader_parameter_set("chunk_lookup", chunk_text)
		
	var data: PackedFloat32Array
	data.resize(dimensions.x * dimensions.y * dimensions.z)
		
	for chunk in chunk_texture_lookup:
		var relative_pos: Vector3i = chunk - min_chunk_bound
		var texture_pos: int = relative_pos.x + relative_pos.y * dimensions.x + relative_pos.z * dimensions.x * dimensions.y
		data.set(texture_pos, float(chunk_texture_lookup[chunk]))

	rd.texture_update(chunk_lookup_text_RID, 0, data.to_byte_array())	

func add_color(color_id: int, color: Color) -> int:
	var text_index: int = missing_colors.pop_back()
	col_id_to_index_lookup[color_id] = text_index
	
	var text_coords := Vector3(text_index % 256, floor(float(text_index) / 256.0), 0.0)
	var bytes: PackedByteArray = PackedColorArray([color]).to_byte_array()
	rd.texture_update(copying_col_text_RID, 0, bytes)
	rd.texture_copy(copying_col_text_RID, col_text_RID, Vector3.ZERO, text_coords, Vector3(1.0, 1.0, 1.0), 0, 0, 0, 0)
	
	return text_index

func change_color(color_id: int, new_color: Color) -> void:
	return

func color_to_vec4(color: Color) -> Vector4:
	return Vector4(color.r, color.g, color.b, color.a) 

func get_chunk(coords: Vector3i) -> Vector3i:
	return Vector3i(floor(Vector3(coords) / float(chunk_size)))

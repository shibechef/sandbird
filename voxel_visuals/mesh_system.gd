extends Node
class_name MeshSystem

var project_prefs: ProjectPreferences
var color_palette_manager: ColorPaletteManager

var use_flat_normals: bool = true

static var cube_vertices: PackedVector3Array = [
	## Y- face
	Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 1), Vector3(1, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 0),
	## Y+ face
	Vector3(0, 1, 0), Vector3(0, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, 0), Vector3(0, 1, 0),
	## Z- face
	Vector3(1, 0, 0), Vector3(0, 0, 0), Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(1, 1, 0), Vector3(1, 0, 0),
	## Z+ face
	Vector3(0, 0, 1), Vector3(1, 0, 1), Vector3(1, 1, 1), Vector3(1, 1, 1), Vector3(0, 1, 1), Vector3(0, 0, 1),
	## X- face
	Vector3(0, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 1), Vector3(0, 1, 1), Vector3(0, 1, 0), Vector3(0, 0, 0),
	## X+ face
	Vector3(1, 0, 1), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(1, 1, 0), Vector3(1, 1, 1), Vector3(1, 0, 1)
]

static var flat_normals: Array[PackedVector3Array] = [
	## Y- face
	PackedVector3Array([Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0), Vector3(0, 1, 0)]),
	## Y+ face
	PackedVector3Array([Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0), Vector3(0, -1, 0)]),
	## Z- face
	PackedVector3Array([Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1), Vector3(0, 0, 1)]),
	## Z+ face
	PackedVector3Array([Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1), Vector3(0, 0, -1)]),
	## X- face
	PackedVector3Array([Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0)]),
	## X+ face
	PackedVector3Array([Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0), Vector3(-1, 0, 0)])

]

func _ready():
	project_prefs = get_node("%ProjectPreferences")
	color_palette_manager = get_node("%ColorPaletteManager")

func generate_chunk_meshes(dimensions: Vector3i, voxel_grid: Dictionary[Vector3i, VoxelData]) -> Dictionary[Vector3i, MeshInstance3D]:
	var chunks: Dictionary[Vector3i, MeshInstance3D]
	
	var chunk_size = project_prefs.mesh_chunk_size
		
	for x_chunk in ceili(float(dimensions.x) / float(chunk_size)):
		for y_chunk in ceili(float(dimensions.y) / float(chunk_size)):
			for z_chunk in ceili(float(dimensions.z) / float(chunk_size)):
				var AABB_lower = Vector3i(x_chunk, y_chunk, z_chunk) * chunk_size
				var AABB_upper = AABB_lower + Vector3i.ONE * chunk_size
				chunks[Vector3i(x_chunk, y_chunk, z_chunk)] = get_chunk_mesh(AABB_lower, AABB_upper, voxel_grid)
	
	return chunks

func get_chunk_mesh(AABB_lower: Vector3i, AABB_upper: Vector3i, voxel_grid: Dictionary[Vector3i, VoxelData], offset: Vector3i = Vector3i.ZERO) -> MeshInstance3D:
	## So there's a dict of color palettes (MATERIALS)
	## Then their Vector3PackedArrays of mesh vertice data
	## Then the UVs for each "color in the color palette" for the same vertices
	var mesh: MeshInstance3D
	
	var mesh_vertex_list: Dictionary[int, PackedVector3Array]
	var mesh_normal_list: Dictionary[int, PackedVector3Array]
	var mesh_UV_list: Dictionary[int, PackedVector2Array]
	for x in range(AABB_lower.x, AABB_upper.x):
		for y in range(AABB_lower.y, AABB_upper.y):
			for z in range(AABB_lower.z, AABB_upper.z):
				var pos = Vector3i(x, y, z)
				
				if !voxel_grid.has(pos) or voxel_grid[pos] == null:
					continue
					
				var voxel: VoxelData = voxel_grid[pos]
				
				## Create the 6 faces
				var multi = 0 if voxel.face_colors.size() == 1 else 1
				for n in 6:
					var face_color: int = voxel.face_colors[n * multi]
					var face_palette: int = voxel.face_palettes[n * multi]
					
					## initialize arrays for new surface
					if !mesh_vertex_list.has(face_palette):
						mesh_vertex_list[face_palette] = PackedVector3Array()
						mesh_UV_list[face_palette] = PackedVector2Array()
						mesh_normal_list[face_palette] = PackedVector3Array()
					
					mesh_vertex_list[face_palette].append_array(get_face_array(n, pos))
					var palette = color_palette_manager.all_palettes[face_palette]
					var UV_index = Vector2(palette.colors[face_color].current_uv_index + 0.5, 0)
					mesh_UV_list[face_palette].append_array(
						[UV_index, UV_index, UV_index, UV_index, UV_index, UV_index])
					if use_flat_normals:
						mesh_normal_list[face_palette].append_array(flat_normals[n])
					else:
						continue
						
	var array_mesh = ArrayMesh.new()
	
	var n: int = 0
	for surface in mesh_vertex_list:
		var mesh_arrays: Array = [] 
		mesh_arrays.resize(Mesh.ARRAY_MAX)
		mesh_arrays[Mesh.ARRAY_VERTEX] = mesh_vertex_list[surface]
		mesh_arrays[Mesh.ARRAY_NORMAL] = mesh_normal_list[surface]
		mesh_arrays[Mesh.ARRAY_TEX_UV] = mesh_UV_list[surface]
		
		array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
		array_mesh.surface_set_material(n, color_palette_manager.all_palettes[surface].material)
		n += 1
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = array_mesh
			
	return mesh_instance

## Slightly stripped down box cause this is called a lot
static func create_voxel(origin: Vector3) -> PackedVector3Array:
	var vertices: PackedVector3Array

	for vert in cube_vertices:
		vertices.append(origin + vert)
	
	return vertices

static func create_box(origin: Vector3, dimensions: Vector3) -> PackedVector3Array:
	var vertices: PackedVector3Array

	for vert in cube_vertices:
		vertices.append(origin + Vector3(vert.x * dimensions.x, vert.y * dimensions.y, vert.z * dimensions.z))
	
	return vertices

static func get_face_array(face_num: int, origin: Vector3) -> PackedVector3Array:
	assert(face_num >= 0 and face_num < 8, " face " + str(face_num) + " is out of bounds")
	face_num *= 6
	return PackedVector3Array([
		cube_vertices[face_num + 2] + origin, cube_vertices[face_num + 1] + origin, cube_vertices[face_num] + origin, 
		cube_vertices[face_num + 5] + origin, cube_vertices[face_num + 4] + origin, cube_vertices[face_num + 3] + origin])

## Bottom left, bottom right, top right, top left
static func create_square(vert_SW: Vector3, vert_SE: Vector3, vert_NE: Vector3, vert_NW: Vector3) -> PackedVector3Array:
	return PackedVector3Array([vert_SW, vert_SE, vert_NE, vert_NE, vert_NW, vert_SW])

static func create_mesh_instance(vertices: PackedVector3Array, UVs: PackedVector2Array = []) -> MeshInstance3D:
	var array_mesh = ArrayMesh.new()
	var mesh_arrays: Array = [] 
	mesh_arrays.resize(Mesh.ARRAY_MAX)

	mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
	if !UVs.is_empty():
		mesh_arrays[Mesh.ARRAY_TEX_UV] = UVs
	
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, mesh_arrays)
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = array_mesh
	
	return mesh_instance

static func create_outline_mesh(AABB_lower: Vector3, AABB_upper: Vector3) -> MeshInstance3D:
	var array_mesh = ArrayMesh.new()
	var mesh_arrays: Array = [] 
	mesh_arrays.resize(Mesh.ARRAY_MAX)
	
	var vertices: PackedVector3Array
	## bottom 4 lines
	vertices.append(AABB_lower)
	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_lower.z))
	
	vertices.append(AABB_lower)
	vertices.append(Vector3(AABB_lower.x, AABB_lower.y, AABB_upper.z))
	
	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_upper.z))
	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_lower.z))
	
	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_upper.z))
	vertices.append(Vector3(AABB_lower.x, AABB_lower.y, AABB_upper.z))
	## top 4 lines
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_lower.z))
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_lower.z))
	
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_lower.z))
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_upper.z))
	
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_upper.z))
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_lower.z))
	
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_upper.z))
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_upper.z))
	## 4 vertical lines
	vertices.append(Vector3(AABB_lower.x, AABB_lower.y, AABB_lower.z))
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_lower.z))

	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_lower.z))
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_lower.z))

	vertices.append(Vector3(AABB_lower.x, AABB_lower.y, AABB_upper.z))
	vertices.append(Vector3(AABB_lower.x, AABB_upper.y, AABB_upper.z))

	vertices.append(Vector3(AABB_upper.x, AABB_lower.y, AABB_upper.z))
	vertices.append(Vector3(AABB_upper.x, AABB_upper.y, AABB_upper.z))
	
	mesh_arrays[Mesh.ARRAY_VERTEX] = vertices
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, mesh_arrays)
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = array_mesh
	
	return mesh_instance
	
func get_chunk_pos(pos: Vector3i, offset: Vector3i) -> Vector3i:
	var chunk_pos: Vector3 = Vector3(pos + offset) / project_prefs.mesh_chunk_size
	return Vector3i(floori(chunk_pos.x), floori(chunk_pos.y), floori(chunk_pos.z))
	

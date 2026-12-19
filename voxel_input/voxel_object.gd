extends Node3D
class_name VoxelObject

@export var voxel_grid: Dictionary[Vector3i, VoxelData]
var previous_grid: Dictionary[Vector3i, VoxelData]
var consecutive_changes: Dictionary[Vector3i, VoxelData]
@export var dimensions: Vector3i
@export var outline_material = preload("res://materials/outline_selection.tres")

@export var outline_object: Node3D

var visual_mesh_chunks: Dictionary[Vector3i, MeshInstance3D]
var visual_offset: Vector3i
var edited_chunks: Array[Vector3i]

var mutex: Mutex

var project_prefs: ProjectPreferences
var mesh_system: MeshSystem
var collision_system: CollisionSystem
var palette_manager: ColorPaletteManager
var cascade_solver: RadianceCascadeSolver

var time: float = 0.0

func on_created() -> void:
	dimensions = project_prefs.default_object_size

func _process(delta):
	update_mesh_chunks()
	time += delta
	if time > 1.0:
		time -= 1.0

func _ready():		
	mutex = Mutex.new()
	mesh_system = get_parent().get_node("%MeshSystem")
	project_prefs = get_parent().get_node("%ProjectPreferences")
	collision_system = get_parent().get_node("%CollisionSystem")
	palette_manager = get_parent().get_node("%ColorPaletteManager")
	cascade_solver = get_parent().get_node("%RadianceCascadeSolver")
	
	outline_material = outline_material.duplicate()
	
	if dimensions == Vector3i.ZERO:
		dimensions = project_prefs.default_object_size
	
	create_BB_outline()	
	call_deferred("late_ready")

func late_ready() -> void:
	cascade_solver.compute_radiance_texture(Vector3(0.0, 0.0, 0.0), Vector3.ONE * 96.0)

func update_mesh_chunks() -> void:
	if edited_chunks.size() == 0:
		return
	
	var id = WorkerThreadPool.add_group_task(update_chunk_visual, edited_chunks.size())
	WorkerThreadPool.wait_for_group_task_completion(id)
	edited_chunks.clear()
	
	if UserPreferences.constant_update_radiance:
		cascade_solver.compute_radiance_texture(Vector3(0.0, 0.0, 0.0), Vector3.ONE * 96.0)
	#var texture_array: Texture2DArray = get_texture_array()
	#cascade_debug.set_shader_parameter("voxels", texture_array)

func end_changes() -> void:
	if !UserPreferences.constant_update_radiance:
		cascade_solver.compute_radiance_texture(Vector3(0.0, 0.0, 0.0), Vector3.ONE * 96.0)

func update_chunk_visual(chunk_index) -> void:	
	var chunk: Vector3i = edited_chunks[chunk_index]
	var is_new_chunk: bool = !visual_mesh_chunks.has(chunk)
	
	var AABB_lower: Vector3i = visual_offset + chunk * project_prefs.mesh_chunk_size
	var AABB_upper: Vector3i = AABB_lower + Vector3i.ONE * project_prefs.mesh_chunk_size
	
	var mesh_instance: MeshInstance3D
	mutex.lock()
	if !visual_mesh_chunks.has(chunk):
		visual_mesh_chunks[chunk] = MeshInstance3D.new()
	mesh_instance = visual_mesh_chunks[chunk]
	mutex.unlock()
	
	mesh_instance.call_thread_safe("set", "mesh", mesh_system.get_chunk_mesh(AABB_lower, AABB_upper, voxel_grid, visual_offset).mesh)
	
	if is_new_chunk:
		call_thread_safe("add_child", visual_mesh_chunks[chunk])

func get_only_changed(voxels: Dictionary[Vector3i, VoxelData]) -> Dictionary[Vector3i, VoxelData]:
	var AABB_lower: Vector3 = position
	var AABB_upper: Vector3 = AABB_lower + Vector3(dimensions)
	
	var final_voxels: Dictionary[Vector3i, VoxelData]
	
	for pos in voxels:
		if !CollisionSystem.is_within_AABB(pos, AABB_lower, AABB_upper):
			continue
		
		if voxels[pos] != null and voxel_grid.has(pos):
			if voxels[pos].face_colors == voxel_grid[pos].face_colors:
				continue
		
		final_voxels[pos] = voxels[pos]
	
	return final_voxels

func change_voxels(voxels: Dictionary[Vector3i, VoxelData]) -> void:
	for pos in voxels:
		if voxels[pos] == null and voxel_grid.has(pos):
			voxel_grid.erase(pos)
		
		var mesh_chunk = mesh_system.get_chunk_pos(pos, visual_offset)
		if !edited_chunks.has(mesh_chunk):
			edited_chunks.append(mesh_chunk)
		
		if voxels[pos] != null:
			var voxel: VoxelData = voxels[pos]
			if palette_manager.voxel_has_null_color(voxel):
				continue
			voxel_grid[pos] = voxels[pos]
			cascade_solver.update_voxel_text(pos, voxels[pos])
		else:
			cascade_solver.r(pos, null)
	
func create_BB_outline() -> void:
	outline_object = mesh_system.create_outline_mesh(Vector3.ZERO, Vector3(dimensions))
	outline_material.set_shader_parameter("current_color", UserPreferences.unselected_color)
		
	outline_object.mesh.surface_set_material(0, outline_material)
	add_child(outline_object)
	outline_object.position += -Vector3.ONE * .0025

func on_size_change() -> void:
	## Needs to change the mesh offset
	
	create_BB_outline()
	
func toggle_selection(selected: bool) -> void:
	## Need to redo all effected edge chunk meshes
	
	if selected:
		outline_material.set_shader_parameter("current_color", UserPreferences.selection_color)
	else:
		outline_material.set_shader_parameter("current_color", UserPreferences.unselected_color)
	outline_object.mesh.surface_set_material(0, outline_material)

func toggle_outline(on: bool) -> void:
	if on:
		outline_object.show()
	else:
		outline_object.hide()

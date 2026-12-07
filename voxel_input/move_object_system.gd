extends Node
class_name MoveObjectSystem

var current_mouse_move: Vector2 = Vector2.ZERO
var actively_moving: bool = false
var current_mode: InputManager.InteractionMode
var pressed_dirs: Vector3 = Vector3.ONE
var last_pressed_dirs: Vector3 = Vector3.ONE
var average_selection_point: Vector3 = Vector3.ZERO
var slow_mode: bool = false
## doesnt work yet!
var grid_aligned: bool = true

var world_click: WorldClick
var object_selection: ObjectSelectionSystem
var edit_logging: EditLogging

var x_display_mesh := MeshInstance3D.new()
var y_display_mesh := MeshInstance3D.new()
var z_display_mesh := MeshInstance3D.new()

var direction_material: ShaderMaterial = load("res://materials/UI/direction_lines.tres")

var previous_obj_positions: Dictionary[int, Vector3]

func _ready():
	world_click = get_tree().current_scene.get_node("%WorldClick")
	object_selection = get_node("%ObjectSelectionSystem")
	edit_logging = get_node("%EditLogger")
	setup_move_visuals()
	UserPreferences.directional_colors_changed.connect(update_move_colors)
	
func _process(delta):
	if !actively_moving:
		return
	
	move_move_visuals()
		
	if pressed_dirs != last_pressed_dirs:
		update_move_lines()
		
	var offset: Vector3 = get_current_offset()
	var rounded_offset: Vector3i = Vector3i(offset)
	
	## make sure to add lights or whatever here
	if current_mode == InputManager.InteractionMode.object:
		var selected_objs: Dictionary[int, VoxelObject] = object_selection.currently_selected_objects
		for obj_id in selected_objs:
			selected_objs[obj_id].position = previous_obj_positions[obj_id] + Vector3(rounded_offset)

func move_mouse(diff: Vector2):
	## y is flipped on the viewport
	if slow_mode:
		diff *= .4
	diff.y = -diff.y
	current_mouse_move += diff


func start_move(mode: InputManager.InteractionMode) -> void:
	current_mode = mode
	actively_moving = true
	
	if current_mode == InputManager.InteractionMode.object:
		average_selection_point = Vector3.ZERO
		var selected_objs: Dictionary[int, VoxelObject] = object_selection.currently_selected_objects

		for obj_id in selected_objs:
			var object_pos: Vector3 = selected_objs[obj_id].position
			average_selection_point += object_pos + selected_objs[obj_id].dimensions / 2.0
			previous_obj_positions[obj_id] = object_pos

		if selected_objs.size() != 0:
			average_selection_point /= float(selected_objs.size())
		
	update_move_lines()

func finalize_move() -> void:		
	var offset: Vector3 = get_current_offset()
	var rounded_offset: Vector3i = Vector3i(offset)
	
	if current_mode == InputManager.InteractionMode.object:
		var selected_objects: Array[int] = object_selection.currently_selected_objects.keys()
		edit_logging.log_edit(EditLogging.EditType.model_move, [Vector3(rounded_offset), selected_objects])
	
	current_mouse_move = Vector2.ZERO
	actively_moving = false
	pressed_dirs = Vector3.ONE
	last_pressed_dirs = Vector3.ONE
	update_move_lines()

## factor zoom into this
func get_current_offset() -> Vector3:
	var mouse_data = world_click.get_forwards_pos()
	var dir: Vector3 = mouse_data[1]
	
	var offset: Vector3 = Vector3.ZERO
	offset.x = current_mouse_move.x * sin(dir.z) * pressed_dirs.x
	offset.y = current_mouse_move.y * pressed_dirs.y * pressed_dirs.y
	offset.z = current_mouse_move.x * -sin(dir.x) * pressed_dirs.z
	offset *= UserPreferences.object_grabbing_sensitivity * .2
		
	return offset

func cancel_move() -> void:
	if !actively_moving:
		return
	
	if current_mode == InputManager.InteractionMode.object:
		var selected_objs: Dictionary[int, VoxelObject] = object_selection.currently_selected_objects
		for obj_id in selected_objs:
			selected_objs[obj_id].position = previous_obj_positions[obj_id]
	
	current_mouse_move = Vector2.ZERO
	actively_moving = false
	pressed_dirs = Vector3.ONE
	last_pressed_dirs = Vector3.ONE
	update_move_lines()

func move_move_visuals() -> void:
	var pos: Vector3 = average_selection_point + get_current_offset()
	x_display_mesh.position = pos
	y_display_mesh.position = pos
	z_display_mesh.position = pos

func update_move_lines() -> void:
	if !actively_moving or object_selection.currently_selected_objects.size() == 0:
		x_display_mesh.hide()
		y_display_mesh.hide()
		z_display_mesh.hide()
		return
	
	var AABB_lower: Vector3 = Vector3(INF, INF, INF)
	var AABB_upper: Vector3 = Vector3(-INF, -INF, -INF)
	for object_id in object_selection.currently_selected_objects:
		var object: VoxelObject = object_selection.currently_selected_objects[object_id]
		var obj_AABB_lower: Vector3 = object.position
		var obj_AABB_upper: Vector3 = object.position + Vector3(object.dimensions)
		AABB_lower.x = min(AABB_lower.x, obj_AABB_lower.x)
		AABB_lower.y = min(AABB_lower.y, obj_AABB_lower.y)
		AABB_lower.z = min(AABB_lower.z, obj_AABB_lower.z)
		AABB_upper.x = max(AABB_upper.x, obj_AABB_upper.x)
		AABB_upper.y = max(AABB_upper.y, obj_AABB_upper.y)
		AABB_upper.z = max(AABB_upper.z, obj_AABB_upper.z)
	direction_material.set_shader_parameter("dimensions", (AABB_upper - AABB_lower) / 2.0)
	
	if pressed_dirs.x != 0.0:
		x_display_mesh.show()
	else:
		x_display_mesh.hide()
		
	if pressed_dirs.y != 0.0:
		y_display_mesh.show()
	else:
		y_display_mesh.hide()
		
	if pressed_dirs.z != 0.0:
		z_display_mesh.show()
	else:
		z_display_mesh.hide()

func setup_move_visuals() -> void:	
	x_display_mesh.mesh = ArrayMesh.new()
	y_display_mesh.mesh = ArrayMesh.new()
	z_display_mesh.mesh = ArrayMesh.new()
	
	var x_mesh_arrays: Array = [] 
	x_mesh_arrays.resize(Mesh.ARRAY_MAX)
	x_mesh_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(100000.0, 0.0, 0.0), Vector3(-100000.0, 0.0, 0.0)])
	
	var y_mesh_arrays: Array = [] 
	y_mesh_arrays.resize(Mesh.ARRAY_MAX)
	y_mesh_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0.0, 100000.0, 0.0), Vector3(0.0, -100000.0, 0.0)])

	var z_mesh_arrays: Array = [] 
	z_mesh_arrays.resize(Mesh.ARRAY_MAX)
	z_mesh_arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0.0, 0.0, 100000.0), Vector3(0.0, 0.0, -100000.0)])
	
	x_display_mesh.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, x_mesh_arrays)
	y_display_mesh.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, y_mesh_arrays)
	z_display_mesh.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, z_mesh_arrays)
	
	x_display_mesh.mesh.surface_set_material(0, direction_material)
	y_display_mesh.mesh.surface_set_material(0, direction_material)
	z_display_mesh.mesh.surface_set_material(0, direction_material)
	
	update_move_colors()
	
	add_child(x_display_mesh)
	add_child(y_display_mesh)
	add_child(z_display_mesh)
	
	x_display_mesh.hide()
	y_display_mesh.hide()
	z_display_mesh.hide()

func update_move_colors():
	direction_material.set_shader_parameter("x_color", UserPreferences.x_directional_color)
	direction_material.set_shader_parameter("y_color", UserPreferences.y_directional_color)
	direction_material.set_shader_parameter("z_color", UserPreferences.z_directional_color)
	

extends Node
class_name InteractionModeVisuals

var edit_mode_read_materal: ShaderMaterial = load("res://materials/stencil/edit_mode_read.tres")
@export var fade_time: float = 0.6
@export var current_fade_progress: float = 0.0
@export var rate: float = 0.0

var post_processing_mesh: AlwaysOnCamera
var selection_system: ObjectSelectionSystem

var edit_mode_objects: Array[EditModeVisualBoundary]

func _ready():
	selection_system = get_node("%ObjectSelectionSystem")
	
	post_processing_mesh = AlwaysOnCamera.new()
	post_processing_mesh.setup_with_material(edit_mode_read_materal)
	add_child(post_processing_mesh)

func _process(delta):
	if rate == 0.0:
		return
	print(current_fade_progress, " ", rate)
		
	current_fade_progress += delta / fade_time * rate
	current_fade_progress = clamp(current_fade_progress, 0.0, 1.0)
	edit_mode_read_materal.set_shader_parameter("progress", current_fade_progress)
	
	if current_fade_progress == 0.0 or current_fade_progress == 1.0:
		rate = 0.0

func enter_edit_mode() -> void:
	rate = 1.0
	for obj_id in selection_system.currently_selected_objects:
		var obj: VoxelObject = selection_system.currently_selected_objects[obj_id]
		var visual_boundary := EditModeVisualBoundary.new()
		
		visual_boundary.create_box(obj.dimensions)
		
		edit_mode_objects.append(visual_boundary)
		obj.add_child(visual_boundary)
	
func exit_edit_mode() -> void:
	rate = -5.0
	for boundary_obj in edit_mode_objects:
		boundary_obj.queue_free()
	edit_mode_objects.clear()

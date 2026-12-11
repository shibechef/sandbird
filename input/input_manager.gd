extends Node
class_name InputManager

@export var interaction_mode: InteractionMode = InteractionMode.object
@export var focus_mode: ActionFocusMode = ActionFocusMode.none
var last_mouse_pos: Vector2 = Vector2.ZERO
var mouse_held_time: float = 0.0
var mouse_held: bool = false

var selection_system: ObjectSelectionSystem
var paint_system: PaintSystem
var creation_system: ObjectCreationSystem
var color_palette_manager: ColorPaletteManager
var edit_logging: EditLogging
var move_obj_system: MoveObjectSystem
var camera_system: CameraSystem
var ui_manager: UIManager
var deletion_system: ObjectDeletionSystem
var interaction_mode_visuals: InteractionModeVisuals

var number_selection_sequence: String

func _ready():
	selection_system = get_node("%ObjectSelectionSystem")
	paint_system = get_node("%PaintSystem")
	creation_system = get_node("%ObjectCreationSystem")
	color_palette_manager = get_node("%ColorPaletteManager")
	edit_logging = get_node("%EditLogger")
	move_obj_system = get_node("%MoveObjectSystem")
	ui_manager = get_node("%UIManager")
	deletion_system = get_node("%ObjectDeletionSystem")
	interaction_mode_visuals = get_node("%InteractionModeVisuals")
	camera_system = get_tree().current_scene.get_node("%CameraSystem")
	reset_mouse_cursor()

func _process(delta):
	handle_mode_switching()
	
	if interaction_mode == InteractionMode.voxel:
		handle_edit_mode_inputs()
	elif interaction_mode == InteractionMode.object:
		handle_object_mode_inputs()
	
	handle_key_interaction()
	handle_grab_inputs()
	## Need to make this unique with other things that use 0-9
	handle_color_selection_inputs()
	save_number_input_chain()
	handle_mouse_held(delta)
	last_mouse_pos = get_viewport().get_mouse_position()

func _unhandled_input(event: InputEvent):
	handle_mouse_interaction(event)
	handle_scroll_wheel(event)

func _input(event):
	if interaction_mode == InteractionMode.voxel:
		if event.is_action_released("select"):
			paint_system.click_ended()
		if event.is_action_pressed("toggle_brush_erase"):
			paint_system.toggle_brush_eraser()

func handle_edit_mode_inputs() -> void:
	return

func handle_object_mode_inputs() -> void:
	if Input.is_action_just_pressed("create_new_object"):
		creation_system.create_new_object()


func handle_key_interaction():
	if Input.is_action_just_pressed("create_new_object"):
		creation_system.create_new_object()
	
	if Input.is_action_just_pressed("delete_object"):
		if selection_system.currently_selected_objects.size() != 0:
			for obj_id in selection_system.currently_selected_objects:
				var obj: VoxelObject = selection_system.currently_selected_objects[obj_id]
				deletion_system.delete_object(obj)
	
	## undo and redo overlap with ctrl z but need to be exclusive
	if Input.is_action_just_pressed("undo_action"):
		if !Input.is_action_pressed("redo_action"):
			edit_logging.undo_last_edit()
	if Input.is_action_just_pressed("redo_action"):
		edit_logging.redo_last_edit()
		
	if Input.is_action_just_pressed("ui_toggle"):
		ui_manager.toggle_UI()
		
func handle_grab_inputs() -> void:
	move_obj_system.slow_mode = Input.is_action_pressed("move_obj_slowly")
	
	if Input.is_action_just_pressed("select"):
		move_obj_system.finalize_move()
	
	if Input.is_action_just_pressed("move_obj_grid_aligned"):
		move_obj_system.grid_aligned = !move_obj_system.grid_aligned
	
	if Input.is_action_pressed("move_object"):
		var diff: Vector2 = get_viewport().get_mouse_position() - last_mouse_pos
		move_obj_system.move_mouse(diff)
	if Input.is_action_just_pressed("move_object"):
		Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		move_obj_system.start_move(interaction_mode)
	if Input.is_action_just_released("move_object"):
		reset_mouse_cursor()
		move_obj_system.finalize_move()
	
	var cur_vector = Vector3(
			Input.is_action_pressed("lock_x"),
			Input.is_action_pressed("lock_y"), 
			Input.is_action_pressed("lock_z"))
	
	if move_obj_system.actively_moving and Input.is_action_just_pressed("escape"):
		move_obj_system.cancel_move()
	
	if move_obj_system.actively_moving:
		if Input.is_action_just_pressed("lock_x") or \
		Input.is_action_just_pressed("lock_y") or \
		Input.is_action_just_pressed("lock_z"):
			move_obj_system.last_pressed_dirs = move_obj_system.pressed_dirs
			if cur_vector == move_obj_system.pressed_dirs:
				move_obj_system.pressed_dirs = Vector3.ONE
			else:
				move_obj_system.pressed_dirs = cur_vector

func handle_mouse_interaction(event: InputEvent) -> void:
	if interaction_mode == InteractionMode.object:
		if event.is_action_pressed("select"):
			selection_system.try_click()
	elif interaction_mode == InteractionMode.voxel:
		mouse_held = true

func handle_mouse_held(delta: float) -> void:
	if interaction_mode == InteractionMode.voxel:
		if Input.is_action_pressed("select") and mouse_held:
			paint_system.try_click(mouse_held_time)
			mouse_held_time += delta
		else:
			mouse_held_time = 0.0
			mouse_held = false

func handle_color_selection_inputs() -> void:
	if !Input.is_action_just_released("color_selection"):
		return
		
	if color_palette_manager.currently_selected_palette == 0:
		return
	
	var palette: VoxelColorPalette = color_palette_manager.all_palettes[color_palette_manager.currently_selected_palette]
	
	var color_num = int(number_selection_sequence) - 1
	if color_num < 0:
		color_num = 10
	
	if palette.color_order.size() <= color_num:
		## Maybe an out of bounds popup here
		return
		
	var color_id: int = palette.color_order[color_num]
	
	if Input.is_action_pressed("select_one"):
		if !color_palette_manager.currently_selected_colors.has(color_id):
			color_palette_manager.currently_selected_colors.append(color_id)
		else:
			color_palette_manager.currently_selected_colors.erase(color_id)
	elif Input.is_action_pressed("select_several"):
		if !color_palette_manager.currently_selected_colors.has(color_id):
			color_palette_manager.currently_selected_colors.append(color_id)
	else:
		color_palette_manager.currently_selected_colors = [color_id]

func handle_scroll_wheel(event: InputEvent) -> void:
	if event is not InputEventMouseButton:
		return

	if interaction_mode == InteractionMode.voxel and Input.is_action_pressed("change_brush_size"):
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			paint_system.change_brush_size(0.5)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			paint_system.change_brush_size(-0.5)
		return
		
	if camera_system.handle_scroll_motion(event):
		return

func save_number_input_chain() -> void:
	## Get any other action like moving or resizing
	if Input.is_action_pressed("color_selection"):
		if Input.is_action_just_pressed("1"):
			number_selection_sequence += "1"
		if Input.is_action_just_pressed("2"):
			number_selection_sequence += "2"
		if Input.is_action_just_pressed("3"):
			number_selection_sequence += "3"
		if Input.is_action_just_pressed("4"):
			number_selection_sequence += "4"
		if Input.is_action_just_pressed("5"):
			number_selection_sequence += "5"
		if Input.is_action_just_pressed("6"):
			number_selection_sequence += "6"
		if Input.is_action_just_pressed("7"):
			number_selection_sequence += "7"
		if Input.is_action_just_pressed("8"):
			number_selection_sequence += "8"
		if Input.is_action_just_pressed("9"):
			number_selection_sequence += "9"
		if Input.is_action_just_pressed("0"):
			number_selection_sequence += "0"
		if Input.is_action_just_pressed("decimal"):
			number_selection_sequence += "."
	else:
		number_selection_sequence = ""

func handle_mode_switching() -> void:
	if !Input.is_action_just_pressed("switch_edit_mode"):
		return
		
	if interaction_mode == InteractionMode.voxel:
		enter_object_mode()
	elif interaction_mode == InteractionMode.object:
		if selection_system.currently_selected_objects.size() != 0:
			enter_edit_mode()
		## TODO: Add a pop-up if nothing is selected

func enter_edit_mode() -> void:
	interaction_mode = InteractionMode.voxel
	selection_system.deselect_all_but_recent()
	selection_system.hide_unselected_borders()
	move_obj_system.cancel_move()
	reset_mouse_cursor()
	interaction_mode_visuals.enter_edit_mode()

func enter_object_mode() -> void:
	interaction_mode = InteractionMode.object
	selection_system.unhide_all_borders()
	reset_mouse_cursor()
	interaction_mode_visuals.exit_edit_mode()
	
func reset_mouse_cursor() -> void:
	match interaction_mode:
		InteractionMode.object:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		InteractionMode.voxel:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)

enum ActionFocusMode {
	none,
	grabbing,
	resizing,
	rotating
}

enum InteractionMode {
	object,
	voxel
} 

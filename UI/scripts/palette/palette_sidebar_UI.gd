extends Control
class_name PaletteSidebarUI

@export var single_palette_scene: PackedScene
@export var single_color_scene: PackedScene
@export var add_color_scene: PackedScene
@export var add_palette_scene: PackedScene

var color_selection: ColorSelectionInput
var palette_manager: ColorPaletteManager
var palette_properties: PalettePropertiesTab
var ui_manager: UIManager

var color_buttons: Dictionary[int, Button]

var min_dimensions: Vector2i = Vector2i(282, 22)

func _ready():
	color_selection = get_node("%ColorSelectionInput")
	palette_manager = get_node("%ColorPaletteManager")
	palette_properties = get_node("%ExtendedPaletteSidebarUI").get_node("%PalettePropertiesTab")
	ui_manager = get_node("%UIManager")

func fill_list(palettes: Array[VoxelColorPalette]) -> void:
	var v_box = get_node("%VBoxContainer")
	
	var children = v_box.get_children()
	for child in children:
		child.queue_free()
	
	for palette in palettes:
		add_palette(palette, v_box)
	
	var add_new_palette = add_palette_scene.instantiate()
	v_box.add_child(add_new_palette)
	var add_butt: Button = add_new_palette.get_node("%Button")
	add_butt.pressed.connect(palette_manager.add_new_palette)
	
func add_palette(palette: VoxelColorPalette, parent: Control) -> void:
	var palette_scene: Control = single_palette_scene.instantiate()
	parent.add_child(palette_scene)
	var grid: GridContainer = palette_scene.get_node("%GridContainer")
	
	var name_button: TextureButton = palette_scene.get_node("%NameButton")
	var name_label: Label = palette_scene.get_node("%NameLabel")
	name_button.pressed.connect(name_button_clicked.bind(palette))
	name_label.text = palette.palette_name
	
	## I like the + button being first so it doesn't move around
	var add_color_node = add_color_scene.instantiate()
	var add_butt: Button = add_color_node.get_node("%Button")
	add_butt.pressed.connect(palette_manager.add_new_color.bind(palette.id))
	grid.add_child(add_color_node)
	
	var colors_per_line: int = palette_scene.get_node("%GridContainer").columns
	
	var lines: int = ceili((palette.colors.size() + 1) / float(colors_per_line))
	var y_size: int = lines * 22
	palette_scene.custom_minimum_size.y = y_size
	palette_scene.get_node("%HBoxContainer").custom_minimum_size.y = y_size
	## rotated 90 degrees
	palette_scene.get_node("%NameLabel").custom_minimum_size.x = y_size - 2
	palette_scene.get_node("%NameLabel").position.y = y_size
	
	for color_id: int in palette.color_order:
		var palette_color: PaletteColor = palette.colors[color_id]
		var color: Color = palette_color.color
		var color_scene: Button = single_color_scene.instantiate()
		grid.add_child(color_scene)
		color_buttons[color_id] = color_scene

		color_scene.icon = get_gradient_text(color)
		
		color_scene.mouse_entered.connect(hover_color_button.bind(color_id))
		color_scene.mouse_exited.connect(unhover_color_button.bind(color_id))				
		color_scene.pressed.connect(color_selection.press_UI_button.bind(color_id))

func get_gradient_text(color: Color) -> GradientTexture2D:
	var text: GradientTexture2D = GradientTexture2D.new()
	text.gradient = Gradient.new()
	text.gradient.set_color(0, color)
	text.gradient.set_color(1, color)
	text.width = 22
	text.height = 22

	return text

func name_button_clicked(palette: VoxelColorPalette) -> void:
	if Input.is_action_pressed("export_import_asset"):
		ui_manager.palette_import_tab.export_item_clicked(palette)
		ui_manager.palette_import_tab.extend(true)
	else:
		palette_properties.open_and_fill(palette)

func hover_color_button(color_id: int) -> void:
	show_color_border(color_id)
	if !palette_manager.currently_selected_colors.has(color_id):
		change_button_border(color_id, UserPreferences.hover_color)

func unhover_color_button(color_id: int) -> void:
	if !palette_manager.currently_selected_colors.has(color_id):
		hide_color_border(color_id)

func select_color_button(color_id: int) -> void:
	show_color_border(color_id)
	change_button_border(color_id, UserPreferences.selection_color)

func deselect_color_button(color_id: int) -> void:
	if color_buttons[color_id].is_hovered():
		hover_color_button(color_id)
	else:
		hide_color_border(color_id)
		
func show_color_border(color_id: int) -> void:
	color_buttons[color_id].get_node("%Border").show()

func hide_color_border(color_id: int) -> void:
	color_buttons[color_id].get_node("%Border").hide()

func change_button_border(color_id: int, color: Color) -> void:
	var color_rects: Array[Node] = color_buttons[color_id].get_node("%Border").get_children()
	for rect: ColorRect in color_rects:
		rect.color = color

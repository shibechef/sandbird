extends Node
class_name ColorSelectionInput

var manager: ColorPaletteManager
var color_picking_tab: ColorPickingTab
var palette_sidebar_UI: PaletteSidebarUI
var palette_UIs: Dictionary[int, RadialMenu]

## Only for selecting colors with keys
@export var currently_selected_palette: int

func _ready():
	manager = get_node("%ColorPaletteManager")
	color_picking_tab = get_node("%ExtendedPaletteSidebarUI").get_node("%ColorPickingTab")
	palette_sidebar_UI = get_node("%PaletteSidebarUI")

func add_palette_UI(palette_id: int, menu: RadialMenu):
	palette_UIs[palette_id] = menu

	var colors: Dictionary[int, Color]
	var palette = manager.all_palettes[palette_id]
	
	for color_id in palette.color_order:
		colors[color_id] = palette.colors[color_id].color
	
	menu.make_children(colors)
	
	menu.on_press.connect(press_UI_button)

func press_UI_button(color_id: int) -> void:
	var selected = manager.currently_selected_colors.has(color_id)
	
	if Input.is_action_pressed("select_one"):
		if selected:
			deselect_color(color_id)
		else:
			select_color(color_id)
	elif Input.is_action_pressed("select_several"):
		select_color(color_id)
	else:
		if manager.currently_selected_colors.size() > 1 or !manager.currently_selected_colors.has(color_id):
			deselect_all()
		select_color(color_id)
	
func deselect_all() -> void:
	var colors = manager.currently_selected_colors.duplicate()
	for color in colors:
		deselect_color(color)

func select_color(color_id: int) -> void:
	var palette = manager.palette_by_color[color_id]
	var index = manager.all_palettes[palette].color_order.find(color_id)
	
	
	if !manager.currently_selected_colors.has(color_id):
		manager.currently_selected_colors.append(color_id)
	else:
		color_picking_tab.extend(true)
	
	palette_sidebar_UI.select_color_button(color_id)
	
	if palette_UIs.has(palette):
		var ui_element: TextureButton = palette_UIs[palette].get_child(index)
		ui_element.set_instance_shader_parameter("black_replacement", UserPreferences.selection_color)
		ui_element.set_pressed_no_signal(true)
	
	if manager.currently_selected_colors.size() < 2:
		color_picking_tab.set_new_color(manager.get_color_from_id(color_id).color)
	
func deselect_color(color_id: int) -> void:
	var palette = manager.palette_by_color[color_id]
	var index = manager.all_palettes[palette].color_order.find(color_id)
	
	palette_sidebar_UI.deselect_color_button(color_id)
	
	manager.currently_selected_colors.erase(color_id)
	if palette_UIs.has(palette):
		var ui_element: TextureButton = palette_UIs[palette].get_child(index)
		ui_element.set_instance_shader_parameter("black_replacement", UserPreferences.hover_color)
		ui_element.set_pressed_no_signal(false)

func update_sidebar_selections() -> void:
	for color_id in manager.currently_selected_colors:
		palette_sidebar_UI.select_color_button(color_id)

func select_palette(palette_id: int) -> void:
	return

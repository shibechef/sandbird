extends Node
class_name ColorPaletteManager

@export var palette_paths: Dictionary[String, String]
@export var all_palettes: Dictionary[int, VoxelColorPalette]
var palettes_by_order: Array[int]
## For finding which palette a color belongs to quickly
var palette_by_color: Dictionary[int, int]

var currently_selected_colors: Array[int]

var ui_manager: UIManager

func _ready():
	ready_palettes()
	ui_manager = get_node("%UIManager")
	call_deferred("update_color_UI")

func add_new_color(palette_id: int) -> void:
	var palette: VoxelColorPalette = all_palettes[palette_id]
	var id = randi()
	
	## Find the lowest UV index available
	var existing_UVs: Array[int]
	for color_id: int in palette.colors:
		existing_UVs.append(palette.colors[color_id].current_uv_index)
	existing_UVs.sort()
	
	palette.colors[id] = PaletteColor.new()
	palette.color_order.append(id)
	palette.colors[id].color = Color(randf(), randf(), randf())
	palette.colors[id].color_id = id
	palette.colors[id].palette_id = palette_id
	palette_by_color[id] = palette.id
		
	print(existing_UVs)
	for i in range(0, existing_UVs.size() + 1):
		if existing_UVs.has(i):
			continue

		palette.colors[id].current_uv_index = i
		break
	update_color_UI()

func update_color_UI() -> void:
	ui_manager.update_palette_sidebar(all_palettes.values())

func delete_color(palette: VoxelColorPalette, color_id: int) -> void:
	palette.colors.erase(color_id)
	palette_by_color.erase(color_id)

func add_existing_palette(palette: VoxelColorPalette) -> void:
	all_palettes[palette.id] = palette
	palettes_by_order.append(palette.id)
	for color_id in palette.colors:
		palette_by_color[color_id] = palette.id
	update_color_UI()

func add_palettes(palettes: Dictionary[int, VoxelColorPalette], order: Array[int]):
	all_palettes = palettes
	palettes_by_order = order
	for palette_id in palettes:
		var palette: VoxelColorPalette = palettes[palette_id]
		for color_id in palette.colors:
			palette_by_color[color_id] = palette_id
	call_deferred("update_color_UI")

func add_new_palette() -> void:
	var id = randi()
	
	var new_palette = VoxelColorPalette.new()
	var palette_name = "1"
	while all_palettes.has(palette_name):
		palette_name = str(int(palette_name) + 1)
	new_palette.palette_name = palette_name
	new_palette.id = id
	
	all_palettes[id] = new_palette
	add_new_color(id)
	update_color_UI()

func delete_palette(palette_id: int) -> void:
	all_palettes.erase(palette_id)

func ready_palettes() -> void:
	palette_paths = FileReader.get_palettes()
	
	for palette_id in all_palettes:
		if !palettes_by_order.has(palette_id):
			palettes_by_order.append(palette_id)
		
		var palette = all_palettes[palette_id]
		for color_id in palette.colors:
			palette_by_color[color_id] = palette_id
	
func get_color_from_id(color_id: int) -> PaletteColor:
	var palette: VoxelColorPalette = get_palette_from_color(color_id)
	if palette == null:
		return null
	return palette.colors[color_id]

func get_palette_from_color(color_id: int) -> VoxelColorPalette:
	if !palette_by_color.has(color_id):
		return null
	return all_palettes[palette_by_color[color_id]]

func voxel_has_null_color(voxel: VoxelData) -> bool:
	for color in voxel.face_colors:
		if get_color_from_id(color) == null:
			return true
	return false

extends Resource
class_name PaletteColor

@export var color: Color
@export var emission: float = 0.0
@export var palette_id: int
@export var color_id: int
## Very sensitive, do not change or the vertex UVs do not match up
@export var current_uv_index: int

var hsv_hue: float
var hsv_saturation: float
var hsl_hue: float
var hsl_saturation: float

var palette_manager: ColorPaletteManager
var cascade_solver: RadianceCascadeSolver

func _init():
	call_deferred("late_ready")

func late_ready() -> void:
	palette_manager = ProjectManager.current_project.get_node("%ColorPaletteManager")
	cascade_solver = ProjectManager.current_project.get_node("%RadianceCascadeSolver")
	update_hsv()
	update_hsl()
	update_material()
	update_cascade_texture()

func update_color():
	update_material()
	update_cascade_texture()

func update_material() -> void:
	assert(palette_manager.all_palettes.has(palette_id), "palette ID " + str(palette_id) + " missing")
	palette_manager.all_palettes[palette_id].update_texture()

func update_cascade_texture() -> void:
	cascade_solver.update_color(color_id, self)

func update_hsv():
	hsv_saturation = clamp(color.s, .01, .99)
	hsv_hue = clamp(color.h, .01, .99)

func update_hsl():
	hsl_saturation = clamp(color.ok_hsl_s, .01, .99)
	hsl_hue = clamp(color.ok_hsl_h, .01, .99)

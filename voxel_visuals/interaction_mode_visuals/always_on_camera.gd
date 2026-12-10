extends MeshInstance3D
class_name AlwaysOnCamera

## to ensure something visible is on camera at all times
## for shitcode reasons
## copied from old project

func setup_with_material(material: Material) -> void:
	mesh = QuadMesh.new()
	mesh.size = Vector2(2.0, 2.0)
	mesh.surface_set_material(0, material)

func _process(delta: float):
	var main_cam: Camera3D = get_viewport().get_camera_3d()
	global_position = main_cam.global_position - main_cam.global_transform.basis.z * 5.0

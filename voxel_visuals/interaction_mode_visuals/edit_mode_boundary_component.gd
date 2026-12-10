extends MeshInstance3D
class_name EditModeVisualBoundary

func create_box(dimensions: Vector3):
	var offset: Vector3 = Vector3.ONE * 0.05
	var verts: PackedVector3Array = MeshSystem.create_box(Vector3.ZERO - offset, dimensions + offset * 2.0)
	mesh = MeshSystem.create_mesh_instance(verts).mesh
	mesh.surface_set_material(0, load("res://materials/stencil/edit_mode_write.tres"))

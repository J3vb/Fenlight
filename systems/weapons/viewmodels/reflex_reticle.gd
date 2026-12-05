## Projects the gameplay aim ray onto the visible polygon of a flat reflex sight lens.
class_name ReflexReticle
extends MeshInstance3D

@export var lens: MeshInstance3D
var _plane: Plane
var _outline: PackedVector2Array


func _ready() -> void:
	var surface: Array = lens.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = surface[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = surface[Mesh.ARRAY_NORMAL]
	_plane = Plane(normals[0].normalized(), vertices[0])
	var points: PackedVector2Array = []
	for vertex: Vector3 in vertices:
		points.append(Vector2(vertex.x, vertex.y))
	_outline = Geometry2D.convex_hull(points)


func align_to(camera: Camera3D) -> void:
	if not camera or not camera.is_inside_tree() or not lens.is_inside_tree():
		hide()
		return
	var to_lens: Transform3D = lens.global_transform.affine_inverse()
	var direction: Vector3 = to_lens.basis * -PlayerCamera.aim_of(camera).z
	var hit: Variant = _plane.intersects_ray(to_lens * camera.global_position, direction)
	if hit == null or not Geometry2D.is_point_in_polygon(Vector2(hit.x, hit.y), _outline):
		hide()
		return
	global_position = lens.to_global(hit)
	show()

extends MultiMeshInstance3D
## Fixed geometry: animate the links with transforms instead of freeing GPU mesh buffers.
const SEGMENTS := 16
var _count := 0

func _init() -> void:
	var link := CylinderMesh.new()
	link.top_radius = 1.0; link.bottom_radius = 1.0; link.height = 1.0
	link.radial_segments = 6; link.rings = 1
	link.cap_top = false; link.cap_bottom = false
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = link
	multimesh.instance_count = 5 * SEGMENTS
	multimesh.visible_instance_count = 0

func update_curves(curves: Array) -> void:
	_count = 0
	var bounds := AABB(curves[0][0][0], Vector3.ZERO)
	for curve in curves:
		var path := U.catmull(curve[0], SEGMENTS)
		var radius: float = curve[1]
		for i in SEGMENTS:
			var a := path[i]; var b := path[i + 1]
			multimesh.set_instance_transform(_count, segment_transform(a, b, radius))
			bounds = bounds.expand(a).expand(b)
			_count += 1
	multimesh.custom_aabb = bounds.grow(0.03)
	multimesh.visible_instance_count = _count

static func segment_transform(a: Vector3, b: Vector3, radius: float) -> Transform3D:
	var length_ := a.distance_to(b)
	var y := (b - a) / maxf(length_, 0.00001)
	if length_ < 0.00001: y = Vector3.UP
	var x := y.cross(Vector3.FORWARD)
	if x.length_squared() < 0.001: x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	# Slight overlap closes seams at bends while retaining the original chain radius.
	var basis_ := Basis(x * radius, y * (length_ + radius * 0.4), z * radius)
	return Transform3D(basis_, (a + b) * 0.5)

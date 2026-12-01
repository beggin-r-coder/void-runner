class_name ObstacleNode
extends StaticBody3D
## Pooled hazard: one StaticBody with a collision shape sized exactly to the
## ObstacleSpec and a unit visual mesh scaled to match.

var kind: int
var spec: ObstacleSpec
var hazard_name: String = ""
var mesh_instance: MeshInstance3D
var shape_node: CollisionShape3D
var mat_on: Material       ## LASER: lit bar
var mat_off: Material      ## LASER: dim emitter line
var _laser_state: int = -1
var _fresh: bool = false


func _init(p_kind: int) -> void:
	kind = p_kind
	collision_layer = 2
	collision_mask = 0
	mesh_instance = MeshInstance3D.new()
	add_child(mesh_instance)
	shape_node = CollisionShape3D.new()
	match kind:
		ObstacleSpec.Kind.BOX:
			shape_node.shape = BoxShape3D.new()
		ObstacleSpec.Kind.SPHERE:
			shape_node.shape = SphereShape3D.new()
		_:
			shape_node.shape = CylinderShape3D.new()
	add_child(shape_node)


func configure(p_spec: ObstacleSpec, mesh: Mesh, mat: Material, p_name: String) -> void:
	spec = p_spec
	hazard_name = p_name
	spec.reset_live()
	position = spec.center
	rotation = Vector3.ZERO
	_laser_state = -1
	_fresh = true
	mat_on = mat
	mesh_instance.mesh = mesh
	mesh_instance.material_override = mat
	mesh_instance.rotation = Vector3.ZERO
	shape_node.rotation = Vector3.ZERO
	match kind:
		ObstacleSpec.Kind.BOX:
			(shape_node.shape as BoxShape3D).size = spec.size * 2.0
			mesh_instance.scale = spec.size
		ObstacleSpec.Kind.SPHERE:
			(shape_node.shape as SphereShape3D).radius = spec.size.x * 0.94
			mesh_instance.scale = Vector3.ONE * spec.size.x
		ObstacleSpec.Kind.CYL_V:
			var c := shape_node.shape as CylinderShape3D
			c.radius = spec.size.x
			c.height = spec.size.y * 2.0
			mesh_instance.scale = Vector3(spec.size.x, spec.size.y, spec.size.x)
		ObstacleSpec.Kind.CYL_H:
			var c2 := shape_node.shape as CylinderShape3D
			c2.radius = spec.size.y
			c2.height = spec.size.x * 2.0
			shape_node.rotation = Vector3(0, 0, PI * 0.5)
			mesh_instance.rotation = Vector3(0, 0, PI * 0.5)
			mesh_instance.scale = Vector3(spec.size.y, spec.size.x, spec.size.y)


## Moves the hazard (and its collider) to its pose at run time t.
func animate(t: float) -> void:
	spec.animate(t)
	if spec.motion == ObstacleSpec.Motion.LASER:
		# 0 off, 1 warning flicker, 2 on
		var st := 2 if spec.live_on else (1 if spec.live_warn else 0)
		var lit := st == 2 or (st == 1 and fposmod(t, 0.12) < 0.06)
		var key := (2 if lit else 0) + (1 if st == 2 else 0)
		if key != _laser_state:
			_laser_state = key
			mesh_instance.material_override = mat_on if lit else mat_off
			var thin := 1.0 if lit else 0.35
			if spec.kind == ObstacleSpec.Kind.CYL_H:
				mesh_instance.scale = Vector3(spec.size.y * thin, spec.size.x, spec.size.y * thin)
			else:
				mesh_instance.scale = Vector3(spec.size.x * thin, spec.size.y, spec.size.x * thin)
			shape_node.set_deferred("disabled", st != 2)
		return
	position = spec.center + spec.live_offset
	rotation.z = spec.live_rot
	if _fresh:
		_fresh = false
		reset_physics_interpolation()  # no tween from the rest pose


func on_acquire() -> void:
	visible = true
	shape_node.set_deferred("disabled", false)


func on_release() -> void:
	visible = false
	shape_node.set_deferred("disabled", true)

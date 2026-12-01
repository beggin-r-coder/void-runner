class_name WormholeDressing
extends Node3D
## Bonus-zone scenery: a swirling energy tunnel (radius 13 m, well outside
## the flight envelope) with glowing hoops rushing past.

const RADIUS := 13.0
var materials: GameMaterials
var _tube: MeshInstance3D
var _hoops: Array[MeshInstance3D] = []


func build() -> void:
	_tube = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS
	cm.bottom_radius = RADIUS
	cm.height = 100.0
	cm.radial_segments = 32
	cm.rings = 6
	cm.cap_top = false
	cm.cap_bottom = false
	_tube.mesh = cm
	_tube.material_override = materials.shared["wormhole"]
	_tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tube.rotation = Vector3(PI * 0.5, 0, 0)
	add_child(_tube)
	var tm := TorusMesh.new()
	tm.inner_radius = 11.6
	tm.outer_radius = 12.2
	tm.rings = 48
	tm.ring_segments = 6
	for i in 4:
		var h := MeshInstance3D.new()
		h.mesh = tm
		h.material_override = materials.shared["wormhole_hoop"]
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.rotation = Vector3(PI * 0.5, 0, 0)
		add_child(h)
		_hoops.append(h)


func randomize_layout(rng: RandomNumberGenerator, length: float, _tm: Dictionary) -> void:
	_tube.scale = Vector3(1, length / 100.0, 1)
	_tube.position = Vector3(0, 0, -length * 0.5)
	for i in _hoops.size():
		_hoops[i].position = Vector3(0, 0, -length * (i + 0.5) / _hoops.size() + rng.randf_range(-4.0, 4.0))


func on_acquire() -> void:
	visible = true


func on_release() -> void:
	visible = false

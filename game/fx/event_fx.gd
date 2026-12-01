class_name EventFX
extends Node3D
## Atmosphere for world events: a background meteor shower (camera-local
## streaks falling far ahead) and the ship's headlight for blackouts.

var meteors: GPUParticles3D
var headlight: SpotLight3D
var _mat: ShaderMaterial


func setup(cam: Camera3D, ship: Node3D, mats: GameMaterials) -> void:
	meteors = GPUParticles3D.new()
	meteors.name = "Meteors"
	meteors.amount = 28
	meteors.lifetime = 2.6
	meteors.local_coords = true
	meteors.emitting = false
	meteors.position = Vector3(0, 0, 0)
	meteors.visibility_aabb = AABB(Vector3(-260, -120, -420), Vector3(520, 260, 440))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(150, 12, 90)
	pm.emission_shape_offset = Vector3(20, 85, -230)
	pm.direction = Vector3(-0.45, -1.0, 0.15)
	pm.spread = 8.0
	pm.initial_velocity_min = 70.0
	pm.initial_velocity_max = 120.0
	pm.gravity = Vector3.ZERO
	pm.particle_flag_align_y = true
	pm.scale_min = 0.7
	pm.scale_max = 1.4
	meteors.process_material = pm
	var streak := BoxMesh.new()
	streak.size = Vector3(0.7, 18.0, 0.7)
	meteors.draw_pass_1 = streak
	_mat = mats.shared["meteor_streak"]
	meteors.material_override = _mat
	meteors.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(meteors)

	headlight = SpotLight3D.new()
	headlight.name = "Headlight"
	headlight.spot_range = 85.0
	headlight.spot_angle = 26.0
	headlight.spot_attenuation = 0.6
	headlight.light_color = Color(0.85, 0.93, 1.0)
	headlight.light_energy = 0.0
	headlight.shadow_enabled = false
	headlight.position = Vector3(0, 0.2, -2.0)
	headlight.visible = false
	ship.add_child(headlight)


func set_meteors(on: bool, color: Color = Color(1.0, 0.55, 0.2)) -> void:
	if on and not meteors.emitting:
		_mat.set_shader_parameter("color", color)
	meteors.emitting = on


func set_headlight(level: float) -> void:
	headlight.visible = level > 0.01
	headlight.light_energy = level * 9.0

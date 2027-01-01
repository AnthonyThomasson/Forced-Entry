extends MeshInstance3D
## Objects domain, the signal lamp's knob behind a motor post, glowing the colour its post says
## (`CheckpointSolid.lamp`): dyed when the post says it turned, never each frame.

## The motor post whose colour it shows.
var _post: CheckpointSolid


## The knob of motor post `post`, in its frame.
static func build(post: CheckpointSolid) -> MeshInstance3D:
	var radius := CheckpointMeshConfig.lamp_radius
	var knob: MeshInstance3D = load("res://scenes/objects/checkpoint/checkpoint_lamp.gd").new()
	knob.mesh = MeshCache.fetch(
		MeshCache.key("checkpoint_lamp", Vector2.ONE * radius, Color.WHITE),
		func() -> Mesh:
			var kit := MeshKit.new()
			kit.sphere(Vector3.ZERO, radius, Color.WHITE)
			return kit.build()
	)
	knob.material_override = ToonMaterial.shared()
	knob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshNodes.place(knob, Vector3(0.0, CheckpointMeshConfig.lamp_height,
			CheckpointMeshConfig.lamp_back))
	knob.watch(post)
	return knob


## Show what `post`'s lamp shows, now and at each turn.
func watch(post: CheckpointSolid) -> void:
	_post = post
	post.lights_changed.connect(_dye)
	_dye()


## Take the colour the post says now.
func _dye() -> void:
	MeshNodes.base_color(self, _post.lamp)
	MeshNodes.glow(self, _post.lamp)

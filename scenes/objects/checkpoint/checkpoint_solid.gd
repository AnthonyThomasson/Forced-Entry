class_name CheckpointSolid
extends Node2D
## Objects domain, one still piece of a checkpoint's hardware (`CheckpointHardware`): a motor post,
## the rest post between the lanes, a gate's post, the booth, a jersey barrier or a run of
## chain-link fence. The plan handle at its middle (groups `TwinSpace.BODIES` and `HARD`), its
## local x along its length, its still 3D twin built by `CheckpointTwins`.
##
## It is hittable (interface 3) so a round stops on it, but takes nothing: no hit moves it, breaks
## it or wears it, and it has no shove, no interaction and no door contract. The fence, the posts
## but the motor posts and the rest post are seen through. The rest post stands between the two
## driving lanes, on a layer no walker or vehicle meets (`TWIN_WALKOVER`), so a car off its lane's
## middle does not snag on it.
##
## A booth and a motor post give light (`get_lights`, interface 20). A motor post's is its arm's
## signal lamp (`bear_lamp`): red while the arm is down or moving, green once it is up,
## `lights_changed` saying it turned.

## A light's colour changed.
signal lights_changed

## The still pieces' meshes, whose barrier profile the collider steps with.
const Still := preload("res://scenes/objects/checkpoint/checkpoint_still_meshes.gd")
## The kinds.
const MOTOR_POST := &"motor_post"
const REST_POST := &"rest_post"
const GATE_POST := &"gate_post"
const BOOTH := &"booth"
const BARRIER := &"barrier"
const FENCE := &"fence"
## What a bullet meets: metal or concrete no round punches through (`stop_power`).
const STOPS_ALL := 1.0e9
## The kinds sight looks through.
const SEE_THROUGH: Array[StringName] = [REST_POST, GATE_POST, FENCE]
## How high (px) the wall that holds vehicles off a barrier stands: over a car's belt, and far
## deeper than a vehicle drives into it in one physics step (21 px at a car's top speed), so that it
## is pushed back and never up. A barrier's foot alone, just over a raised hull, is a ramp.
const STOPPER_TOP := 46.0
## How far (px) the wall stands proud of the road and back faces of the barriers' feet. A hull
## sliding along it rests inside its face by the solver's slop (0.3 px), and would still catch the
## end of a foot across a joint were the feet flush with that face.
const STOPPER_PROUD := 0.5

## Which of the kinds it is.
var kind: StringName
## The footprint along local x and y, px.
var size := Vector2.ZERO
## Which of `CheckpointMeshConfig.wears` it is worn as (a barrier, a fence).
var variant := 0
## -1 or 1: which way a booth faces the road, and the side the booth and gate stand on.
var side := 1
## The span of the stop line a rest post's mesh paints across the lanes, px.
var line_span := 0.0
## The barriers of the run this one is the first of (`join`), itself among them; empty on the rest
## and on every other kind.
var run: Array[CheckpointSolid] = []
## The arm whose lamp a motor post bears (null: no lamp).
var arm: CheckpointArm
## The colour that lamp shows.
var lamp := Color.BLACK


func _enter_tree() -> void:
	add_to_group(TwinSpace.BODIES)
	add_to_group(TwinSpace.HARD)


## Bear the signal lamp of `of`: its colour now and at each change of the arm.
func bear_lamp(of: CheckpointArm) -> void:
	arm = of
	arm.changed.connect(_heed_arm)
	_heed_arm()


## Make `barriers`, a straight run of them in order, one wall to vehicles: the first holds it.
static func join(barriers: Array[CheckpointSolid]) -> void:
	barriers[0].run = barriers.duplicate()


## The lights the piece gives (interface 20): a motor post its lamp, the booth its windows' light.
func get_lights() -> Array:
	if kind == MOTOR_POST and arm != null:
		return [_light(Vector2(0.0, CheckpointMeshConfig.lamp_back), lamp,
				CheckpointMeshConfig.lamp_light)]
	if kind == BOOTH:
		# out on the road's side of the booth
		var out := Vector2(-side * (size.x * 0.5 + 10.0), 0.0)
		return [_light(out, CheckpointArtConfig.window, CheckpointMeshConfig.booth_light)]
	return []


## Metal or concrete no round punches through (interface 3).
func get_surface() -> Dictionary:
	var concrete := kind == BARRIER
	return {
		"penetration": 100.0,
		"material": &"stone" if concrete else &"metal",
		"color": CheckpointArtConfig.concrete if concrete else CheckpointArtConfig.steel,
		"stop_power": STOPS_ALL,
		"transparent": SEE_THROUGH.has(kind),
	}


## A hit throws sparks or chips and nothing else (interface 3).
func take_hit(hit: HitInfo) -> void:
	Physics.spawn_debris(get_parent(), hit, get_surface())


## The twin layer it stands on: the world's, but the rest post, which no mover meets.
func twin_layer() -> int:
	return PhysicsLayers.TWIN_WALKOVER if kind == REST_POST else PhysicsLayers.TWIN_WORLD


## The shapes of its still body, in the frame of this node.
func twin_shapes() -> Array[CollisionShape3D]:
	match kind:
		GATE_POST:
			var disc := CircleShape2D.new()
			disc.radius = size.x * 0.5
			var high := CheckpointMeshConfig.gate_post_height
			return [TwinShapes.lift(disc, Transform2D.IDENTITY, 0.0, high)]
		BARRIER:
			var high := CheckpointHardwareConfig.barrier_height
			var knee := high * Still.KNEE / Still.PROFILE.y
			return [
				_box(size, 0.0, knee),
				_box(Vector2(size.x, size.y * 0.5), knee, CheckpointHardwareConfig.barrier_height),
			]
		MOTOR_POST:
			return [_box(size, 0.0, CheckpointMeshConfig.motor_post_height)]
		REST_POST:
			return [_box(size, 0.0, CheckpointMeshConfig.rest_post_height)]
		BOOTH:
			return [_box(size, 0.0, CheckpointMeshConfig.roof_top)]
	return [_box(size, 0.0, CheckpointHardwareConfig.fence_height)]


## The shape, in the frame of this node, of what holds vehicles alone (`TWIN_BARRIER`): the feet of
## a run of barriers and the joints between them, carried up to `STOPPER_TOP`, one unbroken box, as
## a hull sliding along catches the end of a barrier across a joint. Null but on a run's first.
func stopper_shape() -> CollisionShape3D:
	if run.is_empty():
		return null
	var foot := Rect2(-size * 0.5, size)
	for barrier in run:
		var half := barrier.size * 0.5
		var placed := transform.affine_inverse() * barrier.transform
		foot = foot.merge(placed * Rect2(-half, barrier.size))
	foot = foot.grow_individual(0.0, STOPPER_PROUD, 0.0, STOPPER_PROUD)
	return TwinShapes.box(foot, Transform2D.IDENTITY, 0.0, STOPPER_TOP)


## A steady light of `colour` at `at`, `row` its `[energy, radius, height]`.
func _light(at: Vector2, colour: Color, row: Array) -> Dictionary:
	return {
		"offset": at, "turn": 0.0, "colour": colour, "energy": float(row[0]),
		"radius": float(row[1]), "lift": float(row[2]), "shape": &"round", "rhythm": [],
		"room_light": false, "street": false, "height": &"overhead", "rides": false,
	}


## Turn the lamp when the arm's state asks another colour.
func _heed_arm() -> void:
	var colour := CheckpointArtConfig.lamp_open if arm.is_open() else CheckpointArtConfig.lamp_shut
	if colour != lamp:
		lamp = colour
		lights_changed.emit()


## A box over a footprint `across` px, centred, from `base` to `top` px.
func _box(across: Vector2, base: float, top: float) -> CollisionShape3D:
	return TwinShapes.box(Rect2(-across * 0.5, across), Transform2D.IDENTITY, base, top)

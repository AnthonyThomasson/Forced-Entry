extends UnitSuite
## Native unit suite for `ViewWatch` and a solid a free 3D body leads (`docs/player-vision.md` V1):
## its pose is that body's, in all three axes. The seam is the one of `view_watch_handles_suite.gd`,
## with a twin that leads: a plan handle in the tree that never moves, its 3D body moved by hand.
## The simulation test of the behaviour is `vision/cone_follows_a_toppling_solid`.

const Watch := preload("res://scenes/vision/view_watch.gd")
## Where the viewer stands: out of reach of the world's origin, where other tests' bodies are.
const ORIGIN := Vector2(3000.0, 3000.0)
const FACING := Vector2.RIGHT


func _sight() -> Dictionary:
	return {
		"fov_degrees": 110.0,
		"view_distance": 2520.0,
		"awareness_radius": 48.0,
		"eye_height": 69.4,
	}


## A solid 90 px tall over `footprint` (px, about its foot) at `at`, led by a 3D body: that body.
func _led(at: Vector2, footprint: Rect2) -> LedTwin:
	var handle: Node2D = auto_free(Node2D.new())
	handle.add_to_group(TwinSpace.BODIES)
	handle.position = at
	add_child(handle)
	var body: LedTwin = auto_free(LedTwin.new())
	body.freeze = true
	body.add_child(TwinShapes.box(footprint, Transform2D.IDENTITY, 0.0, 90.0))
	add_child(body)
	body.global_transform = PlanSpace.lift_transform(Transform2D(0.0, at))
	handle.set_meta(TwinSpace.TWIN_META, body)
	return body


## A watch that hears a twin space (only such a one poses a solid by its leader), settled.
func _settled() -> Watch:
	var space: TwinSpace = auto_free(TwinSpace.new())
	var watch := Watch.new()
	watch.attach(get_tree(), [], space)
	for i in 3:
		watch.stale(ORIGIN, FACING, _sight())
		_rebuilt(watch)
	return watch


## Told of a rebuild, and of the one after it (a rebuild made while a blocker moved is repeated).
func _rebuilt(watch: Watch) -> void:
	for i in 2:
		watch.built(ORIGIN, FACING, _sight())


## A turn about the foot moves no origin: it counts by the extent it swings, about any axis. Over
## the 90 px height 0.0001 rad is under 0.01 px and 0.003 rad is over the 0.05 px bound.
func test_a_led_body_turning_in_place_counts_by_the_extent_it_swings() -> void:
	var body := _led(ORIGIN + Vector2(300.0, 0.0), Rect2(-7.0, -30.0, 14.0, 60.0))
	var watch := _settled()
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		body.rotate(axis, 0.0001)
		assert_bool(watch.world_changed(_sight())).is_false()
		body.rotate(axis, 0.003)
		assert_bool(watch.world_changed(_sight())).is_true()
		_rebuilt(watch)
	watch.detach()


## A thin pole 80 px behind the viewer, past the 48 px bubble: its 2 px footprint reaches no ray,
## but leaning half a radian toward the viewer its top is inside the bubble and still above the eye.
func test_a_tall_led_body_reaches_the_view_by_its_height() -> void:
	var body := _led(ORIGIN + Vector2(-80.0, 0.0), Rect2(-1.0, -1.0, 2.0, 2.0))
	var watch := _settled()
	assert_bool(watch.world_changed(_sight())).is_false()
	body.rotate(Vector3.BACK, -0.5)
	assert_bool(watch.world_changed(_sight())).is_true()
	watch.detach()


## What `TwinSpace.leader_of` takes for a free 3D body: a `RigidBody3D` with a `push`.
class LedTwin:
	extends RigidBody3D


	func push(_impulse: Vector2, _at: Vector2, _height: float) -> void:
		pass

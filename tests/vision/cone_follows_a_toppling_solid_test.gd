extends GameTest
## V1 cost (`docs/player-vision.md`): a solid that topples is a blocker that moves. A free body
## tips about its foot, so what stands at the eye's height travels while its plan footprint's place
## hardly does; the cone shown must still follow it. A still viewer looks at a shut door that is
## knocked down, and then at a wardrobe that is toppled, and a checker
## (`tests/_vision/cone_checker.gd`) holds the view's polygon to the reference cone of the live
## world in every frame it publishes or is settled in.

const Probe := preload("res://tests/_vision/vision_probe.gd")
const Checker := preload("res://tests/_vision/cone_checker.gd")
const EYE_AT := Vector2(450, 250)
const DOOR_Y := 250.0
const WARDROBE_AT := Vector2(580, 130)
## The frames a fall is watched for: a leaf or a wardrobe is down and at rest well within them.
const FALL_FRAMES := 150
## The push (px/s of the piece's own weight) and the height (px) it is given at, to topple it.
const TOPPLE_SPEED := 260.0
const TOPPLE_HEIGHT := 75.0
## No backstop rebuild within the test: the cone follows a fall only by what the watch sees, so no
## stale frame is hidden by where the backstop happens to fall.
const NO_BACKSTOP := 100_000


func describe() -> Dictionary:
	return {
		"name": "The cone follows a solid as it topples",
		"description": "A still viewer watches a door knocked down and a wardrobe toppled: every "
			+ "cone shown is the cone a fresh rebuild gives of the world as it is.",
		"tags": ["vision", "scripted"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.layout(Probe.ROOMS, [Probe.doorway(DOOR_Y, "hollow", "flush", "hollow")])
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.switch(&"vision.enabled", true)
	s.set_static(VisionConfig, &"rebuild_every", NO_BACKSTOP)
	s.object(&"wardrobe", "wardrobe", WARDROBE_AT, { "rotated": true })
	s.actor(&"eye", &"puppet", EYE_AT)
	s.view(&"eye")


func run(t: TestContext) -> void:
	var view := Probe.view(t)
	if not t.require(view != null, "the world has a view"):
		return
	var eye := t.actor(&"eye")
	var facing := Vector2.from_angle(-0.25)
	if not t.require(await Probe.place(t, eye, EYE_AT, facing), "the viewer faces the door"):
		return
	await t.frames(20)
	var door: Node2D = t.object(&"hollow")
	var knock := func() -> void: door.take_damage(10_000.0)
	if not await _falls(t, view, eye, "the knocked-down door", knock):
		return
	if not t.require(door.is_down(), "premise: the door was knocked down"):
		return
	var piece: Node2D = t.object(&"wardrobe")
	var topple := func() -> void:
		Knockback.push(
			piece,
			Vector2.RIGHT * TOPPLE_SPEED * piece.get_mass(),
			Vector2.ZERO,
			TOPPLE_HEIGHT,
		)
	if not await _falls(t, view, eye, "the toppled wardrobe", topple):
		return
	var lead := TwinSpace.leader_of(piece)
	t.require(
		lead != null and lead.global_basis.y.normalized().y < 0.5,
		"premise: the wardrobe toppled",
	)


## Do `fell` and watch the fall to its end with a checker of its own: no frame of it holds a cone
## other than a fresh rebuild's. False when the premise fails: the fall changed nothing that is
## seen.
func _falls(
	t: TestContext,
	view: PlayerView,
	eye: Node2D,
	what: String,
	fell: Callable,
) -> bool:
	var checker := Checker.new(view, eye)
	t.world.add_child(checker)
	await t.frames(5)
	var changed := checker.changed
	fell.call()
	await t.frames(FALL_FRAMES)
	checker.queue_free()
	var seen := checker.changed > changed
	if not t.require(seen, "premise: %s changes what the viewer sees" % what):
		return false
	t.check(
		checker.wrong() == 0,
		"%s: %d frames held a cone other than a fresh rebuild's: %s"
		% [what, checker.wrong(), checker.report()],
	)
	return true

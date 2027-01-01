extends GameTest
## A civilian who joins the match passes a security checkpoint, and one taken out of it
## (`MatchCivilians.leave`, `docs/civilians.md` CV18) holds no arm or gate (`docs/checkpoints.md`
## CP14): a part waiting to shut on it shuts once it is gone, and a gate it opened and left the
## match from the swing of, before anyone asked it to shut, shuts when next asked and opens for the
## next.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
## In the city, before the gate.
const BEFORE_GATE := Vector2(236, -60)
## In the gate's swing, and past it: outward of the gate and the unseen line.
const IN_GATE := Vector2(236, -325)
const PAST_Y := -330.0
## Under the out arm.
const UNDER_ARM := Vector2(75, -290)
const CAR_CLEAR := Vector2(75, 150)
## Longer than an arm or the gate takes to shut.
const SHUTS := 1.3


func describe() -> Dictionary:
	return {
		"name": "A civilian who leaves holds no checkpoint arm or gate",
		"description": "A joined civilian walks through the gate; civilians taken out of the match "
			+ "under the gate, under an arm, or with a request never closed leave nothing held.",
		"tags": ["checkpoint", "objects", "arm", "gate", "civilian", "crowd"],
		"timeout": 40.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(CAR_CLEAR.x, CAR_CLEAR.y), -PI * 0.5)
	s.actor(&"driver", &"puppet", Maps.at(-100, 700), { "faction": Factions.CIVILIAN })


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	var crowd: MatchCivilians = t.world.match_handle.crowd
	await _walks_through_then_leaves_under_the_gate(t, crowd, checkpoint.gate)
	await _leaves_with_its_request_open(t, crowd, checkpoint.gate)
	await _leaves_under_an_arm(t, crowd, checkpoint.arm_out)


## One joined walks through the gate and past the line, then stands in the gate's swing and leaves.
func _walks_through_then_leaves_under_the_gate(
	t: TestContext,
	crowd: MatchCivilians,
	gate: CheckpointPart,
) -> void:
	var civilian := await _join(t, crowd, BEFORE_GATE)
	if civilian == null:
		return
	t.check(gate.request_open(civilian), "a civilian who joined opens the gate")
	await t.seconds(1.2)
	civilian.movement.move_input = Maps.dir(0, -1)
	var through := func() -> bool: return civilian.global_position.y < Maps.at(0, PAST_Y).y
	t.check(await t.until(through, 8.0), "it walks through the gate and past the unseen line")
	civilian.movement.move_input = Vector2.ZERO
	civilian.global_position = Maps.at(IN_GATE.x, IN_GATE.y)
	await t.frames(3)
	gate.request_close()
	await t.seconds(SHUTS)
	if not t.require(gate.is_open(), "premise: the gate stays open on it"):
		return
	crowd.leave(civilian)
	await t.seconds(SHUTS)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "the gate shuts once it has left the match")


## One opens the gate and leaves from its swing before anyone asks it to shut.
func _leaves_with_its_request_open(
	t: TestContext,
	crowd: MatchCivilians,
	gate: CheckpointPart,
) -> void:
	var first := await _join(t, crowd, BEFORE_GATE)
	if first == null:
		return
	t.require(gate.request_open(first), "premise: it opens the gate")
	await t.seconds(1.2)
	first.global_position = Maps.at(IN_GATE.x, IN_GATE.y)
	await t.frames(3)
	crowd.leave(first)
	await t.frames(3)
	gate.request_close()
	await t.seconds(SHUTS)
	t.expect_near(gate.open_amount(), 0.0, 0.001, "asked to shut after it left, the gate shuts")
	var next := await _join(t, crowd, BEFORE_GATE)
	if next == null:
		return
	t.check(gate.request_open(next), "and opens for the next civilian")
	await t.seconds(1.2)
	t.check(gate.is_open(), "all the way")
	crowd.leave(next)
	gate.request_close()
	await t.seconds(SHUTS)


## One stands under the out arm as it is asked to shut, and leaves.
func _leaves_under_an_arm(t: TestContext, crowd: MatchCivilians, arm: CheckpointPart) -> void:
	var car := t.vehicle(&"car") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", car, &"front_left"), "the civilian gets in"
	):
		return
	t.require(arm.request_open(car), "premise: the civilian's car opens the arm")
	await t.seconds(1.2)
	var civilian := await _join(t, crowd, UNDER_ARM)
	if civilian == null:
		return
	arm.request_close()
	await t.seconds(SHUTS)
	if not t.require(arm.is_open(), "premise: the arm stays up over it"):
		return
	crowd.leave(civilian)
	await t.seconds(SHUTS)
	t.expect_near(arm.open_amount(), 0.0, 0.001, "the arm comes down once it has left the match")


## One more civilian in the match at own-frame `at`, its own walk stopped so the test steers it.
func _join(t: TestContext, crowd: MatchCivilians, at: Vector2) -> Node2D:
	var civilian: Node2D = crowd.join(Maps.at(at.x, at.y))
	if not t.require(civilian != null and crowd.civilians.has(civilian), "one joins the match"):
		return null
	# Its controller off the body, which else calls it each frame and overwrites the steering.
	civilian.movement.controller = null
	await t.frames(3)
	return civilian

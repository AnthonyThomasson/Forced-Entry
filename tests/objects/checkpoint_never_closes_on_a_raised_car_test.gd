extends GameTest
## Ticket #360 with #344's arm and gate (`docs/checkpoints.md` CP14, `docs/vehicles.md` V13): they
## never close on a car or a van raised off the ground where they close: up on a kerb, tilted with
## one side's wheels on it, or with a wheel on a dead body. Each stays open over the vehicle at rest
## and shuts once it has gone.

const Maps := preload("res://tests/_objects/checkpoint_maps.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
## Where each kind's middle stands, own point, with its tail under the arm out and with its tail in
## the gate's swing: wholly past the unseen line, which would shove an empty vehicle put across it,
## and clear of the booth's floodlight post.
const UNDER := {
	"arm": { &"car": Vector2(75, -385), &"van": Vector2(75, -400) },
	"gate": { &"car": Vector2(195, -458), &"van": Vector2(187, -478) },
}
## Where the dead lie for each, own point: under one of its wheels.
const DEAD := {
	"arm": { &"car": Vector2(25, -315), &"van": Vector2(18, -320) },
	"gate": { &"car": Vector2(145, -388), &"van": Vector2(130, -393) },
}
## The kerb (px) and how far (rad) a vehicle leans with one side on it, at the least.
const KERB := 3.0
const LEANS := 0.01
const AWAY := { &"car": Vector2(-100, 200), &"van": Vector2(100, 200) }


func describe() -> Dictionary:
	return {
		"name": "A checkpoint part never closes on a raised car",
		"description": "A car and a van at rest up on a kerb, tilted on it or on a dead body, "
			+ "under the arm and in the gate's swing, hold it open; it shuts once they are gone.",
		"tags": ["checkpoint", "objects", "arm", "gate", "vehicle", "van", "kerb", "body"],
		"timeout": 180.0,
	}


func configure(s: TestSetup) -> void:
	Maps.arena(s)
	s.vehicle(&"car", &"car", Maps.at(AWAY[&"car"].x, AWAY[&"car"].y), -PI * 0.5)
	s.vehicle(&"van", &"van", Maps.at(AWAY[&"van"].x, AWAY[&"van"].y), -PI * 0.5)
	s.vehicle(&"key", &"car", Maps.at(100, 700), -PI * 0.5)
	var civilian := { "faction": Factions.CIVILIAN }
	s.actor(&"walker", &"puppet", Maps.at(236, -120), civilian)
	s.actor(&"driver", &"puppet", Maps.at(0, 700), civilian)
	var i := 0
	for where: String in DEAD:
		for kind: StringName in DEAD[where]:
			s.actor(StringName("dead_%s_%s" % [where, kind]), &"puppet", Maps.at(-190, 500 + i))
			i += 60


func run(t: TestContext) -> void:
	var checkpoint := await Maps.spawn(t)
	# a civilian sat at a wheel far off: what asks the arm open
	var key := t.vehicle(&"key") as Node2D
	if not t.require(
			await VehicleRide.board_by(t, &"driver", key, &"front_left"), "the civilian gets in"
	):
		return
	if not t.require(key.driver() == t.actor(&"driver"), "premise: the civilian is at the wheel"):
		return
	# the barriers along the road's edge and the wall leave no room a car could rest in by the gate
	for barrier: Node in checkpoint.find_children("exit_barrier_*", "", false, false):
		barrier.queue_free()
	await t.frames(2)
	var parts := {
		"arm": [checkpoint.arm_out, key], "gate": [checkpoint.gate, t.actor(&"walker")],
	}
	for where: String in parts:
		for kind: StringName in [&"car", &"van"]:
			var at := "%s, the %s" % [where, kind]
			await _on_a_kerb(t, parts[where], kind, where, "%s up on a kerb" % at)
			await _tilted(t, parts[where], kind, where, "%s tilted on a kerb" % at)
			await _on_a_body(t, parts[where], kind, where, "%s on a body" % at)


## All four wheels up on a kerb.
func _on_a_kerb(t: TestContext, part: Array, kind: StringName, where: String, what: String) -> void:
	var at: Vector2 = UNDER[where][kind]
	var kerb := Street.raise(
		t, Rect2(Maps.at(at.x - 75.0, at.y - 140.0), Vector2(150.0, 280.0)), KERB
	)
	var up := func(car): return Street.height(car) > KERB - 0.5
	await _held_then_shut(t, part, [kind, at], up, what)
	kerb.queue_free()
	await t.frames(2)


## The right-hand wheels up on a kerb, the left-hand ones down.
func _tilted(t: TestContext, part: Array, kind: StringName, where: String, what: String) -> void:
	var at: Vector2 = UNDER[where][kind]
	var kerb := Street.raise(
		t, Rect2(Maps.at(at.x + 30.0, at.y - 140.0), Vector2(45.0, 280.0)), KERB
	)
	var leans := func(car): return Street.tilt(car) > LEANS and Street.height(car) > 0.5
	await _held_then_shut(t, part, [kind, at], leans, what)
	kerb.queue_free()
	await t.frames(2)


## A wheel on a dead body.
func _on_a_body(t: TestContext, part: Array, kind: StringName, where: String, what: String) -> void:
	var dead := t.actor(StringName("dead_%s_%s" % [where, kind]))
	var spot: Vector2 = DEAD[where][kind]
	if not await Bumps.lay_dead(t, [dead], [Maps.at(spot.x, spot.y)]):
		return
	var on_it := func(car): return Bumps.felt(car).max() >= 5.8
	await _held_then_shut(t, part, [kind, UNDER[where][kind]], on_it, what)
	dead.queue_free()
	await t.frames(2)


## With a vehicle at rest (`stand` is `[its kind, the own point]`), raised as `raised` says, the
## part stays open; with it gone it shuts. `part` is `[the part, who asks it open]`.
func _held_then_shut(
	t: TestContext,
	part: Array,
	stand: Array,
	raised: Callable,
	what: String,
) -> void:
	var it: CheckpointPart = part[0]
	var kind: StringName = stand[0]
	var at: Vector2 = stand[1]
	var car := t.vehicle(kind) as Node2D
	t.check(it.request_open(part[1]), "%s: it opens" % what)
	await t.seconds(1.2)
	await VehicleRide.move_vehicle(t, car, Maps.at(at.x, at.y), -PI * 0.5)
	car.linear_velocity = Vector2.ZERO
	await t.frames(2)
	if not t.require(
			await t.until(func(): return car.sleeping and not car.is_physics_processing(), 8.0),
			"premise: %s, at rest" % what,
	):
		return
	var off := car.global_position.distance_to(Maps.at(at.x, at.y))
	t.check(off < 3.0, "premise: %s, where it was put (%.1f)" % [what, off])
	t.check(raised.call(car), "premise: %s, raised (height %.1f, lean %.3f)" % [
		what, Street.height(car), Street.tilt(car),
	])
	it.request_close()
	await t.seconds(1.5)
	t.check(it.is_open(), "%s: it stays open" % what)
	t.check(car.sleeping, "%s: it leaves the vehicle asleep" % what)
	await VehicleRide.move_vehicle(t, car, Maps.at(AWAY[kind].x, AWAY[kind].y), -PI * 0.5)
	await t.seconds(1.3)
	t.expect_near(it.open_amount(), 0.0, 0.001, "%s: it shuts once the vehicle is gone" % what)

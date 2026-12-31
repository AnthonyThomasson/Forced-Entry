extends GameTest
## #346, docs/civilians.md CV19: with no way round a parked car a walker turns back where it is,
## without walking up to it, also where lamps seal the side as well; and a car that keeps changing
## does not stop one that gets nowhere from giving up.

const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Ground := preload("res://tests/_ai/civilian_ground_probe.gd")
const Cars := preload("res://tests/_ai/civilian_car_probe.gd")
## A car nose to the tower, and two lamp-like solids in one past it.
const CAR_ACROSS := Vector2(-20, 70)
const SEAL := Rect2(60, -60, 20, 105)
## The two places the changing car takes, ahead of the walker, nose to the tower.
const HERE := Vector2(60, 70)
const THERE := Vector2(75, 70)


func describe() -> Dictionary:
	return {
		"name": "A civilian turns back before a car it cannot get round",
		"description": "Lamps and a car seal a sidewalk: the walker turns back without touching "
			+ "the car; one held up still gives up while a car ahead keeps moving about.",
		"tags": ["ai", "civilian", "district", "walkway", "vehicle"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.district(Walk.SEED, Walk.PLAN)
	s.von_down()
	s.vehicle(&"car", &"car", Vector2(-3000, -3000))
	s.actor(&"civ", &"civilian", Vector2(0, 200))


func run(t: TestContext) -> void:
	var at := Cars.frame(t.world.district)
	if not t.require(at != Transform2D.IDENTITY, "premise: a parking lot"):
		return
	await _lamps_and_a_car(t, at)
	await _held_up_while_a_car_changes(t, at)


## It goes back to the corner and up the next side, never near the car.
func _lamps_and_a_car(t: TestContext, at: Transform2D) -> void:
	var car := await Cars.park(t, at, &"car", CAR_ACROSS, -PI / 2.0)
	await t.seconds(1.5)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at, [0, 0], [SEAL]), -125.0)
	var gone := func(p: Vector2) -> bool: return p.y < -90.0
	var seen: Dictionary = await Cars.watch(t, at, civ, gone, 12.0)
	t.check(seen["done"], "lamps and a car: turned back (at %s)" % Ground.local(at, civ))
	t.check(seen["near"] > 30.0, "lamps and a car: not walked up to (%.1f)" % seen["near"])
	t.check(seen["moved"] < 1.0, "lamps and a car: not shoved (%.1f)" % seen["moved"])
	await Cars.clear_off(t, at, &"car")
	t.check(car != null, "premise: a car")


## Pinned where it walks, with the car ahead coming and going under it: it still turns back.
func _held_up_while_a_car_changes(t: TestContext, at: Transform2D) -> void:
	await Cars.park(t, at, &"car", HERE, -PI / 2.0)
	await t.seconds(1.5)
	var civ := Cars.send(t, at, &"civ", Cars.ring(at), -125.0)
	await t.seconds(0.5)
	var pin := civ.global_position
	var vehicle := t.vehicle(&"car") as Node2D
	var started := t.time
	var moves := [0]
	var turned := func() -> bool:
		civ.global_position = pin
		if t.time - started > 2.0 * (moves[0] + 1):
			moves[0] += 1
			var spot := THERE if moves[0] % 2 == 1 else HERE
			vehicle.global_position = at * spot
		return at.basis_xform_inv(civ.movement.move_input.normalized()).x < -0.4
	var gave_up: bool = await t.until(turned, 14.0)
	t.check(moves[0] >= 2, "premise: the car changed under it (%d times)" % moves[0])
	t.check(gave_up, "held up while a car changes: it turns back")
	await Cars.clear_off(t, at, &"car")

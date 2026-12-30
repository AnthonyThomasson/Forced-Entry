class_name Passage
extends RefCounted
## General domain: who may pass a security checkpoint, one rule read by the arm and
## the gate that grant requests and by the bodies the unseen line stops. A **fighter** is any
## character not of the civilian faction. Duck-typed, so General names no Character or Vehicle
## class (as `Hittable` does).


## Whether `body` is a living civilian.
static func is_civilian(body: Variant) -> bool:
	return (_is_character(body) and body.get("faction") == Factions.CIVILIAN
			and not Hittable.is_down(body))


## Whether `body` is a character that is not of the civilian faction.
static func is_fighter(body: Variant) -> bool:
	return _is_character(body) and body.get("faction") != Factions.CIVILIAN


## Whether `body` is a vehicle a living civilian drives with no fighter aboard (a vehicle's seats,
## interface 19: a holder of one is aboard from the moment it claims it until it is out).
static func vehicle_may_pass(body: Variant) -> bool:
	if not (is_instance_valid(body) and body is Node and body.is_in_group(&"vehicles")):
		return false
	if not is_civilian(body.driver()):
		return false
	for seat: Dictionary in body.seats():
		if is_fighter(seat["occupant"]):
			return false
	return true


## Whether `body` is a live node of the group `characters`.
static func _is_character(body: Variant) -> bool:
	return is_instance_valid(body) and body is Node and body.is_in_group(&"characters")

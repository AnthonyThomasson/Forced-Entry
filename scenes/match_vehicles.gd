class_name MatchVehicles
extends RefCounted
## Composition-root module (beside `match_builder.gd`): parks a match's vehicles in the district's
## published bays (`DistrictReads.get_bays`), one a bay, before the nav is baked.

## Salt mixed into the seed for the bays, kinds and colours, so no other draw shifts ("CARS").
const VEHICLE_SEED_SALT := 0x43415253
const SCENES := {
	&"car": preload("res://scenes/vehicle/car.tscn"),
	&"van": preload("res://scenes/vehicle/van.tscn"),
}

## The share of large bays that take a van.
static var van_share := 2.0 / 3.0


## Park `count` vehicles under `world` in the bays of `site` (the district's root, or a lone house,
## which has none), never a loading zone, drawn from `match_seed` XOR `VEHICLE_SEED_SALT`.
static func populate(world: Node2D, site: Node2D, count: int, match_seed: int) -> void:
	if count <= 0:
		return
	var bays := DistrictReads.get_bays(site).filter(
		func(bay: Dictionary) -> bool: return bay["kind"] != "loading",
	)
	if bays.is_empty():
		GameLog.say("No parking bays: no vehicles placed (%d asked for)" % count)
		return
	if count > bays.size():
		GameLog.say("Only %d bays: %d vehicles left out" % [bays.size(), count - bays.size()])
	var rng := RandomNumberGenerator.new()
	rng.seed = match_seed ^ VEHICLE_SEED_SALT
	for i in mini(count, bays.size()):
		var other := rng.randi_range(i, bays.size() - 1)
		var bay: Dictionary = bays[other]
		bays[other] = bays[i]
		_park(world, bay, rng)


## Park one vehicle in `bay`: a van by `van_share` in a large one, else a car; nose along `facing`.
static func _park(world: Node2D, bay: Dictionary, rng: RandomNumberGenerator) -> void:
	var kind: StringName = (&"van"
			if bay["variant"] == "large" and rng.randf() < van_share
			else &"car")
	var vehicle := (SCENES[kind] as PackedScene).instantiate() as Node2D
	vehicle.set("color", WeightedPick.pick(rng, VehiclePaintConfig.colors[kind]))
	vehicle.position = world.to_local(bay["center"])
	vehicle.rotation = (bay["facing"] as Vector2).angle()
	world.add_child(vehicle, true)

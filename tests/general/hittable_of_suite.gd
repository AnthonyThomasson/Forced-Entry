extends UnitSuite
## `Hittable.of` (interface 3): a striker reaches a character through its `health` component and
## anything else (a piece, a wall, a door, a vehicle) on itself. `Hittable.is_down` (interface 11):
## whether what takes the blows is dead.


func test_a_character_resolves_to_its_health_component() -> void:
	var body: Node = auto_free(_Character.new())
	assert_object(Hittable.of(body)).is_same(body.health)
	assert_bool(Hittable.of(body) is CharacterHealth).is_true()


func test_a_piece_resolves_to_itself() -> void:
	var piece: Node = auto_free(_Piece.new())
	assert_object(Hittable.of(piece)).is_same(piece)


func test_a_body_whose_health_is_not_a_component_resolves_to_itself() -> void:
	var counted: Node = auto_free(_Counted.new())
	assert_object(Hittable.of(counted)).is_same(counted)


func test_a_door_a_wall_and_a_vehicle_resolve_to_themselves() -> void:
	var door: Node = auto_free(Door.new())
	var wall: Node = auto_free(load("res://scenes/objects/wall/wall.gd").new())
	var vehicle: Node = auto_free(load("res://scenes/vehicle/vehicle.gd").new())
	assert_object(Hittable.of(door)).is_same(door)
	assert_object(Hittable.of(wall)).is_same(wall)
	assert_object(Hittable.of(vehicle)).is_same(vehicle)


func test_a_non_node_object_resolves_to_itself() -> void:
	var thing := RefCounted.new()
	assert_object(Hittable.of(thing)).is_same(thing)


func test_a_body_whose_health_is_an_object_without_take_hit_resolves_to_itself() -> void:
	var held: Node = auto_free(_Held.new())
	assert_object(Hittable.of(held)).is_same(held)


func test_a_plain_node_with_no_health_resolves_to_itself() -> void:
	var node: Node = auto_free(Node.new())
	assert_object(Hittable.of(node)).is_same(node)


func test_a_character_whose_health_is_dead_is_down() -> void:
	var body: Node = auto_free(_Character.new())
	body.health.is_dead = true
	assert_bool(Hittable.is_down(body)).is_true()


func test_a_living_character_is_not_down() -> void:
	var body: Node = auto_free(_Character.new())
	assert_bool(Hittable.is_down(body)).is_false()


func test_a_thing_with_no_is_dead_is_not_down() -> void:
	var piece: Node = auto_free(_Piece.new())
	assert_bool(Hittable.is_down(piece)).is_false()


func test_a_knocked_down_door_is_not_down() -> void:
	var door: Door = auto_free(Door.new())
	door.setup(
		{ "pos": Vector2(20, 0), "hinge": Vector2.ZERO, "swing_into": Vector2.DOWN },
		{ "name": "Door", "material": "hollow", "style": "plain", "color": Color.WHITE },
	)
	door.take_damage(100_000.0)
	assert_bool(door.is_down()).override_failure_message("premise: the door is felled").is_true()
	assert_bool(Hittable.is_down(door)).is_false()


## A body with a `health` component, as a character has.
class _Character:
	extends Node2D
	var health := CharacterHealth.new(self)


## A body that holds something called `health` that is not a `CharacterHealth`: a number.
class _Counted:
	extends Node2D
	var health := 3.0


## A body whose `health` is an object that cannot take a hit.
class _Held:
	extends Node2D
	var health := RefCounted.new()


## A body with the contract on itself (a piece, a wall, a door, a vehicle).
class _Piece:
	extends Node2D
	func take_hit(_hit: HitInfo) -> void:
		pass

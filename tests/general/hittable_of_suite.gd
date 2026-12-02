extends UnitSuite
## `Hittable.of` (interface 3): a striker reaches a character through its `health` component and
## anything else (a piece, a wall, a door, a vehicle) on itself.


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


func test_a_plain_node_with_no_health_resolves_to_itself() -> void:
	var node: Node = auto_free(Node.new())
	assert_object(Hittable.of(node)).is_same(node)


## A body with a `health` component, as a character has.
class _Character:
	extends Node2D
	var health := CharacterHealth.new(self)


## A body that holds something called `health` that is not a `CharacterHealth`: a number.
class _Counted:
	extends Node2D
	var health := 3.0


## A body with the contract on itself (a piece, a wall, a door, a vehicle).
class _Piece:
	extends Node2D
	func take_hit(_hit: HitInfo) -> void:
		pass

extends UnitSuite
## Native unit suite (pure logic): what the combat read-out (`Behavior.fight.debug_combat`) says of
## where the running leaf is going, over a stand-in behaviour and no world
## (`tests/_ai/walk_probe.gd`). The targets overlay draws a destination from these two keys alone
## (`ai/debug/targets_overlay_destination`): a `move`'s and an `engage`'s `point` is where they
## walk; a throw's is where its grenade lands, and a leaf dropped to hold walks nowhere.

const Probe := preload("res://tests/_ai/walk_probe.gd")
const Fight := preload("res://scenes/ai/behavior/behavior_fight.gd")
## The leaf's `point` as asked for; the stand-in leaf's snapped one is `Probe.FAR`.
const ASKED := Vector2(880, 120)


## The `requested_point` and `point` read out of a leaf of `primitive` with `params`.
func _destination(primitive: StringName, params: Dictionary) -> Array:
	var behavior: Probe.FakeBehavior = auto_free(Probe.behavior())
	Probe.leaf(behavior, primitive, params)
	var out := Fight.new(behavior).debug_combat()
	return [out["requested_point"], out["point"]]


func test_a_move_and_an_engage_read_out_where_they_walk() -> void:
	for primitive: StringName in [&"move", &"engage"]:
		assert_array(_destination(primitive, { "point": ASKED })).is_equal([ASKED, Probe.FAR])


func test_no_other_primitive_reads_out_its_point_as_a_destination() -> void:
	var others: Array[StringName] = [
		&"melee", &"interact", &"hold", &"reload", &"entry", &"throw", &"defend", &"ambush",
		&"follow",
	]
	for primitive in others:
		assert_array(_destination(primitive, { "point": ASKED })).is_equal([null, null])


func test_a_leaf_with_no_point_reads_out_none() -> void:
	for primitive: StringName in [&"move", &"engage"]:
		assert_array(_destination(primitive, {})).is_equal([null, null])

extends UnitSuite
## Native unit suite: the AI controller's `enter_site` (interface 7), on each preset's scene before
## it joins the tree, as a composer calls it, in a world with no squads. It takes the site's rooms
## and doorways, and heads for the front entrance when its side does: the invaders and any side
## the AI's side table does not list, never the household.

const ENTRANCE := Vector2(360, 540)
const ROOMS := [{ "key": "hall", "type": "hall", "rect": Rect2(0, 0, 200, 200) }]
const OPENINGS := [{ "pos": ENTRANCE, "width": 90.0, "front": true, "rooms": ["hall"] }]


func _site(entrance := ENTRANCE) -> SiteInfo:
	var site := SiteInfo.new()
	site.doorways = Doorways.new(null, OPENINGS, ROOMS)
	site.entrance = entrance
	return site


## The controller of a `scene` NPC that has not joined the tree, its body on `faction` when given.
func _brain(scene: PackedScene, faction := &"") -> Node:
	var npc: Node = auto_free(scene.instantiate())
	if faction != &"":
		npc.set("faction", faction)
	return npc.get_node("GoalController")


func test_it_takes_the_rooms_and_doorways_before_the_tree() -> void:
	var brain := _brain(NpcScenes.INVADER)
	var site := _site()
	brain.enter_site(site)
	assert_bool(brain.is_inside_tree()).is_false()
	assert_array(brain.rooms).is_equal(ROOMS)
	assert_array(brain.doorways.openings()).is_equal(OPENINGS)
	assert_object(brain.doorways).is_same(site.doorways)


func test_a_site_with_nothing_set_has_no_doorways_or_rooms() -> void:
	var site := SiteInfo.new()
	assert_array(site.doorways.openings()).is_empty()
	assert_array(site.doorways.rooms()).is_empty()


func test_an_invader_heads_for_the_front_entrance() -> void:
	var brain := _brain(NpcScenes.INVADER)
	brain.enter_site(_site())
	assert_vector(brain.entry_point).is_equal(ENTRANCE)


func test_a_defender_does_not() -> void:
	var brain := _brain(NpcScenes.DEFENDER)
	brain.enter_site(_site())
	assert_vector(brain.entry_point).is_equal(Vector2.ZERO)
	# The premise: it was handed the site all the same.
	assert_array(brain.rooms).is_equal(ROOMS)


func test_the_side_is_read_off_the_body_not_the_preset() -> void:
	var defecting := _brain(NpcScenes.DEFENDER, &"invader")
	defecting.enter_site(_site())
	assert_vector(defecting.entry_point).is_equal(ENTRANCE)
	var turned := _brain(NpcScenes.INVADER, &"household")
	turned.enter_site(_site())
	assert_vector(turned.entry_point).is_equal(Vector2.ZERO)


func test_a_side_the_table_does_not_list_heads_for_the_entrance() -> void:
	var brain := _brain(NpcScenes.DEFENDER, &"player")
	brain.enter_site(_site())
	assert_vector(brain.entry_point).is_equal(ENTRANCE)


func test_a_house_with_no_front_entrance_leaves_the_entry_point() -> void:
	var brain := _brain(NpcScenes.INVADER)
	brain.entry_point = Vector2(5, 5)
	brain.enter_site(_site(Vector2.ZERO))
	assert_vector(brain.entry_point).is_equal(Vector2(5, 5))

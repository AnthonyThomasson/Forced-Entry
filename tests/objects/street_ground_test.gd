extends GameTest
## How far below the pavement a spot of the street lies in the 3D render (#193, Objects'
## `StreetGround`): a road floor (a `Floor` of art `street` whose kind is not the sidewalk) lies
## `ObjectStreetMeshConfig.kerb` px lower over its whole rect, as `StreetMesh` shows it; the
## sidewalk, a floor of another art and a spot off every rect lie at 0. Asserted at the seam Main
## uses (`refresh` over a world's floors and `offset_at`), and on the floors' twins, a road's slab
## a kerb lower than the sidewalk's.

const Floor := preload("res://scenes/objects/floor/floor.gd")
const Probe := preload("res://tests/_general/twin_probe.gd")


func describe() -> Dictionary:
	return {
		"name": "The road lies a kerb lower than the pavement and the floors",
		"description": "StreetGround answers the kerb's drop on a road rect and 0 on a sidewalk, "
			+ "another floor or off the street, and sees a floor added later after a refresh.",
		"tags": ["objects", "3d", "render", "street"],
		"timeout": 30.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 1000, 700))
	s.switch(&"nav.rebake", false)
	s.von_script([])


func run(t: TestContext) -> void:
	var ground := StreetGround.new()
	ground.refresh(t.world)
	var arena_roads := ground.roads()
	_floor(t, "street", {}, Rect2(2000, 0, 300, 200))
	_floor(t, "street", { "kind": "asphalt" }, Rect2(2000, 400, 300, 100))
	_floor(t, "street", { "kind": "sidewalk" }, Rect2(2000, 600, 300, 100))
	_floor(t, "wood", {}, Rect2(3000, 0, 300, 200))
	t.expect_eq(ground.offset_at(Vector2(2100, 100)), 0.0, "not before a refresh")
	ground.refresh(t.world)
	var drop := -ObjectStreetMeshConfig.kerb
	t.expect_eq(ground.roads(), arena_roads + 2, "two roads, not the sidewalk or the wood")
	t.expect_eq(ground.offset_at(Vector2(2100, 100)), drop, "a road is a kerb lower")
	t.expect_eq(ground.offset_at(Vector2(2299, 199)), drop, "to its far corner")
	t.expect_eq(ground.offset_at(Vector2(2100, 450)), drop, "an asphalt floor too")
	t.expect_eq(ground.offset_at(Vector2(2300.5, 100)), 0.0, "not past its edge")
	t.expect_eq(ground.offset_at(Vector2(2100, 650)), 0.0, "the sidewalk is the pavement")
	t.expect_eq(ground.offset_at(Vector2(3100, 100)), 0.0, "another floor is level")
	t.expect_eq(ground.offset_at(Vector2(-500, -500)), 0.0, "and off every rect, level")
	await t.frames(3)
	t.expect_near(Probe.top_at(t, Vector2(2100, 100)), drop, 0.1, "a road's slab lies a kerb lower")
	t.expect_near(Probe.top_at(t, Vector2(2100, 650)), 0.0, 0.1, "the sidewalk's at the ground")


## A floor of `art` with `opts` over `rect`.
func _floor(t: TestContext, art: String, opts: Dictionary, rect: Rect2) -> void:
	var node := Floor.new()
	node.art = art
	node.art_opts = opts
	node.size = rect.size
	node.position = rect.position
	t.world.add_child(node)

extends GameTest
## Every body of a furnished district is claimed by exactly one of the kinds the game's domains
## register (#315, interface 27): an unclaimed body would be invisible, a body claimed twice would
## be shown by whichever kind came first.

const SEED := 30


func describe() -> Dictionary:
	return {
		"name": "Every twinned body of a district is claimed by exactly one kind",
		"description": "The kinds Main's 3D view registers claim each body of a furnished "
			+ "district, its people and a car, once.",
		"tags": ["mirror", "3d", "registry", "district"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.von_down()
	s.vehicle(&"car", &"car", Vector2.ZERO)
	s.declared_match(
		{ "defenders": { "count": 2 }, "invaders": { "count": 2 }, "civilians": 5 },
	)


func run(t: TestContext) -> void:
	await t.frames(3)
	var registry := MeshRegistry.new()
	ObjectMeshes.register(registry)
	VehicleMeshes.register(registry)
	CharacterMeshes.register(registry)
	var twins := TwinSpace.of_world(t.world)
	var bodies: Array[Node2D] = []
	bodies.append_array(twins.bodies())
	bodies.append_array(twins.bodies_without_twin())
	var of_kind := {}
	var wrong: Array[String] = []
	for body: Node2D in bodies:
		var claiming := registry.kinds.filter(
			func(kind: BodyKind) -> bool: return kind.claims.call(body)
		)
		if claiming.size() != 1:
			wrong.append("%s claimed by %d" % [body.get_path(), claiming.size()])
			continue
		of_kind[claiming[0].key] = of_kind.get(claiming[0].key, 0) + 1
	t.expect_eq(
		wrong.slice(0, 10),
		[],
		"%d of %d bodies badly claimed" % [wrong.size(), bodies.size()],
	)
	var keys: Array[StringName] = [
		MeshKinds.WALL, MeshKinds.DOOR, MeshKinds.FLOOR, MeshKinds.FURNITURE,
		MeshKinds.CHARACTER, MeshKinds.VEHICLE,
	]
	for key: StringName in keys:
		t.check(of_kind.get(key, 0) > 0, "premise: the district has bodies of kind %s" % key)

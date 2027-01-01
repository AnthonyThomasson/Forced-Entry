extends GameTest
## Ticket #344 rules 3 and 9: the far end's portal, the sign, its neon column and the floodlights
## stand off the driving lanes, the walkers' way to the gate, the published points, the gate's and
## the arms' sweeps and the booth, past the outer street's edge (so no route or bound changes), and
## no hit moves or breaks them. Real records, all eight places of several seeds, so roads with and
## without parked sides are both there.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
const SEEDS := [1, 2, 3, 5, 8]
## A walker's radius and room past it (px), a car's points' room.
const WALKER := 14.0
## The arm's pivot stands this far past the lane's edge, and the gate's leaf is as long as its
## opening.
const PIVOT_OUT := 9.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's sign, floodlights and portal stand clear and take no damage",
		"description": "On all eight places of five seeds no solid piece of the far end, sign or "
			+ "floodlights stands on a lane, the walkers' way, a published point, the gate's or "
			+ "arms' sweep or the booth, nor inside the district; a hit moves none.",
		"tags": ["checkpoint", "objects", "sign", "floodlight", "collider"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.switch(&"physics.debris", false)
	s.set_static(WorldGenCheckpointConfig, &"count", 8)


func run(t: TestContext) -> void:
	for district_seed: int in SEEDS:
		var layout := DistrictLayout.compute(district_seed, "")
		var extent: Rect2 = layout["extent"]
		for record: Dictionary in layout["checkpoints"]:
			var name := "seed %d place %d" % [district_seed, record["place"]]
			var checkpoint := await Tunnel.spawn(t, record)
			_check_stands(t, name, checkpoint)
			_check_off_the_ways(t, name, record)
			_check_off_the_hardware(t, name, record)
			_check_outside(t, name, checkpoint, extent)
			_check_takes_nothing(t, name, checkpoint)
			checkpoint.queue_free()
			await t.frames(2)


## The portal, the sign, the column and two floodlights are there, and solid.
func _check_stands(t: TestContext, name: String, checkpoint: Checkpoint) -> void:
	for part: StringName in [&"portal", &"sign", &"column"]:
		t.check(Tunnel.pieces(checkpoint, part).size() == 1, "%s has one %s" % [name, part])
	t.check(Tunnel.pieces(checkpoint, &"flood").size() == 2, "%s has two floodlights" % name)
	for part: StringName in [&"portal", &"sign", &"column", &"flood"]:
		for piece: Node2D in Tunnel.pieces(checkpoint, part):
			t.check(TwinSpace.twin_for(piece) != null, "%s: its %s is solid" % [name, part])


## Nothing on the lanes, the walkers' way, or a published point.
func _check_off_the_ways(t: TestContext, name: String, record: Dictionary) -> void:
	var half: float = record["half"]
	var x := -half + 4.0
	while x <= half - 4.0:
		var y := -4.0
		while y > record["mouth_y"] + 24.0:
			t.check(Tunnel.standing(t, Tunnel.at(record, x, y), 4.0).is_empty(),
					"%s: the lanes are clear at %v" % [name, Vector2(x, y)])
			y -= 12.0
		x += 12.0
	var path: PackedVector2Array = record["link"]["path"]
	for i in path.size() - 1:
		var steps := ceili(path[i].distance_to(path[i + 1]) / 6.0)
		for k in steps + 1:
			var p := path[i].lerp(path[i + 1], float(k) / steps)
			t.check(Tunnel.standing(t, p, WALKER).is_empty(),
					"%s: the way is clear at %v" % [name, Tunnel.own(record, p)])
	var people: Dictionary = record["points"]["people"]
	for key: String in ["appear", "disappear", "gate_in", "gate_out"]:
		t.check(Tunnel.standing(t, people[key], WALKER).is_empty(),
				"%s: nothing on the people's %s" % [name, key])
	var deep := Tunnel.own(record, people["gate_in"])
	var up: float = Tunnel.own(record, people["appear"]).y
	while deep.y > up:
		t.check(Tunnel.standing(t, Tunnel.at(record, deep.x, deep.y), WALKER).is_empty(),
				"%s: the walk into the tunnel is clear at %v" % [name, deep])
		deep.y -= 16.0
	for key: String in record["points"]["cars"]:
		t.check(Tunnel.standing(t, record["points"]["cars"][key], 30.0).is_empty(),
				"%s: nothing on the cars' %s" % [name, key])


## Nothing in the gate's swing, at the arms' pivots, in the booth or on the unseen line.
func _check_off_the_hardware(t: TestContext, name: String, record: Dictionary) -> void:
	var gate: Dictionary = record["gate"]
	var side: float = record["side"]
	var hinge := Vector2(maxf(gate["from"], gate["to"]) if side > 0 else minf(gate["from"],
			gate["to"]), gate["y"])
	var reach: float = absf(gate["to"] - gate["from"])
	for a in 7:
		var angle := a / 6.0 * PI * 0.5
		for r: float in [reach * 0.35, reach * 0.7, reach]:
			var p := hinge + Vector2(-side * cos(angle), -sin(angle)) * r
			t.check(Tunnel.standing(t, Tunnel.at(record, p.x, p.y), 4.0).is_empty(),
					"%s: the gate's swing is clear at %v" % [name, p])
	var half: float = record["half"]
	for x: float in [-half - PIVOT_OUT, half + PIVOT_OUT]:
		var p := Tunnel.at(record, x, record["arm_y"])
		t.check(Tunnel.standing(t, p, 14.0).is_empty(), "%s: the arm's pivot is clear" % name)
	var booth: Rect2 = record["booth"]
	for x: float in [booth.position.x, booth.get_center().x, booth.end.x]:
		for y: float in [booth.position.y, booth.get_center().y, booth.end.y]:
			t.check(Tunnel.standing(t, Tunnel.at(record, x, y), 4.0).is_empty(),
					"%s: the booth is clear at %v" % [name, Vector2(x, y)])
	var x: float = record["left"] + 4.0
	while x < record["right"]:
		t.check(Tunnel.standing(t, Tunnel.at(record, x, record["line_y"]), 24.0).is_empty(),
				"%s: nothing stands by the unseen line at x %.0f" % [name, x])
		x += 24.0


## Every solid part stands past the outer street's edge, out of the district's nav area.
func _check_outside(t: TestContext, name: String, checkpoint: Checkpoint, extent: Rect2) -> void:
	for piece: Node2D in Tunnel.pieces(checkpoint):
		var twin := TwinSpace.twin_for(piece)
		if twin == null:
			continue
		for child in twin.find_children("*", "CollisionShape3D", true, false):
			var holder := child as CollisionShape3D
			var at := PlanSpace.plan_of(holder.global_position)
			t.check(not extent.has_point(at), "%s: a %s stands in the district at %v" % [
				name, piece.part, at,
			])


## No hit moves or breaks a piece; none is pushable, interactable, a door or a piece of furniture.
func _check_takes_nothing(t: TestContext, name: String, checkpoint: Checkpoint) -> void:
	for piece: Node2D in Tunnel.pieces(checkpoint):
		var before := piece.global_transform
		var hit := HitInfo.new()
		hit.position = piece.global_position
		hit.direction = Vector2.RIGHT
		hit.normal = Vector2.LEFT
		hit.damage = 1000.0
		piece.take_hit(hit)
		t.check(piece.global_transform == before, "%s: a hit moves no %s" % [name, piece.part])
		t.check(piece.get_surface()["penetration"] >= 100.0, "%s: rounds stop" % name)
		for method: StringName in [&"apply_impulse", &"get_mass", &"get_interactions",
				&"take_blast", &"take_damage"]:
			t.check(not piece.has_method(method), "%s: %s has no %s" % [name, piece.part, method])
		t.check(not piece.is_in_group(TwinSpace.PIECES) and not piece.is_in_group(&"doors"),
				"%s: %s is no furniture and no door" % [name, piece.part])

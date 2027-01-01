extends GameTest
## Ticket #344 rule 4: past each checkpoint the road and pavement run into a dark, roofed tunnel
## mouth: a roof over everything from the mouth to the closed end, a concrete portal whose posts
## stand at the opening's wall faces and stop rounds, and the places where people and cars appear
## and disappear under it. Built from the records of a real district, all eight places.

const Tunnel := preload("res://tests/_objects/checkpoint_tunnel_probe.gd")
## The mock-up's roof lies this high (px); a posted beam and lips stand a little over it.
const ROOF := 112.0


func describe() -> Dictionary:
	return {
		"name": "A checkpoint's far end is a roofed tunnel mouth with a solid portal",
		"description": "At all eight places a roof covers the ground from the mouth to the closed "
			+ "end, the appear and disappear points lie under it and the portal's posts stop "
			+ "lines and rounds at the opening's wall faces.",
		"tags": ["checkpoint", "objects", "tunnel", "roof"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"nav.rebake", false)
	s.set_static(WorldGenCheckpointConfig, &"count", 8)


func run(t: TestContext) -> void:
	var records := Tunnel.records()
	if not t.require(records.size() == 8, "the seed opens all eight places (%d)" % records.size()):
		return
	for record: Dictionary in records:
		var checkpoint := await Tunnel.spawn(t, record)
		var name := "place %d" % record["place"]
		_check_roofed(t, name, record)
		_check_hidden(t, name, record)
		_check_portal(t, name, record)
		_check_sight(t, name, checkpoint)
		checkpoint.queue_free()
		await t.frames(2)


## Every sampled spot of the opening past the mouth has a roof over it at its height.
func _check_roofed(t: TestContext, name: String, record: Dictionary) -> void:
	var bare: Array = []
	var x: float = record["left"] + 4.0
	while x < record["right"] - 3.0:
		var y: float = record["mouth_y"] - 20.0
		while y > record["end_y"]:
			var hit := Tunnel.under(t, Tunnel.at(record, x, y), PhysicsLayers.TWIN_ROOF)
			if hit.is_empty() or hit["height"] < ROOF or hit["height"] > ROOF + 40.0:
				bare.append(Vector2(x, y))
			y -= 40.0
		x += 20.0
	t.check(bare.is_empty(), "%s: a roof covers the tunnel (bare at %s)" % [name, bare.slice(0, 4)])


## Where people and cars appear and disappear, a whole van's footprint included, is roofed.
func _check_hidden(t: TestContext, name: String, record: Dictionary) -> void:
	var points: Dictionary = record["points"]
	var spots: Array = [points["people"]["appear"], points["people"]["disappear"]]
	for key: String in ["appear", "disappear"]:
		var middle := Tunnel.own(record, points["cars"][key])
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			spots.append(Tunnel.at(record, middle.x + corner.x * Tunnel.VAN.x * 0.5,
					middle.y + corner.y * Tunnel.VAN.y * 0.5))
	for spot: Vector2 in spots:
		t.check(
			not Tunnel.under(t, spot, PhysicsLayers.TWIN_ROOF).is_empty(),
			"%s: %v is hidden under the roof" % [name, Tunnel.own(record, spot)],
		)


## A concrete post at each wall face of the mouth, outside the opening, stops a level line.
func _check_portal(t: TestContext, name: String, record: Dictionary) -> void:
	var mouth: float = record["mouth_y"]
	for x: float in [record["left"] - 15.0, record["right"] + 15.0]:
		var hit := Tunnel.along(
			t, Tunnel.at(record, x, mouth + 100.0), Tunnel.at(record, x, mouth - 100.0), 50.0
		)
		if not t.check(not hit.is_empty() and hit["owner"] != null,
				"%s: a post stands at the mouth, x %.0f" % [name, x]):
			continue
		var owner: Node2D = hit["owner"]
		var surface: Dictionary = owner.get_surface()
		t.check(surface["penetration"] >= 100.0, "%s: and no round goes through it" % name)
		var met := Tunnel.own(record, hit["at"])
		t.check(absf(met.y - mouth) < 40.0, "%s: it stands at the mouth (%.0f)" % [name, met.y])
	for x: float in [record["left"] + 4.0, record["right"] - 4.0, 0.0]:
		var clear := Tunnel.along(
			t, Tunnel.at(record, x, mouth + 100.0), Tunnel.at(record, x, mouth - 100.0), 50.0
		)
		t.check(clear.is_empty(), "%s: the mouth is open at x %.0f" % [name, x])


## A line of sight passes the thin posts of the floodlights, the sign and the column, which a
## level line still meets, and does not pass the portal's.
func _check_sight(t: TestContext, name: String, checkpoint: Checkpoint) -> void:
	var space := TwinSpace.space_of(t.world.house)
	var frame: Transform2D = checkpoint.record["frame"]
	for part: StringName in [&"flood", &"sign", &"column", &"portal"]:
		# Past the portal's post along the road, the way the player looks into the tunnel.
		var across := frame.basis_xform(Vector2(0, 60)) if part == &"portal" else Vector2(12, 0)
		for piece: Node2D in Tunnel.pieces(checkpoint, part):
			var post := TwinSpace.twin_for(piece).get_child(0) as Node3D
			var at := PlanSpace.plan_of(post.global_position)
			var met := Tunnel.along(t, at - across, at + across, 30.0)
			if not t.check(met.get("owner") == piece, "%s: a line meets the %s" % [name, part]):
				continue
			var seen := SightRay.hit(
				space, PlanSpace.lift(at - across, 30.0), PlanSpace.lift(at + across, 30.0)
			)
			var stops := part == &"portal"
			t.check(seen.is_empty() != stops, "%s: sight and the %s post" % [name, part])

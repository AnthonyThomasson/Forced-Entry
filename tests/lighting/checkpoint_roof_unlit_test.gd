extends GameTest
## Ticket #344: the sun never lights a checkpoint's tunnel roof. The sun's mask is painted by plan
## position, so the street under the roof would light the roof: the mask is dark over the whole
## roof and as it was everywhere else, the portal's beam in front of it included. The footprint
## checked is the roof mesh's own. A real district, read back through `ToonLight.sky_reaches`.

const Probe := preload("res://tests/_lighting/lighting_3d_probe.gd")
## The px between the spots sampled over a roof, and over the whole mask.
const ROOF_STEP := 4.0
const MASK_STEP := 16.0
## How far (px) off a roof the mask may still be darkened: its texels are whole.
const SLACK := 5.0
## A spot this far (px) behind the mouth is still on the portal's beam (the mock-up's reaches 22).
const ON_BEAM := 18.0


func describe() -> Dictionary:
	return {
		"name": "The sun's mask is dark over a checkpoint's roof and unchanged elsewhere",
		"description": "In a district, no spot under a checkpoint's roof mesh is reached by the "
			+ "sun once the checkpoints stand, and every spot off the roofs is reached as before.",
		"tags": ["checkpoint", "lighting", "3d", "tunnel", "roof"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.district(4)
	s.switch(&"nav.rebake", false)
	s.switch(&"lighting.enabled", true)
	s.set_static(RenderConfig, &"unit", 1.0)


func run(t: TestContext) -> void:
	var district: Node2D = t.world.district
	var records := DistrictReads.get_checkpoints(district)
	if not t.require(not records.is_empty(), "the district has checkpoints"):
		return
	var standing := district.find_children("*", "Node2D", true, false).filter(
		func(node: Node) -> bool: return node is Checkpoint
	)
	for node: Node in standing:
		node.free()
	var roofs: Array = await _roofs(t, records)
	if not t.require(roofs.size() == records.size(), "a roof mesh a checkpoint"):
		return

	var before: Dictionary = await _sky_without(t, records, roofs)
	if before.is_empty():
		return
	for record: Dictionary in records:
		CheckpointFactory.spawn(record, district)
	await t.frames(3)
	if Probe.light(t) == null:
		return
	var lit := _reached(before["under"])
	t.check(
		lit.is_empty(),
		"no sun over the roofs (%d spots lit, %s)" % [lit.size(), lit.slice(0, 3)],
	)
	t.check(
		_reached(before["beam"]) == before["beam_open"],
		"the beams are lit as their ground was",
	)
	var changed: Array = []
	for i in (before["spots"] as Array).size():
		if ToonLight.sky_reaches(before["spots"][i]) != before["open"][i]:
			changed.append(before["spots"][i])
	t.check(changed.is_empty(), "the mask is unchanged off the roofs (%s)" % [changed.slice(0, 4)])


## What the sun reaches with no checkpoint built: `under` the spots over the `roofs`, `spots` the
## ones off them and `open` whether each is reached, `beam` the spots near the beams' back edges and
## `beam_open` those of them reached. Empty when the lighting is not built.
func _sky_without(t: TestContext, records: Array, roofs: Array) -> Dictionary:
	var lighting := Probe.light(t)
	if lighting == null:
		return {}
	var spots := _grid(ToonLight.sky_rect(), MASK_STEP)
	var under := []
	for roof: Rect2 in roofs:
		under.append_array(_grid(roof.grow(-0.5), ROOF_STEP))
		spots.append_array(_grid(roof.grow(SLACK + 8.0), ROOF_STEP))
	spots = spots.filter(func(p: Vector2) -> bool: return not _near(roofs, p))
	var sunned := _reached(under).size()
	t.require(sunned > 100, "premise: the sun reached the street under the roofs (%d)" % sunned)
	var beam := _on_beams(records)
	var out := {
		"under": under, "spots": spots, "beam": beam, "beam_open": _reached(beam),
		"open": spots.map(func(p: Vector2) -> bool: return ToonLight.sky_reaches(p)),
	}
	t.require(not out["beam_open"].is_empty(), "premise: the sun reached where the beams stand")
	lighting.get_parent().queue_free()
	await t.frames(2)
	return out


## Those of `points` the sun reaches.
func _reached(points: Array) -> Array:
	return points.filter(func(p: Vector2) -> bool: return ToonLight.sky_reaches(p))


## Whether `p` is on one of `roofs` or within the mask's slack of it.
func _near(roofs: Array, p: Vector2) -> bool:
	return roofs.any(func(r: Rect2) -> bool: return r.grow(SLACK).has_point(p))


## Spots near the back edge of each record's beam, across the opening.
func _on_beams(records: Array) -> Array:
	var out: Array = []
	for record: Dictionary in records:
		var x: float = record["left"] + 8.0
		while x < record["right"] - 8.0:
			var spot := Vector2(x, record["mouth_y"] - ON_BEAM)
			out.append((record["frame"] as Transform2D) * spot)
			x += 16.0
	return out


## Points `step` px apart over `rect`.
func _grid(rect: Rect2, step: float) -> Array:
	var out: Array = []
	var y := rect.position.y
	while y < rect.end.y:
		var x := rect.position.x
		while x < rect.end.x:
			out.append(Vector2(x, y))
			x += step
		y += step
	return out


## The plan rect each checkpoint's roof mesh covers: the checkpoints are built, shown by a carrier
## of their own, measured and freed again.
func _roofs(t: TestContext, records: Array) -> Array:
	var view := SubViewport.new()
	view.own_world_3d = true
	t.world.add_child(view)
	var mirror := MeshCarrier.new()
	view.add_child(mirror)
	ObjectMeshes.register(mirror.registry)
	mirror.carry(t.world)
	var built: Array = []
	for record: Dictionary in records:
		built.append(CheckpointFactory.spawn(record, t.world.district))
	await t.frames(4)
	var out: Array = []
	for checkpoint: Node in built:
		for piece in checkpoint.get_children():
			if piece is CheckpointTunnelPiece and piece.part == &"roof":
				out.append(_covered(mirror.mesh_of(piece)))
		checkpoint.free()
	view.queue_free()
	await t.frames(2)
	return out


## The plan rect (px) of every mesh under `shown`, seen from straight above.
func _covered(shown: Node3D) -> Rect2:
	var out := Rect2()
	for part: MeshInstance3D in shown.find_children("*", "MeshInstance3D", true, false):
		var box := part.global_transform * part.get_aabb()
		var flat := Rect2(box.position.x, box.position.z, box.size.x, box.size.z)
		out = flat if not out.has_area() else out.merge(flat)
	return out

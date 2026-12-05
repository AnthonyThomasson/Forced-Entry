extends GameTest
## A loading zone takes a van (#298): in a district built for a seed with loading zones, a real van
## is parked at a zone's centre the way the zone faces, on a side forced to park for a zone (a
## cut-in notch) and on a parking lane the road drew, along both ways a road runs. It lies wholly
## inside the zone's painted lines, which lie inside the zone: its ends and its road side (the kerb
## side is the sidewalk's, with no line). So it is off the driving lane (the road tile and the
## junctions), and it stays where it was put. The zone's size is World Generation's, the van's the
## Vehicles'.

const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const VAN := "res://scenes/vehicle/van.tscn"
## A seed with a zone of every case of `CASES`.
const SEED := 8
## The spec's van (docs/vehicles.md): 260 x 125 px, long by wide; a zone is 320 along the curb.
const BODY := Vector2(260.0, 125.0)
const LENGTH := 320.0
## A zone's painted lines are this wide (px), inside it.
const LINE := 4.0
## The cases: a zone on a side forced to park (a cut-in) or on a parking lane the road drew, on a
## road running `along` x or y.
const CASES := [
	{ "forced": true, "along": "x" },
	{ "forced": true, "along": "y" },
	{ "forced": false, "along": "x" },
	{ "forced": false, "along": "y" },
]


func describe() -> Dictionary:
	return {
		"name": "A van fits in a loading zone",
		"description": "A real van parked at a loading zone's centre and facing, on a forced "
			+ "cut-in and on a parking lane, lies inside the zone's lines and off the driving "
			+ "lane.",
		"tags": ["vehicle", "worldgen", "parking", "curb", "loading", "van"],
		"timeout": 200.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"worldgen.curbs", true)
	s.switch(&"worldgen.loading", true)
	s.switch(&"nav.rebake", false)


func run(t: TestContext) -> void:
	var district := t.world.match_handle.district as Node2D
	if not t.require(district != null, "premise: the world is a district"):
		return
	var layout := DistrictLayout.compute(SEED, "")
	var streets := DistrictReads.get_district_street(district)
	var driving := Curbs.of_role(streets, "road") + Curbs.of_role(streets, "junction")
	if not t.require(driving.size() > 20, "premise: %d driving lane floors" % driving.size()):
		return
	for spec: Dictionary in CASES:
		var side := "forced cut-in" if spec["forced"] else "parking lane"
		var at := "the van in the zone on a %s along %s" % [side, spec["along"]]
		var zone := _pick(DistrictReads.get_bays(district), layout, spec)
		if not t.require(not zone.is_empty(), "premise: %s exists" % at):
			return
		await _case(t, zone, driving, at)


## The loading zone of `bays` that `spec` (`forced`, `along`) names; {} when there is none.
func _pick(bays: Array, layout: Dictionary, spec: Dictionary) -> Dictionary:
	for zone: Dictionary in bays:
		if zone["kind"] != "loading":
			continue
		var pick := Curbs.pick_of(layout, zone)
		var forced := (pick.get("forced", []) as Array).has(Curbs.kerb_of(zone))
		var lane: bool = not forced and pick["option"] in ["one", "both"]
		var along := "x" if zone["facing"].x != 0.0 else "y"
		if along == spec["along"] and (forced if spec["forced"] else lane):
			return zone
	return {}


## What of `zone` lies inside its painted lines: they lie inside its two ends and its road side.
func _inside_lines(zone: Dictionary) -> Rect2:
	var rect: Rect2 = zone["rect"]
	var kerb := Curbs.kerb_of(zone)
	if kerb.x != 0.0:
		var x := rect.position.x + (LINE if kerb.x > 0.0 else 0.0)
		return Rect2(x, rect.position.y + LINE, rect.size.x - LINE, rect.size.y - LINE * 2.0)
	var y := rect.position.y + (LINE if kerb.y > 0.0 else 0.0)
	return Rect2(rect.position.x + LINE, y, rect.size.x - LINE * 2.0, rect.size.y - LINE)


## Park a van at the centre of `zone` the way it faces: it lies inside its lines and off every tile
## of `driving` (the roads and junctions), and has not been shoved. Then it is taken away.
func _case(t: TestContext, zone: Dictionary, driving: Array, at: String) -> void:
	var v := (load(VAN) as PackedScene).instantiate() as Node2D
	v.position = t.world.to_local(zone["center"])
	v.rotation = (zone["facing"] as Vector2).angle()
	t.world.add_child(v)
	await t.frames(TwinSpace.PARK_SPREAD + 4)
	if not Probe.has_reads(t, v, Probe.VEHICLE_READS, at):
		return
	await t.seconds(1.0)
	var box := Bays.box(v)
	var along_x: bool = zone["facing"].x != 0.0
	var long := box.size.x if along_x else box.size.y
	var wide := box.size.y if along_x else box.size.x
	var rect: Rect2 = zone["rect"]
	# premise: the body is the spec's size, long along the curb, and the zone the spec's length
	if not t.require(
		absf(long - BODY.x) < 0.5 and absf(wide - BODY.y) < 0.5,
		"premise: %s's body is %s px along the curb (%s)" % [at, BODY, box.size],
	):
		return
	t.expect_near(rect.size.x if along_x else rect.size.y, LENGTH, 0.01, "%s: its length" % at)
	var lines := _inside_lines(zone)
	t.check(
		Bays.overshoot(v, lines) <= 0.0,
		"%s lies inside its lines %.1f px over (body %s, inside the lines %s)"
			% [at, Bays.overshoot(v, lines), box, lines],
	)
	var crossed := driving.filter(
		func(tile: Dictionary) -> bool: return box.intersects(tile["rect"]),
	).map(func(tile: Dictionary) -> Rect2: return tile["rect"])
	t.check(crossed.is_empty(), "%s crosses into the driving lane: %s over %s" % [at, box, crossed])
	t.check(
		box.get_center().distance_to(zone["center"]) < 1.0,
		"%s stays where it was parked (%s, wanted %s)" % [at, box.get_center(), zone["center"]],
	)
	v.queue_free()
	await t.frames(2)

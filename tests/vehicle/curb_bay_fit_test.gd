extends GameTest
## P21 (#297, V1): a curb bay takes its vehicle. In a district built for a seed with curbside
## parking, a real car is parked parallel in a compact and in a standard curb bay and a real van in
## a large one, on a bay of a parking lane and on a bay of a cut-in notch (facing = the bay's
## facing). Each lies wholly inside its bay, so not across into the driving lane (the road tile),
## and boards by its kerb-side doors, standing over the sidewalk, each time opening only that door:
## the car's front-right and rear-right, the van's front-right and sliding side door. Inside is
## inside the bay's painted lines (the lines are centred on the bay's ends and its road side, as
## `bay_fit` holds a lot's bay), with no overshoot. Each case names the bay it takes (`CASES`: the
## variant, lane or notch, the way the road runs, and what stands nearest the bay's door band: a
## lamp, clutter or a podium piece), the nearest of its kind, so the band keepout is what is
## proved: both ways a road runs, lane and notch, and the podium that stops a door are covered.
## The bay sizes are World Generation's, the vehicles' the Vehicles'.

const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
## A seed whose lanes and notches run along both axes, with a lamp, clutter or a podium piece by
## their door bands (`CASES`).
const SEED := 11
const SCENES := {
	&"car": "res://scenes/vehicle/car.tscn",
	&"van": "res://scenes/vehicle/van.tscn",
}
## The spec's bodies (docs/vehicles.md): a car 220 x 110, a van 260 x 125 (long, wide).
const BODIES := {
	&"car": Vector2(220.0, 110.0),
	&"van": Vector2(260.0, 125.0),
}
## What parks in which variant, and the doors on its kerb side (right-hand: its right) a character
## boards by, each with the seat behind it (docs/vehicles.md V1, V2).
const VARIANTS := {
	"compact": &"car",
	"standard": &"car",
	"large": &"van",
}
const KERB_DOORS := {
	&"car": { &"front_right": &"passenger", &"rear_right": &"rear_right" },
	&"van": { &"front_right": &"passenger", &"side": &"cargo_right" },
}
## The cases: a bay of the variant, on a cut-in road (`notch`) or a parking lane road, on a road
## running `along` x or y, with the nearest of `near` (lamp, clutter or podium) to its door band.
const CASES := [
	{ "variant": "compact", "notch": false, "along": "y", "near": "podium" },
	{ "variant": "compact", "notch": true, "along": "x", "near": "podium" },
	{ "variant": "standard", "notch": false, "along": "x", "near": "lamp" },
	{ "variant": "standard", "notch": true, "along": "y", "near": "clutter" },
	{ "variant": "large", "notch": false, "along": "y", "near": "clutter" },
	{ "variant": "large", "notch": true, "along": "y", "near": "clutter" },
]
## How near (px) the named thing stands to the bay's door band for the case to count: what seed 11
## gives is 9.9 to 29.0 px for the podium, lamp and the notches' clutter, and 46.2 for the large
## lane's litter, so 47 is the least that holds all six, under one door band
## (`WorldGenCurbConfig.door_band`, which `_band` reads: no thing is in it, and none is far).
const NEAR := 47.0

## The district's street floors and the footprints of what stands in it (`_things`).
var _streets: Array = []
var _stuff: Array = []


func describe() -> Dictionary:
	return {
		"name": "A car fits a compact and a standard curb bay, a van a large one",
		"description": "Real vehicles parked parallel in curb bays of a district with parking, "
			+ "on a lane and on a cut-in notch: inside the bay, off the driving lane, boarded by "
			+ "the kerb-side doors over the sidewalk, each opening only its own.",
		"tags": ["vehicle", "worldgen", "parking", "curb", "bay", "door", "car", "van", "board"],
		"timeout": 400.0,
	}


func configure(s: TestSetup) -> void:
	s.district(SEED)
	s.switch(&"worldgen.curbs", true)
	s.switch(&"nav.rebake", false)
	s.actor(&"me", &"puppet", Vector2(0, 0))


func run(t: TestContext) -> void:
	var district := t.world.match_handle.district as Node2D
	if not t.require(district != null, "premise: the world is a district"):
		return
	var layout := DistrictLayout.compute(SEED, "")
	_streets = DistrictReads.get_district_street(district)
	_stuff = _things(district)
	var cases: Array = []
	for spec: Dictionary in CASES:
		var bay := _pick(DistrictReads.get_bays(district), layout, spec)
		var lane := "notch" if spec["notch"] else "parking lane"
		var at := "the %s in a %s bay of a %s along %s by a %s" % [
			VARIANTS[spec["variant"]], spec["variant"], lane, spec["along"], spec["near"],
		]
		if not t.require(not bay.is_empty(), "premise: %s exists" % at):
			return
		cases.append({
			"kind": VARIANTS[spec["variant"]],
			"bay": bay,
			"spec": spec,
			"id": "%s_%s_%s" % [VARIANTS[spec["variant"]], spec["variant"], lane.replace(" ", "_")],
			"at": "%s at %s" % [at, (bay["rect"] as Rect2).position.round()],
		})
	for c: Dictionary in cases:
		if not await _case(t, c):
			return


## The footprints of the lamps, clutter and podium pieces of `district`, as `[name, Rect2]`.
func _things(district: Node2D) -> Array:
	var out: Array = []
	for lamp: Dictionary in WorldGen.get_streetlights(district):
		out.append(["lamp", Lots.footprint(lamp["node"])])
	for piece: Dictionary in WorldGen.get_clutter(district):
		out.append([piece["key"], Lots.footprint(piece["node"])])
	for tower: Dictionary in DistrictReads.get_towers(district):
		for piece: Node2D in tower["podium"]:
			out.append(["podium", Lots.footprint(piece)])
	return out


## The door band of `bay`: its length along the curb by `WorldGenCurbConfig.door_band` over the
## sidewalk past it.
func _band(bay: Dictionary) -> Rect2:
	var rect: Rect2 = bay["rect"]
	var kerb := Curbs.kerb_of(bay)
	if kerb.x != 0.0:
		return Rect2(
			rect.end.x if kerb.x > 0.0 else rect.position.x - WorldGenCurbConfig.door_band,
			rect.position.y,
			WorldGenCurbConfig.door_band,
			rect.size.y,
		)
	return Rect2(
		rect.position.x,
		rect.end.y if kerb.y > 0.0 else rect.position.y - WorldGenCurbConfig.door_band,
		rect.size.x,
		WorldGenCurbConfig.door_band,
	)


## The gap (px) between two rects.
func _gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dy).length()


## Which of the three a thing named `name` is: lamp, podium or (any other) clutter.
static func _sort_of(name: String) -> String:
	return name if name == "lamp" or name == "podium" else "clutter"


## How far (px) from `bay`'s door band the nearest thing of the sort `near` stands, and its name.
func _nearest(bay: Dictionary, near: String) -> Array:
	var band := _band(bay)
	var best := [INF, ""]
	for thing: Array in _stuff:
		if _sort_of(thing[0]) != near:
			continue
		var gap := _gap(thing[1], band)
		if gap < best[0]:
			best = [gap, thing[0]]
	return best


## Which way the road of `bay` runs: "y" when the kerb faces along x, else "x".
static func _along(bay: Dictionary) -> String:
	return "y" if Curbs.kerb_of(bay).x != 0.0 else "x"


## The curb bay of `spec` (variant, notch, along) with the thing of its sort `near` nearest its
## door band; {} when there is none.
func _pick(bays: Array, layout: Dictionary, spec: Dictionary) -> Dictionary:
	var best := {}
	var best_gap := INF
	for bay: Dictionary in bays:
		if bay["kind"] != "curb" or bay["variant"] != spec["variant"]:
			continue
		if (Curbs.pick_of(layout, bay)["option"] == "cut_in") != spec["notch"]:
			continue
		if _along(bay) != spec["along"]:
			continue
		var gap: float = _nearest(bay, spec["near"])[0]
		if gap < best_gap:
			best = bay
			best_gap = gap
	return best


## What of `bay` lies inside its painted lines: the lines are centred on the bay's two ends and on
## its road side (the side away from the kerb); the kerb side is the sidewalk's, with no line.
static func _inside_lines(bay: Dictionary) -> Rect2:
	var half := WorldGenCurbConfig.line_width * 0.5
	var rect: Rect2 = bay["rect"]
	var kerb := Curbs.kerb_of(bay)
	if kerb.x != 0.0:
		var x := rect.position.x + (half if kerb.x > 0.0 else 0.0)
		return Rect2(x, rect.position.y + half, rect.size.x - half, rect.size.y - half * 2.0)
	var y := rect.position.y + (half if kerb.y > 0.0 else 0.0)
	return Rect2(rect.position.x + half, y, rect.size.x - half * 2.0, rect.size.y - half)


## Park the right vehicle in the case's bay and check it fits and boards by its kerb-side doors.
func _case(t: TestContext, c: Dictionary) -> bool:
	var bay: Dictionary = c["bay"]
	var at: String = c["at"]
	var near := _nearest(bay, c["spec"]["near"])
	if not t.require(
		near[0] <= NEAR,
		"premise: %s has a %s %.0f px from its door band" % [at, near[1], near[0]],
	):
		return false
	var v := (load(SCENES[c["kind"]]) as PackedScene).instantiate() as Node2D
	v.name = c["id"]
	v.position = t.world.to_local(bay["center"])
	v.rotation = (bay["facing"] as Vector2).angle()
	t.world.add_child(v)
	await t.frames(TwinSpace.PARK_SPREAD + 4)
	if not Probe.has_reads(t, v, Probe.VEHICLE_READS, at):
		return false
	await t.seconds(1.0)
	return _fits(t, v, c) and await _boardings(t, v, c)


## The vehicle lies inside its bay's painted lines and off every road tile.
func _fits(t: TestContext, v: Node2D, c: Dictionary) -> bool:
	var bay: Dictionary = c["bay"]
	var at: String = c["at"]
	var box := Bays.box(v)
	var body: Vector2 = BODIES[c["kind"]]
	# premise: the body is the spec's size, long along the curb (a smaller one fits anything)
	var along_x := Curbs.kerb_of(bay).x == 0.0
	var long_side := box.size.x if along_x else box.size.y
	var wide_side := box.size.y if along_x else box.size.x
	if not t.require(
		absf(long_side - body.x) < 0.5 and absf(wide_side - body.y) < 0.5,
		"premise: %s's body is %s px along the curb (%s)" % [at, body, box.size],
	):
		return false
	var lines := _inside_lines(bay)
	t.check(
		Bays.overshoot(v, lines) <= 0.0,
		"%s lies inside its bay's lines %.1f px over (body %s, inside the lines %s)"
			% [at, Bays.overshoot(v, lines), box, lines],
	)
	for tile: Dictionary in Curbs.of_role(_streets, "road") + Curbs.of_role(_streets, "junction"):
		var cut := box.intersection(tile["rect"])
		t.check(
			cut.size.x <= 0.0 or cut.size.y <= 0.0,
			"%s crosses into the driving lane %s by %s" % [at, tile["rect"], cut.size],
		)
	return true


## It boards by each kerb-side door, over the sidewalk, and only that door opens.
func _boardings(t: TestContext, v: Node2D, c: Dictionary) -> bool:
	var kerb := Curbs.kerb_of(c["bay"])
	var doors: Dictionary = KERB_DOORS[c["kind"]]
	for door: StringName in doors:
		if not _over_the_sidewalk(t, v, door, kerb, c["at"]):
			return false
		if not await _boards(t, v, door, doors[door], c["at"]):
			return false
	return true


## The door `door` of `v` faces the kerb `kerb` and its user stands over a sidewalk floor.
func _over_the_sidewalk(
	t: TestContext, v: Node2D, door: StringName, kerb: Vector2, at: String
) -> bool:
	var outward := VehicleFrame.outward(v, Probe.door(v, door))
	if not t.require(outward.dot(kerb) > 0.9, "premise: %s's %s door faces the kerb" % [at, door]):
		return false
	var stand := VehicleFrame.stand_point(v, door)
	var over := Curbs.at(_streets, stand).filter(
		func(p: Dictionary) -> bool: return p["kind"] == "sidewalk"
	)
	t.check(
		not over.is_empty(),
		"%s's %s door is used from %s, over the sidewalk" % [at, door, stand.round()],
	)
	return true


## Wait until every door of `v` is shut again (a door a character got out by is still closing).
func _shut(t: TestContext, v: Node2D) -> void:
	await t.until(
		func(): return v.doors().all(func(d): return float(d.get("open", 0.0)) < 0.02), 3.0
	)


## Puppet `me` boards `v` by `door`: only that door opens and it sits in `seat`; then it gets out
## (false: ends the test).
func _boards(t: TestContext, v: Node2D, door: StringName, seat: StringName, at: String) -> bool:
	var me := t.actor(&"me")
	await _shut(t, v)
	await VehicleRide.place(t, &"me", VehicleFrame.stand_point(v, door))
	t.puppet(&"me").use()
	var watched: Dictionary = await Probe.watch_doors(
		t, v, func(): return me.use.is_in_vehicle(), 8.0
	)
	if not t.require(watched["done"], "the character gets in %s by its %s door" % [at, door]):
		return false
	t.expect_eq(Probe.opened(watched, 0.05), [door], "only %s's %s door opened" % [at, door])
	t.expect_eq(Probe.seat_of(v, me), seat, "it sits in %s's %s seat" % [at, seat])
	await t.seconds(1.0)
	return t.require(await VehicleRide.exit(t, &"me"), "and gets out of %s again" % at)

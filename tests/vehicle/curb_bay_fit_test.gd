extends GameTest
## P21 (#297, V1): a curb bay takes its vehicle. In a district built for a seed with curbside
## parking, a real car is parked parallel in a compact and in a standard curb bay and a real van in
## a large one, on a bay of a parking lane and on a bay of a cut-in notch (facing = the bay's
## facing). Each lies wholly inside its bay, so not across into the driving lane (the road tile),
## and boards by its kerb-side doors, standing over the sidewalk, each time opening only that door:
## the car's front-right and rear-right, the van's front-right and sliding side door. Of each kind
## of bay the one with a lamp, clutter or a podium piece standing nearest its door band is taken, so
## the band keepout is what is proved. The bay sizes are World Generation's, the vehicles' the
## Vehicles'.

const Curbs := preload("res://tests/_worldgen/curb_probe.gd")
const Lots := preload("res://tests/_worldgen/lot_probe.gd")
const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Bays := preload("res://tests/_vehicle/bay_probe.gd")
const VehicleRide := preload("res://tests/_vehicle/vehicle_ride_probe.gd")
const VehicleFrame := preload("res://tests/_vehicle/vehicle_frame_probe.gd")
## A seed with a parking lane and a cut-in road, each with all three variants of bay, and lamps
## and clutter by the bays' door bands.
const SEED := 33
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
## A door's band over the sidewalk (docs/parking.md P18), and how near a thing stands to it for
## the bay to count as one with something by it (px).
const DOOR_BAND := 55.0
const NEAR := 30.0
## Leeway on lying inside a bay (px): a body settles a hair.
const SLACK := 0.5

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
	for notch in [false, true]:
		for variant: String in VARIANTS:
			var bay := _pick(DistrictReads.get_bays(district), layout, variant, notch)
			if not t.require(
					not bay.is_empty(),
					"premise: a %s bay in a %s" % [variant, "notch" if notch else "parking lane"],
			):
				return
			var lane := "notch" if notch else "parking lane"
			cases.append({
				"kind": VARIANTS[variant],
				"bay": bay,
				"id": "%s_%s" % [VARIANTS[variant], variant] + ("_notch" if notch else "_lane"),
				"at": "the %s in a %s bay of a %s at %s"
					% [VARIANTS[variant], variant, lane, (bay["rect"] as Rect2).position.round()],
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


## The door band of `bay`: its length along the curb by `DOOR_BAND` over the sidewalk past it.
func _band(bay: Dictionary) -> Rect2:
	var rect: Rect2 = bay["rect"]
	var kerb := Curbs.kerb_of(bay)
	if kerb.x != 0.0:
		return Rect2(
			rect.end.x if kerb.x > 0.0 else rect.position.x - DOOR_BAND,
			rect.position.y,
			DOOR_BAND,
			rect.size.y,
		)
	return Rect2(
		rect.position.x,
		rect.end.y if kerb.y > 0.0 else rect.position.y - DOOR_BAND,
		rect.size.x,
		DOOR_BAND,
	)


## The gap (px) between two rects.
func _gap(a: Rect2, b: Rect2) -> float:
	var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
	var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
	return Vector2(dx, dy).length()


## How far (px) from `bay`'s door band the nearest of `_stuff` stands, and which.
func _nearest(bay: Dictionary) -> Array:
	var band := _band(bay)
	var best := [INF, ""]
	for thing: Array in _stuff:
		var gap := _gap(thing[1], band)
		if gap < best[0]:
			best = [gap, thing[0]]
	return best


## The curb bay of `variant` on a cut-in road (`notch`) or a parking lane road, with something
## standing nearest its door band; {} when there is none.
func _pick(bays: Array, layout: Dictionary, variant: String, notch: bool) -> Dictionary:
	var best := {}
	var best_gap := INF
	for bay: Dictionary in bays:
		if bay["kind"] != "curb" or bay["variant"] != variant:
			continue
		if (Curbs.pick_of(layout, bay)["option"] == "cut_in") != notch:
			continue
		var gap: float = _nearest(bay)[0]
		if gap < best_gap:
			best = bay
			best_gap = gap
	return best


## Park the right vehicle in the case's bay and check it fits and boards by its kerb-side doors.
func _case(t: TestContext, c: Dictionary) -> bool:
	var bay: Dictionary = c["bay"]
	var at: String = c["at"]
	var near := _nearest(bay)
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


## The vehicle lies in its bay and off every road tile.
func _fits(t: TestContext, v: Node2D, c: Dictionary) -> bool:
	var bay: Dictionary = c["bay"]
	var at: String = c["at"]
	var box := Bays.box(v)
	var body: Vector2 = BODIES[c["kind"]]
	var size := Vector2(body.y, body.x) if Curbs.kerb_of(bay).x == 0.0 else body
	if not t.require(
		box.size.is_equal_approx(Vector2(size.y, size.x)) or box.size.is_equal_approx(size),
		"premise: %s's body is %s px (%s)" % [at, body, box.size],
	):
		return false
	var rect: Rect2 = bay["rect"]
	t.check(
		Bays.overshoot(v, rect) <= SLACK,
		"%s lies inside its bay %.1f px over (body %s, bay %s)"
			% [at, Bays.overshoot(v, rect), box, rect],
	)
	for tile: Dictionary in Curbs.of_role(_streets, "road") + Curbs.of_role(_streets, "junction"):
		var cut := box.intersection(tile["rect"])
		t.check(
			cut.size.x <= SLACK or cut.size.y <= SLACK,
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

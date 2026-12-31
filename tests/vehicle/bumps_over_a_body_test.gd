extends GameTest
## V10 (#360): a vehicle's wheels feel a dead body and a fallen door as ground. A car and a van roll
## over real dead bodies and real knocked-down doors on the street's slabs, from 100 px/s to top
## speed, straight and at 45 degrees, with the wheels of one side and of both, and with a body lying
## across the kerb: each is raised a little and no more than 9 px, loses at most 5 % more speed than
## on its flat lane, is steady within a second, never leans past the cap or snaps, keeps its hull
## out of every floor and kerb, and leaves the body exactly where it lies. What a lane's thing adds
## is read against its flat control lane, so a kerb's own bump counts for nothing.

const Probe := preload("res://tests/_vehicle/vehicle_probe.gd")
const Street := preload("res://tests/_vehicle/vehicle_street_probe.gd")
const Bumps := preload("res://tests/_vehicle/vehicle_bump_probe.gd")
const TOP := { &"car": 1280.0, &"van": 880.0 }
const RISE := 9.0
const LOSS := 0.05
## The spec's cap on any lean (degrees), and the most a lean may change its pace in one step.
const TILT_CAP := 3.5
const SNAP := 0.5
## A body's trunk and a door's leaf are 6 px thick or more: a wheel over one is raised this much.
const FELT := 5.8
## The least a lane on the flat road leans (degrees): a bump mostly gone at top speed fails.
const BUMP_TILT := 0.5
## Steady means this near its level (px) and this near upright (rad), from `SETTLE` frames after a
## wheel last felt the thing until the lane is over (`WATCH` frames past it).
const STEADY_HEIGHT := 0.25
const STEADY_TILT := 0.006
const SETTLE := 60
const WATCH := 90
## The front wheels start this far (px) short of the middle of what they roll over, and a wheel is
## past it this far beyond.
const GAP := 120.0
const PAST := 90.0
const SLOW := 100.0
const AT := Vector2(6000, 6000)
const CELL := Vector2(3600, 3400)
const COLUMNS := 8
const DRIVE_TIME := 12.0


func describe() -> Dictionary:
	return {
		"name": "Vehicles bump over dead bodies and fallen doors",
		"description": "Cars and vans from 100 px/s to top speed roll over dead bodies and "
			+ "knocked-down doors, straight and at 45 degrees, one side and both, and over a body "
			+ "on the kerb: a small bump, little speed lost, steady at once, the body unmoved.",
		"tags": ["vehicle", "car", "van", "3d", "suspension", "body", "door", "kerb", "street"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 3000, 5000), { "floor": "concrete" })
	s.switch(&"nav.rebake", false)
	var lanes := _lanes()
	var bodies := 0
	for i in lanes.size():
		s.vehicle(_id(i), lanes[i]["kind"], Vector2(200 + 450 * (i % 6), 150 + 380 * int(i / 6.0)))
		for side in (lanes[i]["sides"] if lanes[i]["thing"] == "body" else 0):
			s.actor(_dead(i, side), &"puppet", Vector2(2850, 60 + 40 * bodies))
			bodies += 1


func run(t: TestContext) -> void:
	var lanes := _lanes()
	_lay_street(t, lanes)
	await t.frames(3)
	for i in lanes.size():
		if not Probe.ready(t, _id(i), []):
			return
	var things := await _lay_things(t, lanes)
	if things.is_empty():
		return
	_place(t, lanes, things["middles"])
	await t.seconds(1.0)
	var runs := await _cross(t, lanes, things["middles"])
	for i in lanes.size():
		if lanes[i]["thing"] != "none":
			_judge(t, lanes, i, runs)
	for actor: Node2D in things["lay"]:
		var same: bool = Bumps.lie(actor) == things["lay"][actor]
		t.check(same, "%s lies exactly where it did" % actor.name)
		t.check(actor.anatomy.ragdoll.is_settled(), "%s is not woken" % actor.name)


func _id(i: int) -> StringName:
	return StringName("v%d" % i)


func _dead(i: int, side: int) -> StringName:
	return StringName("dead%d_%d" % [i, side])


## One lane: straight on the road with nothing on it, but as `opts` says.
func _lane(kind: StringName, speed: float, opts: Dictionary) -> Dictionary:
	var lane := {
		"kind": kind, "speed": speed, "thing": "none", "heading": 0.0, "sides": 0, "ground": "road",
	}
	return lane.merged(opts, true)


## The flat lanes (`thing` none) and the lanes with something on them.
func _lanes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for kind: StringName in TOP:
		for thing: String in ["none", "body", "door"]:
			out.append_array(_road_lanes(kind, thing))
		for ground: String in ["up", "down"]:
			for speed: float in [SLOW, 500.0, TOP[kind]]:
				out.append(_lane(kind, speed, { "ground": ground }))
				out.append(
					_lane(kind, speed, { "ground": ground, "thing": "body", "sides": 1 })
				)
	return out


## A `kind`'s lanes on the road with `thing` on them: slow and at top speed, straight and at 45
## degrees, one side and both; and both sides at 500.
func _road_lanes(kind: StringName, thing: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sides := [0] if thing == "none" else [1, 2]
	for speed: float in [SLOW, TOP[kind]]:
		for heading: float in [0.0, PI / 4.0]:
			for side: int in sides:
				var opts := { "thing": thing, "heading": heading, "sides": side }
				out.append(_lane(kind, speed, opts))
	out.append(_lane(kind, 500.0, { "thing": thing, "sides": sides.back() }))
	return out


func _origin(i: int) -> Vector2:
	return AT + CELL * Vector2(i % COLUMNS, int(i / float(COLUMNS)))


## Where the right-hand thing of lane `i` is to lie.
func _spot(i: int) -> Vector2:
	return _origin(i) + Vector2(400, 0)


## The floor before the lane's spot and past it.
func _floors(lane: Dictionary) -> Array:
	match lane["ground"]:
		"up":
			return [Street.ROAD, Street.PAVEMENT]
		"down":
			return [Street.PAVEMENT, Street.ROAD]
	return [Street.ROAD, Street.ROAD]


func _lay_street(t: TestContext, lanes: Array[Dictionary]) -> void:
	for i in lanes.size():
		var size := Vector2(3200, 3000) if lanes[i]["heading"] != 0.0 else Vector2(3200, 600)
		var corner := _origin(i) + Vector2(-200, -300)
		var floors := _floors(lanes[i])
		var cut: float = 600.0 if floors[0] != floors[1] else size.x
		for k in (2 if floors[0] != floors[1] else 1):
			var key := "sidewalk" if floors[k] == Street.PAVEMENT else "asphalt"
			var from: float = 0.0 if k == 0 else cut
			var wide: float = cut if k == 0 else size.x - cut
			var rect := Rect2(corner + Vector2(from, 0), Vector2(wide, size.y))
			Street.lay(t, rect, key, "Slab%d_%d" % [i, k])


## Lay the bodies and fell the doors. Returns `{ middles: [the right-hand thing's middle per lane],
## lay: { actor: where its body lies } }`, empty when a premise fails.
func _lay_things(t: TestContext, lanes: Array[Dictionary]) -> Dictionary:
	var actors: Array = []
	var targets: Array = []
	var doors: Array = []
	var middles: Array[Vector2] = []
	for i in lanes.size():
		var lane: Dictionary = lanes[i]
		middles.append(_spot(i))
		var across := Vector2.DOWN.rotated(lane["heading"]) * float(Street.HALF_TRACK[lane["kind"]])
		for side in (lane["sides"] as int):
			var at := _spot(i) - across * 2.0 * side
			if lane["thing"] == "body":
				actors.append(t.actor(_dead(i, side)))
				targets.append(at)
			else:
				doors.append([i, side, Bumps.hang_door(t, at, "Door%d_%d" % [i, side])])
	await t.frames(3)
	for door: Array in doors:
		(door[2] as Door).take_damage(10_000.0)
	if not await Bumps.lay_dead(t, actors, targets):
		return {}
	var flat := func() -> bool: return doors.all(func(d): return Bumps.lies_flat(d[2]))
	if not t.require(await t.until(flat, 8.0), "premise: every door falls flat"):
		return {}
	for door: Array in doors:
		if door[1] == 0:
			middles[door[0]] = (door[2] as Door).global_position
	var lay := {}
	for actor: Node2D in actors:
		lay[actor] = Bumps.lie(actor)
	return { "middles": middles, "lay": lay }


## Each vehicle with its right-hand wheels in line with its lane's thing, the front one `GAP` short.
func _place(t: TestContext, lanes: Array[Dictionary], middles: Array[Vector2]) -> void:
	for i in lanes.size():
		var car := t.vehicle(_id(i)) as Node2D
		var kind: StringName = lanes[i]["kind"]
		var heading: float = lanes[i]["heading"]
		var back: float = float(Street.AXLES[kind].x) + GAP
		var off := Vector2(back, Street.HALF_TRACK[kind]).rotated(heading)
		car.global_position = middles[i] - off
		car.global_rotation = heading


## Set every vehicle coasting and watch it cross. Per lane `{ middle, tilt, snap, lift, clear,
## clipped, past, end, speeds, steps, done, was, change }`; `steps` holds one `_step` a frame.
func _cross(t: TestContext, lanes: Array[Dictionary], middles: Array[Vector2]) -> Array[Dictionary]:
	var runs: Array[Dictionary] = []
	for i in lanes.size():
		var speed: float = lanes[i]["speed"]
		# a slow lane does its pace as it crosses, a fast one as it gets there
		var way := GAP + (100.0 if speed == SLOW else 0.0)
		var launch := Vector2.RIGHT.rotated(lanes[i]["heading"])
		launch *= sqrt(speed * speed + 2.0 * Street.ROLLING * way)
		t.vehicle(_id(i)).set("linear_velocity", launch)
		runs.append({
			"middle": middles[i], "tilt": 0.0, "snap": 0.0, "lift": 0.0, "clear": true,
			"clipped": 0, "past": -1, "end": 0, "speeds": [], "steps": [], "done": false,
			"was": Vector2.ZERO, "change": Vector2.ZERO,
		})
	var frame := 0
	while frame < DRIVE_TIME * 60.0 and not runs.all(func(r): return r["done"]):
		frame += 1
		await t.frames(1)
		for i in lanes.size():
			_sample(t, lanes[i], i, runs[i], frame)
	return runs


func _sample(t: TestContext, lane: Dictionary, i: int, run_of: Dictionary, frame: int) -> void:
	var car := t.vehicle(_id(i)) as Node2D
	(run_of["speeds"] as Array).append(car.speed())
	(run_of["steps"] as Array).append(_step(car))
	if run_of["done"]:
		return
	_sample_lean(car, run_of, frame)
	var floors := _floors(lane)
	run_of["lift"] = maxf(run_of["lift"], Street.height(car) - maxf(floors[0], floors[1]))
	run_of["clear"] = run_of["clear"] and Street.clear_of_floors(t, car)
	_sample_past(car, lane, run_of, frame)


## One frame of a vehicle: `{ felt, lean (signed pitch and roll, deg), height, tilt (rad) }`.
func _step(car: Node2D) -> Dictionary:
	return {
		"felt": Bumps.felt(car),
		"lean": Vector2(Street.pitch(car), Street.roll(car)) * 180.0 / PI,
		"height": Street.height(car),
		"tilt": Street.tilt(car),
	}


## How far it leans, how much the pace of that changes in a step (signed pitch and roll), and how
## often the cap stops it.
func _sample_lean(car: Node2D, run_of: Dictionary, frame: int) -> void:
	run_of["tilt"] = maxf(run_of["tilt"], rad_to_deg(Street.tilt(car)))
	var signed := Vector2(Street.pitch(car), Street.roll(car)) * 180.0 / PI
	var change: Vector2 = signed - (run_of["was"] as Vector2)
	if frame > 2:
		run_of["snap"] = maxf(run_of["snap"], (change - (run_of["change"] as Vector2)).length())
	run_of["was"] = signed
	run_of["change"] = change
	run_of["clipped"] += int(_at_cap(car))


## The lane is over `WATCH` frames after its last wheel is past its thing.
func _sample_past(car: Node2D, lane: Dictionary, run_of: Dictionary, frame: int) -> void:
	var along := Vector2.RIGHT.rotated(lane["heading"])
	var rear: float = Street.AXLES[lane["kind"]].y
	var gone: float = (car.global_position - (run_of["middle"] as Vector2)).dot(along) + rear
	if run_of["past"] < 0 and gone > PAST:
		run_of["past"] = frame
	var past: int = run_of["past"]
	run_of["done"] = past >= 0 and frame >= past + WATCH
	run_of["end"] = frame


## Whether the body leans as far as its suspension lets it that way (a measure, not an assertion).
func _at_cap(car: Node) -> bool:
	var basis := TwinSpace.leader_of(car).global_transform.basis
	var up := basis.y.normalized()
	if up.angle_to(Vector3.UP) < 0.001:
		return false
	var tipped := basis.inverse() * up
	var cap: float = Street.suspension(car).cap_toward(Vector2(tipped.x, tipped.z).normalized())
	return up.angle_to(Vector3.UP) > cap - 0.0005


## The flat lane like lane `i`.
func _control(lanes: Array[Dictionary], i: int) -> int:
	var of: Dictionary = lanes[i]
	for k in lanes.size():
		var lane: Dictionary = lanes[k]
		if lane["thing"] == "none" and ["kind", "speed", "heading", "ground"].all(
				func(key): return lane[key] == of[key]):
			return k
	return -1


## What a lane's thing adds to its flat control, until the lane is over: `{ felt (px, the most any
## wheel is raised), last (the last frame a wheel felt it), lean (deg), height (px) }`.
func _added(run_of: Dictionary, control: Dictionary) -> Dictionary:
	var added := { "felt": 0.0, "last": 0, "lean": 0.0, "height": 0.0 }
	for f in mini(run_of["end"], (control["steps"] as Array).size()):
		var on: Dictionary = run_of["steps"][f]
		var off: Dictionary = control["steps"][f]
		var more := _raised(on["felt"], off["felt"])
		added["felt"] = maxf(added["felt"], more.x)
		if more.y > 0.05:
			added["last"] = f + 1
		added["lean"] = maxf(added["lean"], (on["lean"] as Vector2).distance_to(off["lean"]))
		added["height"] = maxf(added["height"], absf(float(on["height"]) - float(off["height"])))
	return added


## How much higher the wheels felt `on` than `off`: x the most any is raised, y the most any
## differs either way (px).
func _raised(on: Array, off: Array) -> Vector2:
	var out := Vector2.ZERO
	for k in on.size():
		var more: float = float(on[k]) - float(off[k])
		out = out.max(Vector2(more, absf(more)))
	return out


func _judge(t: TestContext, lanes: Array[Dictionary], i: int, runs: Array[Dictionary]) -> void:
	var lane: Dictionary = lanes[i]
	var run_of: Dictionary = runs[i]
	var what := "the %s at %.0f px/s over a %s (%d side(s), %.0f deg, %s)" % [
		lane["kind"], lane["speed"], lane["thing"], lane["sides"],
		rad_to_deg(lane["heading"]), lane["ground"],
	]
	if not t.require(run_of["past"] >= 0 and run_of["done"], "premise: %s gets past" % what):
		return
	var control: Dictionary = runs[_control(lanes, i)]
	var added := _added(run_of, control)
	_judge_bump(t, what, lane, run_of, added)
	var at := mini(run_of["past"] + SETTLE, (control["speeds"] as Array).size() - 1)
	var lost: float = float(control["speeds"][at]) - float(run_of["speeds"][at])
	lost /= float(lane["speed"])
	_judge_ride(t, what, run_of, lost)
	var settled := _judge_rest(t, what, _floors(lane)[1], run_of, added["last"])
	_report(what, run_of, added, Vector2(lost * 100.0, settled / 60.0))


## The lane's measures, shown by a `--verbose` run; `after` is x the speed lost (%), y the time to
## steady (s).
func _report(what: String, run_of: Dictionary, added: Dictionary, after: Vector2) -> void:
	var bump := "felt %.2f, rise %.2f, tilt %.2f, adds %.2f deg %.2f px, snap %.3f" % [
		added["felt"], run_of["lift"], run_of["tilt"], added["lean"], added["height"],
		run_of["snap"],
	]
	var rest := "lost %.2f%%, %d frames at the cap, steady after %.2f s" % [
		after.x, run_of["clipped"], after.y,
	]
	GameLog.say("MEASURE %s: %s, %s" % [what, bump, rest])


## A wheel feels the thing's thickness and no more, and the vehicle bumps by it.
func _judge_bump(t: TestContext, what: String, lane: Dictionary, run_of: Dictionary,
		added: Dictionary) -> void:
	var felt: float = added["felt"]
	t.check(felt >= FELT and felt <= Bumps.CAP + 0.2, "%s: a wheel rides 6 px up (%.2f)" %
			[what, felt])
	if lane["ground"] == "road":
		t.check(run_of["tilt"] >= BUMP_TILT, "%s: it bumps (%.2f deg)" % [what, run_of["tilt"]])
	else:
		var beyond: float = added["lean"]
		t.check(beyond >= BUMP_TILT,
				"%s: the body tips it beyond what the kerb does (%.2f deg)" % [what, beyond])


func _judge_ride(t: TestContext, what: String, run_of: Dictionary, lost: float) -> void:
	t.check(run_of["lift"] <= RISE, "%s is not launched (%.2f px up)" % [what, run_of["lift"]])
	t.check(lost <= LOSS, "%s loses little speed (%.2f%%)" % [what, lost * 100.0])
	var tilt: float = run_of["tilt"]
	t.check(tilt <= TILT_CAP, "%s leans within the cap (%.2f deg)" % [what, tilt])
	t.check(run_of["snap"] <= SNAP, "%s: its lean never snaps (%.3f)" % [what, run_of["snap"]])
	t.check(run_of["clear"], "%s: the hull meets no floor or kerb" % what)


## Level at `to` and still from `SETTLE` frames after a wheel `last` felt the thing. Returns how
## many frames after that it was last unsteady.
func _judge_rest(t: TestContext, what: String, to: float, run_of: Dictionary, last: int) -> int:
	var unsteady := last
	for f in range(last, run_of["end"]):
		var step: Dictionary = run_of["steps"][f]
		if absf(float(step["height"]) - to) > STEADY_HEIGHT or float(step["tilt"]) > STEADY_TILT:
			unsteady = f + 1
	var watched: int = run_of["end"] - last
	t.check(watched > SETTLE and unsteady - last <= SETTLE,
			"%s is steady within a second of the last wheel on it (%.2f s)" %
			[what, (unsteady - last) / 60.0])
	return unsteady - last

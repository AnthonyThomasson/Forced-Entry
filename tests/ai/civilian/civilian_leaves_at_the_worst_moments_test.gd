extends GameTest
## #345, docs/civilians.md CV18: a civilian leaves at the worst moments, each reached by the game's
## own flow: from a listener of a hit it takes and lives, and of its own death; while it bleeds;
## while its body is still falling; and from listeners of a frag's burst and of a stun, with others
## about. Each time it is gone for good: off the list, its node and twin freed, no spot, search or
## spawn order kept, nothing of it in the 3D view, and nothing logs an error (a logged one fails the
## test). A defender that hears a hit still holds it in its queue when the civilian is gone.

const Flight := preload("res://tests/_ai/civilian_flight_probe.gd")
const Walk := preload("res://tests/_ai/civilian_walk_probe.gd")
const Grenades := preload("res://tests/_ai/grenade_probe.gd")
const Search := preload("res://scenes/ai/civilian/civilian_hide_search.gd")
const View := preload("res://scenes/main_view3d.gd")
## On the house's north sidewalk, and the gunman along it (as `civilian_leaves_the_match`).
const NORTH := Vector2(-200, -800)
const GUNMAN := Vector2(250, -800)
## Where one to be shot stands: a short clear shot from the gunman.
const MARK := GUNMAN + Vector2(-90, 0)
## A round fired this way hits nobody and is heard.
const PAST := GUNMAN + Vector2(300, 0)
## Where the grenades are thrown.
const AIM := Vector2(0, -800)
## Where the defender listens: in earshot of the hits, out of the blast.
const EAR := NORTH + Vector2(-350, 0)
const AWAY := Vector2(9000, 9000)
## How far off (px) a spot is looked for, as in `civilian_leaves_the_match`.
const REACH := 300.0

## The searches an earlier test left queued: the queue is static, and they are none of this one's.
var _stale: Array = []


func describe() -> Dictionary:
	return {
		"name": "A civilian leaves at the worst moments and nothing of it stays",
		"description": "Civilians leave from listeners of their hit, their death, a frag and a "
			+ "stun, and while bleeding or falling: gone for good, the 3D view keeping nothing.",
		"tags": ["ai", "civilian", "district", "flight", "blood", "grenade", "mirror"],
		"timeout": 90.0,
	}


func configure(s: TestSetup) -> void:
	s.own_picture()
	s.district(Walk.SEED, Walk.PLAN)
	# The coordinates are of the district with straight parking lots and no curbside parking.
	s.switch(&"worldgen.lot_angles", false)
	s.switch(&"worldgen.curbs", false)
	s.von_script([{ "pick": "stay" }])
	s.set_static(CivilianFlightTuning, &"search_radius", REACH)
	s.set_static(CivilianFlightTuning, &"quiet_time", 60.0)
	# The gunman and the listener outlive whatever reaches them; the brutes wait AWAY to punch.
	s.actor(&"gunman", &"puppet", GUNMAN, { "start_slot": 3, "health:maximum": 100_000.0 })
	# A brute for each punch: a second punch of one is its other hand's, which lands without force.
	s.actor(&"brute", &"puppet", AWAY, { "start_slot": 2 })
	s.actor(&"second_brute", &"puppet", AWAY + Vector2(100, 0), { "start_slot": 2 })
	s.actor(&"listener", &"defender", EAR, {
		"movement:speed": 0.0, "facing": Vector2.LEFT, "health:maximum": 100_000.0,
	})
	# Blind, so that it only hears and never takes a shot of its own.
	s.set_props(&"listener", "GoalController", { "tuning:senses:vision_enabled": false })


func run(t: TestContext) -> void:
	_stale = Search._queue.duplicate()
	await t.frames(5)
	var view := _view(t)
	Grenades.arm(t.actor(&"gunman"), 1, 1)
	await t.frames(5)
	var before := _counts(t, view)
	var units := CivilianFlightTuning.units_per_frame
	# With no unit served a civilian that hears a shot stands where it is, its search waiting.
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", 0)
	await _hit_told_after(t, view)
	await _hit_told_first(t, view)
	await _dies_searching(t, view)
	await _bleeding(t, view)
	await _falling(t, view)
	await _frag(t, view)
	await _stun(t, view)
	# Served again, so that one runs to a spot and hides.
	StaticLedger.override(CivilianFlightTuning, &"units_per_frame", units)
	await _punched_hidden(t, view)
	await _dies_hidden(t, view)
	await t.seconds(0.5)
	var after := _counts(t, view)
	for what: String in before:
		t.expect_eq(after[what], before[what], "at the end: %s" % what)


## Shot and living, taken out by a listener before it is told of the hit itself.
func _hit_told_after(t: TestContext, view: CanvasLayer) -> void:
	var moment := { "civ": null }
	var listener := _leave_when(t, moment, &"hit", _names_victim)
	var joined := await _join(t, view, MARK)
	moment["civ"] = joined["civ"]
	await _shoot(t, joined["civ"])
	await _moment(t, moment, "hit")
	EventBus.posted.disconnect(listener)
	if not moment.has("at"):
		return
	var at: Dictionary = moment["at"]
	t.require(not at["dead"] and at["health"] < at["full"], "premise: hit and living (%s)" % at)
	t.require(at["searching"], "premise: its search waits")
	t.require(at["heard"] == 0, "premise: it has not taken the hit in")
	t.require(at["npc"], "premise: the defender holds the hit, to heed it later")
	await _gone(t, view, joined, "told after")


## Shot and living, taken out by a listener after it has taken the hit in.
func _hit_told_first(t: TestContext, view: CanvasLayer) -> void:
	var joined := await _join(t, view, MARK)
	var moment := { "civ": joined["civ"] }
	var listener := _leave_when(t, moment, &"hit", _names_victim)
	await _shoot(t, joined["civ"])
	await _moment(t, moment, "hit")
	EventBus.posted.disconnect(listener)
	if not moment.has("at"):
		return
	var at: Dictionary = moment["at"]
	t.require(not at["dead"] and at["health"] < at["full"], "premise: hit and living (%s)" % at)
	t.require(at["heard"] > 0, "premise: it has the hit to heed")
	t.require(at["npc"], "premise: the defender holds the hit, to heed it later")
	await _gone(t, view, joined, "told first")


## Shot dead, taken out by a listener of its death, before its own controller hears of it.
func _dies_searching(t: TestContext, view: CanvasLayer) -> void:
	var joined := await _join(t, view, MARK)
	var civ: Node2D = joined["civ"]
	civ.health.current = 1.0  # one round kills it
	var moment := { "civ": civ }
	var listener := _leave_when(t, moment, &"death", _names_character)
	await _shoot(t, civ)
	await _moment(t, moment, "death")
	EventBus.posted.disconnect(listener)
	if not moment.has("at"):
		return
	t.require(moment["at"]["dead"] and moment["at"]["searching"], "premise: dead, mid-search")
	await _gone(t, view, joined, "dead mid-search")


## Taken out while its wound still drips: no drip falls after, and what fell stays.
func _bleeding(t: TestContext, view: CanvasLayer) -> void:
	# Quick, many drips, so that they are seen to fall and to stop.
	var usual := _set_drips([0.2, 0.2, 1.0])
	var joined := await _join(t, view, MARK)
	var civ: Node2D = joined["civ"]
	var earlier := _splats(t)
	await _shoot(t, civ)
	var hurt := func() -> bool: return civ.health.current < civ.health.maximum
	if not t.require(await t.until(hurt, 2.0) and not civ.health.is_dead, "premise: wounded"):
		return
	await t.seconds(0.3)
	var sprayed := _splats(t)
	var drips := func() -> bool: return _splats(t) > sprayed
	if not t.require(await t.until(drips, 2.0), "premise: a drip falls"):
		return
	t.require(civ.anatomy.wound._drips > 0, "premise: it has drips still to fall")
	# Its own blood: what fell since it was shot and still lies.
	var own := t.spawned("BloodSplat").slice(earlier).filter(_is_there)
	t.require(not own.is_empty(), "premise: its blood lies")
	_crowd(t).leave(civ)
	await t.frames(3)
	var fallen := _splats(t)
	await t.seconds(1.0)
	t.expect_eq(_splats(t), fallen, "bleeding: no drip falls after it left")
	t.check(own.all(_is_there), "bleeding: the blood stays")
	await _gone(t, view, joined, "bleeding")
	_set_drips(usual)


## Taken out while its body is still falling: the fall is stepped no more.
func _falling(t: TestContext, view: CanvasLayer) -> void:
	var joined := await _join(t, view, MARK)
	var civ: Node2D = joined["civ"]
	civ.health.current = 1.0
	await _shoot(t, civ)
	var dead := func() -> bool: return civ.health.is_dead
	if not t.require(await t.until(dead, 2.0), "premise: it is killed"):
		return
	var steps := Ragdoll.steps_total
	await t.frames(2)
	t.require(Ragdoll.steps_total > steps, "premise: its body is moving")
	t.require(not civ.anatomy.ragdoll.is_settled(), "premise: not yet at rest")
	var pools := t.spawned("BloodPool").size()
	_crowd(t).leave(civ)
	await t.frames(3)
	steps = Ragdoll.steps_total
	await t.seconds(1.0)
	t.expect_eq(Ragdoll.steps_total, steps, "falling: no body is stepped any more")
	t.expect_eq(t.spawned("BloodPool").size(), pools, "falling: no pool spreads from it")
	await _gone(t, view, joined, "falling")


## A frag among four: one leaves as the burst is announced, before it has struck anyone; one as its
## own hit is told, with others still to be struck; the other two, struck, after it.
func _frag(t: TestContext, view: CanvasLayer) -> void:
	var crowd := _crowd(t)
	var all: Array = []
	for off: float in [-70.0, 15.0, -35.0, 60.0]:
		all.append(await _join(t, view, AIM + Vector2(off, 0)))
	await Flight.shot(t, &"gunman", PAST)
	await t.frames(5)
	var early := { "civ": all[0]["civ"] }
	var mid := { "civ": all[1]["civ"] }
	# Who the burst strikes, in the order it strikes them.
	var struck: Array[int] = []
	var note_struck := func(topic: StringName, data: Dictionary) -> void:
		if (topic == &"hit"
				and data.get("outcome") == &"blast"
				and is_instance_valid(data["victim"])):
			struck.append(data["victim"].get_instance_id())
	EventBus.posted.connect(note_struck)
	var listeners := [
		note_struck,
		_leave_when(t, early, &"explosion", _is_frag),
		_leave_when(t, mid, &"hit", _names_blasted),
	]
	await Grenades.throw_at(t, &"gunman", Grenades.FRAG, AIM)
	t.require(await Grenades.wait_boom(t, &"frag", 6.0), "premise: the frag goes off")
	for listener: Callable in listeners:
		EventBus.posted.disconnect(listener)
	if not t.require(early.has("at") and mid.has("at"), "premise: both are taken out"):
		return
	t.require(early["at"]["searching"], "premise: the first left mid-search")
	t.require(
		_struck_before(struck, all[1], [all[2], all[3]]),
		"premise: one that stays is struck after the second leaves (%s)" % [struck],
	)
	var burst: Vector2 = t.events_of(&"explosion").back()["position"]
	t.require(burst.distance_to(AIM) < 100.0, "premise: it bursts among them (%s)" % burst)
	await _gone(t, view, all[0], "as the frag bursts", true)
	await _gone(t, view, all[1], "as the frag strikes it", true)
	for other: Dictionary in [all[2], all[3]]:
		var civ: Node2D = other["civ"]
		t.check(crowd.civilians.has(civ), "frag: one that stays is listed")
		t.check(not Grenades.blast_hits(t, civ).is_empty(), "frag: and takes the blast")
	crowd.leave(all[2]["civ"])
	await _gone(t, view, all[2], "thrown by the frag", true)
	crowd.leave(all[3]["civ"])
	await _gone(t, view, _as_before(all[3], all[0]), "the last by the frag")


## Whether the burst struck `first` and, after it, one of `others`.
func _struck_before(struck: Array[int], first: Dictionary, others: Array) -> bool:
	var at := struck.find(first["id"])
	var later := func(other: Dictionary) -> bool: return struck.find(other["id"]) > at
	return at >= 0 and others.any(later)


## A stun among three: one leaves as it is stunned, the others while still stunned.
func _stun(t: TestContext, view: CanvasLayer) -> void:
	var crowd := _crowd(t)
	var all: Array = []
	for off: float in [-40.0, 20.0, 60.0]:
		all.append(await _join(t, view, AIM + Vector2(off, 0)))
	await Flight.shot(t, &"gunman", PAST)
	await t.frames(5)
	var moment := { "civ": all[0]["civ"] }
	var listener := _leave_when(t, moment, &"stun", _names_character)
	await Grenades.throw_at(t, &"gunman", Grenades.STUN, AIM)
	t.require(await Grenades.wait_boom(t, &"stun", 6.0), "premise: the stun goes off")
	EventBus.posted.disconnect(listener)
	if not t.require(moment.has("at"), "premise: it is taken out as it is stunned"):
		return
	t.require(moment["at"]["stunned"] and moment["at"]["searching"], "premise: stunned")
	await _gone(t, view, all[0], "as it is stunned", true)
	for other: Dictionary in [all[1], all[2]]:
		t.require(other["civ"].stun.level() > 0.0, "premise: the others are stunned")
	crowd.leave(all[1]["civ"])
	await _gone(t, view, all[1], "stunned", true)
	crowd.leave(all[2]["civ"])
	await _gone(t, view, _as_before(all[2], all[0]), "the last stunned")


## Hidden at its spot, punched and living: taken out by a listener of the punch, which is told
## before the damage is dealt, so that it lands on one that has left. The listener is told before
## the civilian is, and the brute ticks before it: a flight it began now would start this frame.
func _punched_hidden(t: TestContext, view: CanvasLayer) -> void:
	var moment := { "civ": null }
	var listener := _leave_when(t, moment, &"hit", _names_victim)
	var joined := await _join(t, view, NORTH)
	moment["civ"] = joined["civ"]
	if not await _hide(t, joined["civ"]):
		EventBus.posted.disconnect(listener)
		return
	await _punch(t, &"brute", joined["civ"])
	await _moment(t, moment, "punch")
	EventBus.posted.disconnect(listener)
	if not moment.has("at"):
		return
	var at: Dictionary = moment["at"]
	var left: float = moment["health_left"]
	t.require(not at["dead"] and left > 0.0 and left < at["full"], "premise: hurt, living")
	t.require(at["taken"] and at["heard"] == 0, "premise: it holds its spot, the hit not taken in")
	await _gone(t, view, joined, "punched hidden")


## Hidden at its spot and killed by a punch: taken out by a listener of its death.
func _dies_hidden(t: TestContext, view: CanvasLayer) -> void:
	# The first brute still stands by the spot it punched at.
	(t.actor(&"brute") as Node2D).global_position = AWAY
	await t.frames(3)
	var joined := await _join(t, view, NORTH)
	var civ: Node2D = joined["civ"]
	if not await _hide(t, civ):
		return
	civ.health.current = 1.0
	var moment := { "civ": civ }
	var listener := _leave_when(t, moment, &"death", _names_character)
	await _punch(t, &"second_brute", civ)
	await _moment(t, moment, "death")
	EventBus.posted.disconnect(listener)
	if not moment.has("at"):
		return
	t.require(moment["at"]["dead"] and moment["at"]["taken"], "premise: dead, holding its spot")
	await _gone(t, view, joined, "dead hidden")


## A civilian joined at `at`, shown in the view: `{ civ, id, meshes, carried, twins }`, the last two
## the meshes and twins there were before it came.
func _join(t: TestContext, view: CanvasLayer, at: Vector2) -> Dictionary:
	var carried: int = view.carrier.count
	var twins: int = t.world.match_handle.twins.bodies().size()
	var civ := _crowd(t).join(at)
	await t.frames(3)
	var meshes: Array = view.carrier.proxies_of(civ)
	t.require(not meshes.is_empty(), "premise: the view shows it")
	return {
		"civ": civ, "id": civ.get_instance_id(), "meshes": meshes, "carried": carried,
		"twins": twins,
	}


## Have the civilian `moment.civ` leave from a listener of the first `topic` event that
## `is_it.call(civ, data)`, what there was to see just before noted in `moment.at`. Returns the
## listener, connected.
func _leave_when(
	t: TestContext,
	moment: Dictionary,
	topic: StringName,
	is_it: Callable,
) -> Callable:
	var crowd := _crowd(t)
	var take_out := func(posted: StringName, data: Dictionary) -> void:
		if posted == topic and not moment.has("at") and is_it.call(moment["civ"], data):
			var civ: Node2D = moment["civ"]
			moment["at"] = _facts(t, civ)
			crowd.leave(civ)
			# At the frame's end, the blow done with and its node not yet freed.
			var note := func() -> void: moment["health_left"] = civ.health.current
			note.call_deferred()
	EventBus.posted.connect(take_out)
	return take_out


## What `civ` is in the middle of.
func _facts(t: TestContext, civ: Node2D) -> Dictionary:
	var brain := t.controller(&"listener")
	return {
		"health": civ.health.current,
		"full": civ.health.maximum,
		"dead": civ.health.is_dead,
		"stunned": civ.stun.level() > 0.0,
		"taken": _crowd(t)._spots._taken.has(civ.get_instance_id()),
		"searching": Search._queue.any(
			func(s: RefCounted) -> bool: return s._ask["body"].get_ref() == civ,
		),
		"heard": civ.get_node(^"CivilianController")._flight._heard.size(),
		"npc": brain._comms.event_queue.any(
			func(event: Array) -> bool: return event[1].get("victim") == civ,
		),
	}


## `last` of a group, to be judged by what there was before its `first` came.
func _as_before(last: Dictionary, first: Dictionary) -> Dictionary:
	return last.merged({ "carried": first["carried"], "twins": first["twins"] }, true)


## `joined` has left: nothing of it is kept anywhere, and, with none of its group still about
## (`stay`), the meshes and twins are those there were before it came.
func _gone(
	t: TestContext,
	view: CanvasLayer,
	joined: Dictionary,
	what: String,
	stay := false,
) -> void:
	await t.frames(3)
	var id: int = joined["id"]
	var crowd := _crowd(t)
	t.check(not is_instance_id_valid(id), "%s: its node is freed" % what)
	t.check(
		crowd.civilians.all(
			func(c: Variant) -> bool: return is_instance_valid(c) and c.get_instance_id() != id,
		),
		"%s: off the list" % what,
	)
	t.check(not crowd._spots._taken.has(id), "%s: holds no spot" % what)
	t.check(Search._queue.all(_is_not_of.bind(id)), "%s: no search of it waits" % what)
	t.check(not WorldRng._orders.has(id), "%s: no spawn order" % what)
	t.check(
		joined["meshes"].all(func(mesh: Variant) -> bool: return not is_instance_valid(mesh)),
		"%s: its meshes are freed" % what,
	)
	var carrier: MeshCarrier = view.carrier
	t.check(
		not (carrier._rows.has(id) or carrier._pending.has(id)),
		"%s: the view keeps nothing of it" % what,
	)
	if not stay:
		t.expect_eq(carrier.count, joined["carried"], "%s: the meshes are as before" % what)
		t.expect_eq(
			t.world.match_handle.twins.bodies().size(),
			joined["twins"],
			"%s: the twins are as before" % what,
		)


## Whether the queued `search` is an earlier test's, or that of a body still there other than `id`.
func _is_not_of(search: RefCounted, id: int) -> bool:
	if _stale.has(search):
		return true
	var body: Variant = search._ask["body"].get_ref()
	return body != null and body.get_instance_id() != id


## Wait for the listener of `moment` to have taken its civilian out.
func _moment(t: TestContext, moment: Dictionary, what: String) -> void:
	var come := func() -> bool: return moment.has("at")
	t.check(await t.until(come, 3.0), "premise: the %s comes" % what)


## The gunman puts one round into `civ`, which walks calmly on while they aim.
func _shoot(t: TestContext, civ: Node2D) -> void:
	var shooter := t.puppet(&"gunman")
	shooter.select_slot(Grenades.PISTOL)
	shooter.aim_at(civ.global_position)
	await t.seconds(0.4)
	shooter.shoot()


## Brute `id` steps up to `civ` and punches it.
func _punch(t: TestContext, id: StringName, civ: Node2D) -> void:
	var brute := t.actor(id) as Node2D
	brute.global_position = civ.global_position + Vector2(22, 0)
	var puppet := t.puppet(id)
	puppet.aim_at(civ.global_position)
	await t.seconds(0.3)
	puppet.punch()


## The gunman fires past and `civ` runs to a spot and hides; false when it did not.
func _hide(t: TestContext, civ: Node2D) -> bool:
	var source: Vector2 = await Flight.shot(t, &"gunman", PAST)
	if not t.require(source != Vector2.INF, "premise: the gunman fires"):
		return false
	var seen: Dictionary = await Flight.until_hidden(t, civ, source, 20.0)
	return t.require(seen["hidden"], "premise: it hides")


## A 3D view of the world, as a match has.
func _view(t: TestContext) -> CanvasLayer:
	var camera := Camera2D.new()
	camera.position = AIM
	t.world.add_child(camera)
	camera.make_current()
	var view := View.new()
	t.world.add_child(view)
	view.begin(camera)
	view.mirror_world(t.world)
	return view


## What must be as it was once all who joined have left.
func _counts(t: TestContext, view: CanvasLayer) -> Dictionary:
	var handle: MatchHandle = t.world.match_handle
	return {
		"listed": handle.crowd.civilians.size(),
		"characters": t.world.get_tree().get_nodes_in_group(&"characters").size(),
		"twins": handle.twins.bodies().size(),
		"taken spots": handle.crowd._spots._taken.size(),
		"queued searches": Search._queue.filter(
			func(search: RefCounted) -> bool: return not _stale.has(search),
		).size(),
		# Characters' and freed nodes': a blast's sort numbers furniture too.
		"spawn orders": WorldRng._orders.keys().filter(_character_or_freed).size(),
		"carried meshes": view.carrier.count,
	}


func _character_or_freed(id: int) -> bool:
	var node := instance_from_id(id) as Node
	return node == null or node.is_in_group(&"characters")


func _is_there(node: Variant) -> bool:
	return is_instance_valid(node)


## Sets the drips' tuning to `drips` (shortest and longest wait, drips a point of damage) and
## returns what it was, as the same three.
func _set_drips(drips: Array) -> Array:
	var was := [
		BloodDripConfig.interval_min,
		BloodDripConfig.interval_max,
		BloodDripConfig.drips_per_damage,
	]
	StaticLedger.override(BloodDripConfig, &"interval_min", drips[0])
	StaticLedger.override(BloodDripConfig, &"interval_max", drips[1])
	StaticLedger.override(BloodDripConfig, &"drips_per_damage", drips[2])
	return was


## The splatters of blood made so far.
func _splats(t: TestContext) -> int:
	return t.spawned("BloodSplat").size()


func _crowd(t: TestContext) -> MatchCivilians:
	return t.world.match_handle.crowd


func _names_victim(civ: Variant, data: Dictionary) -> bool:
	return data.get("victim") == civ


func _names_blasted(civ: Variant, data: Dictionary) -> bool:
	return data.get("victim") == civ and data.get("outcome") == &"blast"


func _names_character(civ: Variant, data: Dictionary) -> bool:
	return data.get("character") == civ


func _is_frag(_civ: Variant, data: Dictionary) -> bool:
	return data.get("kind") == &"frag"

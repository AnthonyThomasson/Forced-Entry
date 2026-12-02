extends GameTest
## G16, an evade wave: several NPCs plan their escape from one grenade on one physics frame, and
## what depends on the burst alone (the candidates round it, their spots on the navmesh, each spot's
## verdict) is worked out once and shared among them (agent_throw.gd `_shared_burst`). Sharing it
## must not change any spot: each NPC runs where its own plan, made by itself from scratch, would
## send it. Five defenders stand in the hall of the furnished terrace house round where an ally
## throws a frag; they see it fly and plan together. On every frame one of them makes a new plan,
## its spot is checked against the plain search (every candidate snapped, judged and routed, nothing
## shared) run for it on that same frame, from where it stood when it planned.
##
## The pool is the shipped one (`EscapePool.per_frame`), so a search may land frames after the frame
## it began on (it is first served the frame after it begins; the sliced search is pinned to the
## whole one by `escape_spot_matches_plain`'s `_compare_sliced`). The plain search's inputs are the
## ones the NPC began its search with, which its plan carries (where it stood, the fuse left and the
## grenade's spot), and its pace; the plain search is run after every body has processed, before
## the physics step, on the frame the plan lands, so the walls, the furniture and the navigation
## map are the ones its search saw. The sharing premise is that at least `WAVE` NPCs begin their
## search on one same frame (what depends on the burst alone is then built once, for all of them).

const Maps := preload("res://tests/_ai/flank_maps.gd")
const Probe := preload("res://tests/_ai/grenade_probe.gd")
const GrenadeAi := preload("res://tests/_ai/grenade_ai_probe.gd")
const AgentThrow := preload("res://scenes/ai/perception/agent_throw.gd")
const AgentVision := preload("res://scenes/ai/perception/agent_vision.gd")
## Where the frag is thrown: the middle of the hall, among the defenders.
const LANDING := Vector2(420, 415)
## The defenders round it (inside the frag's zone and within `hear_grenade` of it), each looking
## toward the thrower, so they all see the frag leave its hand and plan together: the wave. (One
## looking away learns of it only when it lands, frames later, alone.)
const DEFENDERS := {
	&"d1": [Vector2(300, 400), Vector2.RIGHT],
	&"d2": [Vector2(360, 445), Vector2.RIGHT],
	&"d3": [Vector2(490, 395), Vector2.RIGHT],
	&"d4": [Vector2(550, 445), Vector2.RIGHT],
	&"d5": [Vector2(610, 410), Vector2.RIGHT],
}
## How many defenders must begin a search on one same frame: the wave whose shared work is checked.
const WAVE := 3


func describe() -> Dictionary:
	return {
		"name": "Every NPC in an evade wave runs to the spot its own plan picks",
		"description": "Five defenders round a frag thrown into the hall plan their escape "
			+ "together; every plan's spot equals the plain search's (nothing shared) for that "
			+ "NPC from where it began, and at least three begin a search on one frame.",
		"tags": ["ai", "grenade", "evade", "scripted"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	Maps.house(s)
	# Von is down: a defender with nothing to decide holds where it stands, so where the frag finds
	# it is where the set-up put it, however the decisions are spread over frames.
	s.von_down()
	for id: StringName in DEFENDERS:
		s.actor(id, &"defender", DEFENDERS[id][0], { "facing": DEFENDERS[id][1] })
	# The thrower is on the defenders' side: nobody fights, and the evade (a reflex for any grenade
	# in whose zone an NPC stands) is all that happens.
	s.switch(&"ai.hostile_on_trespass", false)
	s.actor(
		&"thrower",
		&"puppet",
		Vector2(780, 415),
		{ "faction": &"defender", "health:maximum": 1_000_000.0, "movement:aim_point": LANDING },
	)


func run(t: TestContext) -> void:
	var thrower := t.actor(&"thrower")
	Probe.arm(thrower, 0, 1)
	if not t.require(Probe.count(thrower, Probe.FRAG) == 1, "the thrower carries a frag"):
		return
	var npcs: Array = DEFENDERS.keys().map(func(id: StringName) -> Node: return t.actor(id))
	var ctx := {
		"npcs": npcs,
		"space": TwinSpace.space_of(thrower),
		"map": NavWorld.map_of(thrower),
		# npc -> its AgentThrow: its heights, the grenades it knows the numbers of, its pace
		"own": _own_throws(npcs),
	}
	await t.seconds(0.6)

	ctx["start"] = {}  # the frame's start: { frame, fuse, npc -> { from, speed } }
	ctx["last"] = {}  # npc -> the evade spot it held at the end of the last frame
	ctx["checked"] = []  # { npc, frame, spot, plain }
	ctx["begun"] = {}  # frame -> how many NPCs began a search on it
	ctx["seen"] = {}  # npc -> the search of its last one begun
	t.world.add_child(_late_probe(t, ctx))

	if not await _throw_frag(t, ctx):
		return
	_check_plans(t, ctx["checked"], ctx["begun"])


## Each NPC's own AgentThrow, bound to its body, with its controller's evade margin.
func _own_throws(npcs: Array) -> Dictionary:
	var own := {}
	for npc: Node in npcs:
		var g = AgentThrow.new()
		g.vision = AgentVision.new()
		g.bind(npc)
		var brain := TestContext.controller_of(npc)
		g.evade_margin = float(brain.get_indexed("tuning:grenades:evade_margin"))
		own[npc] = g
	return own


## The probe that runs after every NPC's physics frame: on a frame the grenade's start was noted,
## each NPC's plan is checked.
func _late_probe(t: TestContext, ctx: Dictionary) -> LateProbe:
	var start: Dictionary = ctx["start"]
	var npcs: Array = ctx["npcs"]
	var late := LateProbe.new()
	late.process_physics_priority = 1000
	late.each = func() -> void:
		if start.get("frame", -1) != Engine.get_physics_frames():
			return
		var live := Probe.live(t)
		if live.is_empty():
			return
		for npc: Node in npcs:
			_note_begun(ctx, npc)
			_check_plan(t, ctx, npc, live[0])
	return late


## Whether `npc` began a search this frame: one it has not had before (a replan counts).
func _note_begun(ctx: Dictionary, npc: Node) -> void:
	var brain := TestContext.controller_of(npc)
	var searches: Dictionary = brain.get("_perception").grenades.live.get("_searches")
	var seen: Dictionary = ctx["seen"]
	for search: EscapeSearch in searches.values():
		if search != seen.get(npc):
			seen[npc] = search
			var begun: Dictionary = ctx["begun"]
			var frame: int = ctx["start"]["frame"]
			begun[frame] = int(begun.get(frame, 0)) + 1


## A new evade spot `npc` holds this frame, kept in `ctx.checked` beside its own plain search's.
func _check_plan(t: TestContext, ctx: Dictionary, npc: Node, grenade: Node) -> void:
	var brain := TestContext.controller_of(npc)
	var seen: Dictionary = GrenadeAi.grenades(brain)
	var spot: Vector2 = seen.get("escape", Vector2.INF)
	var last: Dictionary = ctx["last"]
	if spot == last.get(npc, Vector2.INF):
		return
	last[npc] = spot
	var known: Array = seen.get("known", [])
	if known.is_empty():
		return
	var plans: Dictionary = brain.get("_perception").grenades.live.get("_plans")
	var plain := _plain_for(t, ctx, npc, grenade, plans.values()[0])
	var checked: Array = ctx["checked"]
	checked.append({
		"npc": npc.name,
		"frame": ctx["start"]["frame"],
		"spot": spot,
		"plain": plain["spot"],
	})


## The plain search for `npc`, from where it stood and how fast it ran as the frame began.
func _plain_for(
		t: TestContext,
		ctx: Dictionary,
		npc: Node,
		grenade: Node,
		plan: Dictionary,
) -> Dictionary:
	var g = ctx["own"][npc]
	var space: PhysicsDirectSpaceState3D = ctx["space"]
	var map: RID = ctx["map"]
	g.learn_carried()
	g.learn(grenade.call("throw_stats"))
	var kind: StringName = plan["kind"]
	var search := { "space": space, "map": map, "exclude": GrenadeAi.character_rids(t) }
	var threat := GrenadeAi.escape_threat(
		kind, g.radius_of(kind), plan["point"], float(plan["began_fuse"]),
	)
	var runner := GrenadeAi.escape_runner(plan["from"], float(ctx["start"][npc]["speed"]))
	return GrenadeAi.plain_escape(g, search, threat, runner)


## The thrower lobs its frag at the landing; until it goes off, each frame's start is noted.
func _throw_frag(t: TestContext, ctx: Dictionary) -> bool:
	var puppet := t.puppet(&"thrower")
	puppet.select_slot(Probe.FRAG)
	puppet.aim_at(LANDING)
	await t.seconds(0.4)
	puppet.aim_at(LANDING)
	await t.frames(3)
	puppet.shoot()
	var deadline := t.time + 6.0
	while t.time < deadline and Probe.booms(t, &"frag").is_empty():
		await t.frames(1)
		_note_start(t, ctx)
	return t.require(not Probe.booms(t, &"frag").is_empty(), "the frag went off")


## The frame's start: its frame, the live grenade's fuse, and each NPC's place and pace.
func _note_start(t: TestContext, ctx: Dictionary) -> void:
	var live := Probe.live(t)
	var start: Dictionary = ctx["start"]
	var own: Dictionary = ctx["own"]
	start.clear()  # (Filled in place: the late probe's lambda holds this dictionary.)
	start["frame"] = Engine.get_physics_frames()
	start["fuse"] = float(live[0].call("fuse_left")) if not live.is_empty() else 0.0
	for npc: Node in ctx["npcs"]:
		start[npc] = { "from": (npc as Node2D).global_position, "speed": own[npc].run_speed() }


## Every defender planned, enough of them began a search on one frame, and every plan matched its
## plain search.
func _check_plans(t: TestContext, checked: Array, begun: Dictionary) -> void:
	var planned := {}    # npc name -> true
	var differing: Array = []
	for c: Dictionary in checked:
		if c["spot"] != Vector2.INF:
			planned[c["npc"]] = true
		if c["spot"] != c["plain"]:
			differing.append("%s on frame %d ran to %s, its own plan picks %s"
					% [c["npc"], c["frame"], c["spot"].round(), c["plain"].round()])
	var wave: int = begun.values().max() if not begun.is_empty() else 0
	t.check(
		planned.size() == DEFENDERS.size(),
		"every defender planned an escape with a spot (%s)" % str(planned.keys()),
	)
	t.check(
		wave >= WAVE,
		"at least %d defenders began a search on one frame (the most on one frame: %d, %s)"
			% [WAVE, wave, begun],
	)
	t.check(
		differing.is_empty(),
		"%d of %d plans differ from the NPC's own plain search: %s"
			% [differing.size(), checked.size(), differing.slice(0, 3)],
	)


## Runs after every other node on each physics frame, before the physics step.
class LateProbe extends Node:
	var each: Callable

	func _physics_process(_delta: float) -> void:
		each.call()

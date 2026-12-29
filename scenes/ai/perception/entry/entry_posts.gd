extends RefCounted
## AI PERCEPTION sub-domain — ENTRY GEOMETRY's posts, a part the entry geometry holds as `posts`:
## where a member ordered to defend a room stands (`defend_spot`, `docs/leadership.md` D2) and where
## one ordered to ambush a doorway waits (`ambush_spot`, LD15). Built once by `AgentEntry`, it holds
## nothing of it: the geometry is handed in at the call (`entry`), so no reference cycle forms.
## Where a helper would take more parameters than the style allows, the entry rides in the frame it
## already takes (`f["entry"]`, set by `_ambush_ranking`), which dies with the call. The two public
## calls take the member's place in its order as one `Vector2i` (x which post, y of how many).

const DoorwayGeometry := preload("res://scenes/ai/perception/doorway_geometry.gd")
## The entry geometry this part is one of, handed in at the call (never held: it holds the part).
const AgentEntry := preload("res://scenes/ai/perception/agent_entry.gd")
const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
## Where the ambush posts every NPC on a map shares are kept (`EntryLayouts.per_map`).
const EntryLayouts := preload("res://scenes/ai/perception/entry/entry_layouts.gd")
const AgentThrow := preload("res://scenes/ai/perception/agent_throw.gd")
## Where an entry's grenade into the room by the doorway may land (the bang's own rule).
const EntryLandings := preload("res://scenes/ai/perception/entry/entry_landings.gd")
## A defend spot (`defend_spot`, `docs/leadership.md` D2): how far back from its doorway's wall (px)
## it is sought, at best `DEFEND_DEPTH`...
const DEFEND_DEPTHS := [60.0, 90.0, 120.0, 150.0]
const DEFEND_DEPTH := 100.0
## ... and how far along the wall past the doorway's jamb (px), at best `DEFEND_LATERAL`: off the
## doorway's axis, out of its funnel.
const DEFEND_LATERALS := [30.0, 50.0, 75.0, 100.0]
const DEFEND_LATERAL := 50.0
## Inset (px) of a defend spot from the room's walls (a body and half a wall), and the most a snap
## onto the navmesh may move it.
const DEFEND_INSET := 22.0
const DEFEND_SNAP := 10.0
## A spot within a body (px) of a doorway's width and closer than `DEFEND_FUNNEL_DEPTH` (px) to its
## wall stands in its fatal funnel.
const DEFEND_BODY := 14.0
const DEFEND_FUNNEL_DEPTH := 200.0
## Where (px into the room from the doorway's centre) a defender's sight line to its doorway ends.
const DEFEND_DOOR_IN := 8.0
## An ambush post (`ambush_spot`, `docs/leadership.md` LD15): how far back from the doorway's wall
## (px) it is sought, at best `AMBUSH_DEPTH` (the cover depth of a room's holders, E8)...
const AMBUSH_DEPTHS := [40.0, 70.0, 100.0, 130.0, 160.0]
const AMBUSH_DEPTH := 110.0
## ... and how far along the wall past the doorway's jamb (px): well along it, where the wall hides
## the post from a stack outside.
const AMBUSH_LATERALS := [30.0, 60.0, 90.0, 120.0, 150.0, 180.0, 220.0, 260.0]
## Inset (px) of an ambush post from the room's walls.
const AMBUSH_INSET := 22.0
## A chunk of the ranking's candidate offsets that is one piece of a decision's build
## (`ambush_step`: 4 of the 80 offsets, about 1 ms), and one past them all.
const AMBUSH_CHUNK := 4
const AMBUSH_WHOLE := 1 << 30
## How far apart (px) two ambushers' posts on one side of the doorway stand (a stack's slot spacing:
## clear of each other's footprint).
const AMBUSH_SPACING := 44.0
## How far (px) round its post an ambusher may stand once there (it stops within a reach of the
## spot, the `defend` module's `DEFEND_REACH`, and a little): a post is hidden only when it is
## hidden there too.
const AMBUSH_SLACK := 12.0
## The weight of each rank of an ambush post (`_ambush_post`; the lower its score the better), each
## above everything the ranks below it can add up to: seen from outside, then reached by a frag
## thrown in by the doorway (landings), then by a stun's flash, then in a funnel, then no cover on
## its line to the threshold; the side of the axis (`ambush_spot`) above them all.
const RANK_SIDE := 1.0e9
const RANK_SEEN := 1.0e7
const RANK_FRAG := 1.0e5
const RANK_STUN := 1.0e4
const RANK_FUNNEL := 500.0
const RANK_NO_COVER := 300.0
## The grenades an entry may throw in, in the order an ambush post is shielded from them.
const BANG_KINDS: Array[StringName] = [&"frag", &"stun"]

## The ambush posts every NPC on a navigation map shares (map RID -> "<geometry key>|<opening id>>
## <room key>" -> a ranking, `_ambush_ranking`): a doorway's posts are the house's and the map's,
## ranked by nothing of the NPC but the tunables its key names (the geometry's and the sight's,
## `EntryLayouts.key`), every line of the ranking looking through
## the characters' bodies, so they are ranked once a map, not once a member. Only an NPC's ranking
## is kept here (a geometry with no body keeps its own). Forgotten with the map's planning region.
static var _shared := {}

## "<opening id>><room key>" -> the ranking of that doorway's ambush posts, room side
## (`_ambush_ranking`).
var cache := {}
## The NPC's body, handed in by the perception once it knows its body: the characters under its
## world root (the group `characters`, interface 7), itself among them, are the bodies a sight line
## passes through. Null for a geometry built with no NPC (it then excludes none).
var body: Node = null


## Where member `nth` of `count` (`place`: x which post, y of how many) holds room `room_key` it was
## ordered to defend (`docs/leadership.md` LD8, D2), and what it watches: the members share out the
## room's doorways (sorted by id; member `nth` takes doorway `nth` mod their number, the extras
## doubling up on the other side of it), each standing back in the room off its doorway's axis, out
## of every doorway's fatal funnel, with a sight line to it and, where there is one, low furniture
## between (cover it sees over); a lone member takes the spot from which it sees the most doorways.
## `{ spot, door, door_pos, doors }`: `door` is the id of the doorway it keeps its gun on ("" for a
## lone member of a room with several: it turns among `doors`, the room's doorways), `door_pos` that
## doorway's centre (INF for none). {} for a room it does not know.
func defend_spot(
	entry: AgentEntry,
	room_key: String,
	place: Vector2i,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var nth := place.x
	var count := place.y
	var rect: Rect2 = entry.views.room_rect(room_key)
	if rect.size == Vector2.ZERO:
		return {}
	var doors := entry.room_doorways(room_key)
	doors.sort_custom(func(a, b): return String(a["id"]) < String(b["id"]))
	if doors.is_empty():
		return {
			"spot": NavBuilder.snap(map, rect.get_center()),
			"door": "",
			"door_pos": Vector2.INF,
			"doors": doors,
		}
	var lone := count <= 1 and doors.size() > 1
	var own: Dictionary = doors[posmod(nth, doors.size())]
	var round_no := int(float(nth) / float(doors.size()))
	var best := {}
	for d in (doors if lone else [own]):
		var at := _defend_best(entry, _defend_frame(rect, d, doors, round_no, lone), map, space)
		if not at.is_empty() and (best.is_empty() or float(at["score"]) < float(best["score"])):
			best = at
	return {
		"spot": NavBuilder.snap(map, rect.get_center()) if best.is_empty() else best["spot"],
		"door": "" if lone else String(own["id"]),
		"door_pos": Vector2.INF if lone else own["pos"],
		"doors": doors,
	}


## The frame a defend spot by doorway `d` of room `rect` (one of the room's `doors`) is sought in
## (`defend_spot`): `{ id, pos, width, into, along, room, doors, wanted, lone }`, `into` the normal
## into the room, `along` its wall's axis, `wanted` the side of the axis member round `round_no`
## takes (the side with more wall first, then they alternate), `lone` a lone member's.
func _defend_frame(
	rect: Rect2,
	d: Dictionary,
	doors: Array,
	round_no: int,
	lone: bool,
) -> Dictionary:
	var pos: Vector2 = d["pos"]
	var into := HouseRooms.normal_into(rect, pos)
	var along := into.orthogonal()
	var first := _first_side(rect, pos, along)
	return {
		"id": d["id"],
		"pos": pos,
		"width": float(d["width"]),
		"into": into,
		"along": along,
		"room": rect,
		"doors": doors,
		"wanted": first if round_no % 2 == 0 else -first,
		"lone": lone,
	}


## The best defend spot in frame `f` (`_defend_frame`): of the candidates `DEFEND_DEPTHS` back and
## `DEFEND_LATERALS` past the jamb either side (`_defend_candidate`), the first with the lowest
## score (`_defend_score`). `{ score, spot }`, or {} when there is none.
func _defend_best(
	entry: AgentEntry,
	f: Dictionary,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var best := {}
	for at: Array in _offsets(DEFEND_DEPTHS, DEFEND_LATERALS):
		var c := _defend_candidate(entry, f, _offset_point(f, at), map, space)
		if c.is_empty():
			continue
		var score := _defend_score(f, c, at)
		if best.is_empty() or score < float(best["score"]):
			best = { "score": score, "spot": c["spot"] }
	return best


## The rank of defend candidate `c` (`_defend_candidate`) found at offset `at` (`_offsets`) in frame
## `f`, the lower the better: nearest the best depth and lateral, out of every funnel; a lone
## member's seeing the most doorways, any other's seeing its own doorway, on its `wanted` side; then
## low furniture on the line (cover seen over).
func _defend_score(f: Dictionary, c: Dictionary, at: Array) -> float:
	var depth: float = at[0]
	var lateral: float = at[1]
	var score: float = (absf(depth - DEFEND_DEPTH) + absf(lateral - DEFEND_LATERAL)
			+ float(c["funnel"]) * 1000.0)
	if f["lone"]:
		score -= float(c["sees"]) * 2000.0
	else:
		score += ((0.0 if c["sees_door"].has(f["id"]) else 3000.0)
				+ (0.0 if at[2] == f["wanted"] else 400.0))
	score += (0.0
			if c["cover"].has(f["id"]) or (f["lone"] and not c["cover"].is_empty())
			else 300.0)
	return score


## Every offset a spot back from a doorway is sought at: `[depth, lateral, side]` for each of
## `depths`, each of `laterals` past the jamb and each side of the axis (1, then -1), in that order.
func _offsets(depths: Array, laterals: Array) -> Array:
	var out: Array = []
	for depth: float in depths:
		for lateral: float in laterals:
			for s: int in [1, -1]:
				out.append([depth, lateral, s])
	return out


## The point at offset `at` (`_offsets`) in frame `f` (its doorway's `pos`, `width`, the normal
## `into` the room and the wall's axis `along`): `depth` into the room, `lateral` past the jamb on
## side `side`.
func _offset_point(f: Dictionary, at: Array) -> Vector2:
	var pos: Vector2 = f["pos"]
	var into: Vector2 = f["into"]
	var along: Vector2 = f["along"]
	var width: float = f["width"]
	var depth: float = at[0]
	var lateral: float = at[1]
	var s: int = at[2]
	return pos + into * depth + along * s * (width * 0.5 + lateral)


## The side (1 / -1 along `along`) with more of room `rect`'s wall from door `pos`, 1 when even.
func _first_side(rect: Rect2, pos: Vector2, along: Vector2) -> int:
	return (1 if HouseRooms.wall_length(rect, pos, along)
			>= HouseRooms.wall_length(rect, pos, -along) else -1)


## A candidate defend spot near `raw` in frame `f` (`_defend_frame`, `_ambush_ranking`: its `room`
## and the room's `doors`) (`defend_spot`): snapped onto the navmesh inside the room
## (dropped when the snap moves it off), with `funnel` (how many of the room's `doors` it stands in
## the fatal funnel of), `sees` / `sees_door` (the doorways it has a sight line to, how many and
## which) and `cover` (the ids of those with low furniture on the line, which it sees over), both
## lines looking through the frame's `bodies`: an ambush post's, so who stands where has no say in
## them.
## {} when it is no spot.
func _defend_candidate(
	entry: AgentEntry,
	f: Dictionary,
	raw: Vector2,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var inner := (f["room"] as Rect2).grow(-DEFEND_INSET)
	if not inner.has_point(raw):
		return {}
	var p := NavBuilder.snap(map, raw)
	if p.distance_to(raw) > DEFEND_SNAP or not inner.has_point(p):
		return {}
	var bodies: Array = f.get("bodies", [])
	var funnel := 0
	var sees: Dictionary = {}
	var cover: Dictionary = {}
	for d in f["doors"]:
		var pos: Vector2 = d["pos"]
		var into := HouseRooms.normal_into(f["room"], pos)
		var off := p - pos
		if (absf(off.dot(into.orthogonal())) < float(d["width"]) * 0.5 + DEFEND_BODY
				and off.dot(into) < DEFEND_FUNNEL_DEPTH):
			funnel += 1
		var aim := pos + into * DEFEND_DOOR_IN
		if entry._sees(space, p, aim, bodies):
			sees[d["id"]] = true
			if _low_cover(entry, space, p, aim, bodies):
				cover[d["id"]] = true
	return { "spot": p, "funnel": funnel, "sees": sees.size(), "sees_door": sees, "cover": cover }


## Whether furniture hides a ducked body at `from` from a standing eye at `to`, which the caller has
## already found seen: the 3D line from that eye to the ducked body's head is stopped by a piece
## (`AgentVision.hiding_piece`, `docs/cover-and-stance.md` A4; a body is no cover, `bodies` is
## unused in a twin world). A coffee table does not count: it hides nobody.
static func _low_cover(
	entry: AgentEntry,
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	bodies: Array,
) -> bool:
	if space == null:
		return false
	return entry.vision.hiding_piece(space, from, to, -1.0, bodies) != null


## Where member `nth` of `count` (`place`: x which post, y of how many) ordered to ambush a doorway
## from the room it leads into waits, `g` being that way in's entry geometry
## (`AgentEntry.geometry(id, room_key, map, space)`) (`docs/leadership.md` LD15, D17): a post in the
## room, off the doorway's axis, back from its wall and inside the room's walls, out of the fatal
## funnel of every doorway of the room, with a sight line to the threshold, and unseen from outside:
## no sight line to it from any slot or pie step of an entry into the room by that doorway. Among
## the hidden posts, the one the fewest landings of an entry's grenade into the room by that doorway
## reach wins (`_exposures`: a frag's burst counted first, then a stun's flash), then one out of
## every doorway's funnel, then one with low furniture on its line to the threshold (cover it sees
## over), then the nearest `AMBUSH_DEPTH` back; with none hidden, the least seen. Hidden means
## hidden wherever within `AMBUSH_SLACK` of the post the ambusher stops. Members alternate sides of
## the axis (member `nth`: the side with more wall first), and two on one side stand
## `AMBUSH_SPACING` apart. `{ spot, door_pos, seen }`: `door_pos` is the doorway's centre, where its
## gun goes, `seen` how many of those slots and pie steps see the post (0: hidden). {} for a null
## `g` (a doorway or room it does not know), or no post.
func ambush_spot(
	entry: AgentEntry,
	g: DoorwayGeometry,
	place: Vector2i,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var nth := place.x
	var count := place.y
	if g == null:
		return {}
	var bodies := _bodies()
	var ranking := _ambush_ranking(entry, g, map, space, bodies)
	var posts: Array = ranking["posts"]
	if posts.is_empty():
		return {}
	var first := _first_side(g.room(), g.pos(), g.along())
	var taken: Array = []
	var pick := {}
	for k in mini(nth, maxi(count - 1, 0)) + 1:
		var open := posts.filter(
			func(c): return not taken.any(
				func(t): return (t as Vector2).distance_to(c["spot"]) < AMBUSH_SPACING,
			),
		)
		pick = _best_post(ranking, open, first if k % 2 == 0 else -first, space)
		if pick.is_empty():
			return {}
		taken.append(pick["spot"])
	return { "spot": pick["spot"], "door_pos": g.pos(), "seen": pick["seen"] }


## Of the ambush posts `open` (of `ranking`, `_ambush_ranking`), the best for a member on side
## `wanted`: the lowest score, `RANK_SIDE` added off that side, the first among equals. Every rank
## below `seen` adds up to less than one `RANK_SEEN`, so only the posts tied on the least `seen` and
## side can be it, and only theirs have their exposures to an entry's grenade counted (`_expose`,
## once a post). `{ score, spot, seen }`, or {} for none.
func _best_post(
	ranking: Dictionary,
	open: Array,
	wanted: int,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var least := INF
	for c: Dictionary in open:
		least = minf(least, _coarse_rank(c, wanted))
	var pick := {}
	for c: Dictionary in open:
		if _coarse_rank(c, wanted) > least:
			continue
		_expose(ranking, c, space)
		var score := float(c["score"]) + (0.0 if int(c["side"]) == wanted else RANK_SIDE)
		if pick.is_empty() or score < float(pick["score"]):
			pick = { "score": score, "spot": c["spot"], "seen": c["seen"] }
	return pick


## Post `c`'s ranks for a member on side `wanted` that the ranks below them cannot outweigh: its
## side and how many see it.
static func _coarse_rank(c: Dictionary, wanted: int) -> float:
	return float(c["seen"]) * RANK_SEEN + (0.0 if int(c["side"]) == wanted else RANK_SIDE)


## Add to post `c`'s score (of `ranking`) the landings of an entry's grenade that reach it
## (`_exposures`), a frag's at `RANK_FRAG` each and a stun's at `RANK_STUN`, once: a post `exposed`
## already is left as it is.
func _expose(ranking: Dictionary, c: Dictionary, space: PhysicsDirectSpaceState3D) -> void:
	if c["exposed"]:
		return
	var exposed := _exposures(ranking["landings"], c["spot"], space)
	c["score"] = (float(c["score"]) + float(exposed[&"frag"]) * RANK_FRAG
			+ float(exposed[&"stun"]) * RANK_STUN)
	c["exposed"] = true


## The ranking of the ambush posts of entry geometry `g` (into its room `into`, the side the
## ambusher waits on), kept once worked out on a baked map, the NPC's own (`cache`) and shared on
## the map (`_shared`): `{ posts, landings }`, `posts` the candidates `{ spot, side, seen, score,
## exposed }` (`side` the side of the axis it lies on, `seen` how many slots and pie steps see it,
## `score` the post's rank before the side is weighed, the lower the better: hidden first, shielded
## from an entry's grenade once `exposed` (`_expose`, counted only for a post that can be picked),
## out of every funnel, cover on its line, then nearest `AMBUSH_DEPTH`) and `landings` where an
## entry's grenades land (`_bang_landings`), the lines of sight passed through `bodies` (`_bodies`).
func _ambush_ranking(
	entry: AgentEntry,
	g: DoorwayGeometry,
	map: RID,
	space: PhysicsDirectSpaceState3D,
	bodies: Array,
) -> Dictionary:
	var work := ambush_begin(entry, g, map, bodies)
	while not work.has("ranking"):
		ambush_step(work, map, space, AMBUSH_WHOLE)
	return work["ranking"]


## `ambush_begin` for a build's piece, the characters' bodies read as `ambush_spot` reads them.
func ambush_start(entry: AgentEntry, g: DoorwayGeometry, map: RID) -> Dictionary:
	return ambush_begin(entry, g, map, _bodies())


## The ranking of `g`'s ambush posts, begun: `{ ranking }` when it is worked out already (the NPC's
## own `cache` or the map's `_shared`), else the work in hand for `ambush_step`, which goes through
## the candidate offsets a chunk at a time and ends with `ranking` in it. The same ranking whatever
## the chunk, and kept (as `_ambush_ranking` keeps it) when the last chunk is done.
func ambush_begin(
	entry: AgentEntry, g: DoorwayGeometry, map: RID, bodies: Array = []
) -> Dictionary:
	var room_key := g.into()
	var key := "%s>%s" % [g.id(), room_key]
	if cache.has(key):
		return { "ranking": cache[key] }
	# Only an NPC's ranking (its body known: every body under its world root looked through) is
	# shared; a geometry with no NPC keeps its own.
	var npc := is_instance_valid(body)
	var shared_key := "%s|%s" % [entry.layouts.key(entry), key]
	if npc and EntryLayouts.per_map(_shared, map).has(shared_key):
		cache[key] = EntryLayouts.per_map(_shared, map)[shared_key]
		return { "ranking": cache[key] }
	var f := {
		"id": g.id(),
		"pos": g.pos(),
		"width": g.width(),
		"into": -g.out(),
		"along": g.along(),
		"room": g.room(),
		"doors": entry.room_doorways(room_key),
		"entry": entry,
		"bodies": bodies,
	}
	return {
		"key": key, "shared_key": shared_key, "npc": npc, "g": g, "f": f,
		"observers": _observers_of(g), "offsets": _offsets(AMBUSH_DEPTHS, AMBUSH_LATERALS),
		"cursor": 0, "posts": [], "layout": entry.layouts.key(entry),
	}


## The next `count` candidate offsets of the ranking in hand (`ambush_begin`), the last of them
## ending it: `ranking` is `{ posts, landings }` (`_ambush_ranking`) and is kept on a baked map. A
## ranking whose house or tunables (`EntryLayouts.key`) changed since `ambush_begin` is a mix of two
## layouts: it is kept nowhere and the work says `stale`, for its owner to begin again.
func ambush_step(
	work: Dictionary, map: RID, space: PhysicsDirectSpaceState3D, count: int
) -> void:
	var offsets: Array = work["offsets"]
	var posts: Array = work["posts"]
	var end := mini(int(work["cursor"]) + count, offsets.size())
	for i in range(int(work["cursor"]), end):
		var post := _ambush_post(work["f"], offsets[i], work["observers"], map, space)
		if not post.is_empty():
			posts.append(post)
	work["cursor"] = end
	if end < offsets.size():
		return
	var entry: AgentEntry = work["f"]["entry"]
	if work["layout"] != entry.layouts.key(entry):
		work["stale"] = true  # The house or a tunable changed under the chunks: keep nothing.
		return
	var ranking := { "posts": posts, "landings": _bang_landings(work["g"]) }
	if NavBuilder.ready(map):
		# Only keep what was snapped onto a baked map.
		cache[work["key"]] = ranking
		if work["npc"]:
			EntryLayouts.per_map(_shared, map)[work["shared_key"]] = ranking
	work["ranking"] = ranking


## The ambush post at offset `at` (`_offsets`) in frame `f` (`_ambush_ranking`: the doorway, its
## room and the room's doorways, the entry geometry it is one of, `entry`, and the characters'
## bodies its line to the doorway passes through), seen from `observers` (`_observers_of`):
## `{ spot, side, seen, score, exposed }`, its exposures to an entry's grenade not counted yet
## (`_expose`), or {} when it is no post (outside the room's inset, no spot there, no sight line to
## the doorway, or on its axis).
func _ambush_post(
	f: Dictionary,
	at: Array,
	observers: Array,
	map: RID,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var entry: AgentEntry = f["entry"]
	var rect: Rect2 = f["room"]
	var raw := _offset_point(f, at)
	if not rect.grow(-AMBUSH_INSET).has_point(raw):
		return {}
	var c := _defend_candidate(entry, f, raw, map, space)
	if c.is_empty() or not c["sees_door"].has(f["id"]):
		return {}
	var p: Vector2 = c["spot"]
	if absf((p - (f["pos"] as Vector2)).dot(f["along"])) < float(f["width"]) * 0.5 + DEFEND_BODY:
		return {}  # On the axis.
	var seen := _seen_by(entry, space, observers, p, f["bodies"])
	var score := (float(seen) * RANK_SEEN + float(c["funnel"]) * RANK_FUNNEL
			+ (0.0 if c["cover"].has(f["id"]) else RANK_NO_COVER)
			+ absf(float(at[0]) - AMBUSH_DEPTH))
	return { "spot": p, "side": at[2], "seen": seen, "score": score, "exposed": false }


## Where an entry's grenade of each kind (`BANG_KINDS`) thrown into the room of entry geometry `g`
## by its doorway may land (`EntryLandings.spots`, within the reach of a thrower that knows the
## grenade, `AgentThrow.reach_of`): kind -> `{ landings, radius, reach }`, `radius` its danger
## radius and `reach` how near furniture must be to shield a body from it (a stun's flash), from the
## grenade's own numbers (`GrenadeConfig.stats_of`).
func _bang_landings(g: DoorwayGeometry) -> Dictionary:
	var thrower := AgentThrow.new()
	var out := {}
	for kind: StringName in BANG_KINDS:
		var stats := GrenadeConfig.stats_of(kind)
		thrower.learn(stats)
		out[kind] = {
			"landings": EntryLandings.spots(g, thrower.reach_of(kind)),
			"radius": float(stats["danger_radius"]),
			"reach": float(stats["flash_cover_reach"]),
		}
	return out


## How many landings of an entry's grenade of each kind (`bangs`, `_bang_landings`) reach a body
## crouched at `p`: within the kind's danger radius and not shielded from the burst by the blast's
## own cover rule (`Explosion.shields`: the real 3D line from a landing on the floor to a ducked
## body, stopped by a wall or by furniture the line cannot clear; for a stun's flash the line to the
## eye, furniture only within its reach of it). Kind -> count.
func _exposures(
	bangs: Dictionary,
	p: Vector2,
	space: PhysicsDirectSpaceState3D,
) -> Dictionary:
	var out := {}
	for kind: StringName in BANG_KINDS:
		var bang: Dictionary = bangs[kind]
		var cover := CoverRule.new()
		cover.posture = BodyHeights.DUCK
		cover.cover_reach = bang["reach"]
		out[kind] = (bang["landings"] as Array).filter(
			func(l): return _reaches(l, p, float(bang["radius"]), space, cover),
		).size()
	return out


## Whether a burst on the floor at `landing` reaches a body at `p`: within `radius` and not shielded
## from it by `cover` (a null `space` shields nothing).
static func _reaches(
	landing: Vector2,
	p: Vector2,
	radius: float,
	space: PhysicsDirectSpaceState3D,
	cover: CoverRule,
) -> bool:
	if landing.distance_to(p) > radius:
		return false
	var burst := PlanSpace.lift(landing, Explosion.BURST_CENTRE)
	return space == null or not Explosion.shields(space, burst, p, cover)


## The twin rids of every character under the world root of `body` (a sight line passes through
## bodies, and who stands where while a post is worked out has no say in where it is), read once a
## call of `ambush_spot` for its ranking and its picks alike; none without a body in the tree.
func _bodies() -> Array:
	if not is_instance_valid(body) or not body.is_inside_tree():
		return []
	var root: Node = body.world_root()
	if root == null:
		return []
	var rids: Array = []
	for c in body.get_tree().get_nodes_in_group(&"characters"):
		if root.is_ancestor_of(c):
			rids.append_array(SightRay.exclude_of(c))
	return rids


## Who could see an ambush post of entry geometry `g` from outside: its `lookouts`, then each side's
## slots and pie steps (side 1 first).
func _observers_of(g: DoorwayGeometry) -> Array:
	var observers: Array = g.lookouts().duplicate()
	for side in [1, -1]:
		observers.append_array(g.ground().slots()[side])
		observers.append_array(g.pie()[side])
	return observers


## How many of `observers` see post `p` (`_sees_from`, `bodies` looked through); for a post none
## sees, the most that see any of the 8 points `AMBUSH_SLACK` round it.
func _seen_by(
	entry: AgentEntry,
	space: PhysicsDirectSpaceState3D,
	observers: Array,
	p: Vector2,
	bodies: Array,
) -> int:
	var seen := observers.filter(func(o): return _sees_from(entry, space, o, p, bodies)).size()
	if seen == 0:
		for k in 8:
			var q := p + Vector2.from_angle(TAU * k / 8.0) * AMBUSH_SLACK
			seen = maxi(
				seen,
				observers.filter(func(o): return _sees_from(entry, space, o, q, bodies)).size(),
			)
	return seen


## Whether someone standing at `from` sees `to` (over low cover; walls and tall furniture block it,
## `bodies` looked through), at any distance and whichever way it faces: what a stack outside could
## see of a post once it looks.
func _sees_from(
	entry: AgentEntry,
	space: PhysicsDirectSpaceState3D,
	from: Vector2,
	to: Vector2,
	bodies: Array,
) -> bool:
	return space == null or entry.vision.sight_hit(space, from, to, bodies).is_empty()

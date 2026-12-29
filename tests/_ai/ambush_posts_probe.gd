extends RefCounted
## Shared helper for the tests that pin where an ambush order's members wait to a capture
## (`docs/leadership.md` LD15, D17; not a test itself): `const AmbushPosts :=
## preload("res://tests/_ai/ambush_posts_probe.gd")`.
##
## The posts are read through the published `Doorways` (`doorways.gd`, loaded by path, as
## `slots_probe.gd` reads it): `new(world, openings, rooms)`, `geometry(id, into)` and
## `posts.ambush_spot(doorways, g, place)` with no body (so the ranking is the doorways' own, not
## the one the NPCs on the map share). The capture
## beside each test holds the full ranking (every post's grenade landings counted, each member its
## own): for every doorway of the house, laid from each room it joins, every member `nth` of an
## order to `count` (1 to `MAX_COUNT`), the post `ambush_spot` gave (`[x, y, seen]`, `[]` for none).

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const DOORWAYS_SCRIPT := "res://scenes/ai/perception/doorways.gd"
## The largest order a capture holds: past the hidden posts of a side, the later members fall to
## posts seen from outside, where the ranks below `seen` still decide.
const MAX_COUNT := 6
## How near (px) a post must lie to its captured spot.
const SPOT_TOLERANCE := 0.01


## Every post of the world's house (`t.world`'s rooms and openings, its navigation map and physics
## space): "<opening id>><room key>#<nth>/<count>" -> `[x, y, seen]`, or `[]` for no post.
static func posts_of(t: TestContext) -> Dictionary:
	var script := load(DOORWAYS_SCRIPT) as GDScript
	var doorways: RefCounted = script.new(t.world, t.world.openings, t.rooms)
	var ways: Array = []
	for o: Dictionary in t.world.openings:
		for k in o.get("rooms", []):
			ways.append(doorways.geometry(String(HouseRooms.opening_id(o)), String(k)))
	var out := {}
	for g: RefCounted in ways:
		for count in range(1, MAX_COUNT + 1):
			for nth in count:
				var at: Dictionary = doorways.posts.ambush_spot(doorways, g, Vector2i(nth, count))
				out["%s>%s#%d/%d" % [g.id(), g.into(), nth, count]] = (
					[]
					if at.is_empty()
					else [(at["spot"] as Vector2).x, (at["spot"] as Vector2).y, at["seen"]]
				)
	return out


## Check the world's posts (`posts_of`) against the capture at `path`, one check per post that
## differs (and one for the set of posts asked).
static func check_capture(t: TestContext, path: String) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if not t.require(file != null, "the capture exists (%s)" % path):
		return
	var expected: Dictionary = JSON.parse_string(file.get_as_text())
	var got := posts_of(t)
	var keys := got.keys()
	keys.sort()
	var want_keys := expected.keys()
	want_keys.sort()
	if not t.require(
			keys == want_keys,
			"the same doorways, rooms and places as the capture (%d, captured %d)"
				% [keys.size(), want_keys.size()],
	):
		return
	var differ: Array = []
	for key: String in keys:
		if not _same(got[key], expected[key]):
			differ.append("%s: %s, captured %s" % [key, got[key], expected[key]])
	t.check(
		differ.is_empty(),
		"every post of the %d asked is the captured one (%d differ: %s)"
			% [keys.size(), differ.size(), differ.slice(0, 8)],
	)


## Whether post `a` (`posts_of`) is the captured `b`: both none, or the same `seen` and a spot
## within `SPOT_TOLERANCE`.
static func _same(a: Array, b: Array) -> bool:
	if a.is_empty() or b.is_empty():
		return a.is_empty() and b.is_empty()
	return (Vector2(a[0], a[1]).distance_to(Vector2(b[0], b[1])) <= SPOT_TOLERANCE
			and int(a[2]) == int(b[2]))

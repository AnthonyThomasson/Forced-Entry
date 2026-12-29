extends RefCounted
## Shared helper for the test that pins the whole doorway geometry and view areas of generated
## houses to a capture (`ai/entry/doorway_geometry_capture`; not a test itself): `const
## DoorwayCapture := preload("res://tests/_ai/doorway_capture_probe.gd")`.
##
## The capture was taken when a geometry was a dictionary: it also holds `wall` (the room's wall
## either side of the door) and `spacing` (the slot spacing), which no code reads and the typed
## geometry does not have. `ways_of` leaves them out of what it reads and `check_house` out of the
## captured ways (`DROPPED`); the JSON is as captured. What `wall` decided, the ground's `side`, is
## still compared.
##
## `ways_of` is the ONE ADAPTER to the code that lays doorways: everything the capture holds is read
## through it, so a change of the owner or of the types changes only that function and never the
## capture. It reads the published `Doorways` (`doorways.gd`, loaded by path, as `slots_probe.gd`
## does), built on the house's own world with no NPC, so both views and corners are judged from a
## standing eye.
## The rest turns what it returns into plain JSON values and compares them with the capture's,
## numbers within `TOLERANCE`.

const HouseRooms := preload("res://scenes/ai/perception/house_rooms.gd")
const DOORWAYS_SCRIPT := "res://scenes/ai/perception/doorways.gd"
## How near a number must be to the captured one (px, or a unit vector's part).
const TOLERANCE := 0.01
## The step numbers are rounded to in the capture.
const ROUNDING := 0.001
## How many differences a failed check names.
const NAMED := 8
## The captured fields the typed geometry does not have.
const DROPPED := ["wall", "spacing"]
## The geometry's reads and its ground's, each under the name the capture holds it by.
const FIELDS := [
	"id", "into", "pos", "width", "out", "along", "room", "depth", "capacity", "corners", "pie",
	"lookouts",
]
const GROUND_FIELDS := ["kind", "files", "row1", "slots", "side"]
## The ground's reads only a ground laid on a baked map has.
const LAID_FIELDS := ["wall_n", "seq", "tail_from", "capped", "from", "from_room", "from_depth"]

# --- The adapter ----------------------------------------------------------------------------------


## Every way into a room through every doorway of a house: "<opening id>><room key>" ->
## `{ <geometry field>: value, ..., view }`, each field under the name the capture holds it by and
## only those the way has (`LAID_FIELDS` for a laid one, `views_lays` for one that carries layouts),
## `view` the polygon seen out of the doorway from inside that room. The house stands in `world`.
static func ways_of(world: Node, openings: Array, rooms: Array) -> Dictionary:
	var script := load(DOORWAYS_SCRIPT) as GDScript
	var doorways: RefCounted = script.new(world, openings, rooms)
	var map := NavWorld.map_of(world)
	var space := TwinSpace.space_of(world)
	var out := {}
	for o: Dictionary in openings:
		for k in o.get("rooms", []):
			var id := String(HouseRooms.opening_id(o))
			var into := String(k)
			var way := _fields_of(doorways.geometry(id, into))
			way["view"] = doorways.views.door_view(id, into, map, space)
			out["%s>%s" % [id, into]] = way
	return out


## What geometry `g` and its ground say, by name.
static func _fields_of(g: RefCounted) -> Dictionary:
	var out := {}
	for field: String in FIELDS:
		out[field] = g.call(field)
	var ground: RefCounted = g.call(&"ground")
	for field: String in GROUND_FIELDS:
		out[field] = ground.call(field)
	if ground.call(&"laid"):
		for field: String in LAID_FIELDS:
			out[field] = ground.call(field)
	var lays: Dictionary = ground.call(&"views_lays")
	if not lays.is_empty():
		out["views_lays"] = lays
	return out


# --- The houses -----------------------------------------------------------------------------------


## Build generated house `plan` from `house_seed` in a world of its own under `t.world` (its own
## physics space and navigation map), with its doors standing when `doors`, and wait for the map:
## `{ viewport, ways }` (`ways_of` of it), or {} when the map never comes up.
static func build(t: TestContext, plan: String, house_seed: int, doors: bool) -> Dictionary:
	StaticLedger.override(WorldGenDoorConfig, &"enabled", doors)
	var viewport := SubViewport.new()
	viewport.world_2d = World2D.new()
	viewport.disable_3d = true
	viewport.size = Vector2i(64, 64)
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	t.world.add_child(viewport)
	var root := Node2D.new()
	root.name = "World"
	viewport.add_child(root)
	var house := WorldGen.generate(house_seed, plan, Vector2.ZERO, root)
	var handle := await MatchBuilder.stage({ "house": house, "wait_nav": true }, root)
	if handle == null or not NavBuilder.ready(NavWorld.map_of(viewport)):
		viewport.queue_free()
		return {}
	var ways := ways_of(root, handle.doorways.openings(), handle.rooms)
	return { "viewport": viewport, "ways": ways }


# --- The capture ----------------------------------------------------------------------------------


## `value` as plain JSON values: a Vector2 as `[x, y]`, a Rect2 as `[x, y, w, h]`, every key a
## String, a number rounded to `ROUNDING`, one that is not finite as its name ("inf").
static func plain(value: Variant) -> Variant:
	var out: Variant = value
	match typeof(value):
		TYPE_VECTOR2:
			out = plain([value.x, value.y])
		TYPE_RECT2:
			out = plain([value.position.x, value.position.y, value.size.x, value.size.y])
		TYPE_FLOAT:
			if is_finite(value):
				out = snappedf(value, ROUNDING)
			else:
				out = str(value)
		TYPE_STRING_NAME:
			out = String(value)
		TYPE_ARRAY, TYPE_PACKED_VECTOR2_ARRAY:
			var items: Array = []
			for item in value:
				items.append(plain(item))
			out = items
		TYPE_DICTIONARY:
			var fields := {}
			for key in value:
				fields[str(key)] = plain(value[key])
			out = fields
	return out


## The capture at `path` (`{ house label: { way key: fields } }`), {} when there is none.
static func read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	return JSON.parse_string(file.get_as_text())


## Check the ways of house `label` (`ways_of`) against the captured `expected`: the same ways, then
## one check of every field of every way, naming the first differences.
static func check_house(
	t: TestContext,
	label: String,
	ways: Dictionary,
	expected: Dictionary,
) -> void:
	var got: Dictionary = plain(ways)
	expected = expected.duplicate(true)
	for way: Dictionary in expected.values():
		for field: String in DROPPED:
			way.erase(field)
	var keys := got.keys()
	keys.sort()
	var want_keys := expected.keys()
	want_keys.sort()
	if not t.require(
			keys == want_keys,
			"%s: the same doorways and rooms as the capture (%d, captured %d)"
				% [label, keys.size(), want_keys.size()],
	):
		return
	var differ: Array = []
	for key: String in keys:
		_compare(got[key], expected[key], key, differ)
	t.check(
		differ.is_empty(),
		"%s: every field and view area of its %d ways in is the captured one (%d differ: %s)"
			% [label, keys.size(), differ.size(), "; ".join(differ.slice(0, NAMED))],
	)


## Add to `differ` where plain value `got` is not the captured `want`, `path` naming where.
static func _compare(got: Variant, want: Variant, path: String, differ: Array) -> void:
	if got is Dictionary and want is Dictionary:
		var names: Array = got.keys()
		names.sort()
		var want_names: Array = want.keys()
		want_names.sort()
		if names != want_names:
			differ.append("%s: fields %s, captured %s" % [path, names, want_names])
			return
		for name: String in names:
			_compare(got[name], want[name], "%s.%s" % [path, name], differ)
	elif got is Array and want is Array:
		if got.size() != want.size():
			differ.append("%s: %d items, captured %d" % [path, got.size(), want.size()])
			return
		for i in got.size():
			_compare(got[i], want[i], "%s[%d]" % [path, i], differ)
	elif (got is float or got is int) and (want is float or want is int):
		if absf(float(got) - float(want)) > TOLERANCE:
			differ.append("%s: %s, captured %s" % [path, got, want])
	elif typeof(got) != typeof(want) or got != want:
		differ.append("%s: %s, captured %s" % [path, got, want])

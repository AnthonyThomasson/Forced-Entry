extends GameTest
## Pins the whole doorway geometry of generated houses, so a change of who lays it or of the types
## it comes in changes nothing about what is laid (#319): every field of every way into every room
## through every doorway, and the view seen out of it, is the one
## `doorway_geometry_capture.json` beside this test holds, a capture taken before the change
## (`tests/_ai/doorway_capture_probe.gd`, whose `ways_of` is the one adapter to the code). Numbers
## are compared within its tolerance. Geometry only: no actors, so it is judged from a standing eye.
##
## The houses give every layout kind (`wall`, `views`, `open_floor`, `dead_end`) and short rooms:
## the corner flat, the micro flat and Garage Home without doors, and the corner flat once more with
## its doors standing, as a match builds it.

const DoorwayCapture := preload("res://tests/_ai/doorway_capture_probe.gd")
const CAPTURE := "res://tests/ai/entry/doorway_geometry_capture.json"
## The houses captured, `label -> [plan, seed, doors standing]`.
const HOUSES := {
	"corner_flat#1": ["corner_flat", 1, false],
	"micro_flat#1": ["micro_flat", 1, false],
	"garage_home#1": ["garage_home", 1, false],
	"corner_flat#1 doors": ["corner_flat", 1, true],
}
## The layout kinds the houses must give between them, and the capacity of a short room (E13).
const KINDS := ["dead_end", "open_floor", "views", "wall"]
const SHORT_CAPACITY := 2


func describe() -> Dictionary:
	return {
		"name": "Doorway geometry of generated houses matches the capture",
		"description": "Every field of every way in and every doorway view of four generated "
			+ "houses is the one captured before the doorway code changed (#319).",
		"tags": ["ai", "entry", "geometry", "capture", "regression"],
		"timeout": 120.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 200, 200))
	s.switch(&"lighting.enabled", false)


func run(t: TestContext) -> void:
	var expected := DoorwayCapture.read(CAPTURE)
	if not t.require(
			expected.keys().size() == HOUSES.size(),
			"the capture holds the %d houses" % HOUSES.size(),
	):
		return
	var kinds := {}
	var short_rooms := 0
	for label: String in HOUSES:
		var spec: Array = HOUSES[label]
		var built: Dictionary = await DoorwayCapture.build(t, spec[0], spec[1], spec[2])
		if not t.require(
				not built.is_empty(),
				"%s is built and its navigation map comes up" % label,
		):
			return
		var ways: Dictionary = built["ways"]
		for way: Dictionary in ways.values():
			kinds[way["kind"]] = true
			short_rooms += 1 if int(way["capacity"]) == SHORT_CAPACITY else 0
		DoorwayCapture.check_house(t, label, ways, expected.get(label, {}))
		built["viewport"].queue_free()
		await t.frames(1)
	var got_kinds := kinds.keys()
	got_kinds.sort()
	t.check(got_kinds == KINDS, "the houses give every layout kind (%s)" % [got_kinds])
	t.check(short_rooms > 0, "a house has a short room (%d ways in)" % short_rooms)

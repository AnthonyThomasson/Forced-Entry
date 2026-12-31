extends GameTest
## #345: the starting crowd of a match, as recorded from the code before civilians could join and
## leave one (docs/civilians.md CV13, CV14): for several seeds, a lone house among them, where each
## civilian starts, the look it wears, its pace (drawn from its walk seed) and its spawn order, and
## where the world's random stream stands once the match is built. The literals were read off that
## code; a change to any draw of the starting crowd changes them.

const MainProbe := preload("res://tests/_main/main_probe.gd")
## The district seeds, each with the match's default count of civilians.
const DISTRICT_SEEDS := [7, 23, 100]
## The lone house: its seed, plan and the civilians asked for.
const LONE_SEED := 7
const LONE_PLAN := "garage_home"
const LONE_COUNT := 12
## How many of each crowd are spelt out, so a difference can be read.
const SPELT := 3
## The recorded crowds: `count`, the first `SPELT` rows (name, spot, style, look seed, pace, spawn
## order), the hash of every row and the world's stream.
const RECORDED := {
	"district 7": {
		"count": 100,
		"first": [
			"Civilian 1372.1,-97.1 borg 1086233383 0.677643 2",
			"Civilian 2 1480.6,2024.1 merc 3472649447 0.541568 3",
			"Civilian 3 1300.3,-461.3 borg 1513021165 0.634732 4",
		],
		"all": "a9117fd6c7302329b3915e553f9d0da76fc2d770aed78dc9611a787a4bb659bd",
		"stream": -5_470_852_028_710_175_730,
	},
	"district 23": {
		"count": 100,
		"first": [
			"Civilian 614.8,-3348.4 borg 2103957077 0.440334 2",
			"Civilian 2 -1744.2,20.0 merc 3031477559 0.538758 3",
			"Civilian 3 312.5,-829.2 borg 948935616 0.478807 4",
		],
		"all": "f8a621dea813d3da858fa9d166d0b983b57cc4d194c74ec3e16835e6cfe6b8c1",
		"stream": -7_002_480_812_876_679_714,
	},
	"district 100": {
		"count": 100,
		"first": [
			"Civilian -992.3,-190.4 borg 2585851137 0.586283 2",
			"Civilian 2 1753.8,-1608.6 borg 3065127868 0.656128 3",
			"Civilian 3 -1407.0,-263.2 merc 59937853 0.479610 4",
		],
		"all": "957f945c399659856dcd8957a09d804d82b012cd9b2f300012e1a45e6eafa19e",
		"stream": -8_459_382_380_442_622_139,
	},
	"lone house 7": {
		"count": 12,
		"first": [
			"Civilian 234.0,12.4 merc 3722397745 0.540291 2",
			"Civilian 2 65.4,11.0 borg 2769301951 0.676464 3",
			"Civilian 3 925.2,746.1 borg 1414009268 0.466745 4",
		],
		"all": "446dab16ca5f38de80f204cab38b258f0e7c335db4ff227c17d3ba66bedcd1cb",
		"stream": -1_601_785_294_859_701_474,
	},
}


func describe() -> Dictionary:
	return {
		"name": "The starting crowd is the recorded one for every seed",
		"description": "Matches in districts of several seeds and in a lone house: each civilian's "
			+ "spot, look, pace and spawn order, and the world's random stream, as recorded.",
		"tags": ["setup", "match", "district", "civilian", "spawn"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 300, 300))


func run(t: TestContext) -> void:
	for district_seed: int in DISTRICT_SEEDS:
		var world := _world(MainProbe.viewport(t))
		var handle := await MatchBuilder.build(MatchBuilder.spec({ "seed": district_seed }), world)
		_compare(t, "district %d" % district_seed, handle)
	var yard := MainProbe.viewport(t)
	var house := WorldGen.generate(LONE_SEED, LONE_PLAN, Vector2(600, 800), yard)
	var lone := await MatchBuilder.build(
		MatchBuilder.spec({ "seed": LONE_SEED, "house": house, "civilians": LONE_COUNT }),
		_world(yard),
	)
	_compare(t, "lone house %d" % LONE_SEED, lone)


## A world of its own under `viewport`.
func _world(viewport: SubViewport) -> Node2D:
	var world := Node2D.new()
	viewport.add_child(world)
	return world


## The crowd of `handle` is the one recorded as `key`.
func _compare(t: TestContext, key: String, handle: MatchHandle) -> void:
	var rows: Array = handle.crowd.civilians.map(_row)
	var got := {
		"count": rows.size(),
		"first": rows.slice(0, SPELT),
		"all": "\n".join(rows).sha256_text(),
		"stream": WorldRng.of(handle.world).state,
	}
	var want: Dictionary = RECORDED.get(key, {})
	for field: String in got:
		t.check(got[field] == want.get(field), "%s, %s: %s" % [key, field, var_to_str(got[field])])


## One civilian as recorded.
func _row(civilian: Node2D) -> String:
	var at := civilian.global_position
	var walk: RefCounted = civilian.get_node(^"CivilianController")._walk
	return "%s %.1f,%.1f %s %d %.6f %d" % [
		civilian.name,
		at.x,
		at.y,
		civilian.wardrobe.style,
		civilian.wardrobe.look_seed,
		walk.pace(),
		WorldRng.order_of(civilian.get_instance_id()),
	]

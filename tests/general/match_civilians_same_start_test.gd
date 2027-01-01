extends GameTest
## #345: the starting crowd of a match, as recorded from the code before civilians could join and
## leave one (docs/civilians.md CV13, CV14): for several seeds, a lone house among them, where each
## civilian starts, the look it wears, its pace (drawn from its walk seed) and its spawn order, and
## where the world's random stream stands once the match is built. The literals were read off that
## code; a change to any draw of the starting crowd changes them.
## Re-pinned for #343: every district road is 340 px (was 200, or 300 with parking), so the
## blocks, and with them the walkways and start spots, move, and seed 23 draws another crowd.
## Re-recorded only after the old district rows matched with the widths overridden to 200 and 300;
## the streams and the lone house are unchanged.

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
			"Civilian 1412.1,-97.1 borg 1086233383 0.677643 2",
			"Civilian 2 1520.6,2064.1 merc 3472649447 0.541568 3",
			"Civilian 3 1340.3,-461.3 borg 1513021165 0.634732 4",
		],
		"all": "68ceb2b086fd4062fc64a5ca524c65bcfd127f7292e10647ab395548f8a9fb33",
		"stream": -5_470_852_028_710_175_730,
	},
	"district 23": {
		"count": 100,
		"first": [
			"Civilian 614.8,-3388.4 borg 3277202753 0.558108 2",
			"Civilian 2 -2082.4,20.0 borg 462781272 0.675777 3",
			"Civilian 3 312.5,-829.2 merc 2272740150 0.650872 4",
		],
		"all": "c1e17fc3f6af86710d2867d708a2f78b0dd171c0413c8c41428bdb17fde73449",
		"stream": -7_002_480_812_876_679_714,
	},
	"district 100": {
		"count": 100,
		"first": [
			"Civilian -1032.3,-190.4 borg 2585851137 0.586283 2",
			"Civilian 2 1793.8,-1648.6 borg 3065127868 0.656128 3",
			"Civilian 3 -1447.0,-263.2 merc 59937853 0.479610 4",
		],
		"all": "e5e6facde22b236508cf4d33c17f2a702b5b370d26525563341c67a24b0faee0",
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

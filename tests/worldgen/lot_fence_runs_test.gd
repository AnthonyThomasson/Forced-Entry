extends GameTest
## A parking lot's fence run (#295, `LotFence.build`): a run rect, long either way, is stood as
## `lot_fence` pieces end to end that stay inside it, leave no gap a character could pass and none
## along the run longer than a segment cut allows; the district's pre-warm has painted every
## segment's art, whatever the run's length.

const PlanProbe := preload("res://tests/_general/plan_probe.gd")
## The runs: along x (a fence below a lot), along y (a fence at its side), one shorter than a whole
## segment, and runs far from the origin at fractional places and a hair off a length or a depth (a
## run laid in an angled lot's block is not a clean number wherever it stands, and a segment's art
## is cached by its size). Each 10 px deep, one a hair off it.
const RUNS := {
	"across": Rect2(100, 100, 500, 10),
	"down": Rect2(100, 200, 10, 330),
	"short": Rect2(300, 300, 70, 10),
	"far across": Rect2(7900.3719, 16_100.0009766, 500.0003, 10),
	"far down": Rect2(30_000.123, 7123.3719, 10, 330.00004),
	"on a step": Rect2(8000.1234, 9000.7, 47.99999, 10),
	"whole": Rect2(4000.3333, 8100.2468, 288.00002, 10),
	"a hair deep": Rect2(3064.867, 3389.0, 10.000244, 200),
}
## A segment is a whole number of these long (px) and no longer than the longest (the spec's own).
const SEGMENT_STEP := 16.0
const SEGMENT_MAX := 144.0
## A character is 28 px across: no hole in a fence may be wider than this leaves room to pass.
const PASSABLE := 20.0


func describe() -> Dictionary:
	return {
		"name": "A lot's fence run is stood as pieces within it, with pre-warmed art",
		"description": "LotFence.build fills a run rect along either axis with lot_fence "
			+ "pieces inside it, end to end, less than a character's width short at the ends; "
			+ "after DistrictPrewarm.furniture_requests they paint no flat art.",
		"tags": ["furniture", "parking", "art", "perf"],
		"timeout": 60.0,
	}


func configure(s: TestSetup) -> void:
	s.arena(Rect2(0, 0, 800, 600))


func run(t: TestContext) -> void:
	t.expect_near(
		(ObjectDefinitions.get_definition("lot_fence")["size"] as Vector2).y,
		WorldGenLotConfig.fence_depth,
		0.01,
		"the catalogue's fence is as deep as the layout draws a run",
	)
	PixelArt.warm(DistrictPrewarm.furniture_requests())
	PixelArt.finish_warming()
	var before := PixelArt._cache.keys()
	var holder := Node2D.new()
	holder.position = Vector2(40, 30)  # a run is in world space, wherever its holder is
	t.world.add_child(holder)
	for key: String in RUNS:
		var run_rect: Rect2 = RUNS[key]
		_check(t, key, run_rect, LotFence.build(holder, run_rect))
	for body: Node in PlanProbe.pieces_under(holder):
		FurnitureArt.of(FurnitureSpec.of(body as Node2D))
	var fresh: Array = []
	for cached: String in PixelArt._cache:
		if cached.ends_with("|flat") and not before.has(cached):
			fresh.append(cached.get_slice("|", 0).get_file())
	t.check(fresh.is_empty(), "the fences painted flat art the warm lacks: %s" % [fresh])


## The pieces of one run: lot fences inside it, end to end along it, and short of its ends by too
## little to pass.
func _check(t: TestContext, what: String, run_rect: Rect2, pieces: Array) -> void:
	if not t.require(not pieces.is_empty(), "%s: pieces stand" % what):
		return
	var along := Vector2.RIGHT if run_rect.size.x > run_rect.size.y else Vector2.DOWN
	var spans: Array[Vector2] = []
	for piece: Node2D in pieces:
		var size: Vector2 = piece.get("size")
		var area := Rect2(piece.global_position - size * 0.5, size)
		t.check(
			run_rect.grow(0.1).encloses(area),
			"%s: a piece %s stays in the run %s" % [what, area, run_rect],
		)
		t.expect_near(
			minf(size.x, size.y), 10.0, 0.1, "%s: a piece is as deep as the run" % what
		)
		var length := maxf(size.x, size.y)
		t.check(
			absf(length / SEGMENT_STEP - roundf(length / SEGMENT_STEP)) < 0.001
				and length <= SEGMENT_MAX + 0.001,
			"%s: a piece %.3f long is not a step of %d up to %d" % [
				what,
				length,
				SEGMENT_STEP,
				SEGMENT_MAX,
			],
		)
		spans.append(Vector2(area.position.dot(along), area.end.dot(along)))
	spans.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var widest := spans[0].x - run_rect.position.dot(along)
	for i in range(1, spans.size()):
		t.check(spans[i].x >= spans[i - 1].y - 0.1, "%s: pieces do not overlap" % what)
		widest = maxf(widest, spans[i].x - spans[i - 1].y)
	widest = maxf(widest, run_rect.end.dot(along) - spans[-1].y)
	t.check(widest < PASSABLE, "%s: the widest hole is %.1f px" % [what, widest])
